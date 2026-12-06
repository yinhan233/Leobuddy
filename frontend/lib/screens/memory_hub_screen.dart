import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons/lucide_icons.dart';

import '../core/api_client.dart';
import '../core/auth_state.dart';
import '../core/memory_state.dart';
import '../core/theme/app_colors.dart';
import '../core/theme/app_theme.dart';

class MemoryHubScreen extends ConsumerStatefulWidget {
  const MemoryHubScreen({required this.wideLayout, super.key});

  final bool wideLayout;

  @override
  ConsumerState<MemoryHubScreen> createState() => _MemoryHubScreenState();
}

class _MemoryHubScreenState extends ConsumerState<MemoryHubScreen> {
  final _searchController = TextEditingController();
  final _editController = TextEditingController();
  MemoryCategory? _selectedCategory;
  String _query = '';
  String? _editingId;
  String? _editError;
  DateTime? _editExpiry;
  bool _expiryChanged = false;
  bool _savingEdit = false;

  @override
  void dispose() {
    _searchController.dispose();
    _editController.dispose();
    super.dispose();
  }

  bool _matchesQuery(PersonalMemory memory) {
    if (_query.trim().isEmpty) {
      return true;
    }
    final query = _query.trim().toLowerCase();
    return '${memory.title} ${memory.detail} ${memory.category.label} '
            '${memory.source.label}'
        .toLowerCase()
        .contains(query);
  }

  int _countFor(MemoryCategory? category, List<PersonalMemory> memories) {
    return memories.where((memory) {
      return (category == null || memory.category == category) &&
          _matchesQuery(memory);
    }).length;
  }

  Future<void> _openAddDialog() async {
    final id = await showDialog<String>(
      context: context,
      builder: (context) => const _MemoryAddDialog(),
    );
    if (id != null && mounted) {
      setState(() {
        _selectedCategory = null;
        _query = '';
        _searchController.clear();
        _editingId = null;
        _editError = null;
      });
    }
  }

  void _beginEdit(PersonalMemory memory) {
    setState(() {
      _editingId = memory.id;
      _editError = null;
      _editExpiry = memory.expiresAt;
      _expiryChanged = false;
      _editController.value = TextEditingValue(
        text: memory.detail,
        selection: TextSelection.collapsed(offset: memory.detail.length),
      );
    });
  }

  void _cancelEdit() {
    setState(() {
      _editingId = null;
      _editError = null;
      _editExpiry = null;
      _expiryChanged = false;
      _editController.clear();
    });
  }

  Future<void> _saveEdit() async {
    final id = _editingId;
    if (id == null || _savingEdit) {
      return;
    }
    if (_editController.text.trim().isEmpty) {
      setState(() => _editError = '记忆内容不能为空');
      return;
    }
    setState(() => _savingEdit = true);
    try {
      await ref.read(memoryStoreProvider.notifier).updateMemory(
            id,
            _editController.text,
            expiresAt: _editExpiry,
            changeExpiry: _expiryChanged,
          );
      if (mounted && _editingId == id) _cancelEdit();
    } catch (error) {
      if (mounted) setState(() => _editError = apiErrorMessage(error));
    } finally {
      if (mounted) setState(() => _savingEdit = false);
    }
  }

  Future<void> _forget(String id) async {
    final notifier = ref.read(memoryStoreProvider.notifier);
    try {
      await notifier.forgetMemory(id);
      if (mounted && _editingId == id) _cancelEdit();
    } catch (error) {
      if (mounted) notifier.showError(error);
    }
  }

