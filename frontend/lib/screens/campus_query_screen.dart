import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons/lucide_icons.dart';

import '../core/api_client.dart';
import '../core/auth_state.dart';
import '../core/shell_tab.dart';
import '../core/theme/app_colors.dart';
import '../core/theme/app_theme.dart';

enum _Query {
  grades('课程成绩', 'grades'),
  exams('考试安排', 'exams'),
  southlake('南湖跑', 'southlake-run'),
  fitness('体测成绩', 'health/test-scores'),
  pe('体育课成绩', 'health/pe-scores'),
  lake('健康云环湖跑', 'health/lake-run'),
  orders('体测预约', 'health/test-orders'),
  dorm('寝室电量', 'dorm-power'),
  network('校园网账户', 'network'),
  finance('财务概览', 'finance'),
  leave('请假记录', 'leave/applications'),
  library('图书馆检索', 'library/search', field: '关键词', param: 'keyword'),
  rooms('空闲教室', 'empty-rooms',
      field: '教学楼及楼层', param: 'site_name', input: '三教A1'),
  bus('校巴线路', 'bus/routes'),
  realtime('校巴实时位置', 'bus/realtime'),
  chargers('充电桩', 'chargers', field: '楼栋或区域（选填）', param: 'group_keyword'),
  payments('缴费入口', 'payments');

  const _Query(this.label, this.path,
      {this.field, this.param, this.input = ''});

  final String label;
  final String path;
  final String? field;
  final String? param;
  final String input;

  bool get isPublic => index >= library.index;
}

class CampusQueryScreen extends ConsumerStatefulWidget {
  const CampusQueryScreen({required this.wideLayout, super.key});

  final bool wideLayout;

  @override
  ConsumerState<CampusQueryScreen> createState() => _CampusQueryScreenState();
}

class _CampusQueryScreenState extends ConsumerState<CampusQueryScreen> {
  _Query? _selection;

  @override
  Widget build(BuildContext context) {
    final selected = _selection ?? (widget.wideLayout ? _Query.grades : null);
    final menu = ListView(
      padding: const EdgeInsets.fromLTRB(12, 18, 12, 18),
      children: [
        const Padding(
          padding: EdgeInsets.fromLTRB(8, 2, 8, 12),
          child: Text('校园查询', style: AppTextStyles.title),
        ),
        for (final (label, queries) in [
          ('教务', [_Query.grades, _Query.exams]),
          (
            '个人校园服务',
            [
              _Query.southlake,
              _Query.fitness,
              _Query.pe,
              _Query.lake,
              _Query.orders,
              _Query.dorm,
              _Query.network,
              _Query.finance,
              _Query.leave,
            ]
          ),
          ('公共校园服务', _Query.values.where((query) => query.isPublic)),
        ]) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 16, 8, 4),
            child: Text(label, style: AppTextStyles.caption),
          ),
          for (final query in queries)
            ListTile(
              dense: true,
              title: Text(query.label),
              selected: selected == query,
              selectedTileColor: AppColors.brandSubtle,
              trailing: widget.wideLayout
                  ? null
                  : const Icon(LucideIcons.chevronRight, size: 15),
              onTap: () => setState(() => _selection = query),
            ),
        ],
      ],
    );
    final detail = selected == null
        ? const SizedBox.shrink()
        : _QueryPanel(key: ValueKey(selected), query: selected);
    if (widget.wideLayout) {
      return Row(
        children: [
          Container(
            width: 202,
            decoration: const BoxDecoration(
              color: AppColors.sidebar,
              border: Border(right: BorderSide(color: AppColors.border)),
            ),
            child: menu,
          ),
          Expanded(child: detail),
        ],
      );
    }
    if (selected == null) return menu;
    return Column(
      children: [
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            icon: const Icon(LucideIcons.chevronLeft, size: 16),
            onPressed: () => setState(() => _selection = null),
            label: const Text('校园查询'),
          ),
        ),
        Expanded(child: detail),
      ],
    );
  }
}

class _QueryPanel extends ConsumerStatefulWidget {
  const _QueryPanel({required this.query, super.key});

  final _Query query;

