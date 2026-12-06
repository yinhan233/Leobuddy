import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons/lucide_icons.dart';

import '../core/api_client.dart';
import '../core/auth_state.dart';
import '../core/demo_model_state.dart';
import '../core/shell_tab.dart';
import '../core/theme/app_colors.dart';
import '../core/theme/app_theme.dart';
import 'memory_hub_screen.dart';

final _profileProvider = FutureProvider.autoDispose<Json>((ref) async {
  final api = ref.watch(accountApiProvider);
  if (api != null) return api.get('/api/auth/me');
  return ref.watch(authSessionProvider)?.profile ?? {};
});

class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({required this.wideLayout, super.key});

  final bool wideLayout;

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  bool _leaving = false;

  Future<void> _exit() async {
    final api = ref.read(accountApiProvider);
    final auth = ref.read(authSessionProvider.notifier);
    setState(() => _leaving = true);
    try {
      if (api != null) {
        await api.post('/api/auth/logout').timeout(const Duration(seconds: 3));
      }
    } catch (_) {
      // The local session must still end if the connection drops.
    } finally {
      auth.state = null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDemo = ref.watch(authSessionProvider)?.isDemo ?? true;
    final selected = ref.watch(settingsSectionProvider) ??
        (widget.wideLayout ? SettingsSection.account : null);
    final menu = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Padding(
          padding: EdgeInsets.fromLTRB(20, 20, 20, 12),
          child: Text('设置', style: AppTextStyles.title),
        ),
        for (final item in SettingsSection.values)
          ListTile(
            key: ValueKey('settings-${item.name}'),
            leading: Icon(item.icon, size: 18),
            title: Text(item.label),
            trailing: widget.wideLayout
                ? null
                : const Icon(LucideIcons.chevronRight, size: 16),
            selected: selected == item,
            selectedTileColor: AppColors.brandSubtle,
            onTap: () =>
                ref.read(settingsSectionProvider.notifier).state = item,
          ),
        const Divider(height: 24),
        ListTile(
          key: const Key('exit-session-button'),
          leading: const Icon(LucideIcons.logOut, size: 18),
          textColor: AppColors.alert,
          iconColor: AppColors.alert,
          title: Text(isDemo ? '退出演示' : '退出登录'),
          enabled: !_leaving,
          onTap: _exit,
        ),
      ],
    );
    final detail = switch (selected) {
      SettingsSection.account => _AccountPanel(isDemo: isDemo),
      SettingsSection.model => const _ModelPanel(),
      SettingsSection.memory => MemoryHubScreen(wideLayout: widget.wideLayout),
      null => const SizedBox.shrink(),
    };
    if (widget.wideLayout) {
      return Row(
        key: const Key('settings-screen'),
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 192,
            decoration: const BoxDecoration(
              color: AppColors.sidebar,
              border: Border(right: BorderSide(color: AppColors.border)),
            ),
            child: ListView(children: [menu]),
          ),
          Expanded(child: detail),
        ],
      );
    }
    if (selected == null) {
      return ListView(key: const Key('settings-screen'), children: [menu]);
    }
    return Column(
      key: const Key('settings-screen'),
      children: [
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: () =>
                ref.read(settingsSectionProvider.notifier).state = null,
            icon: const Icon(LucideIcons.chevronLeft, size: 16),
            label: const Text('设置'),
          ),
        ),
        Expanded(child: detail),
      ],
    );
  }
}

class _AccountPanel extends ConsumerWidget {
  const _AccountPanel({required this.isDemo});

  final bool isDemo;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profile = ref.watch(_profileProvider);
    return _SettingsPanel(
      title: '账号信息',
      children: [
        if (isDemo)
          const ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Icon(LucideIcons.flaskConical, color: AppColors.brand),
            title: Text('狮山探索者'),
            subtitle: Text('演示模式 · 使用预置课表、对话和记忆'),
          )
        else
          profile.when(
            loading: () => const LinearProgressIndicator(),
            error: (error, _) => Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(apiErrorMessage(error)),
                TextButton(
                  onPressed: () => ref.invalidate(_profileProvider),
                  child: const Text('刷新账号信息'),
                ),
              ],
            ),
            data: (user) => Column(
              children: [
                for (final (label, value) in [
                  ('姓名', user['username']),
                  ('学号', user['student_no']),
                  ('学院', user['college']),
                  ('专业或年级', user['major_grade']),
                  ('个人记忆', user['memory_count']),
                  ('私有文档', user['document_count']),
                ])
                  if (value != null && value.toString().isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          SizedBox(
                            width: 112,
                            child: Text(label, style: AppTextStyles.label),
                          ),
                          Expanded(child: SelectableText(value.toString())),
                        ],
                      ),
                    ),
              ],
            ),
          ),
      ],
    );
  }
}

