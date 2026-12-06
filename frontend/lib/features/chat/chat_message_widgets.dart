import 'package:flutter/material.dart';
import 'package:flutter_markdown/flutter_markdown.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons/lucide_icons.dart';
import 'package:url_launcher/link.dart';

import '../../core/api_client.dart';
import '../../core/auth_state.dart';

import '../../core/memory_state.dart';
import '../../core/schedule_state.dart';
import '../../core/shell_tab.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../schedule/online_plan_card.dart';
import 'chat_state.dart';

class ChatMessageView extends StatelessWidget {
  const ChatMessageView({required this.message, super.key});

  final ChatMessage message;

  @override
  Widget build(BuildContext context) {
    return switch (message.kind) {
      ChatMessageKind.user => _UserMessage(message: message),
      ChatMessageKind.assistantText => _AssistantMessage(message: message),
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
                color: AppColors.subtle,
                borderRadius: AppRadius.containerBorder,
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
                        attachment.name,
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

class _AssistantMessage extends StatelessWidget {
  const _AssistantMessage({required this.message});

  final ChatMessage message;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (message.tools.isNotEmpty)
          ExpansionTile(
            tilePadding: EdgeInsets.zero,
            title: const Text('查询步骤', style: AppTextStyles.caption),
            children: [
              for (final tool in message.tools.entries)
                ListTile(
                  dense: true,
                  title: Text(_toolLabels[tool.key] ?? tool.key),
                  trailing: Text(tool.value == 'completed' ? '已完成' : '查询中'),
                ),
            ],
          ),
        if (message.text.isNotEmpty) _AssistantText(text: message.text),
        for (final source in message.citations) _CitationCard(source: source),
        if (message.plan case final plan?) OnlinePlanCard(plan: plan),
        if (message.memoryCount + message.forgottenMemoryCount > 0)
          Consumer(
              builder: (context, ref, child) => TextButton.icon(
                    onPressed: () {
                      ref.read(settingsSectionProvider.notifier).state =
                          SettingsSection.memory;
                      ref.read(selectedShellTabProvider.notifier).state =
                          ShellTab.settings;
                    },
                    icon: const Icon(LucideIcons.brain, size: 16),
                    label: Text(message.forgottenMemoryCount > 0
                        ? '已遗忘 ${message.forgottenMemoryCount} 条 · 查看记忆'
                        : '已更新 ${message.memoryCount} 条 · 查看记忆'),
                  )),
        if (message.error != null)
          Text(message.error!, style: const TextStyle(color: AppColors.alert)),
      ],
    );
  }
}

const _toolLabels = {
  'hzau_query_courses': '查询课表',
  'campus_timetable': '查询课表',
  'hzau_query_grades': '查询成绩',
  'campus_scores': '查询成绩',
  'hzau_query_exams': '查询考试',
  'campus_exams': '查询考试',
  'campus_rag_search': '检索知识库',
  'extract_ddl_from_text': '提取作业截止时间',
  'plan_study_schedule': '计算学习排程',
  'upsert_user_memory': '保存个人记忆',
};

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
### 缓考申请流程

因病或其他特殊原因无法参加考试的学生，可在考前按要求申请缓考。到教务系统的缓考报名入口选择课程、填写原因，按申请情形补交材料。提交后由所在学院教学秘书审核、任课教师审批。

