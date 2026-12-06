import 'dart:math' as math;

import 'package:flutter/material.dart';
import '../../core/schedule_state.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/apple_motion.dart';
import 'schedule_board_state.dart';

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
      if (minute < _sectionEnds[index]) {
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
                time: _timeLabels[section],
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
                title: '社团例会（记忆规避）',
                subtitle: block.timeLabel,
                tooltip: '社团例会（记忆规避）\n${block.timeLabel}',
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
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          '$section 节',
          style: AppTextStyles.caption.copyWith(height: 1.2),
        ),
        if (time != null)
          Text(
            time!,
            style: AppTextStyles.caption.copyWith(fontSize: 11, height: 1.2),
          ),
      ],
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
  });

  final String title;
  final String subtitle;
  final String tooltip;
  final _BlockKind kind;

  @override
  Widget build(BuildContext context) {
    final isStudy = kind == _BlockKind.study;
    final isAvoidance = kind == _BlockKind.avoidance;
    final content = Container(
      decoration: BoxDecoration(
        color: isStudy ? AppColors.brandSubtle : AppColors.surface,
        border: Border.all(
          color: isStudy ? AppColors.brandBorder : AppColors.border,
        ),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        children: [
          Container(
            width: 4,
            decoration: BoxDecoration(
              color: isStudy ? AppColors.brand : AppColors.textSecondary,
              borderRadius: const BorderRadius.horizontal(
                left: Radius.circular(10),
              ),
            ),
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 5),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (isStudy)
                    Row(
                      children: [
                        const Icon(
                          AppIcons.sparkles,
                          size: 13,
                          color: AppColors.brand,
                        ),
                        const SizedBox(width: 2),
                        Expanded(
                          child: Text(
                            title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppTextStyles.caption.copyWith(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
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
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: AppColors.textPrimary,
                      ),
                    ),
                  if (!isAvoidance)
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTextStyles.caption.copyWith(
                        fontSize: 11.5,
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
        child: isAvoidance
            ? CustomPaint(
                foregroundPainter: _DashedBorderPainter(),
                child: content,
              )
            : content,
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
