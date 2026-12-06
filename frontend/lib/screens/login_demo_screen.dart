import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/auth_state.dart';
import '../core/theme/app_colors.dart';
import '../core/theme/app_theme.dart';
import '../core/theme/apple_motion.dart';

class LoginDemoScreen extends ConsumerStatefulWidget {
  const LoginDemoScreen({super.key});

  @override
  ConsumerState<LoginDemoScreen> createState() => _LoginDemoScreenState();
}

class _LoginDemoScreenState extends ConsumerState<LoginDemoScreen> {
  final _studentIdController = TextEditingController();
  final _passwordController = TextEditingController();
  final _studentIdFocusNode = FocusNode();
  final _passwordFocusNode = FocusNode();

  bool _obscurePassword = true;
  bool _showValidationErrors = false;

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
    super.dispose();
  }

  void _revalidate() {
    if (_showValidationErrors && mounted) {
      setState(() {});
    }
  }

  void _submit() {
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
    _enterWorkspace();
  }

  void _enterWorkspace() {
    FocusScope.of(context).unfocus();
    ref.read(isLoggedInProvider.notifier).state = true;
  }

  InputDecoration _inputDecoration({
    required String hintText,
    required bool hasError,
    Widget? suffixIcon,
  }) {
    OutlineInputBorder border(Color color, [double width = 1.2]) {
      return OutlineInputBorder(
        borderRadius: AppRadius.controlBorder,
        borderSide: BorderSide(color: color, width: width),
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
        vertical: 14,
      ),
      enabledBorder: border(
        hasError ? AppColors.alert : AppColors.border,
      ),
      focusedBorder: border(AppColors.brand, 1.8),
      suffixIcon: suffixIcon,
      suffixIconConstraints: const BoxConstraints.tightFor(
        width: 48,
        height: 48,
      ),
    );
  }

  Widget _fieldLabel(String label) {
    return Align(
      alignment: Alignment.centerLeft,
      child: Text(label, style: AppTextStyles.label),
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
            color: AppColors.alert,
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
              minimumSize: const WidgetStatePropertyAll(Size(48, 50)),
              shape: WidgetStatePropertyAll(
                RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            );
    final demoButtonStyle = OutlinedButton.styleFrom(
      foregroundColor: AppColors.brand,
      backgroundColor: AppColors.brandSubtle,
      minimumSize: const Size(48, 50),
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.sm,
      ),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      side: const BorderSide(color: AppColors.brandBorder, width: 1.2),
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      textStyle: AppTextStyles.label,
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
    );

    return Scaffold(
      body: DecoratedBox(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              Color(0xFFF0F6FF),
              Color(0xFFF6F9FC),
              Color(0xFFEEF4FF),
            ],
          ),
        ),
        child: SafeArea(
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
                      constraints: const BoxConstraints(maxWidth: 440),
                      child: AppleAppear(
                        offsetY: 16,
                        child: Container(
                          key: const Key('login-card'),
                          decoration: BoxDecoration(
                            color: AppColors.surface,
                            borderRadius: BorderRadius.circular(28),
                            border: Border.all(
                              color: AppColors.border,
                              width: 1,
                            ),
                            boxShadow: AppShadows.card,
                          ),
                          padding: const EdgeInsets.all(AppSpacing.lg),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Center(
                                child: Container(
                                  width: 44,
                                  height: 44,
                                  decoration: BoxDecoration(
                                    gradient: const LinearGradient(
                                      begin: Alignment.topLeft,
                                      end: Alignment.bottomRight,
                                      colors: [
                                        Color(0xFF0071E3),
                                        Color(0xFF38BDF8),
                                      ],
                                    ),
                                    borderRadius: BorderRadius.circular(14),
                                    boxShadow: AppShadows.floating,
                                  ),
                                  child: const Icon(
                                    AppIcons.sparkles,
                                    size: 22,
                                    color: AppColors.surface,
                                  ),
                                ),
                              ),
                              const SizedBox(height: AppSpacing.sm),
                              Semantics(
                                header: true,
                                child: const Text(
                                  'LeoBuddy 狮小伴',
                                  textAlign: TextAlign.center,
                                  style: AppTextStyles.display,
                                ),
                              ),
                              const SizedBox(height: AppSpacing.xs),
                              Text(
                                '华中农业大学个人学习与日程智能体',
                                textAlign: TextAlign.center,
                                style: AppTextStyles.body.copyWith(
                                  color: AppColors.textSecondary,
                                ),
                              ),
                              const SizedBox(height: AppSpacing.lg),
                              _fieldLabel('华农学号'),
                              const SizedBox(height: AppSpacing.xs),
                              SizedBox(
                                height: 52,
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
                              _fieldLabel('登录密码'),
                              const SizedBox(height: AppSpacing.xs),
                              SizedBox(
                                height: 52,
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
                                            ? AppIcons.eye
                                            : AppIcons.eyeOff,
                                        size: 20,
                                      ),
                                    ),
                                  ),
                                  onSubmitted: (_) => _submit(),
                                ),
                              ),
                              if (passwordError != null)
                                _fieldError(passwordError),
                              const SizedBox(height: AppSpacing.lg),
                              AppleSpringPress(
                                child: SizedBox(
                                  height: 50,
                                  child: FilledButton(
                                    key: const Key('login-submit-button'),
                                    style: primaryButtonStyle,
                                    onPressed: _submit,
                                    child: const Text('登录工作台'),
                                  ),
                                ),
                              ),
                              const SizedBox(height: AppSpacing.md),
                              Row(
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
                              const SizedBox(height: AppSpacing.md),
                              AppleSpringPress(
                                child: SizedBox(
                                  width: double.infinity,
                                  child: OutlinedButton(
                                    key: const Key('demo-login-button'),
                                    style: demoButtonStyle,
                                    onPressed: _enterWorkspace,
                                    child: const Row(
                                      mainAxisAlignment:
                                          MainAxisAlignment.center,
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(AppIcons.zap, size: 20),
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
              );
            },
          ),
        ),
      ),
    );
  }
}