下方是这段回答采用的校方文件。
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
        for (final source in _demoCitations) _CitationCard(source: source),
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
                      LucideIcons.terminal,
                      size: 14,
                      color: AppColors.textSecondary,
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
                  Icon(
                    expanded ? LucideIcons.chevronUp : LucideIcons.chevronDown,
                    size: 18,
                    color: AppColors.textMuted,
                  ),
                ],
              ),
            ),
          ),
        ),
        AnimatedSize(
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOut,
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

const _demoCitations = [
  {
    'doc_title': '华中农业大学本科课程考核管理办法',
    'page_or_sec': '第十九条 · 缓考申请条件',
    'source_kind': 'OFFICIAL',
    'source_url': 'https://bksy.hzau.edu.cn/info/1043/4384.htm',
  },
  {
    'doc_title': '学生办理缓考手续流程',
    'page_or_sec': '三、办理缓考的流程',
    'source_kind': 'OFFICIAL',
    'source_url': 'https://lst.hzau.edu.cn/info/1043/28691.htm',
  },
];

class _CitationCard extends ConsumerWidget {
  const _CitationCard({required this.source});

  final Json source;

  Future<void> _openDocument(BuildContext context, ApiClient api, String path) {
    final document = api.get(path);
    return showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(source['doc_title'].toString()),
        content: SizedBox(
          width: 600,
          child: FutureBuilder<Json>(
            future: document,
            builder: (context, snapshot) {
              if (snapshot.hasError) {
                return Text(apiErrorMessage(snapshot.error!));
              }
              if (!snapshot.hasData) return const LinearProgressIndicator();
              final body = snapshot.data!['text']?.toString() ?? '';
              return SingleChildScrollView(
                  child: SelectableText(body.isEmpty ? '此文件暂无可提取文字。' : body));
            },
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('关闭'))
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final title = source['doc_title'].toString();
    final section = source['page_or_sec']?.toString() ?? '';
    final kind = source['source_kind'];
    final label = switch (kind) {
      'OFFICIAL' => '校方原文',
      'PRIVATE' => '私有文档',
      'PROJECT' => '项目摘要 · 待核对',
      _ => '历史引用 · 来源待核对',
    };
    final uri = Uri.tryParse(source['source_url']?.toString() ?? '');
    final official = kind == 'OFFICIAL' &&
        uri?.scheme == 'https' &&
        uri!.host.endsWith('.hzau.edu.cn');
    final documentId = source['document_id'];
    final projectFile = source['source_file'];
    final api = documentId != null
        ? ref.watch(accountApiProvider)
        : ref.watch(guestApiProvider);
    final path = documentId != null
        ? '/api/kb/documents/${Uri.encodeComponent(documentId.toString())}/text'
        : projectFile != null
            ? '/api/kb/public-documents/${Uri.encodeComponent(projectFile.toString())}'
            : null;
    final snippet = source['snippet']?.toString();
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        border: Border.all(color: AppColors.border),
        borderRadius: AppRadius.controlBorder,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label,
              style: AppTextStyles.caption.copyWith(
                  color: official ? AppColors.brand : AppColors.textSecondary)),
          if (official)
            Link(
              uri: uri,
              target: LinkTarget.blank,
              builder: (context, followLink) => TextButton.icon(
                onPressed: followLink,
                style: TextButton.styleFrom(padding: EdgeInsets.zero),
                icon: const Icon(LucideIcons.externalLink, size: 16),
                label: Text(title),
              ),
            )
          else if (path != null && api != null)
            TextButton.icon(
              onPressed: () => _openDocument(context, api, path),
              style: TextButton.styleFrom(padding: EdgeInsets.zero),
              icon: const Icon(LucideIcons.fileText, size: 16),
              label: Text(title),
            )
          else
            Text(title, style: AppTextStyles.label),
          if (section.isNotEmpty) Text(section, style: AppTextStyles.caption),
          if (snippet != null && snippet.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child:
                  Text(snippet, maxLines: 3, overflow: TextOverflow.ellipsis),
            ),
        ],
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
        border: Border.all(color: AppColors.brandBorder),
        borderRadius: AppRadius.containerBorder,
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
                            slotId: slot.id,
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
    required this.slotId,
    required this.timeController,
    required this.locationController,
  });

  final String dayLabel;
  final String slotId;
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
                key: Key('schedule-time-$slotId'),
                controller: timeController,
                style: AppTextStyles.body,
                decoration: decoration.copyWith(hintText: '19:00-21:00'),
              ),
              const SizedBox(height: AppSpacing.xs),
              TextField(
                key: Key('schedule-location-$slotId'),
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
          ref.read(settingsSectionProvider.notifier).state =
              SettingsSection.memory;
          ref.read(selectedShellTabProvider.notifier).state = ShellTab.settings;
        },
        borderRadius: AppRadius.controlBorder,
        child: const Padding(
          padding: EdgeInsets.symmetric(vertical: AppSpacing.sm),
          child: Row(
            children: [
              Icon(
                LucideIcons.check,
                size: 14,
                color: AppColors.textMuted,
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
