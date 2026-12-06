import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:lucide_icons/lucide_icons.dart';

import '../../core/schedule_state.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import 'schedule_board_state.dart';

Future<void> showCourseDetails(BuildContext context, FixedCourse course) {
  return showDialog<void>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(course.title),
      content: Text(
          '周${'一二三四五六日'[course.weekday - 1]} 第 ${course.startSection}–${course.endSection} 节\n'
          '${formatClockMinute(course.startMinute)}–${formatClockMinute(course.endMinute)}\n'
          '${course.room.isEmpty ? '地点待公布' : course.room}'),
      actions: [
        TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('关闭'))
      ],
    ),
  );
}

class ScheduleGrid extends StatelessWidget {
  const ScheduleGrid({
    required this.week,
    required this.adoptedBlocks,
    super.key,
  });

  static const timeAxisWidth = 48.0;
  static const headerHeight = 32.0;
  static const rowHeight = 48.0;
  static const rowPitch = 49.0;
  static const gridHeight = 621.0;
  static const minDayWidth = 64.0;

  final TeachingWeek week;
  final List<AdoptedStudyBlock> adoptedBlocks;

  static const _sectionEnds = [
    525,
    580,
    650,
    705,
    885,
    940,
    995,
    1050,
    1185,
    1240,
    1295,
    1350,
  ];
  static const _timeLabels = {
    1: '08:00',
    3: '10:05',
    5: '14:00',
    9: '19:00',
  };

  double _dayLeft(int index, double dayWidth) {
    return timeAxisWidth + 1 + index * (dayWidth + 1);
  }

  double _rowTop(int section) => 33 + (section - 1) * rowPitch;

  int _sectionForMinute(int minute) {
    for (var index = 0; index < _sectionEnds.length; index++) {
      if (minute < (week.sectionTimes[index + 1]?.$2 ?? _sectionEnds[index])) {
        return index + 1;
      }
    }
    return 12;
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final dayWidth = math.max(
          minDayWidth,
          (constraints.maxWidth - timeAxisWidth - 8) / 7,
        );
        final gridWidth = timeAxisWidth + 7 * dayWidth + 8;
        final children = <Widget>[
          const ColoredBox(
            color: AppColors.canvas,
            child: SizedBox.expand(),
          ),
          for (var index = 0; index < 8; index++)
            Positioned(
              left: timeAxisWidth + index * (dayWidth + 1),
              top: 0,
              bottom: 0,
              width: 1,
              child: const ColoredBox(color: AppColors.border),
            ),
          for (var index = 0; index < 13; index++)
            Positioned(
              left: 0,
              right: 0,
              top: headerHeight + index * rowPitch,
              height: 1,
              child: ColoredBox(
                color: index == 4 || index == 8
                    ? AppColors.textMuted
                    : AppColors.border,
              ),
            ),
          const Positioned(
            left: 0,
            top: 0,
            width: timeAxisWidth,
            height: headerHeight,
            child: Center(
              child: Text('节次', style: AppTextStyles.caption),
            ),
          ),
          for (final (index, day) in [
            '周一',
            '周二',
            '周三',
            '周四',
            '周五',
            '周六',
            '周日',
          ].indexed)
            Positioned(
              left: _dayLeft(index, dayWidth),
              top: 0,
              width: dayWidth,
              height: headerHeight,
              child: Center(
                child: Text(day, style: AppTextStyles.caption),
              ),
            ),
          for (var section = 1; section <= 12; section++)
            Positioned(
              left: 0,
              top: _rowTop(section),
              width: timeAxisWidth,
              height: rowHeight,
              child: _TimeAxisLabel(
                section: section,
                time: !_timeLabels.containsKey(section)
                    ? null
                    : week.sectionTimes[section] == null
                        ? _timeLabels[section]
                        : formatClockMinute(week.sectionTimes[section]!.$1),
              ),
            ),
          for (final course in week.fixedCourses)
            _PositionedBlock(
              left: _dayLeft(course.weekday - 1, dayWidth),
              top: _rowTop(course.startSection),
              width: dayWidth,
              height: _blockHeight(
                course.endSection - course.startSection + 1,
              ),
              child: _ScheduleBlock(
                title: course.title,
                subtitle: course.room,
                tooltip: '${course.title} @ ${course.room}\n'
                    '${formatClockMinute(course.startMinute)}-'
                    '${formatClockMinute(course.endMinute)}',
                kind: _BlockKind.fixed,
                onTap: () => showCourseDetails(context, course),
              ),
            ),
          for (final block in week.avoidanceBlocks)
            _PositionedBlock(
              left: _dayLeft(block.weekday - 1, dayWidth),
              top: _rowTop(_sectionForMinute(block.startMinute)),
              width: dayWidth,
              height: _blockHeight(
                _sectionForMinute(block.endMinute - 1) -
                    _sectionForMinute(block.startMinute) +
                    1,
              ),
              child: _ScheduleBlock(
                title: block.title ?? '社团例会（记忆规避）',
                subtitle: block.timeLabel,
                tooltip: '${block.title ?? '社团例会（记忆规避）'}\n${block.timeLabel}',
                kind: _BlockKind.avoidance,
              ),
            ),
          for (final block in adoptedBlocks.where(
            (block) => block.weekId == week.id,
          ))
            _PositionedBlock(
              left: _dayLeft(block.slot.weekday - 1, dayWidth),
              top: _rowTop(_sectionForMinute(block.slot.startMinute)),
              width: dayWidth,
              height: _blockHeight(
                _sectionForMinute(block.slot.endMinute - 1) -
                    _sectionForMinute(block.slot.startMinute) +
                    1,
              ),
              child: _ScheduleBlock(
                title: block.taskId == softwareDesignTaskId
                    ? '软工概要设计'
                    : block.taskTitle,
                subtitle:
                    block.slot.location == '第三综合楼' ? '三综' : block.slot.location,
                tooltip: '${block.taskTitle}\n'
                    '${block.slot.dayLabel} ${block.slot.timeLabel} · '
                    '${block.slot.location}',
                kind: _BlockKind.study,
              ),
            ),
        ];
        return SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: SizedBox(
            key: const Key('schedule-grid-content'),
            width: gridWidth,
            height: gridHeight,
            child: Stack(children: children),
          ),
        );
      },
    );
  }

  double _blockHeight(int sections) {
    return sections * rowHeight + (sections - 1) - 8;
  }
}

