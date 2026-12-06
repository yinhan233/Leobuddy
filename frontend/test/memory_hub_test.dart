import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:leobuddy_app/core/api_client.dart';
import 'package:leobuddy_app/core/auth_state.dart';
import 'package:leobuddy_app/core/memory_state.dart';
import 'package:leobuddy_app/core/theme/app_theme.dart';
import 'package:leobuddy_app/features/chat/chat_state.dart';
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
        home: MemoryHubScreen(wideLayout: wide),
      ),
    ),
  );
}

void main() {
  testWidgets('an expired online memory can be renewed as a permanent memory',
      (tester) async {
    final Json memory = {
      'memory_id': 41,
      'category': 'HABIT',
      'content': '这周先去四综自习',
      'source_type': 'EXPLICIT',
      'updated_at': '2000-01-01T12:00:00',
      'expires_at': '2000-01-02T00:00:00+08:00',
    };
    Json? revision;
    final api = ApiClient(MockClient((request) async {
      if (request.method == 'PUT') {
        expect(request.url.path, '/api/memories/41');
        revision = jsonDecode(request.body) as Json;
        memory['expires_at'] = revision!['expires_at'];
      }
      final payload = request.method == 'GET' ? [memory] : memory;
      return http.Response.bytes(utf8.encode(jsonEncode(payload)), 200);
    }), 'http://test.local');
    addTearDown(api.close);
    await tester.pumpWidget(ProviderScope(
      overrides: [accountApiProvider.overrideWithValue(api)],
      child: MaterialApp(
          theme: AppTheme.light,
          home: const MemoryHubScreen(wideLayout: false)),
    ));
    await tester.pumpAndSettle();
    expect(find.text('已过期'), findsOneWidget);
    expect(find.text('到期 2000-01-02 00:00（北京时间）'), findsOneWidget);

    final edit = find.byKey(const Key('edit-memory-41'));
    await tester.ensureVisible(edit);
    await tester.tap(edit);
    await tester.pump();
    final makePermanent = find.text('改为长期有效');
    await tester.ensureVisible(makePermanent);
    await tester.tap(makePermanent);
    await tester.pump();
    final save = find.byKey(const Key('save-memory-edit-41'));
    await tester.ensureVisible(save);
    await tester.tap(save);
    await tester.pumpAndSettle();

    expect(revision, containsPair('expires_at', null));
    expect(find.text('已过期'), findsNothing);
    expect(find.text('这周先去四综自习'), findsOneWidget);
  });

  test('a chat forget event refreshes the current account memory list',
      () async {
    final memory = {
      'action': 'DELETED',
      'memory_id': 41,
      'category': 'HABIT',
      'content': '临时去四综自习',
      'source_type': 'EXPLICIT',
      'updated_at': '2000-01-01T00:00:00',
    };
    var deleted = false;
    final api = ApiClient(MockClient((request) async {
      if (request.url.path == '/api/chat/stream') {
        deleted = true;
        return http.Response.bytes(
          utf8.encode('event: token\ndata: {"text":"已遗忘"}\n\n'
              'event: memory_updated\ndata: ${jsonEncode({
                'count': 1,
                'items': [memory]
              })}\n\n'
              'event: done\ndata: {"status":"ok"}\n\n'),
          200,
          headers: {'x-session-id': 'test-session'},
        );
      }
      final payload = switch (request.url.path) {
        '/api/chat/sessions' => {'sessions': []},
        '/api/kb/documents' => {'documents': []},
        '/api/memories' => [if (!deleted) memory],
        _ => throw StateError('Unexpected ${request.url.path}'),
      };
      return http.Response.bytes(utf8.encode(jsonEncode(payload)), 200);
    }), 'http://test.local');
    addTearDown(api.close);
    final container = ProviderContainer(
        overrides: [accountApiProvider.overrideWithValue(api)]);
    addTearDown(container.dispose);
    await container.read(memoryStoreProvider.notifier).refresh();
    expect(container.read(memoriesProvider).single.id, '41');

    final chat = container.read(chatWorkspaceProvider.notifier);
    chat.updateDraft('忘掉这条临时偏好');
    await chat.sendCurrent();
    final reply = container
        .read(chatWorkspaceProvider)
        .selectedConversation
        .messages
        .last;
    expect(reply.forgottenMemoryCount, 1);
    expect(reply.memoryCount, 0);
    expect(container.read(memoriesProvider), isEmpty);
  });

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
