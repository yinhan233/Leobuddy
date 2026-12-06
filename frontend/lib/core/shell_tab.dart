import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons/lucide_icons.dart';

import 'auth_state.dart';

enum ShellTab { chat, schedule, campus, settings }

extension ShellTabPresentation on ShellTab {
  String get label => switch (this) {
        ShellTab.chat => '对话',
        ShellTab.schedule => '课表日程',
        ShellTab.campus => '校园查询',
        ShellTab.settings => '设置',
      };

  IconData get icon => switch (this) {
        ShellTab.chat => LucideIcons.messageSquare,
        ShellTab.schedule => LucideIcons.calendar,
        ShellTab.campus => LucideIcons.school,
        ShellTab.settings => LucideIcons.settings,
      };
}

final selectedShellTabProvider = StateProvider<ShellTab>(
  (ref) {
    ref.watch(authSessionProvider);
    return ShellTab.chat;
  },
);

enum SettingsSection {
  account('账号信息', LucideIcons.user),
  model('模型配置', LucideIcons.cpu),
  memory('个人记忆', LucideIcons.brain);

  const SettingsSection(this.label, this.icon);

  final String label;
  final IconData icon;
}

final settingsSectionProvider = StateProvider<SettingsSection?>((ref) {
  ref.watch(authSessionProvider);
  return null;
});
