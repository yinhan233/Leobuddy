import 'package:flutter/material.dart';

import '../core/shell_tab.dart';
import '../core/theme/app_colors.dart';
import '../core/theme/app_theme.dart';

class TabPlaceholder extends StatelessWidget {
  const TabPlaceholder({required this.tab, super.key});

  final ShellTab tab;

  @override
  Widget build(BuildContext context) {
    return Center(
      key: ValueKey('tab-placeholder-${tab.name}'),
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                color: AppColors.subtle,
                borderRadius: AppRadius.containerBorder,
              ),
              child: Icon(tab.icon, color: AppColors.textSecondary),
            ),
            const SizedBox(height: AppSpacing.md),
            Text(
              tab.label,
              style: AppTextStyles.title,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(
              '该模块将在后续步骤中实现。',
              style: AppTextStyles.body.copyWith(color: AppColors.textMuted),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}