  @override
  ConsumerState<_QueryPanel> createState() => _QueryPanelState();
}

class _QueryPanelState extends ConsumerState<_QueryPanel> {
  late final _input = TextEditingController(text: widget.query.input);
  final _building = TextEditingController();
  final _floor = TextEditingController();
  final _room = TextEditingController();
  bool _busy = false;
  String? _error;
  bool _expired = false;
  bool _appDisconnected = false;
  Json? _result;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final account = ref.read(accountApiProvider);
      if (widget.query == _Query.dorm && account != null) {
        _loadDorm(account);
      } else if (widget.query.field == null &&
          (account != null || widget.query.isPublic)) {
        _fetch();
      }
    });
  }

  @override
  void dispose() {
    for (final controller in [_input, _building, _floor, _room]) {
      controller.dispose();
    }
    super.dispose();
  }

  Future<void> _perform(Future<Json?> Function() work) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
      _expired = false;
      _appDisconnected = false;
      _result = null;
    });
    try {
      final result = await work();
      if (mounted) _result = result;
    } catch (error) {
      if (mounted) {
        _error = apiErrorMessage(error);
        _expired = error is ApiException &&
            error.status == 401 &&
            !widget.query.isPublic;
        _appDisconnected = error is ApiException &&
            error.status == 409 &&
            (widget.query == _Query.southlake || widget.query == _Query.dorm);
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _loadDorm(ApiClient api) => _perform(() async {
        final payload = await api.get('/api/hzau/subscriptions');
        if (!mounted) return null;
        for (final row in jsonRows(payload['subscriptions'])) {
          if (row['feature_key'] == 'dorm_power' && row['config'] is Json) {
            final config = row['config'] as Json;
            _building.text =
                (config['building'] ?? config['build_name'] ?? '').toString();
            _floor.text =
                (config['floor'] ?? config['floor_name'] ?? '').toString();
            _room.text =
                (config['room'] ?? config['room_name'] ?? '').toString();
            return api.get('/api/hzau/dorm-power');
          }
        }
        return null;
      });

  Future<void> _fetch() {
    final selected = widget.query;
    final api = selected.isPublic
        ? ref.read(guestApiProvider)
        : ref.read(accountApiProvider);
    if (api == null) return Future.value();
    return _perform(() async {
      if (selected == _Query.dorm) {
        if ([_building, _floor, _room]
            .any((field) => field.text.trim().isEmpty)) {
          throw const ApiException('请填写楼栋、楼层和房间号。');
        }
        await api.request('PUT', '/api/hzau/subscriptions/dorm_power', data: {
          'building': _building.text.trim(),
          'floor': _floor.text.trim(),
          'room': _room.text.trim(),
        });
      }
      final input = _input.text.trim();
      if (selected == _Query.library && input.isEmpty) {
        throw const ApiException('请输入书名、作者或关键词。');
      }
      final result = await api.get('/api/hzau/${selected.path}', query: {
        'allow_mock': 'false',
        if (selected.param != null && input.isNotEmpty) selected.param!: input,
      });
      if (result['source'].toString().toUpperCase().contains('MOCK')) {
        throw const ApiException('暂时无法获取实时结果，请稍后重试。');
      }
      return result;
    });
  }

  Future<void> _connectCampusApp(ApiClient api) async {
    final connected = await showDialog<bool>(
      context: context,
      builder: (context) => _CampusAppDialog(api: api),
    );
    if (connected == true && mounted) await _fetch();
  }

  @override
  Widget build(BuildContext context) {
    final selected = widget.query;
    final api = ref.watch(accountApiProvider);
    final result = _result;
    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Align(
        alignment: Alignment.topLeft,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 820),
          child: SizedBox(
            width: double.infinity,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(selected.label, style: AppTextStyles.title),
                const Divider(height: 28),
                if (api == null && !selected.isPublic)
                  const Text('登录校园账号后可查询本人的校园数据。')
                else ...[
                  if (selected.field != null)
                    TextField(
                      controller: _input,
                      enabled: !_busy,
                      decoration: InputDecoration(labelText: selected.field),
                      onSubmitted: (_) => _fetch(),
                    ),
                  if (selected == _Query.dorm)
                    for (final (label, controller) in [
                      ('楼栋（如 博01栋）', _building),
                      ('楼层（如 1楼）', _floor),
                      ('房间号', _room),
                    ])
                      Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: TextField(
                          controller: controller,
                          enabled: !_busy,
                          decoration: InputDecoration(labelText: label),
                        ),
                      ),
                  const SizedBox(height: 12),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: FilledButton.icon(
                      onPressed: _busy ? null : _fetch,
                      icon: const Icon(LucideIcons.search, size: 17),
                      label: Text(selected == _Query.dorm ? '绑定并查询' : '查询'),
                    ),
                  ),
                  if (_busy)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 16),
                      child: LinearProgressIndicator(),
                    ),
                  if (_error != null)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      child: Semantics(
                        liveRegion: true,
                        child: Text(_error!,
                            style: const TextStyle(color: AppColors.alert)),
                      ),
                    ),
                  if (_expired)
                    Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton(
                        onPressed: () => ref
                            .read(selectedShellTabProvider.notifier)
                            .state = ShellTab.settings,
                        child: const Text('前往账号设置'),
                      ),
                    ),
                  if (_appDisconnected && api != null)
                    Align(
                      alignment: Alignment.centerLeft,
                      child: OutlinedButton(
                        onPressed: () => _connectCampusApp(api),
                        child: const Text('连接狮山有你'),
                      ),
                    ),
                  if (result != null) ...[
                    const SizedBox(height: 20),
                    _QueryResult(query: selected, result: result),
                  ],
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _QueryResult extends StatelessWidget {
  const _QueryResult({required this.query, required this.result});

  final _Query query;
  final Json result;

  Widget _line(String title, Iterable<Object?> values, {String? trailing}) {
    final details = values
        .where((value) => value != null && value.toString().isNotEmpty)
        .join(' · ');
    return Column(
      children: [
        ListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(title),
          subtitle: details.isEmpty ? null : Text(details),
          trailing: trailing == null
              ? null
              : Text(trailing, style: AppTextStyles.label),
        ),
        const Divider(height: 1),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    if (query == _Query.grades) {
      final rows = jsonRows(result['grades']);
      if (rows.isEmpty) return const Text('暂无成绩记录。');
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('加权绩点 ${result['weighted_gpa']}　总学分 ${result['total_credits']}',
              style: AppTextStyles.label),
          const SizedBox(height: 8),
          for (final row in rows)
            _line(
                row['course_name'].toString(),
                [
                  row['academic_year'],
                  row['semester'],
                  '${row['credit']} 学分',
                  '绩点 ${row['gpa']}',
                ],
                trailing: row['score']?.toString()),
        ],
      );
    }
    if (query == _Query.exams) {
      final rows = jsonRows(result['exams']);
      if (rows.isEmpty) return const Text('暂无考试安排。');
      return Column(
        children: [
          for (final row in rows)
            _line(row['course_name'].toString(), [
              row['exam_time'],
              row['location'],
              if (row['seat_no'].toString().isNotEmpty) '座位 ${row['seat_no']}',
              row['exam_mode'],
            ]),
        ],
      );
    }
    if (query == _Query.rooms && result['matrix'] is List) {
      const periods = ['第 1–2 节', '第 3–4 节', '第 5–6 节', '第 7–8 节', '第 9–11 节'];
      final site = result['site_name']?.toString() ?? '';
      final floor = int.tryParse(RegExp(r'[1-5]$').stringMatch(site) ?? '');
      final matrix = result['matrix'] as List;
      if (floor == null ||
          matrix.any((row) =>
              row is! List ||
              row.length != periods.length ||
              row.any((status) => status is! int))) {
        return const Text('空教室数据格式有误，请核对楼层后重试。');
      }
      if (matrix.isEmpty) return const Text('该楼层暂无教室记录。');
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('$site　${result['date_str']}'),
          for (final (index, row) in matrix.cast<List>().indexed)
            _line('教室 ${floor * 100 + index + 1}', [
              for (final (column, label) in periods.indexed)
                if (row[column] == 0) '$label空闲',
              if (!row.contains(0)) '暂无空闲节次',
            ]),
        ],
      );
    }
    final data = result['summary'] ??
        result['data'] ??
        result.entries
            .where((entry) => entry.key != 'source')
            .map((entry) => {entry.key: entry.value})
            .toList();
    final lines = _resultLines(data).toList();
    return lines.isEmpty
        ? const Text('暂无查询记录。')
        : Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final line in lines)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 7),
                  child: SelectableText(line),
                ),
            ],
          );
  }
}

