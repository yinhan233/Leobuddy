import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:leobuddy_app/core/memory_state.dart';
import 'package:leobuddy_app/core/theme/app_theme.dart';
import 'package:leobuddy_app/screens/memory_hub_screen.dart';

ProviderContainer _container() {
  final container = ProviderContainer();
  addTearDown(container.dispose);
  return container;
}

Future<void> _pumpMemory(WidgetTester tester, {bool wide = false}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = Size(wide ? 1000 : 390, 844);
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.view.resetPhysicalSize);
  await tester.pumpWidget(
    ProviderScope(
      child: MaterialApp(
        theme: AppTheme.light,
        themeMode: ThemeMode.light,
        home: Scaffold(
          body: MemoryHubScreen(wideLayout: wide),
        ),
      ),
    ),
  );
}

void main() {
  test('shared initial memories stay five records in two-two-one categories',
      () {
    final container = _container();
    final memories = container.read(memoriesProvider);

    expect(memories, hasLength(5));
    expect(
      memories.where((memory) => memory.category == MemoryCategory.profile),
      hasLength(2),
    );
    expect(
      memories.where((memory) => memory.category == MemoryCategory.habit),
      hasLength(2),
    );
    expect(
      memories.where((memory) => memory.category == MemoryCategory.goal),
      hasLength(1),
    );
    expect(
      memories.map((memory) => memory.id).toSet(),
      contains(softwareDesignGoalMemoryId),
    );
  });

  test('editing preserves source and rejects blank without changing timestamp',
      () {
    final container = _container();
    final notifier = container.read(memoryStoreProvider.notifier);
    final original = container.read(memoriesProvider).first;

    expect(
      () => notifier.updateMemory(original.id, '   '),
      throwsArgumentError,
    );
    expect(
        container.read(memoriesProvider).first.updatedAt, original.updatedAt);

    notifier.updateMemory(original.id, '新的专业背景');
    final updated = container.read(memoriesProvider).first;
    expect(updated.detail, '新的专业背景');
    expect(updated.source, original.source);
    expect(updated.category, original.category);
    expect(updated.updatedAt, isNot(original.updatedAt));
  });

  test('forget and clear tombstones prevent deleted records from returning',
      () {
    final container = _container();
    final notifier = container.read(memoryStoreProvider.notifier);
    notifier.forgetMemory(softwareDesignGoalMemoryId);
    expect(
      container.read(memoriesProvider).any(
            (memory) => memory.id == softwareDesignGoalMemoryId,
          ),
      isFalse,
    );
    expect(
      container.read(forgottenMemoryIdsProvider),
      contains(softwareDesignGoalMemoryId),
    );

    final remainingIds =
        container.read(memoriesProvider).map((memory) => memory.id).toSet();
    notifier.clearMemories();
    expect(container.read(memoriesProvider), isEmpty);
    expect(
      container.read(forgottenMemoryIdsProvider),
      containsAll(remainingIds),
    );
  });

  testWidgets('search intersection empty state can add a visible first result',
      (tester) async {
    await _pumpMemory(tester);
    expect(find.text('全部 (5)'), findsOneWidget);
    await tester.enterText(
      find.byKey(const Key('memory-search-field')),
      '没有匹配的关键词',
    );
    await tester.pump();
    expect(find.byKey(const Key('memory-empty-state')), findsOneWidget);

    await tester.tap(find.byKey(const Key('empty-add-memory-button')));
    await tester.pump();
    await tester.enterText(
      find.byKey(const Key('new-memory-detail')),
      '喜欢晚间整理实验笔记',
    );
    await tester.tap(find.byKey(const Key('save-new-memory')));
    await tester.pump();

    expect(find.byKey(const Key('memory-empty-state')), findsNothing);
    expect(find.text('喜欢晚间整理实验笔记'), findsOneWidget);
    expect(find.text('全部 (6)'), findsOneWidget);
    expect(find.text('手动录入'), findsOneWidget);
    expect(
      tester
          .widget<TextField>(
            find.byKey(const Key('memory-search-field')),
          )
          .controller!
          .text,
      isEmpty,
    );
  });

  testWidgets('inline edit cancel and save preserve the original card source',
      (tester) async {
    await _pumpMemory(tester);
    const editKey = Key('edit-memory-basic-major-grade');
    await tester.tap(find.byKey(editKey));
    await tester.pump();
    final field = find.byKey(
      const Key('memory-edit-field-basic-major-grade'),
    );
    expect(field, findsOneWidget);
    await tester.enterText(field, '   ');
    await tester
        .tap(find.byKey(const Key('save-memory-edit-basic-major-grade')));
    await tester.pump();
    expect(find.text('记忆内容不能为空'), findsOneWidget);

    await tester
        .tap(find.byKey(const Key('cancel-memory-edit-basic-major-grade')));
    await tester.pump();
    expect(find.text('信息学院软件工程专业，24 级。'), findsOneWidget);

    await tester.tap(find.byKey(editKey));
    await tester.pump();
    await tester.enterText(field, '信息学院软件工程专业 2024 级本科生');
    await tester
        .tap(find.byKey(const Key('save-memory-edit-basic-major-grade')));
    await tester.pump();
    expect(find.text('信息学院软件工程专业 2024 级本科生'), findsOneWidget);
    expect(find.text('对话显式指令'), findsWidgets);
  });

  testWidgets('clear confirmation reports all records and cancel is a no-op',
      (tester) async {
    await _pumpMemory(tester);
    await tester.enterText(
      find.byKey(const Key('memory-search-field')),
      '近期目标',
    );
    await tester.pump();
    await tester.tap(find.byKey(const Key('clear-memories-button')));
    await tester.pump();
    expect(find.textContaining('全部 5 条个人记忆'), findsOneWidget);
    await tester.tap(find.byKey(const Key('cancel-clear-memories')));
    await tester.pump();
    expect(
        find.byKey(const Key('memory-card-recent-goal-software-design-docs')),
        findsOneWidget);

    await tester.tap(find.byKey(const Key('clear-memories-button')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('confirm-clear-memories')));
    await tester.pump();
    expect(find.byKey(const Key('memory-empty-state')), findsOneWidget);
    expect(find.text('已清空全部个人记忆'), findsOneWidget);
  });
}
