import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/adaptive_shell.dart';
import 'core/auth_state.dart';
import 'core/theme/app_theme.dart';
import 'core/theme/apple_motion.dart';
import 'screens/login_demo_screen.dart';

void main() {
  runApp(const ProviderScope(child: LeoBuddyApp()));
}

class LeoBuddyApp extends ConsumerWidget {
  const LeoBuddyApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isLoggedIn = ref.watch(isLoggedInProvider);
    return MaterialApp(
      title: 'LeoBuddy',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      themeMode: ThemeMode.light,
      scrollBehavior: const AppleScrollBehavior(),
      home: isLoggedIn ? const AdaptiveShell() : const LoginDemoScreen(),
    );
  }
}
