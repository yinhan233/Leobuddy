import 'package:http/http.dart' as http;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api_client.dart';
import '../../core/auth_state.dart';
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

DateTime campusNow() => DateTime.now().toUtc().add(const Duration(hours: 8));

DateTime parseCampusTime(Object? value) {
  final text = value.toString();
  final parsed = DateTime.parse(text);
  if (parsed.isUtc) return parsed.add(const Duration(hours: 8));
  return DateTime.utc(parsed.year, parsed.month, parsed.day, parsed.hour,
      parsed.minute, parsed.second);
}

String campusTimestamp(DateTime value) =>
    value.toIso8601String().split('Z').first;

DateTime _calendarDay(DateTime date) =>
    DateTime.utc(date.year, date.month, date.day);

DateTime _weekStartFor(DateTime date) =>
    _calendarDay(date).subtract(Duration(days: date.weekday - 1));

int _minuteOfDay(DateTime time) => time.hour * 60 + time.minute;

int _clockMinute(Object? time) {
  final parts = time.toString().split(':');
  return int.parse(parts[0]) * 60 + int.parse(parts[1]);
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
    required this.now,
    required this.fixedCourses,
    required this.avoidanceBlocks,
    this.sectionTimes = const {},
  });

  final String id;
  final int number;
  final DateTime startDate;
  final DateTime endDate;
  final DateTime now;
  final List<FixedCourse> fixedCourses;
  final List<StudySlot> avoidanceBlocks;
  final Map<int, (int, int)> sectionTimes;

  String get label => '第 $number 教学周 (${formatMonthDay(startDate)} - '
      '${formatMonthDay(endDate)})';

  TeachingWeek copyWith({List<FixedCourse>? fixedCourses}) {
    return TeachingWeek(
      id: id,
      number: number,
      startDate: startDate,
      endDate: endDate,
      now: now,
      fixedCourses: fixedCourses ?? this.fixedCourses,
      avoidanceBlocks: avoidanceBlocks,
      sectionTimes: sectionTimes,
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
    this.estimatedMinutes = 120,
    this.scheduled = false,
  });

  final String id;
  final String title;
  final String courseLabel;
  final String weekId;
  final DateTime due;
  final bool completed;
  final bool scheduled;
  final int estimatedMinutes;

  Json get taskData => {
        'title': title,
        'course_name': courseLabel,
        'deadline': campusTimestamp(due),
        'estimated_minutes': estimatedMinutes,
      };

  DdlItem copyWith({bool? completed}) {
    return DdlItem(
      id: id,
      title: title,
      courseLabel: courseLabel,
      weekId: weekId,
      due: due,
      completed: completed ?? this.completed,
      scheduled: scheduled,
      estimatedMinutes: estimatedMinutes,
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
    this.studyBlocks = const [],
    this.loading = false,
    this.error,
  });

  final List<TeachingWeek> weeks;
  final String selectedWeekId;
  final List<DdlItem> todos;
  final List<AdoptedStudyBlock> studyBlocks;
  final bool loading;
  final String? error;

  TeachingWeek get selectedWeek =>
      weeks.firstWhere((week) => week.id == selectedWeekId);

  List<DdlItem> get selectedTodos => todos.where((todo) {
        final day = _calendarDay(todo.due);
        return !day.isBefore(selectedWeek.startDate) &&
            !day.isAfter(selectedWeek.endDate);
      }).toList();

  ScheduleBoardState copyWith({
    List<TeachingWeek>? weeks,
    String? selectedWeekId,
    List<DdlItem>? todos,
    List<AdoptedStudyBlock>? studyBlocks,
    bool? loading,
    String? error,
    bool clearError = false,
  }) {
    return ScheduleBoardState(
      weeks: weeks ?? this.weeks,
      selectedWeekId: selectedWeekId ?? this.selectedWeekId,
      todos: todos ?? this.todos,
      studyBlocks: studyBlocks ?? this.studyBlocks,
      loading: loading ?? this.loading,
      error: clearError ? null : error ?? this.error,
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
    now: demoScheduleNow,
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
      weekId: _week15Id,
      due: _wallClock(2025, 12, 10, 18),
    ),
    DdlItem(
      id: 'english-listening-review',
      title: '六级听力复盘',
      courseLabel: '英语学习',
      weekId: _week15Id,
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
        title: block.title ?? '社团例会（记忆规避）',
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
  final adopted = [
    ...board.studyBlocks,
    ...ref.watch(adoptedScheduleBlocksProvider)
  ];
  return findScheduleConflicts(board.selectedWeek, adopted);
});

class ScheduleBoardNotifier extends Notifier<ScheduleBoardState> {
  int _todoSequence = 0;
  int _loadSequence = 0;