class _PositionedBlock extends StatelessWidget {
  const _PositionedBlock({
    required this.left,
    required this.top,
    required this.width,
    required this.height,
    required this.child,
  });

  final double left;
  final double top;
  final double width;
  final double height;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Positioned(
      left: left + 4,
      top: top + 4,
      width: width - 8,
      height: height,
      child: child,
    );
  }
}

class _TimeAxisLabel extends StatelessWidget {
  const _TimeAxisLabel({required this.section, this.time});

  final int section;
  final String? time;

  @override
  Widget build(BuildContext context) {
    return FittedBox(
      fit: BoxFit.scaleDown,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text('$section 节', style: AppTextStyles.caption),
          if (time != null)
            Text(time!, style: AppTextStyles.caption.copyWith(fontSize: 11)),
        ],
      ),
    );
  }
}

enum _BlockKind { fixed, study, avoidance }

class _ScheduleBlock extends StatelessWidget {
  const _ScheduleBlock({
    required this.title,
    required this.subtitle,
    required this.tooltip,
    required this.kind,
    this.onTap,
  });

  final String title;
  final String subtitle;
  final String tooltip;
  final _BlockKind kind;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final isStudy = kind == _BlockKind.study;
    final isAvoidance = kind == _BlockKind.avoidance;
    final content = Container(
      decoration: BoxDecoration(
        color: isStudy ? AppColors.brandSubtle : AppColors.subtle,
        border: isStudy ? Border.all(color: AppColors.brandBorder) : null,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Row(
        children: [
          Container(
            width: 3,
            decoration: BoxDecoration(
              color: isStudy ? AppColors.brand : AppColors.textSecondary,
              borderRadius: const BorderRadius.horizontal(
                left: Radius.circular(6),
              ),
            ),
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (isStudy)
                    Row(
                      children: [
                        const Icon(
                          LucideIcons.sparkles,
                          size: 12,
                          color: AppColors.brand,
                        ),
                        const SizedBox(width: 2),
                        Expanded(
                          child: Text(
                            title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppTextStyles.caption.copyWith(
                              color: AppColors.brand,
                            ),
                          ),
                        ),
                      ],
                    )
                  else
                    Text(
                      title,
                      maxLines: isAvoidance ? 2 : 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTextStyles.caption.copyWith(
                        color: AppColors.textPrimary,
                      ),
                    ),
                  if (!isAvoidance)
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTextStyles.caption.copyWith(
                        fontSize: 11,
                        color:
                            isStudy ? AppColors.brand : AppColors.textSecondary,
                      ),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
    return Tooltip(
      message: tooltip,
      child: Semantics(
        label: tooltip,
        button: onTap == null ? null : true,
        child: isAvoidance
            ? CustomPaint(
                foregroundPainter: _DashedBorderPainter(),
                child: content,
              )
            : onTap == null
                ? content
                : Material(
                    type: MaterialType.transparency,
                    child: InkWell(onTap: onTap, child: content)),
      ),
    );
  }
}

class _DashedBorderPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = AppColors.textMuted
      ..strokeWidth = 1
      ..style = PaintingStyle.stroke;
    const dash = 4.0;
    const gap = 3.0;
    for (var x = 0.0; x < size.width; x += dash + gap) {
      canvas.drawLine(
        Offset(x, 0.5),
        Offset(math.min(x + dash, size.width), 0.5),
        paint,
      );
      canvas.drawLine(
        Offset(x, size.height - 0.5),
        Offset(math.min(x + dash, size.width), size.height - 0.5),
        paint,
      );
    }
    for (var y = 0.0; y < size.height; y += dash + gap) {
      canvas.drawLine(
        Offset(0.5, y),
        Offset(0.5, math.min(y + dash, size.height)),
        paint,
      );
      canvas.drawLine(
        Offset(size.width - 0.5, y),
        Offset(size.width - 0.5, math.min(y + dash, size.height)),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_DashedBorderPainter oldDelegate) => false;
}
