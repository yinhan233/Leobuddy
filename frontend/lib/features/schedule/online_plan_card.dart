import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons/lucide_icons.dart';

import '../../core/api_client.dart';
import '../../core/auth_state.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import 'schedule_board_state.dart';

class OnlinePlanCard extends ConsumerStatefulWidget {
  const OnlinePlanCard({required this.plan, this.task, super.key});

  final Json plan;
  final DdlItem? task;

  @override
  ConsumerState<OnlinePlanCard> createState() => _OnlinePlanCardState();
}

class _OnlinePlanCardState extends ConsumerState<OnlinePlanCard> {
  late final _blocks = jsonRows(widget.plan['blocks']).map(Json.of).toList();
  bool _saving = false;
  bool _confirmed = false;
  String? _error;

  Json? get _taskData =>
      widget.task?.taskData ?? widget.plan['task_data'] as Json?;

  Future<void> _confirm() async {
    final api = ref.read(accountApiProvider);
    final data = _taskData;
    if (api == null || data == null) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await api.post('/api/schedule/plan/confirm', {
        'plan_id': widget.plan['plan_id'],
        'task_data': data,
        if (widget.task case final DdlItem task) 'task_id': int.parse(task.id),
        'blocks': _blocks,
      });
      if (!mounted) return;
      setState(() => _confirmed = true);
      await ref.read(scheduleBoardProvider.notifier).reload();
    } catch (error) {
      if (mounted) setState(() => _error = apiErrorMessage(error));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _edit(int index) async {
    final revised = await showDialog<Json>(
      context: context,
      builder: (context) => _SlotDialog(block: _blocks[index]),
    );
    if (revised != null && mounted) setState(() => _blocks[index] = revised);
  }

  @override
  Widget build(BuildContext context) {
    final title = _taskData?['title']?.toString();
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 8),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.sidebar,
        border: Border.all(color: AppColors.border),
        borderRadius: AppRadius.containerBorder,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(title ?? '学习排程', style: AppTextStyles.label),
          if (_blocks.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 10),
              child: Text('截止前没有可用学习时段。'),
            ),
          if (widget.plan['conflict_warning'] == true && _blocks.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text('尚缺 ${widget.plan['shortfall_minutes']} 分钟。'),
            ),
          for (final (index, row) in _blocks.indexed)
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(row['sub_title'].toString()),
              subtitle: Text(
                '${formatDeadline(parseCampusTime(row['start_time']))} – '
                '${formatDeadline(parseCampusTime(row['end_time']))}\n'
                '${row['suggested_location'] ?? ''}'
                '${row['plan_reason'] == null ? '' : '\n${row['plan_reason']}'}',
              ),
              trailing: _confirmed
                  ? null
                  : IconButton(
                      tooltip: '微调时段',
                      icon: const Icon(LucideIcons.pencil, size: 17),
                      onPressed: _saving ? null : () => _edit(index),
                    ),
            ),
          if (_blocks.isNotEmpty && _taskData != null)
            FilledButton(
              onPressed: _confirmed || _saving ? null : _confirm,
              child: Text(_confirmed
                  ? '已加入课表'
                  : _saving
                      ? '正在保存…'
                      : '采纳排程'),
            ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child:
                  Text(_error!, style: const TextStyle(color: AppColors.alert)),
            ),
        ],
      ),
    );
  }
}

class _SlotDialog extends StatefulWidget {
  const _SlotDialog({required this.block});

  final Json block;

  @override
  State<_SlotDialog> createState() => _SlotDialogState();
}

class _SlotDialogState extends State<_SlotDialog> {
  late final _start = TextEditingController(text: _display('start_time'));
  late final _end = TextEditingController(text: _display('end_time'));
  late final _location = TextEditingController(
      text: widget.block['suggested_location']?.toString() ?? '');
  String? _error;

  String _display(String key) =>
      campusTimestamp(parseCampusTime(widget.block[key]))
          .replaceFirst('T', ' ')
          .substring(0, 16);

  @override
  void dispose() {
    _start.dispose();
    _end.dispose();
    _location.dispose();
    super.dispose();
  }

  DateTime? _parse(String text) {
    final value = text.trim();
    if (!RegExp(r'^\d{4}-\d{2}-\d{2} \d{2}:\d{2}$').hasMatch(value)) {
      return null;
    }
    final parsed = DateTime.tryParse(value);
    if (parsed == null ||
        parsed.toIso8601String().replaceFirst('T', ' ').substring(0, 16) !=
            value) return null;
    return parsed;
  }

  void _save() {
    final start = _parse(_start.text);
    final end = _parse(_end.text);
    if (start == null || end == null || !end.isAfter(start)) {
      setState(() => _error = '请按 YYYY-MM-DD HH:MM 填写起止时间。');
      return;
    }
    Navigator.of(context).pop({
      ...widget.block,
      'start_time': campusTimestamp(start),
      'end_time': campusTimestamp(end),
      'suggested_location': _location.text.trim(),
    });
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('微调时段'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
                controller: _start,
                decoration: const InputDecoration(labelText: '开始时间（东八区）')),
            TextField(
                controller: _end,
                decoration: const InputDecoration(labelText: '结束时间（东八区）')),
            TextField(
                controller: _location,
                decoration: const InputDecoration(labelText: '学习地点')),
            if (_error != null)
              Text(_error!, style: const TextStyle(color: AppColors.alert)),
          ],
        ),
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('取消')),
        FilledButton(onPressed: _save, child: const Text('确认时段')),
      ],
    );
  }
}
