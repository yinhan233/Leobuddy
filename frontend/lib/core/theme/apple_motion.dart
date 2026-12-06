import 'dart:ui';

import 'package:flutter/material.dart';

import 'app_colors.dart';

/// 统一圆润图标映射（使用 Flutter 内置 Rounded 图标族，兼容 Flutter 3.50+）。
abstract final class AppIcons {
  static const brain = Icons.psychology_rounded;
  static const calendar = Icons.calendar_today_rounded;
  static const chevronLeft = Icons.chevron_left_rounded;
  static const chevronRight = Icons.chevron_right_rounded;
  static const chevronUp = Icons.keyboard_arrow_up_rounded;
  static const chevronDown = Icons.keyboard_arrow_down_rounded;
  static const eye = Icons.visibility_rounded;
  static const eyeOff = Icons.visibility_off_rounded;
  static const image = Icons.image_rounded;
  static const menu = Icons.menu_rounded;
  static const messageSquare = Icons.chat_bubble_outline_rounded;
  static const paperclip = Icons.attach_file_rounded;
  static const pencil = Icons.edit_rounded;
  static const plus = Icons.add_rounded;
  static const refreshCw = Icons.refresh_rounded;
  static const search = Icons.search_rounded;
  static const send = Icons.arrow_upward_rounded;
  static const sparkles = Icons.auto_awesome_rounded;
  static const trash2 = Icons.delete_outline_rounded;
  static const x = Icons.close_rounded;
  static const zap = Icons.bolt_rounded;
  static const terminal = Icons.terminal_rounded;
  static const bookOpen = Icons.menu_book_rounded;
  static const check = Icons.check_rounded;
}

abstract final class AppMotion {
  /// 参考 Apple Fluid Interfaces 与 make.design 的快速切入、平顺回落曲线。
  static const Curve fluidCurve = Cubic(0.22, 1.0, 0.36, 1.0);
  static const Curve springCurve = Curves.easeOutBack;

  static const Duration fast = Duration(milliseconds: 140);
  static const Duration medium = Duration(milliseconds: 260);
  static const Duration slow = Duration(milliseconds: 360);
}

/// 全局 iOS 弹性滚动物理。
class AppleScrollBehavior extends MaterialScrollBehavior {
  const AppleScrollBehavior();

  @override
  ScrollPhysics getScrollPhysics(BuildContext context) {
    return const BouncingScrollPhysics(
      parent: AlwaysScrollableScrollPhysics(),
    );
  }
}

/// 按下即响应、松手带弹性回弹的 Apple 触控反馈容器。
class AppleSpringPress extends StatefulWidget {
  const AppleSpringPress({
    required this.child,
    this.onTap,
    this.pressedScale = 0.968,
    super.key,
  });

  final Widget child;
  final VoidCallback? onTap;
  final double pressedScale;

  @override
  State<AppleSpringPress> createState() => _AppleSpringPressState();
}

class _AppleSpringPressState extends State<AppleSpringPress> {
  bool _pressed = false;
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final scale = _pressed
        ? widget.pressedScale
        : _hovered
            ? 1.012
            : 1.0;
    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.translucent,
        onTapDown: widget.onTap == null ? null : (_) => setState(() => _pressed = true),
        onTapUp: widget.onTap == null ? null : (_) => setState(() => _pressed = false),
        onTapCancel: widget.onTap == null ? null : () => setState(() => _pressed = false),
        onTap: widget.onTap,
        child: AnimatedScale(
          scale: scale,
          duration: _pressed ? const Duration(milliseconds: 90) : const Duration(milliseconds: 240),
          curve: _pressed ? Curves.easeOut : AppMotion.fluidCurve,
          child: widget.child,
        ),
      ),
    );
  }
}

/// 轻盈浮入入场动画（微上移 + 淡入）。
class AppleAppear extends StatefulWidget {
  const AppleAppear({
    required this.child,
    this.delay = Duration.zero,
    this.offsetY = 12,
    super.key,
  });

  final Widget child;
  final Duration delay;
  final double offsetY;

  @override
  State<AppleAppear> createState() => _AppleAppearState();
}

class _AppleAppearState extends State<AppleAppear> with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _opacity;
  late final Animation<Offset> _slide;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: AppMotion.slow,
    );
    final curved = CurvedAnimation(parent: _controller, curve: AppMotion.fluidCurve);
    _opacity = Tween<double>(begin: 0, end: 1).animate(curved);
    _slide = Tween<Offset>(
      begin: const Offset(0, 0.025),
      end: Offset.zero,
    ).animate(curved);

    if (widget.delay == Duration.zero) {
      _controller.forward();
    } else {
      Future<void>.delayed(widget.delay, () {
        if (mounted) _controller.forward();
      });
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FadeTransition(
      opacity: _opacity,
      child: SlideTransition(
        position: _slide,
        child: widget.child,
      ),
    );
  }
}

/// 半透明毛玻璃导航栏容器。
class AppleGlassSurface extends StatelessWidget {
  const AppleGlassSurface({
    required this.child,
    this.borderRadius,
    this.border,
    this.padding,
    super.key,
  });

  final Widget child;
  final BorderRadius? borderRadius;
  final BoxBorder? border;
  final EdgeInsetsGeometry? padding;

  @override
  Widget build(BuildContext context) {
    final content = Container(
      padding: padding,
      decoration: BoxDecoration(
        color: AppColors.glass,
        borderRadius: borderRadius,
        border: border,
      ),
      child: child,
    );
    if (borderRadius != null) {
      return ClipRRect(
        borderRadius: borderRadius!,
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
          child: content,
        ),
      );
    }
    return ClipRect(
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
        child: content,
      ),
    );
  }
}
