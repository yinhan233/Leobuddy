import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons/lucide_icons.dart';

import '../core/api_client.dart';
import '../core/auth_state.dart';
import '../core/theme/app_colors.dart';
import '../core/theme/app_theme.dart';

class LoginDemoScreen extends ConsumerStatefulWidget {
  const LoginDemoScreen({super.key});

  @override
  ConsumerState<LoginDemoScreen> createState() => _LoginDemoScreenState();
}

class _LoginDemoScreenState extends ConsumerState<LoginDemoScreen> {
  final _studentIdController = TextEditingController();
  final _passwordController = TextEditingController();
  final _captchaController = TextEditingController();
  final _studentIdFocusNode = FocusNode();
  final _passwordFocusNode = FocusNode();

  bool _obscurePassword = true;
  bool _showValidationErrors = false;
  bool _busy = false;
  Json? _challenge;
  String? _loginError;

  bool get _needsCaptcha => _challenge?['captcha_required'] == true;

  String? get _studentIdError {
    return _studentIdController.text.trim().isEmpty ? '请输入华农学号' : null;
  }

  String? get _passwordError {
    return _passwordController.text.characters.length < 6 ? '密码至少 6 位' : null;
  }

  @override
  void initState() {
    super.initState();
    _studentIdController.addListener(_revalidate);
    _passwordController.addListener(_revalidate);
  }

  @override
  void dispose() {
    _studentIdController
      ..removeListener(_revalidate)
      ..dispose();
    _passwordController
      ..removeListener(_revalidate)
      ..dispose();
    _studentIdFocusNode.dispose();
    _passwordFocusNode.dispose();
    _captchaController.dispose();
    super.dispose();
  }

  void _revalidate() {
    if (_showValidationErrors && mounted) {
      setState(() {});
    }
  }

  Future<void> _submit() async {
    if (_busy) return;
    final studentIdError = _studentIdError;
    final passwordError = _passwordError;
    setState(() => _showValidationErrors = true);

    if (studentIdError != null) {
      _studentIdFocusNode.requestFocus();
      return;
    }
    if (passwordError != null) {
      _passwordFocusNode.requestFocus();
      return;
    }
    if (_needsCaptcha && _captchaController.text.trim().isEmpty) {
      setState(() => _loginError = '请输入图形验证码。');
      return;
    }

    FocusScope.of(context).unfocus();
    final api = ref.read(guestApiProvider);
    setState(() {
      _busy = true;
      _loginError = null;
    });
    try {
      if (_challenge == null) {
        final challenge = await api.get('/api/hzau/login-init');
        if (!mounted) return;
        setState(() => _challenge = challenge);
        if (_needsCaptcha) return;
      }
      final response = await api.post('/api/hzau/portal-login', {
        'username': _studentIdController.text.trim(),
        'password': _passwordController.text,
        'session_id': _challenge!['session_id'],
        'captcha': _captchaController.text.trim(),
      });
      if (!mounted) return;
      ref.read(authSessionProvider.notifier).state =
          AuthSession.campus(response);
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() => _loginError = error.message);
      if (error.details?['captcha_required'] == true || _needsCaptcha) {
        await _loadCaptcha();
      } else if (error.status == 400 || error.status == 502) {
        _challenge = null;
      }
    } catch (error) {
      if (mounted) setState(() => _loginError = apiErrorMessage(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _loadCaptcha() async {
    final api = ref.read(guestApiProvider);
    final challenge = _challenge;
    try {
      if (challenge == null) return;
      final image = await api.get('/api/hzau/captcha', query: {
        'session_id': challenge['session_id'] as String,
      });
      if (!mounted) return;
      _captchaController.clear();
      setState(() => _challenge = {
            ...challenge,
            ...image,
            'captcha_required': true,
          });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _challenge = null;
        _loginError = apiErrorMessage(error);
      });
    }
  }

  Future<void> _refreshCaptcha() async {
    setState(() {
      _busy = true;
      _loginError = null;
    });
    await _loadCaptcha();
    if (mounted) setState(() => _busy = false);
  }

  void _enterDemo() {
    FocusScope.of(context).unfocus();
    ref.read(authSessionProvider.notifier).state = const AuthSession.demo();
  }

  InputDecoration _inputDecoration({
    required String hintText,
    required bool hasError,
    Widget? suffixIcon,
  }) {
    OutlineInputBorder border(Color color) {
      return OutlineInputBorder(
        borderRadius: AppRadius.controlBorder,
        borderSide: BorderSide(color: color),
      );
    }

    return InputDecoration(
      filled: true,
      fillColor: AppColors.canvas,
      isDense: true,
      hintText: hintText,
      hintStyle: AppTextStyles.body.copyWith(color: AppColors.textMuted),
      contentPadding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.sm,
      ),
      enabledBorder: border(
        hasError ? AppColors.textSecondary : AppColors.border,
      ),
      focusedBorder: border(AppColors.brand),
      suffixIcon: suffixIcon,
      suffixIconConstraints: const BoxConstraints.tightFor(
        width: 48,
        height: 48,
      ),
    );
  }

