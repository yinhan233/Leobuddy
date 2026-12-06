import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'api_client.dart';
import 'auth_state.dart';

const softwareDesignGoalMemoryId = 'recent-goal-software-design-docs';

DateTime beijingWallTime(DateTime value) =>
    value.toUtc().add(const Duration(hours: 8));

String memoryExpiryLabel(DateTime expiresAt) {
  final time = beijingWallTime(expiresAt);
  String digits(int n) => n.toString().padLeft(2, '0');
  return '${time.year}-${digits(time.month)}-${digits(time.day)} '
      '${digits(time.hour)}:${digits(time.minute)}';
}

enum MemoryCategory { profile, habit, goal }

extension MemoryCategoryLabel on MemoryCategory {
  String get label => switch (this) {
        MemoryCategory.profile => '基础画像',
        MemoryCategory.habit => '学习习惯',
        MemoryCategory.goal => '近期目标',
      };
}

enum MemorySource { implicit, explicit, manual }

extension MemorySourceLabel on MemorySource {
  String get label => switch (this) {
        MemorySource.implicit => '对话隐式提取',
        MemorySource.explicit => '对话显式指令',
        MemorySource.manual => '手动录入',
      };
}

class PersonalMemory {
  const PersonalMemory({
    required this.id,
    required this.title,
    required this.detail,
    required this.isRecentGoal,
    this.category = MemoryCategory.profile,
    this.source = MemorySource.implicit,
    this.updatedAt = '12-06 13:45',
    this.expiresAt,
  });

  factory PersonalMemory.fromJson(Json row) {
    final category = MemoryCategory.values.byName(
      (row['category'] as String).toLowerCase(),
    );
    final timestamp = row['updated_at'].toString().replaceFirst('T', ' ');
    return PersonalMemory(
      id: row['memory_id'].toString(),
      title: category.label,
      detail: row['content'] as String,
      isRecentGoal: category == MemoryCategory.goal,
      category: category,
      source: MemorySource.values.firstWhere(
        (source) => source.name.toUpperCase() == row['source_type'],
        orElse: () => MemorySource.manual,
      ),
      updatedAt:
          timestamp.length >= 16 ? timestamp.substring(5, 16) : timestamp,
      expiresAt: DateTime.tryParse(row['expires_at']?.toString() ?? ''),
    );
  }

  final String id;
  final String title;
  final String detail;
  final bool isRecentGoal;
  final MemoryCategory category;
  final MemorySource source;
  final String updatedAt;
  final DateTime? expiresAt;

  bool get isExpired {
    final expiry = expiresAt;
    return expiry != null && !expiry.isAfter(DateTime.now());
  }

  PersonalMemory copyWith({
    String? detail,
    String? updatedAt,
    DateTime? expiresAt,
    bool changeExpiry = false,
  }) {
    return PersonalMemory(
      id: id,
      title: title,
      detail: detail ?? this.detail,
      isRecentGoal: isRecentGoal,
      category: category,
      source: source,
      updatedAt: updatedAt ?? this.updatedAt,
      expiresAt: changeExpiry ? expiresAt : this.expiresAt,
    );
  }
}

class MemoryStore {
  const MemoryStore({
    required this.memories,
    required this.forgottenIds,
    this.notice,
    this.loading = false,
  });

  final List<PersonalMemory> memories;
  final Set<String> forgottenIds;
  final String? notice;
  final bool loading;

  MemoryStore copyWith({
    List<PersonalMemory>? memories,
    Set<String>? forgottenIds,
    String? notice,
    bool clearNotice = false,
    bool? loading,
  }) {
    return MemoryStore(
      memories: memories ?? this.memories,
      forgottenIds: forgottenIds ?? this.forgottenIds,
      notice: clearNotice ? null : notice ?? this.notice,
      loading: loading ?? this.loading,
    );
  }
}

class MemoryNotifier extends Notifier<MemoryStore> {
  int _manualSequence = 0;
  int _mutationSequence = 0;
  int _loadSequence = 0;
  Timer? _expiryTimer;