const _fieldLabels = {
  'routes': '线路',
  'online_vehicles': '在线车辆',
  'items': '记录',
  'entry_url': '入口地址',
  'title': '名称',
  'name': '名称',
  'plateNo': '车牌',
  'speed': '速度',
  'author': '作者',
  'publisher': '出版社',
  'entries': '缴费入口',
  'fee_type': '缴费类型',
  'balance': '余额',
  'package': '套餐',
  'status': '状态',
  'student_name': '姓名',
  'student_no': '学号',
  'class_name': '班级',
  'college': '学院',
  'power': '剩余电量',
  'remainPower': '剩余电量',
  'total': '合计',
  'count': '次数',
  'distance': '距离',
};

Iterable<String> _resultLines(Object? value) sync* {
  if (value is Map) {
    for (final entry in value.entries) {
      final key = entry.key.toString();
      final item = entry.value;
      if (const {'html_length', 'metric', 'title_code', 'url'}.contains(key) ||
          item == null ||
          item == '') continue;
      final label = _fieldLabels[key] ?? key;
      if (item is Map || item is List) {
        yield* _resultLines(item);
      } else {
        yield '$label　$item';
      }
    }
  } else if (value is List) {
    if (value.isNotEmpty &&
        value.every((item) => item is String || item is num)) {
      yield value.join('　');
    } else {
      for (final row in value) {
        yield* _resultLines(row);
      }
    }
  } else if (value != null && value.toString().isNotEmpty) {
    yield value.toString();
  }
}

