import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/adaptive_shell.dart';
import 'core/auth_state.dart';
import 'core/theme/app_theme.dart';
import 'screens/login_demo_screen.dart';

void main() {
  runApp(const ProviderScope(child: LeoBuddyApp()));
}

class LeoBuddyApp extends ConsumerWidget {
  const LeoBuddyApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(authSessionProvider);
    return MaterialApp(
      title: 'LeoBuddy',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      themeMode: ThemeMode.light,
      home: session == null
          ? const LoginDemoScreen()
          : AdaptiveShell(key: ObjectKey(session)),
    );
  }
}