  @override
  MemoryStore build() {
    ref.onDispose(() => _expiryTimer?.cancel());
    ref.watch(authSessionProvider);
    final api = ref.watch(accountApiProvider);
    if (api != null) {
      final initialLoad = _loadSequence;
      Future.microtask(() {
        if (initialLoad == _loadSequence) return _load(api);
      });
      return const MemoryStore(memories: [], forgottenIds: {}, loading: true);
    }
    return const MemoryStore(
      memories: [
        PersonalMemory(
          id: 'basic-major-grade',
          title: '专业与年级',
          detail: '信息学院软件工程专业，24 级。',
          isRecentGoal: false,
          category: MemoryCategory.profile,
          source: MemorySource.explicit,
        ),
        PersonalMemory(
          id: 'basic-current-week',
          title: '当前教学周',
          detail: '演示课表当前为第 14 周。',
          isRecentGoal: false,
          category: MemoryCategory.profile,
        ),
        PersonalMemory(
          id: 'basic-study-place',
          title: '常用自习地点',
          detail: '晚间偏好第三综合楼。',
          isRecentGoal: false,
          category: MemoryCategory.habit,
        ),
        PersonalMemory(
          id: 'basic-study-time',
          title: '晚间学习时段',
          detail: '偏好 19:00-21:00 的完整自习时段。',
          isRecentGoal: false,
          category: MemoryCategory.habit,
          source: MemorySource.explicit,
        ),
        PersonalMemory(
          id: softwareDesignGoalMemoryId,
          title: '近期目标',
          detail: '周日 22:00 前提交软工需求与概要设计。',
          isRecentGoal: true,
          category: MemoryCategory.goal,
        ),
      ],
      forgottenIds: {},
    );
  }

  Future<void> refresh({bool background = false}) async {
    final api = ref.read(accountApiProvider);
    if (api == null) return;
    if (!background) state = state.copyWith(loading: true, clearNotice: true);
    await _load(api);
  }

  Future<void> _load(ApiClient api, {String? notice}) async {
    if (api.closed) return;
    final sequence = ++_loadSequence;
    try {
      final rows = await api.getList('/api/memories');
      if (api.closed || sequence != _loadSequence) return;
      state = state.copyWith(
        memories: rows.map(PersonalMemory.fromJson).toList(),
        notice: notice,
        loading: false,
      );
      _watchExpiry();
    } catch (error) {
      if (api.closed || sequence != _loadSequence) return;
      state = state.copyWith(loading: false, notice: apiErrorMessage(error));
    }
  }

  void _watchExpiry() {
    _expiryTimer?.cancel();
    final now = DateTime.now();
    final upcoming = state.memories
        .map((memory) => memory.expiresAt)
        .whereType<DateTime>()
        .where((date) => date.isAfter(now))
        .toList()
      ..sort();
    if (upcoming.isEmpty) return;
    final remaining = upcoming.first.difference(now);
    const maxTimer = Duration(days: 1);
    _expiryTimer = Timer(remaining < maxTimer ? remaining : maxTimer, () {
      state = state.copyWith();
      _watchExpiry();
    });
  }

  String _nextTimestamp() {
    _mutationSequence += 1;
    final timestamp = DateTime.utc(2025, 12, 6, 13, 45).add(
      Duration(minutes: _mutationSequence),
    );
    final month = timestamp.month.toString().padLeft(2, '0');
    final day = timestamp.day.toString().padLeft(2, '0');
    final hour = timestamp.hour.toString().padLeft(2, '0');
    final minute = timestamp.minute.toString().padLeft(2, '0');
    return '$month-$day $hour:$minute';
  }