  Future<void> _confirmClearAll() async {
    final total = ref.read(memoriesProvider).length;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) {
        return AlertDialog(
          key: const Key('clear-memories-dialog'),
          backgroundColor: AppColors.canvas,
          surfaceTintColor: AppColors.canvas,
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: AppRadius.containerBorder,
            side: const BorderSide(color: AppColors.border),
          ),
          title: const Text('确认清空全部记忆', style: AppTextStyles.title),
          content: Text(
            '将永久遗忘全部 $total 条个人记忆。此操作作用于全部记忆，'
            '不受当前筛选或搜索影响，且无法撤销。',
            style: AppTextStyles.body,
          ),
          actions: [
            TextButton(
              key: const Key('cancel-clear-memories'),
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('取消'),
            ),
            FilledButton(
              key: const Key('confirm-clear-memories'),
              onPressed: () => Navigator.of(context).pop(true),
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.alert,
                foregroundColor: AppColors.canvas,
              ),
              child: const Text('确认清空'),
            ),
          ],
        );
      },
    );
    if (confirmed == true && mounted) {
      final notifier = ref.read(memoryStoreProvider.notifier);
      try {
        await notifier.clearMemories();
        if (mounted) _cancelEdit();
      } catch (error) {
        if (mounted) notifier.showError(error);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final store = ref.watch(memoryStoreProvider);
    final online = ref.watch(accountApiProvider) != null;
    final memories = store.memories;
    final visible = memories.where((memory) {
      return (_selectedCategory == null ||
              memory.category == _selectedCategory) &&
          _matchesQuery(memory);
    }).toList();

    return Material(
      key: const Key('memory-hub-screen'),
      color: AppColors.canvas,
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1040),
            child: SizedBox(
              width: double.infinity,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _MemoryHeader(
                    wide: widget.wideLayout,
                    onClear: _confirmClearAll,
                    onAdd: _openAddDialog,
                  ),
                  if (online)
                    Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton.icon(
                        onPressed: store.loading
                            ? null
                            : ref.read(memoryStoreProvider.notifier).refresh,
                        icon: const Icon(LucideIcons.refreshCw, size: 16),
                        label: const Text('刷新记忆'),
                      ),
                    ),
                  const SizedBox(height: AppSpacing.lg),
                  _MemoryFilterBar(
                    wide: widget.wideLayout,
                    selectedCategory: _selectedCategory,
                    query: _query,
                    searchController: _searchController,
                    countFor: (category) => _countFor(category, memories),
                    onCategory: (category) {
                      setState(() => _selectedCategory = category);
                    },
                    onQuery: (query) => setState(() => _query = query),
                  ),
                  if (store.notice != null) ...[
                    const SizedBox(height: AppSpacing.md),
                    _MemoryNotice(
                      message: store.notice!,
                      onClose: () {
                        ref.read(memoryStoreProvider.notifier).clearNotice();
                      },
                    ),
                  ],
                  const SizedBox(height: AppSpacing.lg),
                  if (store.loading)
                    const LinearProgressIndicator()
                  else if (visible.isEmpty)
                    _MemoryEmptyState(onAdd: _openAddDialog)
                  else
                    LayoutBuilder(
                      builder: (context, constraints) {
                        final columns = widget.wideLayout ? 2 : 1;
                        final cardWidth = columns == 2
                            ? (constraints.maxWidth - AppSpacing.md) / 2
                            : constraints.maxWidth;
                        return Wrap(
                          spacing: AppSpacing.md,
                          runSpacing: AppSpacing.md,
                          children: [
                            for (final memory in visible)
                              SizedBox(
                                width: cardWidth,
                                child: _MemoryCard(
                                  key: ValueKey('memory-card-${memory.id}'),
                                  memory: memory,
                                  editing: _editingId == memory.id,
                                  editController: _editController,
                                  editError: _editError,
                                  editExpiry: _editExpiry,
                                  onExpiryChanged: (expiry) => setState(() {
                                    _editExpiry = expiry;
                                    _expiryChanged = expiry != memory.expiresAt;
                                  }),
                                  onEdit: () => _beginEdit(memory),
                                  onForget: () => _forget(memory.id),
                                  onCancelEdit: _cancelEdit,
                                  onSaveEdit: _savingEdit ? null : _saveEdit,
                                ),
                              ),
                          ],
                        );
                      },
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _MemoryHeader extends StatelessWidget {
  const _MemoryHeader({
    required this.wide,
    required this.onClear,
    required this.onAdd,
  });

  final bool wide;
  final VoidCallback onClear;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    final title = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('个人长期记忆', style: AppTextStyles.title),
        const SizedBox(height: AppSpacing.xs),
        Text(
          'LeoBuddy 在对话与排程时自动参考以下个人背景，你可随时修正或彻底遗忘',
          style: AppTextStyles.body.copyWith(
            fontSize: 13,
            color: AppColors.textMuted,
          ),
        ),
      ],
    );
    final clear = OutlinedButton(
      key: const Key('clear-memories-button'),
      onPressed: onClear,
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(48, 40),
        foregroundColor: AppColors.alert,
        backgroundColor: AppColors.canvas,
        side: const BorderSide(color: AppColors.alert),
        textStyle: AppTextStyles.caption,
      ),
      child: const Text('清空全部'),
    );
    final add = FilledButton(
      key: const Key('add-memory-button'),
      onPressed: onAdd,
      style: Theme.of(context).filledButtonTheme.style!.copyWith(
            minimumSize: const WidgetStatePropertyAll(Size(48, 40)),
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          ),
      child: const Text('新增记忆'),
    );
    if (wide) {
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(child: title),
          const SizedBox(width: AppSpacing.md),
          clear,
          const SizedBox(width: AppSpacing.sm),
          add,
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        title,
        const SizedBox(height: AppSpacing.md),
        Row(
          children: [
            Expanded(child: clear),
            const SizedBox(width: AppSpacing.sm),
            Expanded(child: add),
          ],
        ),
      ],
    );
  }
}

