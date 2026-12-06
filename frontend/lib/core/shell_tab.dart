import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons/lucide_icons.dart';

enum ShellTab { chat, schedule, memory }

extension ShellTabPresentation on ShellTab {
  String get label => switch (this) {
        ShellTab.chat => '对话',
        ShellTab.schedule => '课表日程',
        ShellTab.memory => '个人记忆',
      };

  IconData get icon => switch (this) {
        ShellTab.chat => LucideIcons.messageSquare,
        ShellTab.schedule => LucideIcons.calendar,
        ShellTab.memory => LucideIcons.brain,
      };
}

final selectedShellTabProvider = StateProvider<ShellTab>(
  (ref) => ShellTab.chat,
);