  @override
  ScheduleBoardState build() {
    final session = ref.watch(authSessionProvider);
    final api = ref.watch(accountApiProvider);
    if (api != null) {
      Future.microtask(() => _loadRemote(api));
      final now = campusNow();
      final start =
          DateTime.utc(now.year, now.month, now.day - now.weekday + 1);
      return ScheduleBoardState(
        weeks: [_emptyWeek(1, start, 1, now)],
        selectedWeekId: '1',
        todos: const [],
        loading: true,
        error: session?.courseSyncError,
      );
    }
    return ScheduleBoardState(
      weeks: _buildDemoWeeks(),
      selectedWeekId: defaultTeachingWeekId,
      todos: _buildDemoTodos(),
    );
  }

  TeachingWeek _emptyWeek(
      int number, DateTime anchor, int anchorNumber, DateTime now) {
    final start = anchor.add(Duration(days: (number - anchorNumber) * 7));
    return TeachingWeek(
      id: '$number',
      number: number,
      startDate: start,
      endDate: start.add(const Duration(days: 6)),
      now: now,
      fixedCourses: const [],
      avoidanceBlocks: const [],
    );
  }

  Future<void> _loadRemote(ApiClient api,
      {int? weekNumber, bool clearWarning = false}) async {
    if (api.closed) return;
    final sequence = ++_loadSequence;
    state = state.copyWith(loading: true, clearError: clearWarning);
    try {
      final responses = await Future.wait([
        api.get('/api/schedule/weekly',
            query: weekNumber == null ? null : {'week_no': '$weekNumber'}),
        api.get('/api/schedule/tasks'),
      ]);
      if (api.closed || sequence != _loadSequence) return;
      final weekly = responses.first;
      final number = weekly['week_no'] as int;
      final weekStart = parseCampusTime(weekly['week_start_date']);
      final now = campusNow();
      final times = {
        for (final row in jsonRows(weekly['section_timings']))
          row['section'] as int: (
            _clockMinute(row['start_time']),
            _clockMinute(row['end_time'])
          ),
      };
      final week = TeachingWeek(
        id: '$number',
        number: number,
        startDate: weekStart,
        now: now,
        endDate: parseCampusTime(weekly['week_end_date']),
        sectionTimes: times,
        fixedCourses: [
          for (final row in jsonRows(weekly['courses']))
            FixedCourse(
              id: row['course_id'].toString(),
              title: row['course_name'] as String,
              room: row['location']?.toString() ?? '',
              weekday: row['day_of_week'] as int,
              startSection: row['section_start'] as int,
              endSection: row['section_end'] as int,
              startMinute: times[row['section_start']]?.$1 ?? 480,
              endMinute: times[row['section_end']]?.$2 ?? 590,
            ),
        ],
        avoidanceBlocks: [
          for (final row in jsonRows(weekly['avoidance_blocks']))
            StudySlot(
              id: 'avoid-${row['source_memory_id']}',
              title: row['title']?.toString(),
              weekday: row['day_of_week'] as int,
              dayLabel: _dayLabel(row['day_of_week'] as int),
              location: '',
              startMinute: times[row['section_start']]?.$1 ?? 1140,
              endMinute: times[row['section_end']]?.$2 ?? 1260,
            ),
        ],
      );
      final first = weekStart.subtract(Duration(days: (number - 1) * 7));
      DdlItem parseTodo(Json row) {
        final due = parseCampusTime(row['deadline']);
        final days = _weekStartFor(due).difference(first).inDays;
        return DdlItem(
          id: row['task_id'].toString(),
          title: row['title'] as String,
          courseLabel: row['course_name']?.toString() ?? '',
          weekId: '${days ~/ 7 + 1}',
          due: due,
          completed: row['status'] == 'DONE',
          scheduled: row['status'] == 'SCHEDULED',
          estimatedMinutes: row['estimated_minutes'] as int,
        );
      }

      state = state.copyWith(
        weeks: [
          for (var index = 1; index <= 20; index += 1)
            if (index == number)
              week
            else
              _emptyWeek(index, weekStart, number, now),
        ],
        selectedWeekId: week.id,
        todos: jsonRows(responses.last['tasks']).map(parseTodo).toList(),
        studyBlocks: jsonRows(weekly['study_blocks'])
            .map((row) => _studyBlock(week.id, row))
            .toList(),
        loading: false,
      );
    } catch (error) {
      if (api.closed || sequence != _loadSequence) return;
      state = state.copyWith(loading: false, error: apiErrorMessage(error));
    }
  }

  String _dayLabel(int weekday) => '周${'一二三四五六日'[weekday - 1]}';

  AdoptedStudyBlock _studyBlock(String weekId, Json row) {
    final start = parseCampusTime(row['start_time']);
    final end = parseCampusTime(row['end_time']);
    final id = row['block_id'].toString();
    return AdoptedStudyBlock(
      id: id,
      taskId: row['task_id'].toString(),
      taskTitle: row['sub_title'] as String,
      weekId: weekId,
      slot: StudySlot(
        id: id,
        weekday: start.weekday,
        dayLabel: _dayLabel(start.weekday),
        startMinute: _minuteOfDay(start),
        endMinute: _minuteOfDay(end),
        location: row['suggested_location']?.toString() ?? '',
      ),
    );
  }

