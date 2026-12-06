import 'dart:math' as math;

import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:lucide_icons/lucide_icons.dart';

import '../core/api_client.dart';
import '../core/auth_state.dart';
import '../core/schedule_state.dart';
import '../core/theme/app_colors.dart';
import '../core/theme/app_theme.dart';
import '../features/schedule/online_plan_card.dart';
import '../features/schedule/schedule_board_state.dart';
import '../features/schedule/schedule_grid.dart';

class ScheduleBoardScreen extends ConsumerStatefulWidget {
  const ScheduleBoardScreen({required this.wideLayout, super.key});

  final bool wideLayout;

  @override
  ConsumerState<ScheduleBoardScreen> createState() =>
      _ScheduleBoardScreenState();
}

enum _ScheduleSection { schedule, todos }

class _ScheduleBoardScreenState extends ConsumerState<ScheduleBoardScreen> {
  _ScheduleSection _section = _ScheduleSection.schedule;

  void _moveWeek(int delta) {
    final board = ref.read(scheduleBoardProvider);
    final index = board.weeks.indexWhere(
      (week) => week.id == board.selectedWeekId,
    );
    final next = index + delta;
    if (next >= 0 && next < board.weeks.length) {
      ref.read(scheduleBoardProvider.notifier).selectWeek(
            board.weeks[next].id,
          );
    }
  }

  Future<void> _openSyncDialog() {
    final online = ref.read(accountApiProvider) != null;
    return showDialog<void>(
      context: context,
      builder: (context) =>
          online ? const _OnlineSyncDialog() : const _SyncDialog(),
    );
  }

  Future<void> _openAddTodoDialog() {
    return showDialog<void>(
      context: context,
      builder: (context) => const _AddTodoDialog(),
    );
  }

  Future<void> _openFreeSlotsDialog(DdlItem todo) async {
    final api = ref.read(accountApiProvider);
    if (api != null) {
      return showDialog<void>(
        context: context,
        builder: (context) => _OnlineTodoPlan(api: api, todo: todo),
      );
    }
    final slots = ref.read(scheduleBoardProvider.notifier).findFreeSlots(
          todo.id,
        );
    if (!mounted) {
      return;
    }
    await showDialog<void>(
      context: context,
      builder: (context) => _FreeSlotsDialog(todo: todo, slots: slots),
    );
  }

  Future<void> _toggleTodo(String id) async {
    try {
      await ref.read(scheduleBoardProvider.notifier).toggleTodo(id);
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(apiErrorMessage(error))));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final board = ref.watch(scheduleBoardProvider);
    final adopted = [
      ...board.studyBlocks,
      ...ref.watch(adoptedScheduleBlocksProvider)
    ];
    final week = board.selectedWeek;
    final todos = board.selectedTodos;
    final weekIndex = board.weeks.indexWhere((item) => item.id == week.id);

    final screen = ColoredBox(
      key: const Key('schedule-board-screen'),
      color: AppColors.canvas,
      child: LayoutBuilder(
        builder: (context, constraints) {
          if (widget.wideLayout) {
            final rightWidth = math.max(
              300.0,
              (constraints.maxWidth / 3).floorToDouble(),
            );
            final leftWidth = constraints.maxWidth - rightWidth;
            return Row(
              children: [
                SizedBox(
                  width: leftWidth,
                  child: _SchedulePane(
                    week: week,
                    adoptedBlocks: adopted,
                    includeToolbar: true,
                    weekIndex: weekIndex,
                    weekCount: board.weeks.length,
                    onPrevious: () => _moveWeek(-1),
                    onNext: () => _moveWeek(1),
                    onSync: _openSyncDialog,
                  ),
                ),
                SizedBox(
                  width: rightWidth,
                  child: _TodoPane(
                    week: week,
                    todos: todos,
                    adoptedBlocks: adopted,
                    narrow: false,
                    onAdd: _openAddTodoDialog,
                    onToggle: _toggleTodo,
                    onFindSlots: _openFreeSlotsDialog,
                  ),
                ),
              ],
            );
          }
          return Column(
            children: [
              _SectionTabs(
                selected: _section,
                todoCount: todos.length,
                onSelected: (section) => setState(() => _section = section),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.md,
                ),
                child: _WeekToolbar(
                  week: week,
                  canPrevious: weekIndex > 0,
                  canNext: weekIndex < board.weeks.length - 1,
                  onPrevious: () => _moveWeek(-1),
                  onNext: () => _moveWeek(1),
                  onSync: _openSyncDialog,
                ),
              ),
              Expanded(
                child: switch (_section) {
                  _ScheduleSection.schedule => _NarrowSchedule(
                      week: week,
                      adoptedBlocks: adopted,
                    ),
                  _ScheduleSection.todos => _TodoPane(
                      week: week,
                      todos: todos,
                      adoptedBlocks: adopted,
                      narrow: true,
                      onAdd: _openAddTodoDialog,
                      onToggle: _toggleTodo,
                      onFindSlots: _openFreeSlotsDialog,
                    ),
                },
              ),
            ],
          );
        },
      ),
    );
    if (!board.loading && board.error == null) return screen;
    return Column(
      children: [
        if (board.loading) const LinearProgressIndicator(minHeight: 2),
        if (board.error case final error?)
          MaterialBanner(
            content: Text(error),
            actions: [
              TextButton(onPressed: _openSyncDialog, child: const Text('同步课表'))
            ],
          ),
        Expanded(child: screen),
      ],
    );
  }
}

