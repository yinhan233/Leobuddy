import 'package:flutter/material.dart';
import 'package:flutter_markdown/flutter_markdown.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/memory_state.dart';
import '../../core/schedule_state.dart';
import '../../core/shell_tab.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/apple_motion.dart';
import 'chat_state.dart';

class ChatMessageView extends StatelessWidget {
  const ChatMessageView({required this.message, super.key});

  final ChatMessage message;

  @override
  Widget build(BuildContext context) {
    return switch (message.kind) {
      ChatMessageKind.user => _UserMessage(message: message),
      ChatMessageKind.assistantText => _AssistantText(text: message.text),
      ChatMessageKind.policyDemo => const PolicyDemoMessage(),
    };
  }
}

class _UserMessage extends StatelessWidget {
  const _UserMessage({required this.message});

  final ChatMessage message;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        return Align(
          alignment: Alignment.centerRight,
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: constraints.maxWidth * 0.8),
            child: Container(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.md,
                vertical: AppSpacing.sm,
              ),
              decoration: BoxDecoration(
                color: AppColors.brandSubtle,
                border: Border.all(color: AppColors.brandBorder),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (message.text.isNotEmpty)
                    Text(message.text, style: AppTextStyles.body),
                  for (final attachment in message.attachments)
                    Padding(
                      padding: const EdgeInsets.only(top: AppSpacing.xs),
                      child: Text(
                        '本地附件：${attachment.name}',
                        style: AppTextStyles.caption,
                      ),
                    ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _AssistantText extends StatelessWidget {
  const _AssistantText({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.centerLeft,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 630),
        child: MarkdownBody(data: text, styleSheet: _markdownStyleSheet),
      ),
    );
  }
}

class PolicyDemoMessage extends StatelessWidget {
  const PolicyDemoMessage({super.key});

  static const markdown = '''
### 缓考申请流程（演示整理）

> 以下内容用于界面演示，不代表已核验你的个人资格；正式要求以学校最新通知为准。

1. 考试前确认因病或其他特殊原因需要申请缓考，并准备相应证明材料。
2. 按校方《学生办理缓考手续流程》进入教务系统对应入口，提交申请。
3. 跟进学院及学校审核结果，按最新流程完成后续手续。

**来源边界**

- 已核验：《本科课程考核管理办法》第十九条说明因病或其他特殊原因可在考试前申请缓考。
- 已核验：校方《学生办理缓考手续流程》用于了解申请入口和审核流程。
- 当前内容不代替个人资格审核，也不虚构未展示的教务系统菜单层级。
''';

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const ToolDisclosure(messageId: 'policy-demo'),
        const SizedBox(height: AppSpacing.md),
        Align(
          alignment: Alignment.centerLeft,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 630),
            child: MarkdownBody(
              data: markdown,
              styleSheet: _markdownStyleSheet,
              softLineBreak: true,
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        const CitationPill(),
        const SizedBox(height: AppSpacing.md),
        const SchedulePreviewCard(),
        const SizedBox(height: AppSpacing.sm),
        const MemoryUpdateHint(),
      ],
    );
  }
}

final _markdownStyleSheet = MarkdownStyleSheet(
  h3: AppTextStyles.title,
  p: AppTextStyles.body,
  blockquote: AppTextStyles.body.copyWith(color: AppColors.textSecondary),
  blockquoteDecoration: BoxDecoration(
    color: AppColors.subtle,
    borderRadius: AppRadius.controlBorder,
  ),
  blockquotePadding: const EdgeInsets.all(AppSpacing.sm),
  listBullet: AppTextStyles.body,
  strong: AppTextStyles.body.copyWith(fontWeight: FontWeight.w600),
);

class ToolDisclosure extends ConsumerWidget {
  const ToolDisclosure({required this.messageId, super.key});

  final String messageId;