class _MemoryFilterBar extends StatelessWidget {
  const _MemoryFilterBar({
    required this.wide,
    required this.selectedCategory,
    required this.query,
    required this.searchController,
    required this.countFor,
    required this.onCategory,
    required this.onQuery,
  });

  final bool wide;
  final MemoryCategory? selectedCategory;
  final String query;
  final TextEditingController searchController;
  final int Function(MemoryCategory? category) countFor;
  final ValueChanged<MemoryCategory?> onCategory;
  final ValueChanged<String> onQuery;

  @override
  Widget build(BuildContext context) {
    final filters = Wrap(
      spacing: AppSpacing.xs,
      runSpacing: AppSpacing.xs,
      children: [
        _MemoryFilterChip(
          label: '全部 (${countFor(null)})',
          selected: selectedCategory == null,
          onTap: () => onCategory(null),
        ),
        for (final category in MemoryCategory.values)
          _MemoryFilterChip(
            label: '${category.label} (${countFor(category)})',
            selected: selectedCategory == category,
            onTap: () => onCategory(category),
          ),
      ],
    );
    final search = SizedBox(
      width: wide ? 260 : double.infinity,
      height: 48,
      child: TextField(
        key: const Key('memory-search-field'),
        controller: searchController,
        onChanged: onQuery,
        style: AppTextStyles.body,
        decoration: InputDecoration(
          isDense: true,
          hintText: '搜索记忆',
          hintStyle: AppTextStyles.body.copyWith(color: AppColors.textMuted),
          prefixIcon: const Icon(
            LucideIcons.search,
            size: 18,
            color: AppColors.textMuted,
          ),
          suffixIcon: query.isEmpty
              ? null
              : IconButton(
                  key: const Key('clear-memory-search'),
                  onPressed: () {
                    searchController.clear();
                    onQuery('');
                  },
                  tooltip: '清除搜索',
                  icon: const Icon(LucideIcons.x, size: 16),
                ),
          contentPadding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.sm,
            vertical: AppSpacing.sm,
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: AppRadius.controlBorder,
            borderSide: const BorderSide(color: AppColors.border),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: AppRadius.controlBorder,
            borderSide: const BorderSide(color: AppColors.brand),
          ),
        ),
      ),
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        if (wide && constraints.maxWidth >= 640) {
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: filters),
              const SizedBox(width: AppSpacing.md),
              search,
            ],
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            filters,
            const SizedBox(height: AppSpacing.md),
            search,
          ],
        );
      },
    );
  }
}

class _MemoryFilterChip extends StatelessWidget {
  const _MemoryFilterChip({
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
        borderRadius: AppRadius.controlBorder,
        child: Container(
          height: 40,
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
          decoration: BoxDecoration(
            color: selected ? AppColors.subtle : AppColors.canvas,
            border: Border.all(
              color: selected ? AppColors.brand : AppColors.border,
            ),
            borderRadius: AppRadius.controlBorder,
          ),
          alignment: Alignment.center,
          child: Text(
            label,
            style: AppTextStyles.caption.copyWith(
              color: selected ? AppColors.brand : AppColors.textSecondary,
            ),
          ),
        ),
      ),
    );
  }
}

class _MemoryNotice extends StatelessWidget {
  const _MemoryNotice({required this.message, required this.onClose});

  final String message;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.only(left: AppSpacing.sm),
      decoration: BoxDecoration(
        color: AppColors.subtle,
        borderRadius: AppRadius.controlBorder,
      ),
      child: Row(
        children: [
          Expanded(
            child: Semantics(
              liveRegion: true,
              child: Text(message, style: AppTextStyles.body),
            ),
          ),
          IconButton(
            onPressed: onClose,
            tooltip: '关闭提示',
            icon: const Icon(LucideIcons.x, size: 16),
          ),
        ],
      ),
    );
  }
}

class _MemoryCard extends StatelessWidget {
  const _MemoryCard({
    required this.memory,
    required this.editing,
    required this.editController,
    required this.editError,
    required this.editExpiry,
    required this.onExpiryChanged,
    required this.onEdit,
    required this.onForget,
    required this.onCancelEdit,
    required this.onSaveEdit,
    super.key,
  });

