import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:leobuddy_app/core/memory_state.dart';
import 'package:leobuddy_app/core/schedule_state.dart';
import 'package:leobuddy_app/core/theme/app_theme.dart';
import 'package:leobuddy_app/features/schedule/schedule_board_state.dart';
import 'package:leobuddy_app/screens/schedule_board_screen.dart';

ProviderContainer _container() {
  final container = ProviderContainer();
  addTearDown(container.dispose);
  return container;
}

Future<void> _pumpSchedule(WidgetTester tester, {required bool wide}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = Size(wide ? 840 : 390, 844);
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.view.resetPhysicalSize);
  await tester.pumpWidget(
    ProviderScope(
      child: MaterialApp(
        theme: AppTheme.light,
        themeMode: ThemeMode.light,
        home: ScheduleBoardScreen(wideLayout: wide),
      ),
    ),
  );
}

void main() {
  test('default week and urgent countdown use one fixed UTC+8 demo clock', () {
    final container = _container();
    final board = container.read(scheduleBoardProvider);
    final week = board.selectedWeek;

    expect(week.id, defaultTeachingWeekId);
    expect(week.number, 14);
    expect(week.label, '第 14 教学周 (12.01 - 12.07)');
    expect(board.selectedTodos, hasLength(1));
    expect(board.selectedTodos.first.remainingMinutes(week.now), 18 * 60);
    expect(board.selectedTodos.first.isUrgent(week.now), isTrue);

    final exactly24Hours = DdlItem(
      id: 'boundary-24h',
      title: '边界',
      courseLabel: '演示',
      weekId: week.id,
      due: week.now.add(const Duration(hours: 24)),
    );
    expect(exactly24Hours.isUrgent(week.now), isFalse);
    expect(
      exactly24Hours.copyWith().remainingMinutes(week.now),
      24 * 60,
    );
  });

  test('adjacent half-open intervals do not conflict but overlap does', () {
    final container = _container();
    final week = container.read(scheduleBoardProvider).selectedWeek;
    AdoptedStudyBlock block(int start, int end) {
      return AdoptedStudyBlock(
        id: 'test-$start',
        taskId: 'test-$start',
        taskTitle: '测试自习',
        weekId: week.id,
        slot: StudySlot(
          id: 'slot-$start',
          weekday: DateTime.monday,
          dayLabel: '周一',
          startMinute: start,
          endMinute: end,
          location: '第三综合楼',
        ),
      );
    }

    expect(
      findScheduleConflicts(week, [block(9 * 60 + 40, 10 * 60)]),
      isEmpty,
    );
    final conflicts = findScheduleConflicts(
      week,
      [block(8 * 60 + 30, 8 * 60 + 45)],
    );
    expect(conflicts, hasLength(1));
    expect(conflicts.single.overlapMinutes, 15);
  });

  test('snapshot replaces only fixed courses and keeps shared user data', () {
    final container = _container();
    final notifier = container.read(scheduleBoardProvider.notifier);
    final before = container.read(scheduleBoardProvider);
    final adopted = container.read(adoptedScheduleBlocksProvider);
    final memories = container.read(memoriesProvider);
    notifier.addTodo(
      title: '本地新增待办',
      courseLabel: '软件工程',
      due: DateTime.utc(2025, 12, 11, 18),
    );
    final added = container.read(scheduleBoardProvider).todos.last;

    notifier.applySnapshot(defaultTeachingWeekId);
    notifier.applySnapshot(defaultTeachingWeekId);

    final after = container.read(scheduleBoardProvider);
    expect(after.selectedWeek.fixedCourses, hasLength(3));
    expect(after.todos.any((todo) => todo.id == added.id), isTrue);
    expect(container.read(adoptedScheduleBlocksProvider), same(adopted));
    expect(container.read(memoriesProvider), same(memories));
    expect(before.selectedWeekId, after.selectedWeekId);
    notifier.applySnapshot('2025-12-08');
    expect(container.read(scheduleBoardProvider).selectedWeekId, '2025-12-08');
  });

  test('free slots avoid busy blocks and adoption keeps its target week', () {
    final container = _container();
    final notifier = container.read(scheduleBoardProvider.notifier);
    final slots = notifier.findFreeSlots(softwareDesignTaskId);
    expect(slots, isNotEmpty);
    final board = container.read(scheduleBoardProvider);
    final due = board.selectedTodos.single.due;
    for (final slot in slots) {
      expect(
          slot.date!
              .add(Duration(minutes: slot.startMinute))
              .isBefore(board.selectedWeek.now),
          isFalse);
      expect(slot.date!.add(Duration(minutes: slot.endMinute)).isAfter(due),
          isFalse);
      expect(slot.weekday, DateTime.sunday);
    }
    expect(
      findScheduleConflicts(
        container.read(scheduleBoardProvider).selectedWeek,
        [
          AdoptedStudyBlock(
            id: 'candidate',
            taskId: 'os-lab-report',
            taskTitle: '操作系统实验报告',
            slot: slots.first,
          ),
        ],
      ),
      isEmpty,
    );

    container.read(adoptedScheduleBlocksProvider.notifier).adopt(
          taskId: 'os-lab-report',
          taskTitle: '操作系统实验报告',
          slots: [slots.first],
          weekId: defaultTeachingWeekId,
        );
    notifier.selectWeek('2025-12-08');
    expect(
      container
          .read(adoptedScheduleBlocksProvider)
          .where((block) => block.weekId == '2025-12-08'),
      isEmpty,
    );
  });

  testWidgets('840 grid keeps 240-style minimum day tracks and 300 DDL rail',
      (tester) async {
    await _pumpSchedule(tester, wide: true);
    expect(tester.getSize(find.byKey(const Key('schedule-grid-content'))),
        const Size(504, 621));
    expect(
        tester.getSize(find.byKey(const Key('schedule-todo-pane'))).width, 300);
    expect(find.text('软件工程'), findsWidgets);
    expect(find.text('操作系统'), findsWidgets);
    expect(find.text('数据库原理'), findsWidgets);
    expect(find.text('社团例会（记忆规避）'), findsOneWidget);
    expect(find.text('本周排程与固定课程 0 冲突'), findsOneWidget);
  });

  testWidgets('narrow tabs, todo completion and add form stay operable',
      (tester) async {
    await _pumpSchedule(tester, wide: false);
    await tester.tap(find.byKey(const Key('schedule-section-todos')));
    await tester.pump();
    expect(find.text('待办清单 (1)'), findsOneWidget);
    await tester.tap(find.byKey(const Key('todo-check-software-design-docs')));
    await tester.pump();
    expect(
      tester
          .widget<Checkbox>(
            find.byKey(const Key('todo-check-software-design-docs')),
          )
          .value,
      isTrue,
    );

    await tester.tap(find.byKey(const Key('add-todo-button')));
    await tester.pump();
    await tester.enterText(
      find.byKey(const Key('todo-title-field')),
      '新的实验任务',
    );
    await tester.tap(find.byKey(const Key('save-todo-button')));
    await tester.pump();
    expect(find.text('新的实验任务'), findsOneWidget);
    expect(find.text('待办清单 (3)'), findsOneWidget);
    expect(find.text('操作系统实验报告'), findsOneWidget);
    expect(find.text('六级听力复盘'), findsOneWidget);
  });

  testWidgets('sync validates locally, applies mock and closes without network',
      (tester) async {
    await _pumpSchedule(tester, wide: false);
    await tester.tap(find.byKey(const Key('sync-schedule')));
    await tester.pump();
    expect(find.byKey(const Key('sync-schedule-dialog')), findsOneWidget);
    await tester.tap(find.byKey(const Key('sync-primary-button')));
    await tester.pump();
    expect(find.text('请输入演示 Cookie'), findsOneWidget);

    await tester.enterText(
      find.byKey(const Key('demo-cookie-field')),
      'mock-only-not-a-real-cookie',
    );
    await tester.tap(find.byKey(const Key('sync-primary-button')));
    await tester.pump();
    expect(find.textContaining('未发送请求'), findsOneWidget);
    await tester.tap(find.byKey(const Key('sync-primary-button')));
    await tester.pump();
    expect(find.textContaining('未访问教务系统'), findsOneWidget);
    await tester.tap(find.byKey(const Key('sync-primary-button')));
    await tester.pump();
    expect(find.byKey(const Key('sync-schedule-dialog')), findsNothing);
  });
}
