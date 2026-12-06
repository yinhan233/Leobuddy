import 'package:flutter_riverpod/flutter_riverpod.dart';

const softwareDesignGoalMemoryId = 'recent-goal-software-design-docs';

class DemoMemory {
  const DemoMemory({
    required this.id,
    required this.title,
    required this.detail,
    required this.isRecentGoal,
  });

  final String id;
  final String title;
  final String detail;
  final bool isRecentGoal;
}

final memoriesProvider = Provider<List<DemoMemory>>((ref) {
  return const [
    DemoMemory(
      id: 'basic-major-grade',
      title: '专业与年级',
      detail: '信息学院软件工程专业，24 级。',
      isRecentGoal: false,
    ),
    DemoMemory(
      id: 'basic-current-week',
      title: '当前教学周',
      detail: '演示课表当前为第 14 周。',
      isRecentGoal: false,
    ),
    DemoMemory(
      id: 'basic-study-place',
      title: '常用自习地点',
      detail: '晚间偏好第三综合楼。',
      isRecentGoal: false,
    ),
    DemoMemory(
      id: 'basic-study-time',
      title: '晚间学习时段',
      detail: '偏好 19:00-21:00 的完整自习时段。',
      isRecentGoal: false,
    ),
    DemoMemory(
      id: softwareDesignGoalMemoryId,
      title: '近期目标',
      detail: '周日 22:00 前提交软工需求与概要设计。',
      isRecentGoal: true,
    ),
  ];
});