  final PersonalMemory memory;
  final bool editing;
  final TextEditingController editController;
  final String? editError;
  final DateTime? editExpiry;
  final ValueChanged<DateTime?> onExpiryChanged;
  final VoidCallback onEdit;
  final VoidCallback onForget;
  final VoidCallback onCancelEdit;
  final VoidCallback? onSaveEdit;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: AppColors.canvas,
        border: Border.all(color: AppColors.border),
        borderRadius: AppRadius.containerBorder,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: AppSpacing.xs,
            runSpacing: AppSpacing.xs,
            children: [
              _MemoryTag(label: memory.category.label),
              _MemoryTag(
                label: memory.source.label,
                explicit: memory.source == MemorySource.explicit,
              ),
              if (memory.isExpired) const _MemoryTag(label: '已过期'),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          if (editing) ...[
            TextField(
              key: Key('memory-edit-field-${memory.id}'),
              controller: editController,
              minLines: 4,
              maxLines: 6,
              style: AppTextStyles.body,
              decoration: InputDecoration(
                hintText: '输入记忆正文',
                contentPadding: const EdgeInsets.all(AppSpacing.sm),
                enabledBorder: OutlineInputBorder(
                  borderRadius: AppRadius.controlBorder,
                  borderSide: const BorderSide(color: AppColors.border),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: AppRadius.controlBorder,
                  borderSide: const BorderSide(color: AppColors.brand),
                ),
              ),
            ),
            _MemoryExpiryField(value: editExpiry, onChanged: onExpiryChanged),
            if (editError != null)
              Padding(
                padding: const EdgeInsets.only(top: AppSpacing.xxs),
                child: Text(
                  editError!,
                  style: AppTextStyles.caption.copyWith(
                    color: AppColors.textSecondary,
                  ),
                ),
              ),
            const SizedBox(height: AppSpacing.sm),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton(
                  key: Key('cancel-memory-edit-${memory.id}'),
                  onPressed: onCancelEdit,
                  child: const Text('取消'),
                ),
                const SizedBox(width: AppSpacing.xs),
                FilledButton(
                  key: Key('save-memory-edit-${memory.id}'),
                  onPressed: onSaveEdit,
                  child: const Text('保存记忆'),
                ),
              ],
            ),
          ] else ...[
            Text(memory.detail, style: AppTextStyles.body),
            if (memory.expiresAt case final expiry?)
              Text('到期 ${memoryExpiryLabel(expiry)}（北京时间）',
                  style: AppTextStyles.caption),
            const SizedBox(height: AppSpacing.md),
            Row(
              children: [
                Expanded(
                  child: Text(
                    '更新于 ${memory.updatedAt}',
                    style: AppTextStyles.caption.copyWith(
                      color: AppColors.textMuted,
                    ),
                  ),
                ),
                IconButton(
                  key: Key('edit-memory-${memory.id}'),
                  onPressed: onEdit,
                  tooltip: '编辑记忆',
                  icon: const Icon(LucideIcons.pencil, size: 18),
                ),
                IconButton(
                  key: Key('forget-memory-${memory.id}'),
                  onPressed: onForget,
                  tooltip: '遗忘记忆',
                  icon: const Icon(LucideIcons.trash2, size: 18),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _MemoryExpiryField extends StatelessWidget {
  const _MemoryExpiryField({required this.value, required this.onChanged});

  final DateTime? value;
  final ValueChanged<DateTime?> onChanged;

  Future<void> _pickExpiry(BuildContext context) async {
    final now = beijingWallTime(DateTime.now());
    final today = DateTime(now.year, now.month, now.day);
    final lastDate = DateTime(now.year + 10, now.month, now.day);
    final expiry = value;
    final initial = expiry != null && expiry.isAfter(DateTime.now())
        ? beijingWallTime(expiry)
        : now;
    final initialDay = DateTime(initial.year, initial.month, initial.day);
    final day = await showDatePicker(
      context: context,
      firstDate: today,
      lastDate: lastDate,
      initialDate: initialDay.isAfter(lastDate) ? lastDate : initialDay,
      helpText: '选择到期日期（北京时间）',
      cancelText: '取消',
      confirmText: '下一步',
    );
    if (day == null || !context.mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: expiry == null
          ? const TimeOfDay(hour: 23, minute: 59)
          : TimeOfDay.fromDateTime(initial),
      helpText: '选择到期时间（北京时间）',
      cancelText: '取消',
      confirmText: '确认',
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: true),
        child: child!,
      ),
    );
    if (time == null || !context.mounted) return;
    onChanged(DateTime.utc(day.year, day.month, day.day, time.hour, time.minute)
        .subtract(const Duration(hours: 8)));
  }

  @override
  Widget build(BuildContext context) => Wrap(
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          TextButton.icon(
            onPressed: () => _pickExpiry(context),
            icon: const Icon(LucideIcons.calendar, size: 16),
            label: Text(
                value == null ? '设置有效期' : '到期 ${memoryExpiryLabel(value!)}'),
          ),
          if (value != null)
            TextButton(
              onPressed: () => onChanged(null),
              child: const Text('改为长期有效'),
            ),
        ],
      );
}

class _MemoryTag extends StatelessWidget {
  const _MemoryTag({required this.label, this.explicit = false});

  final String label;
  final bool explicit;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.xs,
        vertical: AppSpacing.xxs,
      ),
      decoration: BoxDecoration(
        color: explicit ? AppColors.brandSubtle : AppColors.subtle,
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(
        label,
        style: AppTextStyles.caption.copyWith(
          color: explicit ? AppColors.brand : AppColors.textSecondary,
        ),
      ),
    );
  }
}