  static const argumentsJson = '''{
  "campus_rag_search": {
    "query": "缓考申请条件与流程",
    "top_k": 4
  },
  "plan_study_schedule": {
    "task_id": "software-design-docs",
    "preferred_location": "第三综合楼",
    "slots": [
      "周四 19:00-21:00",
      "周六 19:00-21:00"
    ]
  }
}''';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final expanded = ref.watch(
      chatWorkspaceProvider.select(
        (state) => state.expandedToolMessageIds.contains(messageId),
      ),
    );
    return Column(
      children: [
        Semantics(
          button: true,
          expanded: expanded,
          child: InkWell(
            key: const Key('tool-disclosure'),
            onTap: () {
              ref.read(chatWorkspaceProvider.notifier).toggleTool(messageId);
            },
            borderRadius: AppRadius.controlBorder,
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.xs,
                vertical: AppSpacing.sm,
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Padding(
                    padding: EdgeInsets.only(top: AppSpacing.xxs),
                    child: Icon(
                      AppIcons.terminal,
                      size: 16,
                      color: AppColors.brand,
                    ),
                  ),
                  const SizedBox(width: AppSpacing.xs),
                  const Expanded(
                    child: Text(
                      '已调用 2 个工具：campus_rag_search, '
                      'plan_study_schedule (320ms)',
                      style: AppTextStyles.body,
                    ),
                  ),
                  const SizedBox(width: AppSpacing.xs),
                  AnimatedRotation(
                    turns: expanded ? 0.5 : 0.0,
                    duration: AppMotion.medium,
                    curve: AppMotion.fluidCurve,
                    child: const Icon(
                      AppIcons.chevronDown,
                      size: 20,
                      color: AppColors.textMuted,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        AnimatedSize(
          duration: AppMotion.medium,
          curve: AppMotion.fluidCurve,
          alignment: Alignment.topCenter,
          child: expanded
              ? Container(
                  key: const Key('tool-arguments'),
                  width: double.infinity,
                  constraints: const BoxConstraints(maxHeight: 240),
                  margin: const EdgeInsets.only(top: AppSpacing.xs),
                  padding: const EdgeInsets.all(AppSpacing.sm),
                  decoration: BoxDecoration(
                    color: AppColors.subtle,
                    borderRadius: AppRadius.controlBorder,
                  ),
                  child: Scrollbar(
                    child: SingleChildScrollView(
                      child: SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: SelectableText(
                          argumentsJson,
                          style: AppTextStyles.caption.copyWith(
                            fontFamily: 'monospace',
                            height: 1.5,
                          ),
                        ),
                      ),
                    ),
                  ),
                )
              : const SizedBox(width: double.infinity),
        ),
      ],
    );
  }
}

class CitationPill extends StatelessWidget {
  const CitationPill({super.key});

  Future<void> _showSources(BuildContext context) {
    return showDialog<void>(
      context: context,
      builder: (context) {
        return AlertDialog(
          key: const Key('citation-popover'),
          backgroundColor: AppColors.canvas,
          surfaceTintColor: AppColors.canvas,
          elevation: 0,
          insetPadding: const EdgeInsets.all(AppSpacing.md),
          shape: RoundedRectangleBorder(
            borderRadius: AppRadius.containerBorder,
            side: const BorderSide(color: AppColors.border),
          ),
          title: const Text('引用来源说明', style: AppTextStyles.title),
          content: const SizedBox(
            width: 360,
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('演示索引（未核实）', style: AppTextStyles.label),
                  SizedBox(height: AppSpacing.xs),
                  Text(
                    '文件：《华中农业大学本科生手册》\n'
                    '条号：学籍管理第 28 条，来自项目演示线框。\n'
                    '原文摘录：当前无可核验原文，暂不展示。',
                    style: AppTextStyles.body,
                  ),
                  SizedBox(height: AppSpacing.lg),
                  Text('已核验参考（属于另一文件）', style: AppTextStyles.label),
                  SizedBox(height: AppSpacing.xs),
                  Text(
                    '文件：《本科课程考核管理办法》\n'
                    '条号：第十九条。\n'
                    '短摘录：因病或其他特殊原因，可在考试前申请缓考；'
                    '完整条文以校方源页为准。',
                    style: AppTextStyles.body,
                  ),
                  SizedBox(height: AppSpacing.xs),
                  SelectableText(
                    'https://bksy.hzau.edu.cn/info/1043/4384.htm',
                    style: AppTextStyles.caption,
                  ),
                  SizedBox(height: AppSpacing.md),
                  Text(
                    '《学生办理缓考手续流程》只作为流程来源，'
                    '不归入手册第 28 条。',
                    style: AppTextStyles.body,
                  ),
                  SizedBox(height: AppSpacing.xs),
                  SelectableText(
                    'https://lst.hzau.edu.cn/info/1043/28691.htm',
                    style: AppTextStyles.caption,
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('关闭'),
            ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.centerLeft,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 630),
        child: Semantics(
          button: true,
          label: '《华中农业大学本科生手册》学籍管理第 28 条',
          child: AppleSpringPress(
            child: InkWell(
              key: const Key('citation-pill'),
              onTap: () => _showSources(context),
              borderRadius: AppRadius.pillBorder,
              child: Container(
                height: 38,
                padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  border: Border.all(color: AppColors.brandBorder),
                  borderRadius: AppRadius.pillBorder,
                  boxShadow: AppShadows.card,
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      AppIcons.bookOpen,
                      size: 16,
                      color: AppColors.brand,
                    ),
                    SizedBox(width: AppSpacing.xs),
                    Flexible(
                      child: Text(
                        '《华中农业大学本科生手册》学籍管理第 28 条',
                        overflow: TextOverflow.ellipsis,
                        style: AppTextStyles.caption,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class SchedulePreviewCard extends ConsumerStatefulWidget {
  const SchedulePreviewCard({super.key});

  @override
  ConsumerState<SchedulePreviewCard> createState() =>
      _SchedulePreviewCardState();
}

class _SchedulePreviewCardState extends ConsumerState<SchedulePreviewCard> {
  late List<TextEditingController> _timeControllers;
  late List<TextEditingController> _locationControllers;
  bool _editing = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _resetControllers();
  }

  @override
  void dispose() {
    _disposeControllers();
    super.dispose();
  }

  void _disposeControllers() {
    for (final controller in _timeControllers) {
      controller.dispose();
    }
    for (final controller in _locationControllers) {
      controller.dispose();
    }
  }

  void _resetControllers() {
    final slots = ref.read(scheduleDraftProvider).slots;
    _timeControllers = [
      for (final slot in slots) TextEditingController(text: slot.timeLabel),
    ];
    _locationControllers = [
      for (final slot in slots) TextEditingController(text: slot.location),
    ];
  }

  void _beginEditing() {
    _disposeControllers();
    _resetControllers();
    setState(() {
      _editing = true;
      _error = null;
    });
  }

  ({int start, int end})? _parseTimeRange(String value) {
    final match = RegExp(
      r'^(\d{1,2}):([0-5]\d)\s*-\s*(\d{1,2}):([0-5]\d)$',
    ).firstMatch(value.trim());
    if (match == null) {
      return null;
    }
    final startHour = int.parse(match.group(1)!);
    final endHour = int.parse(match.group(3)!);
    if (startHour > 23 || endHour > 23) {
      return null;
    }
    final start = startHour * 60 + int.parse(match.group(2)!);
    final end = endHour * 60 + int.parse(match.group(4)!);
    if (start >= end) {
      return null;
    }
    return (start: start, end: end);
  }

  void _saveEditing() {
    final current = ref.read(scheduleDraftProvider);
    final slots = <StudySlot>[];
    for (final (index, slot) in current.slots.indexed) {
      final range = _parseTimeRange(_timeControllers[index].text);
      final location = _locationControllers[index].text.trim();
      if (range == null || location.isEmpty) {
        setState(() {
          _error = '请输入有效的 24 小时时段和非空地点，'
              '并确保结束时间晚于开始时间。';
        });
        return;
      }
      slots.add(
        StudySlot(
          id: slot.id,
          weekday: slot.weekday,
          dayLabel: slot.dayLabel,
          startMinute: range.start,
          endMinute: range.end,
          location: location,
        ),
      );
    }
    ref.read(scheduleDraftProvider.notifier).replaceSlots(slots);
    setState(() {
      _editing = false;
      _error = null;
    });
  }

  ButtonStyle _compactPrimaryStyle(BuildContext context) {
    return Theme.of(context).filledButtonTheme.style!.copyWith(
          minimumSize: const WidgetStatePropertyAll(Size(48, 40)),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        );
  }

  @override
  Widget build(BuildContext context) {
    final draft = ref.watch(scheduleDraftProvider);
    final adopted = ref.watch(
      adoptedScheduleBlocksProvider.select(
        (blocks) => blocks.any((block) => block.taskId == draft.taskId),
      ),
    );
    return Container(
      key: const Key('schedule-preview'),
      decoration: BoxDecoration(
        color: AppColors.surface,
        border: Border.all(color: AppColors.brandBorder),
        borderRadius: AppRadius.containerBorder,
        boxShadow: AppShadows.card,
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            color: AppColors.brandSubtle,
            padding: const EdgeInsets.all(AppSpacing.md),
            child: const Text('智能排程预览', style: AppTextStyles.label),
          ),
          Padding(
            padding: const EdgeInsets.all(AppSpacing.md),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  '提交软工需求与概要设计（截止 周日 22:00）',
                  style: AppTextStyles.label,
                ),
                const SizedBox(height: AppSpacing.md),
                for (final (index, slot) in draft.slots.indexed)
                  Padding(
                    padding: EdgeInsets.only(
                      bottom:
                          index == draft.slots.length - 1 ? 0 : AppSpacing.xs,
                    ),
                    child: _editing
                        ? _ScheduleSlotEditor(
                            dayLabel: slot.dayLabel,
                            timeController: _timeControllers[index],
                            locationController: _locationControllers[index],
                          )
                        : _ScheduleSlotLabel(slot: slot),
                  ),
                if (_error != null) ...[
                  const SizedBox(height: AppSpacing.xs),
                  Text(
                    _error!,
                    style: AppTextStyles.caption.copyWith(
                      color: AppColors.textSecondary,
                    ),
                  ),
                ],
                const SizedBox(height: AppSpacing.md),
                const Text(
                  '已避开早八后时段，匹配晚间三综自习习惯',
                  style: AppTextStyles.body,
                ),
                const SizedBox(height: AppSpacing.md),
                if (_editing)
                  LayoutBuilder(
                    builder: (context, constraints) {
                      final save = FilledButton(
                        key: const Key('save-schedule-edit'),
                        style: _compactPrimaryStyle(context),
                        onPressed: _saveEditing,
                        child: const Text('保存时段'),
                      );
                      final cancel = OutlinedButton(
                        key: const Key('cancel-schedule-edit'),
                        onPressed: () {
                          setState(() {
                            _editing = false;
                            _error = null;
                          });
                        },
                        child: const Text('取消'),
                      );
                      if (constraints.maxWidth < 360) {
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            save,
                            const SizedBox(height: AppSpacing.xs),
                            cancel,
                          ],
                        );
                      }
                      return Row(
                        children: [
                          save,
                          const SizedBox(width: AppSpacing.xs),
                          cancel,
                        ],
                      );
                    },
                  )
                else
                  LayoutBuilder(
                    builder: (context, constraints) {
                      final adopt = FilledButton(
                        key: const Key('adopt-schedule'),
                        style: _compactPrimaryStyle(context),
                        onPressed: adopted
                            ? null
                            : () {
                                ref
                                    .read(
                                        adoptedScheduleBlocksProvider.notifier)
                                    .adopt(
                                      taskId: draft.taskId,
                                      taskTitle: draft.taskTitle,
                                      slots: draft.slots,
                                    );
                              },
                        child: Text(adopted ? '已写入周课表' : '采纳排程'),
                      );
                      final edit = OutlinedButton(
                        key: const Key('edit-schedule'),
                        onPressed: adopted ? null : _beginEditing,
                        child: const Text('微调时段'),
                      );
                      if (constraints.maxWidth < 360) {
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            adopt,
                            const SizedBox(height: AppSpacing.xs),
                            edit,
                          ],
                        );
                      }
                      return Row(
                        children: [
                          adopt,
                          const SizedBox(width: AppSpacing.xs),
                          edit,
                        ],
                      );
                    },
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ScheduleSlotLabel extends StatelessWidget {
  const _ScheduleSlotLabel({required this.slot});

  final StudySlot slot;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 40,
          child: Text(slot.dayLabel, style: AppTextStyles.body),
        ),
        Expanded(
          child: Text(
            '${slot.timeLabel} · ${slot.location}',
            style: AppTextStyles.body,
          ),
        ),
      ],
    );
  }
}

class _ScheduleSlotEditor extends StatelessWidget {
  const _ScheduleSlotEditor({
    required this.dayLabel,
    required this.timeController,
    required this.locationController,
  });

  final String dayLabel;
  final TextEditingController timeController;
  final TextEditingController locationController;

  @override
  Widget build(BuildContext context) {
    final decoration = InputDecoration(
      isDense: true,
      contentPadding: const EdgeInsets.all(AppSpacing.xs),
      enabledBorder: OutlineInputBorder(
        borderRadius: AppRadius.controlBorder,
        borderSide: const BorderSide(color: AppColors.border),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: AppRadius.controlBorder,
        borderSide: const BorderSide(color: AppColors.brand),
      ),
    );
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 40,
          child: Padding(
            padding: const EdgeInsets.only(top: AppSpacing.sm),
            child: Text(dayLabel, style: AppTextStyles.body),
          ),
        ),
        Expanded(
          child: Column(
            children: [
              TextField(
                key: Key('schedule-time-$dayLabel'),
                controller: timeController,
                style: AppTextStyles.body,
                decoration: decoration.copyWith(hintText: '19:00-21:00'),
              ),
              const SizedBox(height: AppSpacing.xs),
              TextField(
                key: Key('schedule-location-$dayLabel'),
                controller: locationController,
                style: AppTextStyles.body,
                decoration: decoration.copyWith(hintText: '自习地点'),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class MemoryUpdateHint extends ConsumerWidget {
  const MemoryUpdateHint({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hasGoal = ref.watch(
      memoriesProvider.select(
        (memories) => memories.any(
          (memory) => memory.id == softwareDesignGoalMemoryId,
        ),
      ),
    );
    if (!hasGoal) {
      return const SizedBox.shrink();
    }
    return Semantics(
      button: true,
      child: InkWell(
        key: const Key('memory-update-hint'),
        onTap: () {
          ref.read(selectedShellTabProvider.notifier).state = ShellTab.memory;
        },
        borderRadius: AppRadius.controlBorder,
        child: const Padding(
          padding: EdgeInsets.symmetric(vertical: AppSpacing.sm),
          child: Row(
            children: [
              Icon(
                AppIcons.check,
                size: 16,
                color: AppColors.mint,
              ),
              SizedBox(width: AppSpacing.xs),
              Expanded(
                child: Text(
                  '已更新 1 条近期目标记忆，点击查看',
                  style: AppTextStyles.caption,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