  Future<void> reload({int? weekNumber}) async {
    final api = ref.read(accountApiProvider);
    if (api == null) return;
    await _loadRemote(api,
        weekNumber: weekNumber ?? int.tryParse(state.selectedWeekId),
        clearWarning: true);
  }

  Future<int> sync({http.MultipartFile? file}) async {
    final api = ref.read(accountApiProvider)!;
    final response = file == null
        ? await api.post('/api/schedule/sync', {'mode': 'CAS'})
        : await api.upload('/api/hzau/import-ics', file);
    if (!api.closed) await reload();
    return response['synced_count'] as int? ??
        response['synced_courses'] as int? ??
        0;
  }

  void selectWeek(String weekId) {
    final api = ref.read(accountApiProvider);
    if (api != null) {
      _loadRemote(api, weekNumber: int.parse(weekId), clearWarning: true);
      return;
    }
    if (state.weeks.any((week) => week.id == weekId)) {
      state = state.copyWith(selectedWeekId: weekId);
    }
  }

  Future<void> addTodo({
    required String title,
    required String courseLabel,
    required DateTime due,
  }) async {
    if (title.trim().isEmpty) {
      throw ArgumentError.value(title, 'title', '待办标题不能为空');
    }
    final api = ref.read(accountApiProvider);
    if (api != null) {
      await api.post('/api/schedule/tasks', {
        'title': title.trim(),
        'course_name': courseLabel.trim(),
        'deadline': campusTimestamp(due),
      });
      if (!api.closed) {
        final firstWeek = state.weeks.first;
        final weekNumber = firstWeek.number +
            _weekStartFor(due).difference(firstWeek.startDate).inDays ~/ 7;
        await reload(
            weekNumber:
                weekNumber >= 1 && weekNumber <= 20 ? weekNumber : null);
      }
      return;
    }
    final monday = _weekStartFor(due);
    final weekId = campusTimestamp(monday).split('T').first;
    final weeks = [...state.weeks];
    if (!weeks.any((week) => week.id == weekId)) {
      final anchor = weeks.first;
      final number =
          anchor.number + monday.difference(anchor.startDate).inDays ~/ 7;
      weeks.add(_demoWeek(weekId, number, monday));
      weeks
          .sort((first, second) => first.startDate.compareTo(second.startDate));
    }
    final todo = DdlItem(
      id: 'local-todo-${++_todoSequence}',
      title: title.trim(),
      courseLabel: courseLabel.trim().isEmpty ? '课程' : courseLabel.trim(),
      weekId: weekId,
      due: due,
    );
    state = state.copyWith(
        weeks: weeks, selectedWeekId: weekId, todos: [...state.todos, todo]);
  }

  Future<void> toggleTodo(String id) async {
    final api = ref.read(accountApiProvider);
    if (api != null) {
      final todo = state.todos.firstWhere((todo) => todo.id == id);
      await api.request('PATCH', '/api/schedule/tasks/$id/status', data: {
        'status': todo.completed ? 'TODO' : 'DONE',
      });
      if (!api.closed) await reload();
      return;
    }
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
    final deadline = todo.due;
    final now = state.selectedWeek.now;
    final adopted = ref.read(adoptedScheduleBlocksProvider);
    if (adopted.any(
      (block) => block.taskId == todoId,
    )) {
      return const [];
    }
    if (!deadline.isAfter(now)) return const [];
    final free = <StudySlot>[];
    for (final week in state.weeks) {
      if (week.endDate.isBefore(_calendarDay(now)) ||
          week.startDate.isAfter(_calendarDay(deadline))) continue;
      final busy = _busyBlocks(week, adopted);
      for (var weekday = 1; weekday <= 7; weekday += 1) {
        final date = week.startDate.add(Duration(days: weekday - 1));
        for (var start = 8 * 60;
            start + durationMinutes <= 22 * 60;
            start += 30) {
          final end = start + durationMinutes;
          if (date.add(Duration(minutes: start)).isBefore(now) ||
              date.add(Duration(minutes: end)).isAfter(deadline)) continue;
          if (busy.any((block) =>
              block.weekday == weekday &&
              intervalsOverlap(start, end, block.startMinute, block.endMinute))) {
            continue;
          }
          free.add(StudySlot(
            id: '${todo.id}-${week.id}-$weekday-$start',
            weekday: weekday,
            dayLabel: _dayLabel(weekday),
            date: date,
            weekId: week.id,
            startMinute: start,
            endMinute: end,
            location: '第三综合楼',
          ));
          if (free.length == 6) return List.unmodifiable(free);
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
