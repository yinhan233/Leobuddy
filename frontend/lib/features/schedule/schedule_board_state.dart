import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/schedule_state.dart';

const _week13Id = '2025-11-24';
const _week15Id = '2025-12-08';

DateTime _wallClock(
  int year,
  int month,
  int day, [
  int hour = 0,
  int minute = 0,
]) {
  return DateTime.utc(year, month, day, hour, minute);
}

String twoDigits(int value) => value.toString().padLeft(2, '0');

String formatClockMinute(int minute) {
  return '${twoDigits(minute ~/ 60)}:${twoDigits(minute % 60)}';
}

String formatMonthDay(DateTime date) {
  return '${twoDigits(date.month)}.${twoDigits(date.day)}';
}

String formatDeadline(DateTime date) {
  return '${date.month}月${date.day}日 '
      '${twoDigits(date.hour)}:${twoDigits(date.minute)}';
}

bool intervalsOverlap(
  int firstStart,
  int firstEnd,
  int secondStart,
  int secondEnd,
) {
  return firstStart < secondEnd && secondStart < firstEnd;
}

class FixedCourse {
  const FixedCourse({
    required this.id,
    required this.title,
    required this.room,
    required this.weekday,
    required this.startSection,
    required this.endSection,
    required this.startMinute,
    required this.endMinute,
  });

  final String id;
  final String title;
  final String room;
  final int weekday;
  final int startSection;
  final int endSection;
  final int startMinute;
  final int endMinute;
}

class TeachingWeek {
  const TeachingWeek({
    required this.id,
    required this.number,
    required this.startDate,
    required this.endDate,
    required this.demoNow,
    required this.fixedCourses,
    required this.avoidanceBlocks,
  });

  final String id;
  final int number;
  final DateTime startDate;
  final DateTime endDate;
  final DateTime demoNow;
  final List<FixedCourse> fixedCourses;
  final List<StudySlot> avoidanceBlocks;

  String get label => '第 $number 教学周 (${formatMonthDay(startDate)} - '
      '${formatMonthDay(endDate)})';

  TeachingWeek copyWith({List<FixedCourse>? fixedCourses}) {
    return TeachingWeek(
      id: id,
      number: number,
      startDate: startDate,
      endDate: endDate,
      demoNow: demoNow,
      fixedCourses: fixedCourses ?? this.fixedCourses,
      avoidanceBlocks: avoidanceBlocks,
    );
  }
}

class DdlItem {
  const DdlItem({
    required this.id,
    required this.title,
    required this.courseLabel,
    required this.weekId,
    required this.due,
    this.completed = false,
  });

  final String id;
  final String title;
  final String courseLabel;
  final String weekId;
  final DateTime due;
  final bool completed;

  DdlItem copyWith({bool? completed}) {
    return DdlItem(
      id: id,
      title: title,
      courseLabel: courseLabel,
      weekId: weekId,
      due: due,
      completed: completed ?? this.completed,
    );
  }

  int remainingMinutes(DateTime now) => due.difference(now).inMinutes;

  bool isUrgent(DateTime now) {
    final remaining = remainingMinutes(now);
    return remaining >= 0 && remaining < 24 * 60;
  }
}

class ScheduleBoardState {
  const ScheduleBoardState({
    required this.weeks,
    required this.selectedWeekId,
    required this.todos,
  });

  final List<TeachingWeek> weeks;
  final String selectedWeekId;
  final List<DdlItem> todos;

  TeachingWeek get selectedWeek =>
      weeks.firstWhere((week) => week.id == selectedWeekId);

  List<DdlItem> get selectedTodos =>
      todos.where((todo) => todo.weekId == selectedWeekId).toList();

  ScheduleBoardState copyWith({
    List<TeachingWeek>? weeks,
    String? selectedWeekId,
    List<DdlItem>? todos,
  }) {
    return ScheduleBoardState(
      weeks: weeks ?? this.weeks,
      selectedWeekId: selectedWeekId ?? this.selectedWeekId,
      todos: todos ?? this.todos,
    );
  }
}

class ScheduleConflict {
  const ScheduleConflict({
    required this.dayLabel,
    required this.firstTitle,
    required this.secondTitle,
    required this.overlapMinutes,
  });

  final String dayLabel;
  final String firstTitle;
  final String secondTitle;
  final int overlapMinutes;
}

class _BusyBlock {
  const _BusyBlock({
    required this.title,
    required this.weekday,
    required this.startMinute,
    required this.endMinute,
  });