  Widget _fieldLabel(String label) {
    return SizedBox(
      height: 20,
      child: Align(
        alignment: Alignment.centerLeft,
        child: Text(label, style: AppTextStyles.label),
      ),
    );
  }

  Widget _fieldError(String message) {
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.xxs),
      child: Semantics(
        liveRegion: true,
        child: Text(
          message,
          style: AppTextStyles.caption.copyWith(
            height: 1.5,
            color: AppColors.textSecondary,
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final studentIdError = _showValidationErrors ? _studentIdError : null;
    final passwordError = _showValidationErrors ? _passwordError : null;
    final primaryButtonStyle =
        Theme.of(context).filledButtonTheme.style!.copyWith(
              minimumSize: const WidgetStatePropertyAll(Size(48, 40)),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            );
    final demoButtonStyle = OutlinedButton.styleFrom(
      foregroundColor: AppColors.brand,
      backgroundColor: AppColors.brandSubtle,
      minimumSize: const Size(48, 40),
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.sm,
        vertical: AppSpacing.xs,
      ),
      shape: RoundedRectangleBorder(borderRadius: AppRadius.controlBorder),
      side: const BorderSide(color: AppColors.brandBorder),
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      textStyle: AppTextStyles.body,
    ).copyWith(
      foregroundColor: WidgetStateProperty.resolveWith((states) {
        final emphasized = states.contains(WidgetState.hovered) ||
            states.contains(WidgetState.pressed) ||
            states.contains(WidgetState.focused);
        return emphasized ? AppColors.brandHover : AppColors.brand;
      }),
      backgroundColor: WidgetStateProperty.resolveWith((states) {
        final emphasized = states.contains(WidgetState.hovered) ||
            states.contains(WidgetState.pressed) ||
            states.contains(WidgetState.focused);
        return emphasized ? AppColors.brandBorder : AppColors.brandSubtle;
      }),
      side: WidgetStateProperty.resolveWith((states) {
        final emphasized = states.contains(WidgetState.hovered) ||
            states.contains(WidgetState.pressed) ||
            states.contains(WidgetState.focused);
        return BorderSide(
          color: emphasized ? AppColors.brand : AppColors.brandBorder,
        );
      }),
      overlayColor: const WidgetStatePropertyAll(AppColors.brandSubtle),
    );

    return Scaffold(
      backgroundColor: AppColors.sidebar,
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final minContentHeight = constraints.maxHeight > AppSpacing.xl
                ? constraints.maxHeight - AppSpacing.xl
                : 0.0;
            return SingleChildScrollView(
              padding: const EdgeInsets.all(AppSpacing.md),
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: minContentHeight),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 400),
                    child: SizedBox(
                      width: double.infinity,
                      child: Card(
                        key: const Key('login-card'),
                        child: Padding(
                          padding: const EdgeInsets.all(AppSpacing.xl),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              SizedBox(
                                height: 24,
                                child: Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    const Icon(
                                      LucideIcons.sparkles,
                                      size: 18,
                                      color: AppColors.brand,
                                    ),
                                    const SizedBox(width: AppSpacing.xs),
                                    Semantics(
                                      header: true,
                                      child: const Text(
                                        'LeoBuddy 狮搭',
                                        style: AppTextStyles.title,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(height: AppSpacing.xs),
                              Text(
                                '华中农业大学个人学习与日程智能体',
                                textAlign: TextAlign.center,
                                style: AppTextStyles.body.copyWith(
                                  fontSize: 13,
                                  color: AppColors.textMuted,
                                ),
                              ),
                              const SizedBox(height: AppSpacing.lg),
                              _fieldLabel('华农学号'),
                              const SizedBox(height: AppSpacing.xs),
                              SizedBox(
                                height: 48,
                                child: TextField(
                                  key: const Key('student-id-field'),
                                  controller: _studentIdController,
                                  focusNode: _studentIdFocusNode,
                                  style: AppTextStyles.body,
                                  cursorColor: AppColors.brand,
                                  autocorrect: false,
                                  enableSuggestions: false,
                                  textInputAction: TextInputAction.next,
                                  scrollPadding:
                                      const EdgeInsets.all(AppSpacing.lg),
                                  decoration: _inputDecoration(
                                    hintText: '如 2024317220001',
                                    hasError: studentIdError != null,
                                  ),
                                  onSubmitted: (_) {
                                    _passwordFocusNode.requestFocus();
                                  },
                                ),
                              ),
                              if (studentIdError != null)
                                _fieldError(studentIdError),
                              const SizedBox(height: AppSpacing.md),
                              _fieldLabel('统一身份认证密码'),
                              const SizedBox(height: AppSpacing.xs),
                              SizedBox(
                                height: 48,
                                child: TextField(
                                  key: const Key('password-field'),
                                  controller: _passwordController,
                                  focusNode: _passwordFocusNode,
                                  style: AppTextStyles.body,
                                  cursorColor: AppColors.brand,
                                  obscureText: _obscurePassword,
                                  autocorrect: false,
                                  enableSuggestions: false,
                                  textInputAction: TextInputAction.done,
                                  scrollPadding:
                                      const EdgeInsets.all(AppSpacing.lg),
                                  decoration: _inputDecoration(
                                    hintText: '',
                                    hasError: passwordError != null,
                                    suffixIcon: IconButton(
                                      key: const Key(
                                        'password-visibility-button',
                                      ),
                                      onPressed: () {
                                        setState(() {
                                          _obscurePassword = !_obscurePassword;
                                        });
                                        _passwordFocusNode.requestFocus();
                                      },
                                      tooltip:
                                          _obscurePassword ? '显示密码' : '隐藏密码',
                                      icon: Icon(
                                        _obscurePassword
                                            ? LucideIcons.eye
                                            : LucideIcons.eyeOff,
                                        size: 18,
                                      ),
                                    ),
                                  ),
                                  onSubmitted: (_) => _submit(),
                                ),
                              ),
                              if (passwordError != null)
                                _fieldError(passwordError),
                              if (_needsCaptcha) ...[
                                const SizedBox(height: AppSpacing.md),
                                _fieldLabel('图形验证码'),
                                Row(
                                  children: [
                                    Expanded(
                                      child: TextField(
                                        key: const Key('captcha-field'),
                                        controller: _captchaController,
                                        enabled: !_busy,
                                        onSubmitted: (_) => _submit(),
                                      ),
                                    ),
                                    const SizedBox(width: AppSpacing.xs),
                                    if (_challenge?['captcha_image_b64']
                                        case final String image)
                                      Image.memory(base64Decode(image),
                                          height: 38, width: 84),
                                    IconButton(
                                      tooltip: '刷新验证码',
                                      onPressed: _busy ? null : _refreshCaptcha,
                                      icon: const Icon(LucideIcons.refreshCw,
                                          size: 17),
                                    ),
                                  ],
                                ),
                              ],
                              if (_loginError != null)
                                _fieldError(_loginError!),
                              const SizedBox(height: AppSpacing.lg),
                              SizedBox(
                                height: 40,
                                child: FilledButton(
                                  key: const Key('login-submit-button'),
                                  style: primaryButtonStyle,
                                  onPressed: _busy ? null : _submit,
                                  child: Text(_busy ? '正在认证并同步课表…' : '登录工作台'),
                                ),
                              ),
                              const SizedBox(height: AppSpacing.lg),
                              SizedBox(
                                height: 18,
                                child: Row(
                                  children: [
                                    const Expanded(child: Divider(height: 1)),
                                    Padding(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: AppSpacing.sm,
                                      ),
                                      child: Text(
                                        '或演示模式',
                                        style: AppTextStyles.caption.copyWith(
                                          color: AppColors.textMuted,
                                        ),
                                      ),
                                    ),
                                    const Expanded(child: Divider(height: 1)),
                                  ],
                                ),
                              ),
                              const SizedBox(height: AppSpacing.lg),
                              SizedBox(
                                width: double.infinity,
                                child: OutlinedButton(
                                  key: const Key('demo-login-button'),
                                  style: demoButtonStyle,
                                  onPressed: _busy ? null : _enterDemo,
                                  child: const Row(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(LucideIcons.zap, size: 18),
                                      SizedBox(width: AppSpacing.xs),
                                      Flexible(
                                        child: Text(
                                          '一键进入演示账号（信科院软工 24 级）',
                                          textAlign: TextAlign.center,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                              const SizedBox(height: AppSpacing.sm),
                              Text(
                                '已预置第 14 周课表、培养方案与 4 条个人记忆',
                                textAlign: TextAlign.center,
                                style: AppTextStyles.caption.copyWith(
                                  height: 1.5,
                                  color: AppColors.textMuted,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