class _MemoryEmptyState extends StatelessWidget {
  const _MemoryEmptyState({required this.onAdd});

  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    return Center(
      key: const Key('memory-empty-state'),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: AppSpacing.xl),
        child: Column(
          children: [
            const Icon(
              LucideIcons.brain,
              size: 32,
              color: AppColors.textMuted,
            ),
            const SizedBox(height: AppSpacing.md),
            const Text(
              '暂无个人记忆，在对话中提及你的专业或作息习惯即可自动沉淀',
              textAlign: TextAlign.center,
              style: AppTextStyles.body,
            ),
            const SizedBox(height: AppSpacing.md),
            OutlinedButton(
              key: const Key('empty-add-memory-button'),
              onPressed: onAdd,
              child: const Text('手动添加第一条'),
            ),
          ],
        ),
      ),
    );
  }
}

class _MemoryAddDialog extends ConsumerStatefulWidget {
  const _MemoryAddDialog();

  @override
  ConsumerState<_MemoryAddDialog> createState() => _MemoryAddDialogState();
}

class _MemoryAddDialogState extends ConsumerState<_MemoryAddDialog> {
  final _detailController = TextEditingController();
  MemoryCategory _category = MemoryCategory.profile;
  DateTime? _expiry;
  String? _error;
  bool _saving = false;

  @override
  void dispose() {
    _detailController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_detailController.text.trim().isEmpty) {
      setState(() => _error = '记忆内容不能为空');
      return;
    }
    setState(() => _saving = true);
    try {
      final id = await ref.read(memoryStoreProvider.notifier).addMemory(
            category: _category,
            detail: _detailController.text,
            expiresAt: _expiry,
          );
      if (mounted) Navigator.of(context).pop(id);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = apiErrorMessage(error);
        _saving = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      key: const Key('add-memory-dialog'),
      backgroundColor: AppColors.canvas,
      surfaceTintColor: AppColors.canvas,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: AppRadius.containerBorder,
        side: const BorderSide(color: AppColors.border),
      ),
      title: const Text('新增记忆', style: AppTextStyles.title),
      content: SizedBox(
        width: 400,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<MemoryCategory>(
                key: const Key('new-memory-category'),
                isExpanded: true,
                value: _category,
                decoration: const InputDecoration(labelText: '记忆类别'),
                items: [
                  for (final category in MemoryCategory.values)
                    DropdownMenuItem(
                      value: category,
                      child: Text(category.label),
                    ),
                ],
                onChanged: (value) {
                  if (value != null) {
                    setState(() => _category = value);
                  }
                },
              ),
              const SizedBox(height: AppSpacing.md),
              TextField(
                key: const Key('new-memory-detail'),
                controller: _detailController,
                minLines: 4,
                maxLines: 6,
                decoration: const InputDecoration(
                  labelText: '记忆内容',
                  hintText: '记录你的专业、习惯或近期目标',
                  alignLabelWithHint: true,
                ),
              ),
              _MemoryExpiryField(
                value: _expiry,
                onChanged: (expiry) => setState(() => _expiry = expiry),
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
          key: const Key('save-new-memory'),
          onPressed: _saving ? null : _save,
          child: const Text('保存记忆'),
        ),
      ],
    );
  }
}