  final String title;
  final int weekday;
  final int startMinute;
  final int endMinute;
}

List<FixedCourse> _demoCourses(String weekId) {
  return [
    FixedCourse(
      id: '$weekId-software-engineering',
      title: '软件工程',
      room: '三综 A305',
      weekday: DateTime.monday,
      startSection: 1,
      endSection: 2,
      startMinute: 8 * 60,
      endMinute: 9 * 60 + 40,
    ),
    FixedCourse(
      id: '$weekId-operating-system',
      title: '操作系统',
      room: '逸夫楼 B201',
      weekday: DateTime.wednesday,
      startSection: 3,
      endSection: 4,
      startMinute: 10 * 60 + 5,
      endMinute: 11 * 60 + 50,
    ),
    FixedCourse(
      id: '$weekId-database',
      title: '数据库原理',
      room: '二综 B104',
      weekday: DateTime.friday,
      startSection: 5,
      endSection: 6,
      startMinute: 14 * 60,
      endMinute: 15 * 60 + 45,
    ),
  ];
}

List<StudySlot> _demoAvoidanceBlocks() {
  return const [
    StudySlot(
      id: 'club-meeting-avoidance',
      weekday: DateTime.tuesday,
      dayLabel: '周二',
      startMinute: 19 * 60,
      endMinute: 20 * 60,
      location: '社团活动室',
    ),
  ];
}

TeachingWeek _demoWeek(String id, int number, DateTime startDate) {
  return TeachingWeek(
    id: id,
    number: number,
    startDate: startDate,
    endDate: startDate.add(const Duration(days: 6)),
    demoNow: startDate.add(const Duration(days: 6, hours: 4)),
    fixedCourses: _demoCourses(id),
    avoidanceBlocks: _demoAvoidanceBlocks(),
  );
}

List<TeachingWeek> _buildDemoWeeks() {
  return [
    _demoWeek(_week13Id, 13, _wallClock(2025, 11, 24)),
    _demoWeek(defaultTeachingWeekId, 14, _wallClock(2025, 12, 1)),
    _demoWeek(_week15Id, 15, _wallClock(2025, 12, 8)),
  ];
}

List<DdlItem> _buildDemoTodos() {
  return [
    DdlItem(
      id: softwareDesignTaskId,
      title: softwareDesignTaskTitle,
      courseLabel: '软件工程',
      weekId: defaultTeachingWeekId,
      due: _wallClock(2025, 12, 7, 22),
    ),
    DdlItem(
      id: 'os-lab-report',
      title: '操作系统实验报告',
      courseLabel: '操作系统',
      weekId: defaultTeachingWeekId,
      due: _wallClock(2025, 12, 10, 18),
    ),
    DdlItem(
      id: 'english-listening-review',
      title: '六级听力复盘',
      courseLabel: '英语学习',
      weekId: defaultTeachingWeekId,
      due: _wallClock(2025, 12, 12, 18),
    ),
  ];
}

List<_BusyBlock> _busyBlocks(
  TeachingWeek week,
  List<AdoptedStudyBlock> adopted,
) {
  return [
    for (final course in week.fixedCourses)
      _BusyBlock(
        title: course.title,
        weekday: course.weekday,
        startMinute: course.startMinute,
        endMinute: course.endMinute,
      ),
    for (final block in week.avoidanceBlocks)
      _BusyBlock(
        title: '社团例会（记忆规避）',
        weekday: block.weekday,
        startMinute: block.startMinute,
        endMinute: block.endMinute,
      ),
    for (final block in adopted.where((block) => block.weekId == week.id))
      _BusyBlock(
        title: block.taskTitle,
        weekday: block.slot.weekday,
        startMinute: block.slot.startMinute,
        endMinute: block.slot.endMinute,
      ),
  ];
}

List<ScheduleConflict> findScheduleConflicts(
  TeachingWeek week,
  List<AdoptedStudyBlock> adopted,
) {
  final busy = _busyBlocks(week, adopted);
  final conflicts = <ScheduleConflict>[];
  for (var first = 0; first < busy.length; first++) {
    for (var second = first + 1; second < busy.length; second++) {
      final a = busy[first];
      final b = busy[second];
      if (a.weekday != b.weekday ||
          !intervalsOverlap(
            a.startMinute,
            a.endMinute,
            b.startMinute,
            b.endMinute,
          )) {
        continue;
      }
      final overlapStart =
          a.startMinute > b.startMinute ? a.startMinute : b.startMinute;
      final overlapEnd = a.endMinute < b.endMinute ? a.endMinute : b.endMinute;
      conflicts.add(
        ScheduleConflict(
          dayLabel: '周${'一二三四五六日'[a.weekday - 1]}',
          firstTitle: a.title,
          secondTitle: b.title,
          overlapMinutes: overlapEnd - overlapStart,
        ),
      );
    }
  }
  return conflicts;
}