class _SchedulePane extends StatelessWidget {
  const _SchedulePane({
    required this.week,
    required this.adoptedBlocks,
    required this.includeToolbar,
    required this.weekIndex,
    required this.weekCount,
    required this.onPrevious,
    required this.onNext,
    required this.onSync,
  });

  final TeachingWeek week;
  final List<AdoptedStudyBlock> adoptedBlocks;
  final bool includeToolbar;
  final int weekIndex;
  final int weekCount;
  final VoidCallback onPrevious;
  final VoidCallback onNext;
  final VoidCallback onSync;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
      child: Column(
        children: [
          if (includeToolbar)
            _WeekToolbar(
              week: week,
              canPrevious: weekIndex > 0,
              canNext: weekIndex < weekCount - 1,
              onPrevious: onPrevious,
              onNext: onNext,
              onSync: onSync,
            ),
          Expanded(
            child: _ScheduleGridPane(
              week: week,
              adoptedBlocks: adoptedBlocks,
              padded: false,
            ),
          ),
        ],
      ),
    );
  }
}

class _ScheduleGridPane extends StatelessWidget {
  const _ScheduleGridPane({
    required this.week,
    required this.adoptedBlocks,
    this.padded = true,
  });

  final TeachingWeek week;
  final List<AdoptedStudyBlock> adoptedBlocks;
  final bool padded;

  @override
  Widget build(BuildContext context) {
    final grid = SingleChildScrollView(
      key: const Key('schedule-grid-viewport'),
      child: ScheduleGrid(week: week, adoptedBlocks: adoptedBlocks),
    );
    if (!padded) {
      return grid;
    }
    return Padding(
      padding: const EdgeInsets.all(AppSpacing.md),
      child: grid,
    );
  }
}

class _NarrowSchedule extends StatefulWidget {
  const _NarrowSchedule({required this.week, required this.adoptedBlocks});

  final TeachingWeek week;
  final List<AdoptedStudyBlock> adoptedBlocks;

  @override
  State<_NarrowSchedule> createState() => _NarrowScheduleState();
}

class _NarrowScheduleState extends State<_NarrowSchedule> {
  bool _weekView = false;
  late int _day = _initialDay;

  int get _initialDay {
    final week = widget.week;
    final today = DateTime.utc(week.now.year, week.now.month, week.now.day);
    return !today.isBefore(week.startDate) && !today.isAfter(week.endDate)
        ? today.weekday
        : 1;
  }

  @override
  void didUpdateWidget(covariant _NarrowSchedule oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.week.id != widget.week.id) _day = _initialDay;
  }

  @override
  Widget build(BuildContext context) {
    final week = widget.week;
    final day = week.startDate.add(Duration(days: _day - 1));
    final items = <({
      String title,
      String location,
      int start,
      int end,
      FixedCourse? course
    })>[
      for (final course
          in week.fixedCourses.where((course) => course.weekday == _day))
        (
          title: course.title,
          location: course.room,
          start: course.startMinute,
          end: course.endMinute,
          course: course
        ),
      for (final slot
          in week.avoidanceBlocks.where((slot) => slot.weekday == _day))
        (
          title: slot.title ?? '社团例会（记忆规避）',
          location: slot.location,
          start: slot.startMinute,
          end: slot.endMinute,
          course: null
        ),
      for (final block in widget.adoptedBlocks.where(
          (block) => block.weekId == week.id && block.slot.weekday == _day))
        (
          title: block.taskTitle,
          location: block.slot.location,
          start: block.slot.startMinute,
          end: block.slot.endMinute,
          course: null
        ),
    ]..sort((first, second) => first.start.compareTo(second.start));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Align(
          alignment: Alignment.centerLeft,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: SegmentedButton<bool>(
              showSelectedIcon: false,
              segments: const [
                ButtonSegment(value: false, label: Text('按天')),
                ButtonSegment(value: true, label: Text('周视图')),
              ],
              selected: {_weekView},
              onSelectionChanged: (choice) =>
                  setState(() => _weekView = choice.single),
            ),
          ),
        ),
        if (_weekView) ...[
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: Text('左右滑动查看全周，点击课格查看详情。', style: AppTextStyles.caption),
          ),
          Expanded(
              child: _ScheduleGridPane(
                  week: week, adoptedBlocks: widget.adoptedBlocks)),
        ] else ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
            child: Row(
              children: [
                for (var index = 1; index <= 7; index += 1)
                  Expanded(
                    child: Semantics(
                      selected: index == _day,
                      child: TextButton(
                        style: TextButton.styleFrom(
                          padding: EdgeInsets.zero,
                          minimumSize: const Size(0, 48),
                          backgroundColor:
                              index == _day ? AppColors.brandSubtle : null,
                          foregroundColor: index == _day
                              ? AppColors.brand
                              : AppColors.textSecondary,
                        ),
                        onPressed: () => setState(() => _day = index),
                        child: Text('周${'一二三四五六日'[index - 1]}'),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          Expanded(
            child: ListView(
              key: const Key('schedule-day-list'),
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
              children: [
                Text('${day.month} 月 ${day.day} 日', style: AppTextStyles.label),
                if (items.isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 24),
                    child: Text('当天暂无课程或学习安排。', style: AppTextStyles.body),
                  ),
                for (final item in items) ...[
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(item.title),
                    subtitle: Text(
                        '${formatClockMinute(item.start)}–${formatClockMinute(item.end)}'
                        '${item.location.isEmpty ? '' : '\n${item.location}'}'),
                    onTap: item.course == null
                        ? null
                        : () => showCourseDetails(context, item.course!),
                  ),
                  const Divider(height: 1),
                ],
              ],
            ),
          ),
        ],
      ],
    );
  }
}

