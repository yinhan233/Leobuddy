import 'package:flutter_riverpod/flutter_riverpod.dart';

const softwareDesignTaskId = 'software-design-docs';
const softwareDesignTaskTitle = '提交软工需求与概要设计';
const defaultTeachingWeekId = '2025-12-01';

class StudySlot {
  const StudySlot({
    required this.id,
    required this.weekday,
    required this.dayLabel,
    required this.startMinute,
    required this.endMinute,
    required this.location,
  });

  final String id;
  final int weekday;
  final String dayLabel;
  final int startMinute;
  final int endMinute;
  final String location;

  bool get isValid =>
      startMinute >= 0 &&
      endMinute <= 24 * 60 &&
      startMinute < endMinute &&
      location.trim().isNotEmpty;

  String formatMinute(int minute) {
    final hour = minute ~/ 60;
    final remainder = minute % 60;
    return '${hour.toString().padLeft(2, '0')}:'
        '${remainder.toString().padLeft(2, '0')}';
  }

  String get timeLabel =>
      '${formatMinute(startMinute)}-${formatMinute(endMinute)}';
}

class ScheduleDraft {
  const ScheduleDraft({
    required this.taskId,
    required this.taskTitle,
    required this.slots,
  });

  final String taskId;
  final String taskTitle;
  final List<StudySlot> slots;
}

class ScheduleDraftNotifier extends Notifier<ScheduleDraft> {
  @override
  ScheduleDraft build() {
    return const ScheduleDraft(
      taskId: softwareDesignTaskId,
      taskTitle: softwareDesignTaskTitle,
      slots: [
        StudySlot(
          id: 'thursday-evening',
          weekday: DateTime.thursday,
          dayLabel: '周四',
          startMinute: 19 * 60,
          endMinute: 21 * 60,
          location: '第三综合楼',
        ),
        StudySlot(
          id: 'saturday-evening',
          weekday: DateTime.saturday,
          dayLabel: '周六',
          startMinute: 19 * 60,
          endMinute: 21 * 60,
          location: '第三综合楼',
        ),
      ],
    );
  }

  void replaceSlots(List<StudySlot> slots) {
    state = ScheduleDraft(
      taskId: state.taskId,
      taskTitle: state.taskTitle,
      slots: List.unmodifiable(slots),
    );
  }
}

final scheduleDraftProvider =
    NotifierProvider<ScheduleDraftNotifier, ScheduleDraft>(
  ScheduleDraftNotifier.new,
);

class AdoptedStudyBlock {
  const AdoptedStudyBlock({
    required this.id,
    required this.taskId,
    required this.taskTitle,
    required this.slot,
    this.weekId = defaultTeachingWeekId,
  });

  final String id;
  final String taskId;
  final String taskTitle;
  final StudySlot slot;
  final String weekId;
}

class AdoptedScheduleNotifier extends Notifier<List<AdoptedStudyBlock>> {
  @override
  List<AdoptedStudyBlock> build() => const [];

  void adopt({
    required String taskId,
    required String taskTitle,
    required List<StudySlot> slots,
    String weekId = defaultTeachingWeekId,
  }) {
    if (state.any((block) => block.taskId == taskId)) {
      return;
    }
    state = List.unmodifiable([
      ...state,
      for (final slot in slots)
        AdoptedStudyBlock(
          id: '$taskId:${slot.id}',
          taskId: taskId,
          taskTitle: taskTitle,
          slot: slot,
          weekId: weekId,
        ),
    ]);
  }
}

final adoptedScheduleBlocksProvider =
    NotifierProvider<AdoptedScheduleNotifier, List<AdoptedStudyBlock>>(
  AdoptedScheduleNotifier.new,
);