class _ModelPanel extends ConsumerStatefulWidget {
  const _ModelPanel();

  @override
  ConsumerState<_ModelPanel> createState() => _ModelPanelState();
}

class _ModelPanelState extends ConsumerState<_ModelPanel> {
  final _provider = TextEditingController(text: 'deepseek');
  final _base = TextEditingController(text: deepSeekBaseUrl);
  final _model = TextEditingController(text: deepSeekDefaultModel);
  final _vision = TextEditingController();
  final _key = TextEditingController();
  Json? _config;
  bool _enabled = true;
  bool _busy = false;
  String? _feedback;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    final api = ref.read(accountApiProvider);
    if (api != null) {
      _run(() => _load(api));
    } else {
      _model.text = ref.read(demoModelProvider)?.model ?? deepSeekDefaultModel;
    }
  }

  @override
  void dispose() {
    for (final controller in [_provider, _base, _model, _vision, _key]) {
      controller.dispose();
    }
    super.dispose();
  }

  Future<void> _load(ApiClient api) async {
    final config = await api.get('/api/settings/llm');
    if (!mounted) return;
    _config = config;
    _provider.text = config['provider_name']?.toString() ?? '';
    _base.text = config['base_url']?.toString() ?? '';
    _model.text = config['model_name']?.toString() ?? '';
    _vision.text = config['vlm_model']?.toString() ?? '';
    _enabled =
        config['configured_by_user'] != true || config['is_active'] == true;
    _key.clear();
  }

  Future<void> _run(Future<void> Function() action) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _feedback = null;
      _failed = false;
    });
    try {
      await action();
    } catch (error) {
      if (mounted) {
        _failed = true;
        _feedback = apiErrorMessage(error);
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Json _draft() {
    final base = Uri.tryParse(_base.text.trim());
    if (base == null ||
        !const ['http', 'https'].contains(base.scheme) ||
        base.host.isEmpty ||
        base.userInfo.isNotEmpty ||
        base.hasQuery ||
        base.hasFragment ||
        _model.text.trim().isEmpty) {
      throw const ApiException('请核对 API 地址和模型名称。');
    }
    if (_key.text.trim().isNotEmpty &&
        (_key.text.trim().length < 6 || _key.text.trim().length > 256)) {
      throw const ApiException('请填入有效的 API Key。');
    }
    return {
      'base_url': _base.text.trim(),
      'model_name': _model.text.trim(),
      if (_key.text.trim().isNotEmpty) 'api_key': _key.text.trim(),
    };
  }

  Future<void> _save(ApiClient? api) async {
    if (api == null) {
      final current = ref.read(demoModelProvider);
      final key =
          _key.text.trim().isEmpty ? current?.apiKey ?? '' : _key.text.trim();
      if (key.length < 6 || key.length > 256) {
        throw const ApiException('请输入有效的 DeepSeek API Key。');
      }
      ref.read(demoModelProvider.notifier).state =
          DemoModelConfig(apiKey: key, model: _model.text);
      _key.clear();
    } else {
      await api.request('PUT', '/api/settings/llm', data: {
        ..._draft(),
        'provider_name': _provider.text.trim(),
        'vlm_model': _vision.text.trim().isEmpty ? null : _vision.text.trim(),
        'is_active': _enabled,
      });
      await _load(api);
    }
    if (mounted) _feedback = '模型配置已保存。';
  }

  Future<void> _test(ApiClient? api) async {
    final draft = _draft();
    if (api == null) {
      final current = ref.read(demoModelProvider);
      if (draft['api_key'] == null && current != null) {
        draft['api_key'] = current.apiKey;
      }
    } else if (_config?['configured_by_user'] != true &&
        draft['base_url'] == _config?['base_url'] &&
        draft['api_key'] == null) {
      draft.remove('base_url');
    }
    final ApiClient client = api ?? ref.read(guestApiProvider);
    final result = await client.post('/api/settings/llm/test', draft);
    if (!mounted) return;
    _failed = result['ok'] != true;
    _feedback = _failed
        ? result['message']?.toString() ?? '连接失败。'
        : '连接成功，用时 ${result['latency_ms']} 毫秒。';
  }

  Future<void> _restoreDefaults(ApiClient? api) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('恢复默认模型？'),
        content: Text(api == null
            ? '将清除本次演示保存的 API Key，并把模型恢复为 DeepSeek Flash。'
            : '将删除自定义模型配置和已保存的 API Key，改用系统默认配置。'),
        actions: [
          TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('取消')),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('删除配置并恢复默认'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    await _run(() async {
      if (api == null) {
        ref.read(demoModelProvider.notifier).state = null;
        _model.text = deepSeekDefaultModel;
        _key.clear();
      } else {
        await api.request('DELETE', '/api/settings/llm');
        await _load(api);
      }
      if (mounted) _feedback = '已恢复默认配置。';
    });
  }

  Widget _field(String label, TextEditingController controller,
      {bool secret = false, String? hint}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: TextField(
        controller: controller,
        enabled: !_busy,
        obscureText: secret,
        autocorrect: false,
        enableSuggestions: false,
        decoration: InputDecoration(labelText: label, hintText: hint),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final api = ref.watch(accountApiProvider);
    final demo = api == null;
    final demoConfig = ref.watch(demoModelProvider);
    final configured =
        demo ? demoConfig != null : _config?['configured_by_user'] == true;
    final provider = (_config?['provider_name'] ?? 'deepseek').toString();
    final service =
        provider.toLowerCase() == 'deepseek' ? 'DeepSeek' : provider;
    final model = demo
        ? demoConfig?.model ?? deepSeekDefaultModel
        : _config?['model_name']?.toString() ?? deepSeekDefaultModel;
    final status = demo
        ? (configured ? '已为本次演示配置' : '填入 API Key 后即可在线对话')
        : switch (_config?['effective_source']) {
            'user_byok' => '已启用自定义配置',
            'system_default' => '使用系统配置',
            _ => '填入 API Key 后即可在线对话',
          };
    return _SettingsPanel(
      title: '模型配置',
      children: [
        if (!demo && _config == null) ...[
          if (!_busy)
            TextButton(
              onPressed: () => _run(() => _load(api)),
              child: const Text('重新加载'),
            ),
        ] else ...[
          Text('$service · $model', style: AppTextStyles.label),
          const SizedBox(height: 4),
          Text(status, style: AppTextStyles.caption),
          const SizedBox(height: 16),
          _field('API Key', _key,
              secret: true,
              hint: configured
                  ? (_config?['api_key_masked'] as String? ?? '已保存，留空沿用')
                  : null),
          if (demo)
            const Text('API Key 仅保留在本次演示内。', style: AppTextStyles.caption),
          const SizedBox(height: 12),
          Wrap(
            spacing: 10,
            runSpacing: 8,
            children: [
              FilledButton(
                onPressed: _busy ? null : () => _run(() => _save(api)),
                child: const Text('保存配置'),
              ),
              OutlinedButton(
                onPressed: _busy ? null : () => _run(() => _test(api)),
                child: const Text('测试连接'),
              ),
              if (configured)
                TextButton(
                  onPressed: _busy ? null : () => _restoreDefaults(api),
                  child: const Text('恢复默认'),
                ),
            ],
          ),
          const SizedBox(height: 12),
          ExpansionTile(
            tilePadding: EdgeInsets.zero,
            title: const Text('高级设置', style: AppTextStyles.label),
            expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (demo)
                DropdownButtonFormField<String>(
                  value: _model.text,
                  decoration: const InputDecoration(labelText: '模型'),
                  items: [
                    for (final model in deepSeekModels)
                      DropdownMenuItem(value: model, child: Text(model)),
                  ],
                  onChanged: _busy
                      ? null
                      : (value) => setState(() => _model.text = value!),
                )
              else ...[
                _field('服务商', _provider),
                _field('API 地址', _base),
                _field('对话模型', _model),
                _field('视觉模型（选填）', _vision),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  value: _enabled,
                  onChanged: _busy
                      ? null
                      : (value) => setState(() => _enabled = value),
                  title: const Text('启用自定义模型'),
                ),
              ],
            ],
          ),
        ],
        if (_busy) const LinearProgressIndicator(),
        if (_feedback != null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Semantics(
              liveRegion: true,
              child: Text(_feedback!,
                  style: TextStyle(
                      color: _failed ? AppColors.alert : AppColors.brand)),
            ),
          ),
      ],
    );
  }
}

class _SettingsPanel extends StatelessWidget {
  const _SettingsPanel({required this.title, required this.children});

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Align(
        alignment: Alignment.topLeft,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640),
          child: SizedBox(
            width: double.infinity,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: AppTextStyles.title),
                const SizedBox(height: 12),
                const Divider(),
                const SizedBox(height: 12),
                ...children,
              ],
            ),
          ),
        ),
      ),
    );
  }
}
