import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../screens/chat_workspace_screen.dart';
import '../screens/memory_hub_screen.dart';
import '../screens/schedule_board_screen.dart';
import 'shell_tab.dart';
import 'theme/app_colors.dart';
import 'theme/app_theme.dart';
import 'theme/apple_motion.dart';

class AdaptiveShell extends ConsumerWidget {
  const AdaptiveShell({super.key});

  static const wideLayoutMinWidth = 840.0;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final selectedTab = ref.watch(selectedShellTabProvider);

    void selectTab(ShellTab tab) {
      ref.read(selectedShellTabProvider.notifier).state = tab;
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final isWide = constraints.maxWidth >= wideLayoutMinWidth;
        final content = KeyedSubtree(
          key: ValueKey('${selectedTab.name}-$isWide'),
          child: switch (selectedTab) {
            ShellTab.chat => ChatWorkspaceScreen(wideLayout: isWide),
            ShellTab.schedule => ScheduleBoardScreen(wideLayout: isWide),
            ShellTab.memory => MemoryHubScreen(wideLayout: isWide),
          },
        );
        final animatedContent = AnimatedSwitcher(
          duration: AppMotion.medium,
          switchInCurve: AppMotion.fluidCurve,
          switchOutCurve: Curves.easeInCubic,
          transitionBuilder: (child, animation) {
            final slide = Tween<Offset>(
              begin: const Offset(0, 0.018),
              end: Offset.zero,
            ).animate(animation);
            return FadeTransition(
              opacity: animation,
              child: SlideTransition(position: slide, child: child),
            );
          },
          child: content,
        );

        if (isWide) {
          return Scaffold(
            backgroundColor: AppColors.canvas,
            body: Row(
              children: [
                _WideSidebar(selectedTab: selectedTab, onSelected: selectTab),
                Expanded(child: SafeArea(child: animatedContent)),
              ],
            ),
          );
        }

        return Scaffold(
          backgroundColor: AppColors.canvas,
          body: SafeArea(bottom: false, child: animatedContent),
          bottomNavigationBar: _NarrowNavigation(
            selectedTab: selectedTab,
            onSelected: selectTab,
          ),
        );
      },
    );
  }
}

class _WideSidebar extends StatelessWidget {
  const _WideSidebar({required this.selectedTab, required this.onSelected});

  static const _width = 64.0;
  static const _targetSize = 48.0;
  static const _avatarSize = 34.0;

  final ShellTab selectedTab;
  final ValueChanged<ShellTab> onSelected;

  @override
  Widget build(BuildContext context) {
    return Container(
      key: const Key('wide-sidebar'),
      width: _width,
      decoration: const BoxDecoration(
        color: AppColors.surface,
        border: Border(
          right: BorderSide(color: AppColors.border, width: 1),
        ),
      ),
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: AppSpacing.md),
          child: Column(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [Color(0xFF0071E3), Color(0xFF38BDF8)],
                  ),
                  borderRadius: BorderRadius.circular(14),
                  boxShadow: AppShadows.floating,
                ),
                child: const Icon(
                  AppIcons.sparkles,
                  color: AppColors.surface,
                  size: 22,
                ),
              ),
              const SizedBox(height: AppSpacing.lg),
              Expanded(
                child: SingleChildScrollView(
                  child: Column(
                    children: [
                      for (final (index, tab) in ShellTab.values.indexed) ...[
                        if (index > 0) const SizedBox(height: AppSpacing.sm),
                        _WideNavigationButton(
                          tab: tab,
                          selected: tab == selectedTab,
                          onTap: () => onSelected(tab),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              const SizedBox(height: AppSpacing.xs),
              Semantics(
                label: '当前用户头像',
                excludeSemantics: true,
                child: CircleAvatar(
                  radius: _avatarSize / 2,
                  backgroundColor: AppColors.brandSubtle,
                  child: Text(
                    '我',
                    style: AppTextStyles.caption.copyWith(
                      fontWeight: FontWeight.w600,
                      color: AppColors.brand,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _WideNavigationButton extends StatelessWidget {
  const _WideNavigationButton({
    required this.tab,
    required this.selected,
    required this.onTap,
  });

  final ShellTab tab;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: tab.label,
      button: true,
      selected: selected,
      child: Tooltip(
        message: tab.label,
        excludeFromSemantics: true,
        child: AppleSpringPress(
          onTap: onTap,
          child: AnimatedContainer(
            duration: AppMotion.medium,
            curve: AppMotion.fluidCurve,
            width: _WideSidebar._targetSize,
            height: _WideSidebar._targetSize,
            decoration: BoxDecoration(
              color: selected ? AppColors.brandSubtle : Colors.transparent,
              border: selected
                  ? Border.all(color: AppColors.brandBorder, width: 1.5)
                  : null,
              borderRadius: BorderRadius.circular(15),
            ),
            child: InkWell(
              onTap: onTap,
              borderRadius: BorderRadius.circular(15),
              splashFactory: NoSplash.splashFactory,
              child: Icon(
                tab.icon,
                key: Key('nav-${tab.name}'),
                size: 22,
                color: selected ? AppColors.brand : AppColors.textMuted,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _NarrowNavigation extends StatelessWidget {
  const _NarrowNavigation({
    required this.selectedTab,
    required this.onSelected,
  });

  static const _height = 56.0;

  final ShellTab selectedTab;
  final ValueChanged<ShellTab> onSelected;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      child: AppleGlassSurface(
        border: const Border(
          top: BorderSide(color: AppColors.border, width: 1),
        ),
        child: SizedBox(
          key: const Key('narrow-navigation'),
          height: _height,
          child: DecoratedBox(
            key: const Key('narrow-navigation-border'),
            position: DecorationPosition.foreground,
            decoration: const BoxDecoration(
              border: Border(
                top: BorderSide(color: AppColors.border, width: 1),
              ),
            ),
            child: BottomNavigationBar(
              backgroundColor: Colors.transparent,
              currentIndex: selectedTab.index,
              onTap: (index) => onSelected(ShellTab.values[index]),
              items: [
                for (final tab in ShellTab.values)
                  BottomNavigationBarItem(
                    icon: Icon(tab.icon, key: Key('nav-${tab.name}'), size: 19),
                    activeIcon: Icon(tab.icon, size: 19),
                    label: tab.label,
                    tooltip: tab.label,
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
