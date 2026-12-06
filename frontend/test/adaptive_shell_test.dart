import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:leobuddy_app/core/adaptive_shell.dart';
import 'package:leobuddy_app/core/shell_tab.dart';
import 'package:leobuddy_app/core/theme/app_colors.dart';
import 'package:leobuddy_app/core/theme/app_theme.dart';
import 'package:leobuddy_app/screens/chat_workspace_screen.dart';
import 'package:leobuddy_app/screens/campus_query_screen.dart';
import 'package:leobuddy_app/screens/memory_hub_screen.dart';
import 'package:leobuddy_app/screens/settings_screen.dart';
import 'package:leobuddy_app/screens/schedule_board_screen.dart';

const _wideSidebar = Key('wide-sidebar');
const _narrowNavigation = Key('narrow-navigation');

Future<void> _pumpApp(WidgetTester tester, Size size) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.view.resetPhysicalSize);
  await tester.pumpWidget(
    ProviderScope(
      child: MaterialApp(
        theme: AppTheme.light,
        themeMode: ThemeMode.light,
        home: const AdaptiveShell(),
      ),
    ),
  );
}

Future<void> _resize(WidgetTester tester, Size size) async {
  tester.view.physicalSize = size;
  await tester.pump();
}

void _expectTab(ShellTab tab) {
  if (tab == ShellTab.chat) {
    expect(find.byType(ChatWorkspaceScreen), findsOneWidget);
    return;
  }
  if (tab == ShellTab.schedule) {
    expect(find.byType(ScheduleBoardScreen), findsOneWidget);
    return;
  }
  if (tab == ShellTab.campus) {
    expect(find.byType(CampusQueryScreen), findsOneWidget);
    return;
  }
  expect(find.byType(SettingsScreen), findsOneWidget);
}

void main() {
  test('primary buttons and cards resolve the frozen tokens', () {
    final theme = AppTheme.light;
    final buttonStyle = theme.filledButtonTheme.style!;

    expect(
      buttonStyle.backgroundColor!.resolve({WidgetState.hovered}),
      AppColors.brandHover,
    );
    expect(
      buttonStyle.backgroundColor!.resolve({WidgetState.pressed}),
      AppColors.brandHover,
    );
    expect(buttonStyle.backgroundColor!.resolve({}), AppColors.brand);
    final buttonShape =
        buttonStyle.shape!.resolve({}) as RoundedRectangleBorder;
    expect(buttonShape.borderRadius, AppRadius.controlBorder);

    final cardShape = theme.cardTheme.shape! as RoundedRectangleBorder;
    expect(
      cardShape.side,
      const BorderSide(color: AppColors.border, width: 1),
    );
  });

  testWidgets('839px uses only the 56px bottom navigation', (tester) async {
    await _pumpApp(tester, const Size(839, 600));

    expect(find.byKey(_narrowNavigation), findsOneWidget);
    expect(find.byKey(_wideSidebar), findsNothing);
    expect(find.byType(BottomNavigationBar), findsOneWidget);
    expect(tester.getSize(find.byKey(_narrowNavigation)), const Size(839, 56));
    expect(
      tester.getSize(find.byType(BottomNavigationBar)),
      const Size(839, 56),
    );
    final borderBox = tester.widget<DecoratedBox>(
      find.byKey(const Key('narrow-navigation-border')),
    );
    expect(borderBox.position, DecorationPosition.foreground);
    final decoration = borderBox.decoration as BoxDecoration;
    expect(decoration.color, isNull);
    expect(
      (decoration.border! as Border).top,
      const BorderSide(color: AppColors.border, width: 1),
    );
  });

  testWidgets('840px uses only the 64px sidebar', (tester) async {
    await _pumpApp(tester, const Size(840, 600));

    expect(find.byKey(_wideSidebar), findsOneWidget);
    expect(find.byKey(_narrowNavigation), findsNothing);
    expect(find.byType(BottomNavigationBar), findsNothing);
    expect(tester.getSize(find.byKey(_wideSidebar)), const Size(64, 600));
    expect(
      tester.getSize(find.byKey(const Key('chat-workspace'))),
      const Size(776, 600),
    );
    expect(
      tester.getSize(find.byKey(const Key('chat-session-sidebar'))),
      const Size(240, 600),
    );
  });

  testWidgets('tapping narrow destinations shows the matching content',
      (tester) async {
    await _pumpApp(tester, const Size(390, 700));
    _expectTab(ShellTab.chat);

    await tester.tap(find.byKey(const Key('nav-schedule')));
    await tester.pump();
    _expectTab(ShellTab.schedule);

    await tester.tap(find.byKey(const Key('nav-settings')));
    await tester.pump();
    _expectTab(ShellTab.settings);
    await tester.tap(find.byKey(const Key('settings-memory')));
    await tester.pump();
    expect(find.byType(MemoryHubScreen), findsOneWidget);
  });

  testWidgets('tapping wide destinations shows the matching content',
      (tester) async {
    await _pumpApp(tester, const Size(1000, 700));

    await tester.tap(find.byKey(const Key('nav-schedule')));
    await tester.pump();
    _expectTab(ShellTab.schedule);

    await tester.tap(find.byKey(const Key('nav-settings')));
    await tester.pump();
    _expectTab(ShellTab.settings);
    await tester.tap(find.byKey(const Key('settings-memory')));
    await tester.pump();
    expect(find.byType(MemoryHubScreen), findsOneWidget);
  });

  testWidgets('selection survives resizing across both sides of the breakpoint',
      (tester) async {
    await _pumpApp(tester, const Size(839, 600));
    await tester.tap(find.byKey(const Key('nav-schedule')));
    await tester.pump();

    await _resize(tester, const Size(840, 600));
    expect(find.byKey(_wideSidebar), findsOneWidget);
    expect(find.byKey(_narrowNavigation), findsNothing);
    _expectTab(ShellTab.schedule);

    await tester.tap(find.byKey(const Key('nav-settings')));
    await tester.pump();
    await _resize(tester, const Size(600, 320));
    expect(find.byKey(_narrowNavigation), findsOneWidget);
    expect(find.byKey(_wideSidebar), findsNothing);
    _expectTab(ShellTab.settings);
  });

  testWidgets('short wide layouts keep navigation and avatar available',
      (tester) async {
    await _pumpApp(tester, const Size(900, 220));

    expect(find.byKey(const Key('nav-chat')), findsOneWidget);
    expect(find.byType(CircleAvatar), findsOneWidget);
    expect(find.bySemanticsLabel('当前用户头像'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('bottom safe area is separate from the 56px navigation',
      (tester) async {
    await _pumpApp(tester, const Size(390, 700));
    tester.view.padding = const FakeViewPadding(bottom: 24);
    addTearDown(tester.view.resetPadding);
    await tester.pump();

    final navigationRect = tester.getRect(find.byKey(_narrowNavigation));
    expect(navigationRect.size, const Size(390, 56));
    expect(navigationRect.bottom, 676);
    expect(tester.takeException(), isNull);
  });
}