class _WeekToolbar extends StatelessWidget {
  const _WeekToolbar({
    required this.week,
    required this.canPrevious,
    required this.canNext,
    required this.onPrevious,
    required this.onNext,
    required this.onSync,
  });

  final TeachingWeek week;
  final bool canPrevious;
  final bool canNext;
  final VoidCallback onPrevious;
  final VoidCallback onNext;
  final VoidCallback onSync;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      key: const Key('schedule-week-toolbar'),
      height: 48,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final compact = constraints.maxWidth < 420;
          return Row(
            children: [
              IconButton(
                key: const Key('previous-week'),
                onPressed: canPrevious ? onPrevious : null,
                tooltip: '上一周',
                icon: const Icon(LucideIcons.chevronLeft, size: 18),
              ),
              Expanded(
                child: Text(
                  week.label,
                  key: const Key('week-label'),
                  textAlign: TextAlign.center,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyles.caption.copyWith(
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
              IconButton(
                key: const Key('next-week'),
                onPressed: canNext ? onNext : null,
                tooltip: '下一周',
                icon: const Icon(LucideIcons.chevronRight, size: 18),
              ),
              if (compact)
                IconButton(
                  key: const Key('sync-schedule'),
                  onPressed: onSync,
                  tooltip: '同步华农课表',
                  icon: const Icon(LucideIcons.refreshCw, size: 18),
                )
              else
                TextButton.icon(
                  key: const Key('sync-schedule'),
                  onPressed: onSync,
                  icon: const Icon(LucideIcons.refreshCw, size: 16),
                  label: const Text('同步华农课表'),
                  style: TextButton.styleFrom(
                    minimumSize: const Size(48, 40),
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.xs,
                    ),
                    textStyle: AppTextStyles.caption,
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

class _SectionTabs extends StatelessWidget {
  const _SectionTabs({
    required this.selected,
    required this.todoCount,
    required this.onSelected,
  });

  final _ScheduleSection selected;
  final int todoCount;
  final ValueChanged<_ScheduleSection> onSelected;

  @override
  Widget build(BuildContext context) {
    return Container(
      key: const Key('schedule-section-tabs'),
      height: 48,
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: AppColors.border)),
      ),
      child: Row(
        children: [
          for (final section in _ScheduleSection.values)
            Expanded(
              child: Semantics(
                button: true,
                selected: selected == section,
                child: InkWell(
                  key: Key('schedule-section-${section.name}'),
                  onTap: () => onSelected(section),
                  child: Container(
                    decoration: BoxDecoration(
                      color: selected == section
                          ? AppColors.subtle
                          : AppColors.canvas,
                      border: Border(
                        bottom: BorderSide(
                          color: selected == section
                              ? AppColors.brand
                              : AppColors.canvas,
                          width: 2,
                        ),
                      ),
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      section == _ScheduleSection.schedule
                          ? '周课表'
                          : '待办清单 ($todoCount)',
                      style: AppTextStyles.body.copyWith(
                        color: selected == section
                            ? AppColors.brand
                            : AppColors.textSecondary,
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _TodoPane extends ConsumerWidget {
  const _TodoPane({
    required this.week,
    required this.todos,
    required this.adoptedBlocks,
    required this.narrow,
    required this.onAdd,
    required this.onToggle,
    required this.onFindSlots,
  });

  final TeachingWeek week;
  final List<DdlItem> todos;
  final List<AdoptedStudyBlock> adoptedBlocks;
  final bool narrow;
  final VoidCallback onAdd;
  final ValueChanged<String> onToggle;
  final ValueChanged<DdlItem> onFindSlots;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final conflicts = ref.watch(scheduleConflictsProvider);
    return Container(
      key: const Key('schedule-todo-pane'),
      decoration: BoxDecoration(
        color: AppColors.sidebar,
        border: narrow
            ? null
            : const Border(left: BorderSide(color: AppColors.border)),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
        child: Column(
          children: [
            SizedBox(
              height: 48,
              child: Row(
                children: [
                  const Expanded(
                    child: Text('待办截止清单', style: AppTextStyles.label),
                  ),
                  TextButton(
                    key: const Key('add-todo-button'),
                    onPressed: onAdd,
                    child: const Text('新增待办'),
                  ),
                ],
              ),
            ),
            _ConflictBanner(conflicts: conflicts),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.symmetric(
                  vertical: AppSpacing.sm,
                ),
                children: [
                  for (final todo in todos)
                    _TodoCard(
                      key: ValueKey('todo-${todo.id}'),
                      todo: todo,
                      week: week,
                      scheduled: todo.scheduled ||
                          adoptedBlocks.any(
                            (block) => block.taskId == todo.id,
                          ),
                      adoptedBlocks: adoptedBlocks,
                      onToggle: () => onToggle(todo.id),
                      onFindSlots: () => onFindSlots(todo),
                    ),
                  if (todos.isEmpty)
                    const Padding(
                      padding: EdgeInsets.all(AppSpacing.lg),
                      child: Text(
                        '本周还没有待办。',
                        textAlign: TextAlign.center,
                        style: AppTextStyles.body,
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ConflictBanner extends StatelessWidget {
  const _ConflictBanner({required this.conflicts});

  final List<ScheduleConflict> conflicts;

  @override
  Widget build(BuildContext context) {
    final hasConflict = conflicts.isNotEmpty;
    final minutes = conflicts.fold<int>(
      0,
      (total, conflict) => total + conflict.overlapMinutes,
    );
    return Container(
      key: const Key('conflict-banner'),
      width: double.infinity,
      padding: const EdgeInsets.all(AppSpacing.sm),
      decoration: BoxDecoration(
        color: hasConflict ? AppColors.alertSubtle : AppColors.brandSubtle,
        border: Border.all(
          color: hasConflict ? AppColors.alert : AppColors.brandBorder,
        ),
        borderRadius: AppRadius.controlBorder,
      ),
      child: Text(
        hasConflict
            ? '本周排程与固定课程 ${conflicts.length} 冲突 · '
                '需调整 $minutes 分钟'
            : '本周排程与固定课程 0 冲突',
        style: AppTextStyles.caption.copyWith(
          color: hasConflict ? AppColors.alert : AppColors.brand,
        ),
      ),
    );
  }
}

class _TodoCard extends StatelessWidget {
  const _TodoCard({
    required this.todo,
    required this.week,
    required this.scheduled,
    required this.adoptedBlocks,
    required this.onToggle,
    required this.onFindSlots,
    super.key,
  });

  final DdlItem todo;
  final TeachingWeek week;
  final bool scheduled;
  final List<AdoptedStudyBlock> adoptedBlocks;
  final VoidCallback onToggle;
  final VoidCallback onFindSlots;

  @override
  Widget build(BuildContext context) {
    final urgent = todo.isUrgent(week.now) && !todo.completed;
    final remaining = todo.remainingMinutes(week.now);
    final dueLabel =
        urgent ? _remainingLabel(remaining) : formatDeadline(todo.due);
    final accepted = adoptedBlocks.where(
      (block) => block.taskId == todo.id,
    );
    return Container(
      margin: const EdgeInsets.only(bottom: AppSpacing.sm),
      padding: const EdgeInsets.all(AppSpacing.sm),
      decoration: BoxDecoration(
        color: AppColors.canvas,
        border: Border.all(color: AppColors.border),
        borderRadius: AppRadius.controlBorder,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: 40,
                height: 40,
                child: Checkbox(
                  key: Key('todo-check-${todo.id}'),
                  value: todo.completed,
                  onChanged: (_) => onToggle(),
                  activeColor: AppColors.brand,
                  checkColor: AppColors.canvas,
                  side: const BorderSide(color: AppColors.border),
                ),
              ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(top: AppSpacing.xs),
                  child: Text(
                    todo.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: AppTextStyles.body.copyWith(
                      color: todo.completed
                          ? AppColors.textMuted
                          : AppColors.textPrimary,
                      decoration:
                          todo.completed ? TextDecoration.lineThrough : null,
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          Row(
            children: [
              if (urgent) ...[
                Container(
                  width: 6,
                  height: 6,
                  decoration: const BoxDecoration(
                    color: AppColors.alert,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: AppSpacing.xs),
              ],
              Expanded(
                child: Text(
                  dueLabel,
                  style: AppTextStyles.caption.copyWith(
                    color: urgent ? AppColors.alert : AppColors.textMuted,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          Wrap(
            spacing: AppSpacing.xs,
            runSpacing: AppSpacing.xxs,
            children: [
              _TodoTag(label: todo.courseLabel),
              _TodoTag(
                label: scheduled ? '已排程' : '未排程',
                scheduled: scheduled,
              ),
            ],
          ),
          if (scheduled) ...[
            const SizedBox(height: AppSpacing.xs),
            for (final block in accepted)
              Text(
                '${block.slot.date == null ? '' : '${formatMonthDay(block.slot.date!)} '}'
                '${block.slot.dayLabel} ${block.slot.timeLabel} · '
                '${block.slot.location}',
                style: AppTextStyles.caption,
              ),
          ] else if (!todo.completed) ...[
            const SizedBox(height: AppSpacing.sm),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton(
                key: Key('find-slots-${todo.id}'),
                onPressed: onFindSlots,
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(48, 40),
                  foregroundColor: AppColors.brand,
                  side: const BorderSide(color: AppColors.brandBorder),
                ),
                child: const Text('AI 排入空闲课时'),
              ),
            ),
          ],
        ],
      ),
    );
  }

  String _remainingLabel(int minutes) {
    if (minutes < 60) {
      return '剩 ${minutes}m';
    }
    final hours = minutes ~/ 60;
    final remainder = minutes % 60;
    return remainder == 0 ? '剩 ${hours}h' : '剩 ${hours}h ${remainder}m';
  }
}

class _TodoTag extends StatelessWidget {
  const _TodoTag({required this.label, this.scheduled = false});

  final String label;
  final bool scheduled;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.xs,
        vertical: AppSpacing.xxs,
      ),
      decoration: BoxDecoration(
        color: scheduled ? AppColors.brandSubtle : AppColors.subtle,
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(
        label,
        style: AppTextStyles.caption.copyWith(
          color: scheduled ? AppColors.brand : AppColors.textSecondary,
        ),
      ),
    );
  }
}

class _FreeSlotsDialog extends ConsumerWidget {
  const _FreeSlotsDialog({required this.todo, required this.slots});

  final DdlItem todo;
  final List<StudySlot> slots;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return AlertDialog(
      key: const Key('free-slots-dialog'),
      backgroundColor: AppColors.canvas,
      surfaceTintColor: AppColors.canvas,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: AppRadius.containerBorder,
        side: const BorderSide(color: AppColors.border),
      ),
      title: const Text('选择空闲课时', style: AppTextStyles.title),
      content: SizedBox(
        width: 400,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                '${todo.title}\n截止 ${formatDeadline(todo.due)}',
                style: AppTextStyles.body,
              ),
              const SizedBox(height: AppSpacing.md),
              if (slots.isEmpty)
                const Text(
                  '截止前没有可用的 120 分钟空闲课时。',
                  style: AppTextStyles.body,
                )
              else
                for (final slot in slots)
                  Padding(
                    padding: const EdgeInsets.only(bottom: AppSpacing.xs),
                    child: OutlinedButton(
                      key: Key('free-slot-${slot.id}'),
                      onPressed: () {
                        ref.read(adoptedScheduleBlocksProvider.notifier).adopt(
                              taskId: todo.id,
                              taskTitle: todo.title,
                              slots: [slot],
                              weekId: slot.weekId ?? todo.weekId,
                            );
                        Navigator.of(context).pop();
                      },
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(double.infinity, 48),
                        foregroundColor: AppColors.brand,
                        side: const BorderSide(color: AppColors.brandBorder),
                      ),
                      child: Text(
                        '${slot.date == null ? '' : '${formatMonthDay(slot.date!)} '}'
                        '${slot.dayLabel} ${slot.timeLabel} · ${slot.location}',
                        textAlign: TextAlign.center,
                      ),
                    ),
                  ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('取消'),
        ),
      ],
    );
  }
}

class _AddTodoDialog extends ConsumerStatefulWidget {
  const _AddTodoDialog();

  @override
  ConsumerState<_AddTodoDialog> createState() => _AddTodoDialogState();
}

class _AddTodoDialogState extends ConsumerState<_AddTodoDialog> {
  late final TextEditingController _titleController;
  late final TextEditingController _courseController;
  late final TextEditingController _dueController;
  String? _error;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _titleController = TextEditingController();
    _courseController = TextEditingController();
    final week = ref.read(scheduleBoardProvider).selectedWeek;
    final tomorrow = week.now.add(const Duration(days: 1));
    final firstDate =
        tomorrow.isAfter(week.startDate) ? tomorrow : week.startDate;
    final due = campusTimestamp(
        DateTime.utc(firstDate.year, firstDate.month, firstDate.day, 18));
    _dueController = TextEditingController(
      text: due.replaceFirst('T', ' ').substring(0, 16),
    );
  }

  @override
  void dispose() {
    _titleController.dispose();
    _courseController.dispose();
    _dueController.dispose();
    super.dispose();
  }

  DateTime? _parseDue(String value) {
    final match = RegExp(
      r'^(\d{4})-(\d{2})-(\d{2}) (\d{2}):(\d{2})$',
    ).firstMatch(value.trim());
    if (match == null) {
      return null;
    }
    final parts =
        match.groups([1, 2, 3, 4, 5]).map((part) => int.parse(part!)).toList();
    final date = DateTime.utc(
      parts[0],
      parts[1],
      parts[2],
      parts[3],
      parts[4],
    );
    if (date.year != parts[0] ||
        date.month != parts[1] ||
        date.day != parts[2] ||
        date.hour != parts[3] ||
        date.minute != parts[4]) {
      return null;
    }
    return date;
  }

  Future<void> _submit() async {
    final due = _parseDue(_dueController.text);
    if (_titleController.text.trim().isEmpty) {
      setState(() => _error = '请输入待办标题');
      return;
    }
    if (due == null) {
      setState(() => _error = '请按 YYYY-MM-DD HH:MM 填写截止时间。');
      return;
    }
    setState(() => _saving = true);
    try {
      await ref.read(scheduleBoardProvider.notifier).addTodo(
            title: _titleController.text,
            courseLabel: _courseController.text,
            due: due,
          );
      if (mounted) Navigator.of(context).pop();
    } catch (error) {
      if (mounted) {
        setState(() {
          _error = apiErrorMessage(error);
          _saving = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      key: const Key('add-todo-dialog'),
      backgroundColor: AppColors.canvas,
      surfaceTintColor: AppColors.canvas,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: AppRadius.containerBorder,
        side: const BorderSide(color: AppColors.border),
      ),
      title: const Text('新增待办', style: AppTextStyles.title),
      content: SizedBox(
        width: 400,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                key: const Key('todo-title-field'),
                controller: _titleController,
                decoration: const InputDecoration(labelText: '待办标题'),
              ),
              const SizedBox(height: AppSpacing.sm),
              TextField(
                key: const Key('todo-course-field'),
                controller: _courseController,
                decoration: const InputDecoration(labelText: '课程标签（可选）'),
              ),
              const SizedBox(height: AppSpacing.sm),
              TextField(
                key: const Key('todo-due-field'),
                controller: _dueController,
                decoration: const InputDecoration(
                  labelText: '截止时间（东八区）',
                  hintText: 'YYYY-MM-DD HH:MM',
                ),
              ),
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.only(top: AppSpacing.xs),
                  child: Text(
                    _error!,
                    style: AppTextStyles.caption.copyWith(
                      color: AppColors.textSecondary,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('取消'),
        ),
        FilledButton(
          key: const Key('save-todo-button'),
          onPressed: _saving ? null : _submit,
          child: const Text('保存待办'),
        ),
      ],
    );
  }
}

enum _SyncMode { online, snapshot }

class _SyncDialog extends ConsumerStatefulWidget {
  const _SyncDialog();

  @override
  ConsumerState<_SyncDialog> createState() => _SyncDialogState();
}

class _SyncDialogState extends ConsumerState<_SyncDialog> {
  final _cookieController = TextEditingController();
  _SyncMode _mode = _SyncMode.online;
  late String _weekId;
  String _semester = '2025-2026-1';
  String? _error;
  bool _previewReady = false;
  bool _applied = false;

  @override
  void initState() {
    super.initState();
    _weekId = ref.read(scheduleBoardProvider).selectedWeekId;
  }

  @override
  void dispose() {
    _cookieController.dispose();
    super.dispose();
  }

  void _changeMode(_SyncMode mode) {
    setState(() {
      _mode = mode;
      _error = null;
      _previewReady = false;
      _applied = false;
    });
  }

  void _generatePreview() {
    if (_mode == _SyncMode.online && _cookieController.text.trim().isEmpty) {
      setState(() => _error = '请输入演示 Cookie');
      return;
    }
    if (_semester.isEmpty || _weekId.isEmpty) {
      setState(() => _error = '请选择学期和教学周');
      return;
    }
    setState(() {
      _error = null;
      _previewReady = true;
    });
  }

  void _apply() {
    ref.read(scheduleBoardProvider.notifier).applySnapshot(_weekId);
    setState(() => _applied = true);
  }

  @override
  Widget build(BuildContext context) {
    final weeks = ref.watch(scheduleBoardProvider).weeks;
    final horizontalPadding =
        MediaQuery.sizeOf(context).width < 480 ? AppSpacing.md : AppSpacing.lg;
    return AlertDialog(
      key: const Key('sync-schedule-dialog'),
      backgroundColor: AppColors.canvas,
      surfaceTintColor: AppColors.canvas,
      elevation: 0,
      insetPadding: const EdgeInsets.all(AppSpacing.md),
      contentPadding: EdgeInsets.fromLTRB(
        horizontalPadding,
        AppSpacing.sm,
        horizontalPadding,
        0,
      ),
      shape: RoundedRectangleBorder(
        borderRadius: AppRadius.containerBorder,
        side: const BorderSide(color: AppColors.border),
      ),
      title: Row(
        children: [
          const Expanded(
            child: Text('同步华农课表', style: AppTextStyles.title),
          ),
          IconButton(
            key: const Key('close-sync-dialog'),
            onPressed: () => Navigator.of(context).pop(),
            tooltip: '关闭',
            icon: const Icon(LucideIcons.x, size: 18),
          ),
        ],
      ),
      content: SizedBox(
        width: 480,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: _SyncTab(
                      label: '教务 Cookie 在线同步',
                      selected: _mode == _SyncMode.online,
                      onTap: () => _changeMode(_SyncMode.online),
                    ),
                  ),
                  Expanded(
                    child: _SyncTab(
                      label: '加载华农标准快照',
                      selected: _mode == _SyncMode.snapshot,
                      onTap: () => _changeMode(_SyncMode.snapshot),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.md),
              if (_mode == _SyncMode.online) ...[
                const Text(
                  '当前仅为本地 Mock，不会连接教务系统。请勿输入真实教务 Cookie。',
                  style: AppTextStyles.body,
                ),
                const SizedBox(height: AppSpacing.sm),
                TextField(
                  key: const Key('demo-cookie-field'),
                  controller: _cookieController,
                  obscureText: true,
                  enableSuggestions: false,
                  autocorrect: false,
                  decoration: const InputDecoration(
                    labelText: '教务 Cookie（演示）',
                    hintText: '仅输入虚构演示内容',
                  ),
                ),
                const SizedBox(height: AppSpacing.sm),
                DropdownButtonFormField<String>(
                  key: const Key('sync-semester-field'),
                  isExpanded: true,
                  value: _semester,
                  decoration: const InputDecoration(labelText: '学期'),
                  items: const [
                    DropdownMenuItem(
                      value: '2025-2026-1',
                      child: Text('2025–2026 学年第 1 学期（演示）'),
                    ),
                    DropdownMenuItem(
                      value: '2025-2026-2',
                      child: Text('2025–2026 学年第 2 学期（演示）'),
                    ),
                  ],
                  onChanged: (value) {
                    if (value != null) {
                      setState(() => _semester = value);
                    }
                  },
                ),
              ] else ...[
                const Text(
                  '快照为本地演示数据，不代表实时官方课表。',
                  style: AppTextStyles.body,
                ),
                const SizedBox(height: AppSpacing.sm),
                DropdownButtonFormField<String>(
                  key: const Key('snapshot-source-field'),
                  isExpanded: true,
                  value: 'local-demo',
                  decoration: const InputDecoration(labelText: '快照来源'),
                  items: const [
                    DropdownMenuItem(
                      value: 'local-demo',
                      child: Text('华农标准快照（本地演示）'),
                    ),
                  ],
                  onChanged: (_) {},
                ),
              ],
              const SizedBox(height: AppSpacing.sm),
              DropdownButtonFormField<String>(
                key: const Key('sync-week-field'),
                isExpanded: true,
                value: _weekId,
                decoration: const InputDecoration(labelText: '教学周'),
                items: [
                  for (final week in weeks)
                    DropdownMenuItem(value: week.id, child: Text(week.label)),
                ],
                onChanged: (value) {
                  if (value != null) {
                    setState(() {
                      _weekId = value;
                      _previewReady = false;
                      _applied = false;
                    });
                  }
                },
              ),
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.only(top: AppSpacing.xs),
                  child: Text(
                    _error!,
                    style: AppTextStyles.caption.copyWith(
                      color: AppColors.textSecondary,
                    ),
                  ),
                ),
              if (_previewReady) ...[
                const SizedBox(height: AppSpacing.md),
                Container(
                  padding: const EdgeInsets.all(AppSpacing.sm),
                  decoration: BoxDecoration(
                    color: AppColors.subtle,
                    borderRadius: AppRadius.controlBorder,
                  ),
                  child: Text(
                    _applied
                        ? _mode == _SyncMode.online
                            ? '已应用本地演示课表，未访问教务系统。'
                            : '已加载本地演示快照（第 ${weeks.firstWhere((week) => week.id == _weekId).number} 周），未访问教务系统。'
                        : _mode == _SyncMode.online
                            ? '本地 Mock 预览已生成，未发送请求；应用后只替换固定课程演示数据。'
                            : '本地快照预览已生成；应用后只替换固定课程演示数据。',
                    style: AppTextStyles.body,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        if (!_applied)
          TextButton(
            key: const Key('cancel-sync-button'),
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('取消'),
          ),
        FilledButton(
          key: const Key('sync-primary-button'),
          onPressed: _applied
              ? () => Navigator.of(context).pop()
              : _previewReady
                  ? _apply
                  : _generatePreview,
          child: Text(
            _applied
                ? '完成'
                : _previewReady
                    ? '应用演示课表'
                    : _mode == _SyncMode.online
                        ? '生成同步预览'
                        : '加载本地快照',
          ),
        ),
      ],
    );
  }
}

class _SyncTab extends StatelessWidget {
  const _SyncTab({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      child: InkWell(
        onTap: onTap,
        child: Container(
          height: 48,
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xs),
          decoration: BoxDecoration(
            color: selected ? AppColors.brandSubtle : AppColors.canvas,
            border: Border(
              bottom: BorderSide(
                color: selected ? AppColors.brand : AppColors.border,
                width: 2,
              ),
            ),
          ),
          alignment: Alignment.center,
          child: Text(
            label,
            textAlign: TextAlign.center,
            maxLines: 2,
            style: AppTextStyles.caption.copyWith(
              color: selected ? AppColors.brand : AppColors.textSecondary,
            ),
          ),
        ),
      ),
    );
  }
}

class _OnlineTodoPlan extends StatefulWidget {
  const _OnlineTodoPlan({required this.api, required this.todo});

  final ApiClient api;
  final DdlItem todo;

  @override
  State<_OnlineTodoPlan> createState() => _OnlineTodoPlanState();
}

class _OnlineTodoPlanState extends State<_OnlineTodoPlan> {
  late final _preview =
      widget.api.post('/api/schedule/plan/preview', widget.todo.taskData);

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('学习排程'),
      content: SizedBox(
        width: 440,
        child: SingleChildScrollView(
          child: FutureBuilder<Json>(
            future: _preview,
            builder: (context, snapshot) {
              if (snapshot.hasError) {
                return Text(apiErrorMessage(snapshot.error!));
              }
              if (!snapshot.hasData) return const LinearProgressIndicator();
              return OnlinePlanCard(plan: snapshot.data!, task: widget.todo);
            },
          ),
        ),
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('关闭')),
      ],
    );
  }
}

class _OnlineSyncDialog extends ConsumerStatefulWidget {
  const _OnlineSyncDialog();

  @override
  ConsumerState<_OnlineSyncDialog> createState() => _OnlineSyncDialogState();
}

class _OnlineSyncDialogState extends ConsumerState<_OnlineSyncDialog> {
  bool _busy = false;
  bool _failed = false;
  String? _notice;

  Future<void> _sync({bool importFile = false}) async {
    setState(() {
      _busy = true;
      _failed = false;
      _notice = null;
    });
    try {
      http.MultipartFile? upload;
      if (importFile) {
        final file = await openFile(acceptedTypeGroups: const [
          XTypeGroup(
            label: '日历课表',
            extensions: ['ics'],
            mimeTypes: ['text/calendar'],
            uniformTypeIdentifiers: ['com.apple.ical.ics'],
          ),
        ]);
        if (!mounted || file == null) return;
        if (!file.name.toLowerCase().endsWith('.ics')) {
          throw const ApiException('请选择 .ics 日历文件。');
        }
        upload = http.MultipartFile.fromBytes('file', await file.readAsBytes(),
            filename: file.name);
      }
      if (!mounted) return;
      final count =
          await ref.read(scheduleBoardProvider.notifier).sync(file: upload);
      if (mounted) {
        _notice = importFile ? '已导入 $count 门课程。' : '教务同步完成，共 $count 门课程。';
      }
    } catch (error) {
      if (mounted) {
        _failed = true;
        _notice = apiErrorMessage(error);
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('同步课表'),
      content: SizedBox(
        width: 360,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('使用当前校园会话同步本学期课表，也可导入 .ics 日历文件。'),
            if (_busy)
              const Padding(
                padding: EdgeInsets.only(top: 12),
                child: LinearProgressIndicator(),
              ),
            if (_notice != null)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Text(_notice!,
                    style: TextStyle(
                        color: _failed ? AppColors.alert : AppColors.brand)),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
            onPressed: _busy ? null : () => Navigator.of(context).pop(),
            child: const Text('关闭')),
        OutlinedButton(
            onPressed: _busy ? null : () => _sync(importFile: true),
            child: const Text('导入 .ics')),
        FilledButton(
            onPressed: _busy ? null : _sync, child: const Text('同步教务课表')),
      ],
    );
  }
}