  Future<String> addMemory({
    required MemoryCategory category,
    required String detail,
    DateTime? expiresAt,
  }) async {
    final normalized = detail.trim();
    if (normalized.isEmpty) {
      throw ArgumentError.value(detail, 'detail', '记忆内容不能为空');
    }
    if (expiresAt != null && !expiresAt.isAfter(DateTime.now())) {
      throw const ApiException('到期时间须晚于当前时间');
    }
    final api = ref.read(accountApiProvider);
    if (api != null) {
      final row = await api.post('/api/memories', {
        'category': category.name.toUpperCase(),
        'content': normalized,
        'expires_at': expiresAt?.toUtc().toIso8601String(),
      });
      await _load(api, notice: '已保存个人记忆');
      return row['memory_id'].toString();
    }
    final id = 'manual-memory-${++_manualSequence}';
    final memory = PersonalMemory(
      id: id,
      title: category.label,
      detail: normalized,
      isRecentGoal: category == MemoryCategory.goal,
      category: category,
      source: MemorySource.manual,
      updatedAt: _nextTimestamp(),
      expiresAt: expiresAt,
    );
    state = state.copyWith(
      memories: [memory, ...state.memories],
      notice: '已新增 1 条个人记忆',
    );
    _watchExpiry();
    return id;
  }

  Future<void> updateMemory(
    String id,
    String detail, {
    DateTime? expiresAt,
    bool changeExpiry = false,
  }) async {
    final normalized = detail.trim();
    if (normalized.isEmpty) {
      throw ArgumentError.value(detail, 'detail', '记忆内容不能为空');
    }
    if (changeExpiry &&
        expiresAt != null &&
        !expiresAt.isAfter(DateTime.now())) {
      throw const ApiException('到期时间须晚于当前时间');
    }
    final api = ref.read(accountApiProvider);
    if (api != null) {
      final memory = state.memories.firstWhere((memory) => memory.id == id);
      await api.request('PUT', '/api/memories/$id', data: {
        'category': memory.category.name.toUpperCase(),
        'content': normalized,
        if (changeExpiry) 'expires_at': expiresAt?.toUtc().toIso8601String(),
      });
      await _load(api, notice: '已保存记忆修改');
      return;
    }
    final timestamp = _nextTimestamp();
    state = state.copyWith(
      memories: [
        for (final memory in state.memories)
          if (memory.id == id)
            memory.copyWith(
              detail: normalized,
              updatedAt: timestamp,
              expiresAt: expiresAt,
              changeExpiry: changeExpiry,
            )
          else
            memory,
      ],
      notice: '已保存记忆修改',
    );
    _watchExpiry();
  }

  Future<void> forgetMemory(String id) async {
    if (!state.memories.any((memory) => memory.id == id)) {
      return;
    }
    final api = ref.read(accountApiProvider);
    if (api != null) {
      await api.request('DELETE', '/api/memories/$id');
      await _load(api, notice: '已遗忘该条记忆');
      return;
    }
    state = state.copyWith(
      memories: state.memories.where((memory) => memory.id != id).toList(),
      forgottenIds: {...state.forgottenIds, id},
      notice: '已遗忘该条记忆',
    );
    _watchExpiry();
  }

  Future<void> clearMemories() async {
    final api = ref.read(accountApiProvider);
    if (api != null) {
      await api.request('DELETE', '/api/memories/clear-all',
          query: {'confirm': 'true'});
      await _load(api, notice: '已清空全部个人记忆');
      return;
    }
    state = state.copyWith(
      memories: const [],
      forgottenIds: {
        ...state.forgottenIds,
        for (final memory in state.memories) memory.id,
      },
      notice: '已清空全部个人记忆',
    );
    _watchExpiry();
  }

  void clearNotice() {
    state = state.copyWith(clearNotice: true);
  }

  void showError(Object error) {
    state = state.copyWith(notice: apiErrorMessage(error));
  }
}

final memoryStoreProvider = NotifierProvider<MemoryNotifier, MemoryStore>(
  MemoryNotifier.new,
);

final memoriesProvider = Provider<List<PersonalMemory>>((ref) {
  return ref.watch(memoryStoreProvider).memories;
});

final forgottenMemoryIdsProvider = Provider<Set<String>>((ref) {
  return ref.watch(memoryStoreProvider).forgottenIds;
});
