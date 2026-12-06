import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../screens/campus_query_screen.dart';
import '../screens/chat_workspace_screen.dart';
import '../screens/schedule_board_screen.dart';
import '../screens/settings_screen.dart';
import 'auth_state.dart';
import 'shell_tab.dart';
import 'theme/app_colors.dart';
import 'theme/app_theme.dart';

class AdaptiveShell extends ConsumerWidget {
  const AdaptiveShell({super.key});

  static const wideLayoutMinWidth = 840.0;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final selectedTab = ref.watch(selectedShellTabProvider);
    final session = ref.watch(authSessionProvider);

    void selectTab(ShellTab tab) {
      ref.read(selectedShellTabProvider.notifier).state = tab;
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final isWide = constraints.maxWidth >= wideLayoutMinWidth;
        final screen = switch (selectedTab) {
          ShellTab.chat => ChatWorkspaceScreen(wideLayout: isWide),
          ShellTab.schedule => ScheduleBoardScreen(wideLayout: isWide),
          ShellTab.campus => CampusQueryScreen(wideLayout: isWide),
          ShellTab.settings => SettingsScreen(wideLayout: isWide),
        };
        final content = session?.isDemo == true
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const ColoredBox(
                    color: AppColors.brandSubtle,
                    child: Padding(
                      padding:
                          EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                      child: Text('演示模式', style: AppTextStyles.caption),
                    ),
                  ),
                  Expanded(child: screen),
                ],
              )
            : screen;
        if (isWide) {
          return Scaffold(
            backgroundColor: AppColors.canvas,
            body: Row(
              children: [
                _WideSidebar(
                  selectedTab: selectedTab,
                  onSelected: selectTab,
                  avatar: session?.isDemo == false
                      ? (session?.profile['username'] as String? ?? '我')
                          .characters
                          .first
                      : '我',
                ),
                Expanded(child: SafeArea(child: content)),
              ],
            ),
          );
        }

        return Scaffold(
          backgroundColor: AppColors.canvas,
          body: SafeArea(bottom: false, child: content),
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
  const _WideSidebar(
      {required this.selectedTab,
      required this.onSelected,
      required this.avatar});

  static const _width = 64.0;
  static const _targetSize = 48.0;
  static const _avatarSize = 32.0;

  final ShellTab selectedTab;
  final ValueChanged<ShellTab> onSelected;
  final String avatar;

  @override
  Widget build(BuildContext context) {
    return Container(
      key: const Key('wide-sidebar'),
      width: _width,
      decoration: const BoxDecoration(
        color: AppColors.sidebar,
        border: Border(
          right: BorderSide(color: AppColors.border, width: 1),
        ),
      ),
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
          child: Column(
            children: [
              const SizedBox(
                width: 56,
                height: 40,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text('LeoBuddy', style: AppTextStyles.title),
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              Expanded(
                child: SingleChildScrollView(
                  child: Column(
                    children: [
                      for (final (index, tab) in ShellTab.values.indexed) ...[
                        if (index > 0) const SizedBox(height: AppSpacing.xs),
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
                button: true,
                onTap: () => onSelected(ShellTab.settings),
                child: Tooltip(
                  message: '账号设置',
                  child: InkWell(
                    customBorder: const CircleBorder(),
                    onTap: () => onSelected(ShellTab.settings),
                    child: CircleAvatar(
                      radius: _avatarSize / 2,
                      backgroundColor: AppColors.brandSubtle,
                      child: Text(avatar,
                          style: AppTextStyles.caption
                              .copyWith(color: AppColors.brand)),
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
        child: Material(
          type: MaterialType.transparency,
          child: Ink(
            decoration: BoxDecoration(
              color: selected ? AppColors.brandSubtle : AppColors.sidebar,
              border:
                  selected ? Border.all(color: AppColors.brandBorder) : null,
              borderRadius: AppRadius.controlBorder,
            ),
            child: InkWell(
              onTap: onTap,
              borderRadius: AppRadius.controlBorder,
              focusColor: AppColors.brandSubtle,
              hoverColor: AppColors.brandSubtle,
              splashFactory: NoSplash.splashFactory,
              child: SizedBox.square(
                dimension: _WideSidebar._targetSize,
                child: Icon(
                  tab.icon,
                  key: Key('nav-${tab.name}'),
                  size: 18,
                  color: selected ? AppColors.brand : AppColors.textMuted,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _NarrowNavigation extends StatelessWidget {
  const _NarrowNavigation(
      {required this.selectedTab, required this.onSelected});

  static const _height = 56.0;

  final ShellTab selectedTab;
  final ValueChanged<ShellTab> onSelected;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      child: SizedBox(
        key: const Key('narrow-navigation'),
        height: _height,
        child: DecoratedBox(
          key: const Key('narrow-navigation-border'),
          decoration: const BoxDecoration(
            border: Border(
              top: BorderSide(color: AppColors.border, width: 1),
            ),
          ),
          position: DecorationPosition.foreground,
          child: BottomNavigationBar(
            currentIndex: selectedTab.index,
            onTap: (index) => onSelected(ShellTab.values[index]),
            items: [
              for (final tab in ShellTab.values)
                BottomNavigationBarItem(
                  icon: Icon(tab.icon, key: Key('nav-${tab.name}'), size: 18),
                  activeIcon: Icon(tab.icon, size: 18),
                  label: tab.label,
                  tooltip: tab.label,
                ),
            ],
          ),
        ),
      ),
    );
  }
}
