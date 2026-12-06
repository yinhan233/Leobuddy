import 'package:flutter_riverpod/flutter_riverpod.dart';

const softwareDesignGoalMemoryId = 'recent-goal-software-design-docs';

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

class DemoMemory {
  const DemoMemory({
    required this.id,
    required this.title,
    required this.detail,
    required this.isRecentGoal,
    this.category = MemoryCategory.profile,
    this.source = MemorySource.implicit,
    this.updatedAt = '12-06 13:45',
  });

  final String id;
  final String title;
  final String detail;
  final bool isRecentGoal;
  final MemoryCategory category;
  final MemorySource source;
  final String updatedAt;

  DemoMemory copyWith({String? detail, String? updatedAt}) {
    return DemoMemory(
      id: id,
      title: title,
      detail: detail ?? this.detail,
      isRecentGoal: isRecentGoal,
      category: category,
      source: source,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }
}

class MemoryStore {
  const MemoryStore({
    required this.memories,
    required this.forgottenIds,
    this.notice,
  });

  final List<DemoMemory> memories;
  final Set<String> forgottenIds;
  final String? notice;

  MemoryStore copyWith({
    List<DemoMemory>? memories,
    Set<String>? forgottenIds,
    String? notice,
    bool clearNotice = false,
  }) {
    return MemoryStore(
      memories: memories ?? this.memories,
      forgottenIds: forgottenIds ?? this.forgottenIds,
      notice: clearNotice ? null : notice ?? this.notice,
    );
  }
}

class MemoryNotifier extends Notifier<MemoryStore> {
  int _manualSequence = 0;
  int _mutationSequence = 0;

  @override
  MemoryStore build() {
    return const MemoryStore(
      memories: [
        DemoMemory(
          id: 'basic-major-grade',
          title: '专业与年级',
          detail: '信息学院软件工程专业，24 级。',
          isRecentGoal: false,
          category: MemoryCategory.profile,
          source: MemorySource.explicit,
        ),
        DemoMemory(
          id: 'basic-current-week',
          title: '当前教学周',
          detail: '演示课表当前为第 14 周。',
          isRecentGoal: false,
          category: MemoryCategory.profile,
        ),
        DemoMemory(
          id: 'basic-study-place',
          title: '常用自习地点',
          detail: '晚间偏好第三综合楼。',
          isRecentGoal: false,
          category: MemoryCategory.habit,
        ),
        DemoMemory(
          id: 'basic-study-time',
          title: '晚间学习时段',
          detail: '偏好 19:00-21:00 的完整自习时段。',
          isRecentGoal: false,
          category: MemoryCategory.habit,
          source: MemorySource.explicit,
        ),
        DemoMemory(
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

  String addMemory({
    required MemoryCategory category,
    required String detail,
  }) {
    final normalized = detail.trim();
    if (normalized.isEmpty) {
      throw ArgumentError.value(detail, 'detail', '记忆内容不能为空');
    }
    final id = 'manual-memory-${++_manualSequence}';
    final memory = DemoMemory(
      id: id,
      title: category.label,
      detail: normalized,
      isRecentGoal: category == MemoryCategory.goal,
      category: category,
      source: MemorySource.manual,
      updatedAt: _nextTimestamp(),
    );
    state = state.copyWith(
      memories: [memory, ...state.memories],
      notice: '已新增 1 条个人记忆',
    );
    return id;
  }

  void updateMemory(String id, String detail) {
    final normalized = detail.trim();
    if (normalized.isEmpty) {
      throw ArgumentError.value(detail, 'detail', '记忆内容不能为空');
    }
    final timestamp = _nextTimestamp();
    state = state.copyWith(
      memories: [
        for (final memory in state.memories)
          if (memory.id == id)
            memory.copyWith(detail: normalized, updatedAt: timestamp)
          else
            memory,
      ],
      notice: '已保存记忆修改',
    );
  }

  void forgetMemory(String id) {
    if (!state.memories.any((memory) => memory.id == id)) {
      return;
    }
    state = state.copyWith(
      memories: state.memories.where((memory) => memory.id != id).toList(),
      forgottenIds: {...state.forgottenIds, id},
      notice: '已遗忘该条记忆',
    );
  }

  void clearMemories() {
    state = state.copyWith(
      memories: const [],
      forgottenIds: {
        ...state.forgottenIds,
        for (final memory in state.memories) memory.id,
      },
      notice: '已清空全部个人记忆',
    );
  }

  void clearNotice() {
    state = state.copyWith(clearNotice: true);
  }
}

final memoryStoreProvider = NotifierProvider<MemoryNotifier, MemoryStore>(
  MemoryNotifier.new,
);

final memoriesProvider = Provider<List<DemoMemory>>((ref) {
  return ref.watch(memoryStoreProvider).memories;
});

final forgottenMemoryIdsProvider = Provider<Set<String>>((ref) {
  return ref.watch(memoryStoreProvider).forgottenIds;
});
