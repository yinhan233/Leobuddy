import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:leobuddy_app/core/adaptive_shell.dart';
import 'package:leobuddy_app/core/schedule_state.dart';
import 'package:leobuddy_app/core/theme/app_theme.dart';
import 'package:leobuddy_app/main.dart';
import 'package:leobuddy_app/screens/login_demo_screen.dart';
import 'package:leobuddy_app/screens/memory_hub_screen.dart';
import 'package:leobuddy_app/screens/schedule_board_screen.dart';

Future<ProviderContainer> _pump(
  WidgetTester tester,
  Widget home, {
  Size size = const Size(390, 844),
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.view.resetPhysicalSize);
  final container = ProviderContainer();
  addTearDown(container.dispose);
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        theme: AppTheme.light,
        themeMode: ThemeMode.light,
        home: home,
      ),
    ),
  );
  return container;
}

void main() {
  testWidgets('completely empty form can still enter demo workspace',
      (tester) async {
    await _pump(tester, const LeoBuddyApp());
    expect(find.byType(LoginDemoScreen), findsOneWidget);
    await tester.ensureVisible(find.byKey(const Key('demo-login-button')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('demo-login-button')));
    await tester.pump();

    expect(find.byType(LoginDemoScreen), findsNothing);
    expect(find.byType(AdaptiveShell), findsOneWidget);
    expect(find.byType(BottomNavigationBar), findsOneWidget);
  });

  testWidgets('wide history tabs switch the actual selected conversation',
      (tester) async {
    await _pump(
      tester,
      const AdaptiveShell(),
      size: const Size(1000, 844),
    );
    await tester.tap(find.byKey(const Key('conversation-curriculum-credits')));
    await tester.pump();
    expect(find.text('24级培养方案学分核对'), findsWidgets);
    expect(find.text('24级培养方案里，学分核对应该先看哪些部分？'), findsOneWidget);

    await tester.tap(find.byKey(const Key('conversation-english-plan')));
    await tester.pump();
    expect(find.text('六级冲刺时间拆解'), findsWidgets);
    expect(find.text('六级冲刺可以怎样拆解时间？'), findsOneWidget);
  });

  testWidgets('two adopted chat blocks appear once in the schedule tab',
      (tester) async {
    final container = await _pump(
      tester,
      const AdaptiveShell(),
      size: const Size(1000, 844),
    );
    final slots = [
      const StudySlot(
        id: 'thursday-evening',
        weekday: DateTime.thursday,
        dayLabel: '周四',
        startMinute: 20 * 60,
        endMinute: 22 * 60,
        location: '第三综合楼',
      ),
      const StudySlot(
        id: 'saturday-evening',
        weekday: DateTime.saturday,
        dayLabel: '周六',
        startMinute: 19 * 60,
        endMinute: 21 * 60,
        location: '第三综合楼',
      ),
    ];
    final notifier = container.read(adoptedScheduleBlocksProvider.notifier);
    notifier.adopt(
      taskId: softwareDesignTaskId,
      taskTitle: softwareDesignTaskTitle,
      slots: slots,
    );
    notifier.adopt(
      taskId: softwareDesignTaskId,
      taskTitle: softwareDesignTaskTitle,
      slots: slots,
    );
    expect(container.read(adoptedScheduleBlocksProvider), hasLength(2));

    await tester.tap(find.byKey(const Key('nav-schedule')));
    await tester.pumpAndSettle();
    expect(find.text('软工概要设计'), findsNWidgets(2));
    expect(find.text('三综'), findsNWidgets(2));
    final blocks = container.read(adoptedScheduleBlocksProvider);
    expect(blocks.map((block) => block.slot.startMinute), [20 * 60, 19 * 60]);
    expect(
        blocks.map((block) => block.weekId).toSet(), {defaultTeachingWeekId});
  });

  testWidgets('snapshot mode previews and applies only local demo data',
      (tester) async {
    await _pump(
      tester,
      const Scaffold(body: ScheduleBoardScreen(wideLayout: false)),
    );
    await tester.tap(find.byKey(const Key('sync-schedule')));
    await tester.pump();
    await tester.tap(find.text('加载华农标准快照'));
    await tester.pump();
    await tester.tap(find.byKey(const Key('sync-primary-button')));
    await tester.pump();
    expect(find.textContaining('本地快照预览已生成'), findsOneWidget);

    await tester.tap(find.byKey(const Key('sync-primary-button')));
    await tester.pump();
    expect(find.textContaining('已加载本地演示快照'), findsOneWidget);
    expect(find.textContaining('未访问教务系统'), findsOneWidget);
    await tester.tap(find.byKey(const Key('sync-primary-button')));
    await tester.pump();
    expect(find.byKey(const Key('sync-schedule-dialog')), findsNothing);
  });

  testWidgets('week navigation updates the shared label and todo count',
      (tester) async {
    await _pump(
      tester,
      const Scaffold(body: ScheduleBoardScreen(wideLayout: false)),
    );
    await tester.tap(find.byKey(const Key('next-week')));
    await tester.pump();
    expect(find.text('第 15 教学周 (12.08 - 12.14)'), findsOneWidget);
    expect(find.text('待办清单 (0)'), findsOneWidget);

    await tester.tap(find.byKey(const Key('previous-week')));
    await tester.pump();
    expect(find.text('第 14 教学周 (12.01 - 12.07)'), findsOneWidget);
    expect(find.text('待办清单 (3)'), findsOneWidget);
  });

  testWidgets('overlap produces a data-derived conflict banner',
      (tester) async {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    container.read(adoptedScheduleBlocksProvider.notifier).adopt(
      taskId: 'conflict-task',
      taskTitle: '冲突自习',
      slots: const [
        StudySlot(
          id: 'conflict-slot',
          weekday: DateTime.monday,
          dayLabel: '周一',
          startMinute: 8 * 60 + 30,
          endMinute: 9 * 60,
          location: '第三综合楼',
        ),
      ],
    );
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1000, 844);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: AppTheme.light,
          home: const Scaffold(
            body: ScheduleBoardScreen(wideLayout: true),
          ),
        ),
      ),
    );
    expect(find.textContaining('1 冲突'), findsOneWidget);
    expect(find.textContaining('需调整 30 分钟'), findsOneWidget);
  });

  testWidgets('category and search intersect and single forget updates counts',
      (tester) async {
    await _pump(
        tester, const Scaffold(body: MemoryHubScreen(wideLayout: false)));
    await tester.tap(find.text('学习习惯 (2)'));
    await tester.pump();
    await tester.enterText(
      find.byKey(const Key('memory-search-field')),
      '19:00',
    );
    await tester.pump();
    expect(find.text('偏好 19:00-21:00 的完整自习时段。'), findsOneWidget);
    expect(find.text('晚间偏好第三综合楼。'), findsNothing);

    await tester.tap(find.byKey(const Key('clear-memory-search')));
    await tester.pump();
    await tester.ensureVisible(
      find.byKey(const Key('forget-memory-basic-study-place')),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('forget-memory-basic-study-place')));
    await tester.pump();
    expect(find.text('已遗忘该条记忆'), findsOneWidget);
    expect(find.text('学习习惯 (1)'), findsOneWidget);
    expect(find.text('晚间偏好第三综合楼。'), findsNothing);
  });
}