final scheduleConflictsProvider = Provider<List<ScheduleConflict>>((ref) {
  final board = ref.watch(scheduleBoardProvider);
  final adopted = ref.watch(adoptedScheduleBlocksProvider);
  return findScheduleConflicts(board.selectedWeek, adopted);
});

class ScheduleBoardNotifier extends Notifier<ScheduleBoardState> {
  int _todoSequence = 0;

  @override
  ScheduleBoardState build() {
    return ScheduleBoardState(
      weeks: _buildDemoWeeks(),
      selectedWeekId: defaultTeachingWeekId,
      todos: _buildDemoTodos(),
    );
  }

  void selectWeek(String weekId) {
    if (state.weeks.any((week) => week.id == weekId)) {
      state = state.copyWith(selectedWeekId: weekId);
    }
  }

  void addTodo({
    required String title,
    required String courseLabel,
    required String weekId,
    required DateTime due,
  }) {
    if (title.trim().isEmpty) {
      throw ArgumentError.value(title, 'title', '待办标题不能为空');
    }
    if (!state.weeks.any((week) => week.id == weekId)) {
      throw ArgumentError.value(weekId, 'weekId', '目标教学周不存在');
    }
    final todo = DdlItem(
      id: 'local-todo-${++_todoSequence}',
      title: title.trim(),
      courseLabel: courseLabel.trim().isEmpty ? '课程' : courseLabel.trim(),
      weekId: weekId,
      due: due,
    );
    state = state.copyWith(todos: [...state.todos, todo]);
  }

  void toggleTodo(String id) {
    state = state.copyWith(
      todos: [
        for (final todo in state.todos)
          if (todo.id == id)
            todo.copyWith(completed: !todo.completed)
          else
            todo,
      ],
    );
  }

  void applySnapshot(String weekId) {
    state = state.copyWith(
      selectedWeekId: weekId,
      weeks: [
        for (final week in state.weeks)
          if (week.id == weekId)
            week.copyWith(fixedCourses: _demoCourses(weekId))
          else
            week,
      ],
    );
  }

  List<StudySlot> findFreeSlots(String todoId, {int durationMinutes = 120}) {
    if (durationMinutes <= 0) {
      return const [];
    }
    DdlItem? todo;
    for (final candidate in state.todos) {
      if (candidate.id == todoId) {
        todo = candidate;
        break;
      }
    }
    if (todo == null) {
      return const [];
    }
    final week = state.weeks.firstWhere((week) => week.id == todo!.weekId);
    final adopted = ref.read(adoptedScheduleBlocksProvider);
    if (adopted.any(
      (block) => block.taskId == todoId && block.weekId == week.id,
    )) {
      return const [];
    }
    final busy = _busyBlocks(week, adopted);
    final weekdays = [
      DateTime.thursday,
      DateTime.saturday,
      DateTime.monday,
      DateTime.tuesday,
      DateTime.wednesday,
      DateTime.friday,
      DateTime.sunday,
    ];
    final starts = <int>[
      for (var start = 19 * 60; start + durationMinutes <= 22 * 60; start += 30)
        start,
      for (var start = 8 * 60; start + durationMinutes <= 19 * 60; start += 30)
        start,
    ];
    final free = <StudySlot>[];
    for (final weekday in weekdays) {
      for (final start in starts) {
        final end = start + durationMinutes;
        final hasConflict = busy.any(
          (block) =>
              block.weekday == weekday &&
              intervalsOverlap(
                start,
                end,
                block.startMinute,
                block.endMinute,
              ),
        );
        if (hasConflict) {
          continue;
        }
        free.add(
          StudySlot(
            id: '${todo.id}-$weekday-$start',
            weekday: weekday,
            dayLabel: '周${'一二三四五六日'[weekday - 1]}',
            startMinute: start,
            endMinute: end,
            location: '第三综合楼',
          ),
        );
        if (free.length == 6) {
          return List.unmodifiable(free);
        }
      }
    }
    return List.unmodifiable(free);
  }
}

final scheduleBoardProvider =
    NotifierProvider<ScheduleBoardNotifier, ScheduleBoardState>(
  ScheduleBoardNotifier.new,
);