class _CampusAppDialog extends StatefulWidget {
  const _CampusAppDialog({required this.api});

  final ApiClient api;

  @override
  State<_CampusAppDialog> createState() => _CampusAppDialogState();
}

class _CampusAppDialogState extends State<_CampusAppDialog> {
  final _input = TextEditingController();
  bool _mfa = false;
  bool _busy = false;
  String? _notice;

  @override
  void dispose() {
    _input.dispose();
    super.dispose();
  }

  Future<void> _send(String action, [Json? data]) async {
    if (_busy) return;
    if (action != 'send-code' && _input.text.trim().isEmpty) {
      setState(() => _notice = _mfa ? '请输入短信验证码。' : '请输入狮山有你密码。');
      return;
    }
    setState(() {
      _busy = true;
      _notice = null;
    });
    try {
      final response =
          await widget.api.post('/api/hzau/southlake-run/$action', data);
      if (!mounted) return;
      switch (response['status']) {
        case 'connected':
          Navigator.of(context).pop(true);
        case 'mfa_required':
          _input.clear();
          _mfa = true;
          _notice = '请发送短信后输入验证码。';
        case 'sent':
          _notice = '短信已发送。';
      }
    } catch (error) {
      if (mounted) _notice = apiErrorMessage(error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('连接狮山有你'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            controller: _input,
            enabled: !_busy,
            obscureText: !_mfa,
            decoration: InputDecoration(labelText: _mfa ? '短信验证码' : '应用登录密码'),
          ),
          if (_notice != null)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Text(_notice!),
            ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.of(context).pop(),
          child: const Text('取消'),
        ),
        if (_mfa)
          TextButton(
            onPressed: _busy ? null : () => _send('send-code'),
            child: const Text('发送短信'),
          ),
        FilledButton(
          onPressed: _busy
              ? null
              : () => _mfa
                  ? _send('verify-code', {'code': _input.text.trim()})
                  : _send('connect', {'password': _input.text}),
          child: Text(_mfa ? '验证' : '连接'),
        ),
      ],
    );
  }
}
