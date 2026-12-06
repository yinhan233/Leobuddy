import 'package:flutter/material.dart';
import 'package:flutter_markdown/flutter_markdown.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:leobuddy_app/core/adaptive_shell.dart';
import 'package:leobuddy_app/core/memory_state.dart';
import 'package:leobuddy_app/core/schedule_state.dart';
import 'package:leobuddy_app/core/shell_tab.dart';
import 'package:leobuddy_app/core/theme/app_theme.dart';
import 'package:leobuddy_app/features/chat/chat_message_widgets.dart';
import 'package:leobuddy_app/features/chat/chat_state.dart';

ProviderContainer _container() {
  final container = ProviderContainer();
  addTearDown(container.dispose);
  return container;
}

Future<void> _pumpShell(WidgetTester tester) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(390, 844);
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

ProviderContainer _widgetContainer(WidgetTester tester) {
  return ProviderScope.containerOf(
    tester.element(find.byType(AdaptiveShell)),
  );
}

void main() {
  test('new conversations keep independent messages and transparent replies',
      () {
    final container = _container();
    final notifier = container.read(chatWorkspaceProvider.notifier);
    notifier.createConversation();
    final newId = container.read(chatWorkspaceProvider).selectedConversationId;

    notifier.updateDraft('本地问题');
    notifier.sendCurrent();
    expect(container.read(chatWorkspaceProvider).selectedConversation.messages,
        hasLength(2));
    expect(
      container
          .read(chatWorkspaceProvider)
          .selectedConversation
          .messages
          .last
          .text,
      contains('未调用在线模型或后端服务'),
    );

    notifier.selectConversation('policy-schedule');
    expect(container.read(chatWorkspaceProvider).selectedConversation.messages,
        hasLength(2));
    notifier.selectConversation(newId);
    expect(container.read(chatWorkspaceProvider).selectedConversation.draft,
        isEmpty);
  });

  test('schedule adoption reads edited slots and never duplicates a task', () {
    final container = _container();
    final draft = container.read(scheduleDraftProvider);
    final edited = [
      for (final slot in draft.slots)
        StudySlot(
          id: slot.id,
          weekday: slot.weekday,
          dayLabel: slot.dayLabel,
          startMinute: 20 * 60,
          endMinute: 22 * 60,
          location: '第三综合楼',
        ),
    ];
    container.read(scheduleDraftProvider.notifier).replaceSlots(edited);
    final notifier = container.read(adoptedScheduleBlocksProvider.notifier);
    notifier.adopt(
      taskId: draft.taskId,
      taskTitle: draft.taskTitle,
      slots: edited,
    );
    notifier.adopt(
      taskId: draft.taskId,
      taskTitle: draft.taskTitle,
      slots: edited,
    );

    final blocks = container.read(adoptedScheduleBlocksProvider);
    expect(blocks, hasLength(2));
    expect(blocks.map((block) => block.taskId).toSet(), {draft.taskId});
    expect(blocks.every((block) => block.slot.startMinute == 20 * 60), isTrue);
    expect(blocks.map((block) => block.slot.weekday).toSet(), {4, 6});
  });

  test('demo memories have four basics and one stable recent goal', () {
    final container = _container();
    final first = container.read(memoriesProvider);
    final second = container.read(memoriesProvider);

    expect(first, same(second));
    expect(first.where((memory) => !memory.isRecentGoal), hasLength(4));
    expect(
      first.singleWhere((memory) => memory.isRecentGoal).id,
      softwareDesignGoalMemoryId,
    );
  });

  testWidgets('all five policy modules expose their interactions',
      (tester) async {
    await _pumpShell(tester);
    expect(find.byType(ToolDisclosure), findsOneWidget);
    expect(find.byType(MarkdownBody), findsOneWidget);
    expect(find.byType(CitationPill), findsOneWidget);
    expect(find.byType(SchedulePreviewCard), findsOneWidget);
    expect(find.byType(MemoryUpdateHint), findsOneWidget);

    await tester.ensureVisible(find.byKey(const Key('tool-disclosure')));
    await tester.tap(find.byKey(const Key('tool-disclosure')));
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.byKey(const Key('tool-arguments')), findsOneWidget);
    expect(find.textContaining('"top_k": 4'), findsOneWidget);

    await tester.ensureVisible(find.byKey(const Key('citation-pill')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('citation-pill')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('citation-popover')), findsOneWidget);
    expect(find.textContaining('演示索引（未核实）'), findsOneWidget);
    expect(find.textContaining('条号：第十九条'), findsOneWidget);
    await tester.tap(find.text('关闭'));
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.byKey(const Key('edit-schedule')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('edit-schedule')));
    await tester.pump();
    await tester.enterText(
      find.byKey(const Key('schedule-time-周四')),
      '21:00-19:00',
    );
    await tester.tap(find.byKey(const Key('save-schedule-edit')));
    await tester.pump();
    expect(find.textContaining('结束时间晚于开始时间'), findsOneWidget);

    await tester.enterText(
      find.byKey(const Key('schedule-time-周四')),
      '20:00-22:00',
    );
    await tester.tap(find.byKey(const Key('save-schedule-edit')));
    await tester.pump();
    expect(find.textContaining('20:00-22:00 · 第三综合楼'), findsOneWidget);
    await tester.tap(find.byKey(const Key('adopt-schedule')));
    await tester.pump();
    expect(find.text('已写入周课表'), findsOneWidget);
    expect(_widgetContainer(tester).read(adoptedScheduleBlocksProvider),
        hasLength(2));

    await tester.ensureVisible(find.byKey(const Key('memory-update-hint')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('memory-update-hint')));
    await tester.pump();
    expect(
      _widgetContainer(tester).read(selectedShellTabProvider),
      ShellTab.memory,
    );
  });

  testWidgets('drawer new chat sends locally and preserves draft on resize',
      (tester) async {
    await _pumpShell(tester);
    await tester.tap(find.byKey(const Key('chat-drawer-button')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('new-conversation-button')));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byKey(const Key('chat-draft-field')),
      '新的本地问题',
    );
    await tester.pump();
    await tester.tap(find.byKey(const Key('send-message-button')));
    await tester.pump();
    expect(find.textContaining('未调用在线模型或后端服务'), findsOneWidget);

    await tester.enterText(
      find.byKey(const Key('chat-draft-field')),
      '保留这份草稿',
    );
    tester.view.physicalSize = const Size(840, 844);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('chat-session-sidebar')), findsOneWidget);
    expect(find.byType(Drawer), findsNothing);
    final field = tester.widget<TextField>(
      find.byKey(const Key('chat-draft-field')),
    );
    expect(field.controller!.text, '保留这份草稿');
  });
}
