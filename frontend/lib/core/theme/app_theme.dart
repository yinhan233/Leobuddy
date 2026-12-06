import 'package:flutter/material.dart';

import 'app_colors.dart';

abstract final class AppSpacing {
  static const double xxs = 4;
  static const double xs = 8;
  static const double sm = 12;
  static const double md = 16;
  static const double lg = 24;
  static const double xl = 32;
}

abstract final class AppRadius {
  static const double container = 12;
  static const double control = 8;

  static final containerBorder = BorderRadius.circular(container);
  static final controlBorder = BorderRadius.circular(control);
}

abstract final class AppTextStyles {
  static const _tabularFigures = [FontFeature.tabularFigures()];

  static const title = TextStyle(
    fontFamily: 'Inter',
    fontSize: 18,
    fontWeight: FontWeight.w600,
    color: AppColors.textPrimary,
    fontFeatures: _tabularFigures,
  );

  static const label = TextStyle(
    fontFamily: 'Inter',
    fontSize: 15,
    fontWeight: FontWeight.w500,
    color: AppColors.textPrimary,
    fontFeatures: _tabularFigures,
  );

  static const body = TextStyle(
    fontFamily: 'Inter',
    fontSize: 14,
    fontWeight: FontWeight.w400,
    height: 1.5,
    color: AppColors.textPrimary,
    fontFeatures: _tabularFigures,
  );

  static const caption = TextStyle(
    fontFamily: 'Inter',
    fontSize: 12,
    fontWeight: FontWeight.w400,
    color: AppColors.textSecondary,
    fontFeatures: _tabularFigures,
  );
}

abstract final class AppTheme {
  static ThemeData get light {
    const colorScheme = ColorScheme(
      brightness: Brightness.light,
      primary: AppColors.brand,
      onPrimary: AppColors.canvas,
      primaryContainer: AppColors.brandSubtle,
      onPrimaryContainer: AppColors.textPrimary,
      primaryFixed: AppColors.brandSubtle,
      primaryFixedDim: AppColors.brandBorder,
      onPrimaryFixed: AppColors.textPrimary,
      onPrimaryFixedVariant: AppColors.textSecondary,
      secondary: AppColors.brand,
      onSecondary: AppColors.canvas,
      secondaryContainer: AppColors.subtle,
      onSecondaryContainer: AppColors.textPrimary,
      secondaryFixed: AppColors.subtle,
      secondaryFixedDim: AppColors.border,
      onSecondaryFixed: AppColors.textPrimary,
      onSecondaryFixedVariant: AppColors.textSecondary,
      tertiary: AppColors.textSecondary,
      onTertiary: AppColors.canvas,
      tertiaryContainer: AppColors.subtle,
      onTertiaryContainer: AppColors.textPrimary,
      tertiaryFixed: AppColors.subtle,
      tertiaryFixedDim: AppColors.border,
      onTertiaryFixed: AppColors.textPrimary,
      onTertiaryFixedVariant: AppColors.textSecondary,
      error: AppColors.alert,
      onError: AppColors.canvas,
      errorContainer: AppColors.alertSubtle,
      onErrorContainer: AppColors.alert,
      surface: AppColors.canvas,
      onSurface: AppColors.textPrimary,
      surfaceDim: AppColors.subtle,
      surfaceBright: AppColors.canvas,
      surfaceContainerLowest: AppColors.canvas,
      surfaceContainerLow: AppColors.sidebar,
      surfaceContainer: AppColors.subtle,
      surfaceContainerHigh: AppColors.subtle,
      surfaceContainerHighest: AppColors.border,
      onSurfaceVariant: AppColors.textSecondary,
      outline: AppColors.border,
      outlineVariant: AppColors.border,
      shadow: AppColors.textPrimary,
      scrim: AppColors.textPrimary,
      inverseSurface: AppColors.textPrimary,
      onInverseSurface: AppColors.canvas,
      inversePrimary: AppColors.brandSubtle,
      surfaceTint: AppColors.canvas,
    );

    const textTheme = TextTheme(
      titleLarge: AppTextStyles.title,
      titleMedium: AppTextStyles.label,
      bodyMedium: AppTextStyles.body,
      bodySmall: AppTextStyles.caption,
      labelLarge: AppTextStyles.label,
      labelMedium: AppTextStyles.caption,
      labelSmall: AppTextStyles.caption,
    );

    final base = ThemeData(
      useMaterial3: true,
      brightness: Brightness.light,
      colorScheme: colorScheme,
      fontFamily: 'Inter',
      fontFamilyFallback: const [
        'PingFang SC',
        'HarmonyOS Sans SC',
        'Microsoft YaHei',
        'sans-serif',
      ],
      textTheme: textTheme,
      primaryTextTheme: textTheme,
      scaffoldBackgroundColor: AppColors.canvas,
      materialTapTargetSize: MaterialTapTargetSize.padded,
    );

    final controlOverlay = WidgetStateProperty.resolveWith<Color>((states) {
      if (states.contains(WidgetState.pressed) ||
          states.contains(WidgetState.focused)) {
        return AppColors.brandSubtle;
      }
      if (states.contains(WidgetState.hovered)) {
        return AppColors.brandSubtle;
      }
      return AppColors.canvas;
    });

    final primaryButtonStyle = ButtonStyle(
      backgroundColor: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.disabled)) {
          return AppColors.subtle;
        }
        if (states.contains(WidgetState.hovered) ||
            states.contains(WidgetState.pressed) ||
            states.contains(WidgetState.focused)) {
          return AppColors.brandHover;
        }
        return AppColors.brand;
      }),
      foregroundColor: WidgetStateProperty.resolveWith((states) {
        return states.contains(WidgetState.disabled)
            ? AppColors.textMuted
            : AppColors.canvas;
      }),
      overlayColor: const WidgetStatePropertyAll(AppColors.brandHover),
      elevation: const WidgetStatePropertyAll(0),
      minimumSize: const WidgetStatePropertyAll(Size(48, 48)),
      padding: const WidgetStatePropertyAll(
        EdgeInsets.symmetric(horizontal: AppSpacing.md),
      ),
      shape: WidgetStatePropertyAll(
        RoundedRectangleBorder(borderRadius: AppRadius.controlBorder),
      ),
      textStyle: const WidgetStatePropertyAll(AppTextStyles.label),
    );

    return base.copyWith(
      hoverColor: AppColors.brandSubtle,
      focusColor: AppColors.brandSubtle,
      highlightColor: AppColors.brandSubtle,
      splashColor: AppColors.brandSubtle,
      splashFactory: NoSplash.splashFactory,
      appBarTheme: const AppBarTheme(
        backgroundColor: AppColors.canvas,
        foregroundColor: AppColors.textPrimary,
        surfaceTintColor: AppColors.canvas,
        elevation: 0,
        scrolledUnderElevation: 0,
      ),
      cardTheme: base.cardTheme.copyWith(
        color: AppColors.canvas,
        surfaceTintColor: AppColors.canvas,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: AppRadius.containerBorder,
          side: const BorderSide(color: AppColors.border, width: 1),
        ),
      ),
      dividerTheme: const DividerThemeData(
        color: AppColors.border,
        thickness: 1,
        space: 1,
      ),
      iconTheme: const IconThemeData(
        color: AppColors.textSecondary,
        size: 18,
      ),
      primaryIconTheme: const IconThemeData(
        color: AppColors.textPrimary,
        size: 18,
      ),
      iconButtonTheme: IconButtonThemeData(
        style: ButtonStyle(
          foregroundColor:
              const WidgetStatePropertyAll(AppColors.textSecondary),
          backgroundColor: controlOverlay,
          overlayColor: const WidgetStatePropertyAll(AppColors.brandSubtle),
          elevation: const WidgetStatePropertyAll(0),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(style: primaryButtonStyle),
      elevatedButtonTheme: ElevatedButtonThemeData(style: primaryButtonStyle),
      bottomNavigationBarTheme: const BottomNavigationBarThemeData(
        backgroundColor: AppColors.canvas,
        selectedItemColor: AppColors.brand,
        unselectedItemColor: AppColors.textMuted,
        selectedIconTheme: IconThemeData(color: AppColors.brand, size: 18),
        unselectedIconTheme:
            IconThemeData(color: AppColors.textMuted, size: 18),
        selectedLabelStyle: AppTextStyles.caption,
        unselectedLabelStyle: AppTextStyles.caption,
        elevation: 0,
        type: BottomNavigationBarType.fixed,
        landscapeLayout: BottomNavigationBarLandscapeLayout.spread,
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: AppColors.canvas,
        indicatorColor: AppColors.brandSubtle,
        elevation: 0,
        height: 56,
        iconTheme: WidgetStateProperty.resolveWith((states) {
          return IconThemeData(
            color: states.contains(WidgetState.selected)
                ? AppColors.brand
                : AppColors.textMuted,
            size: 18,
          );
        }),
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          return AppTextStyles.caption.copyWith(
            color: states.contains(WidgetState.selected)
                ? AppColors.brand
                : AppColors.textMuted,
          );
        }),
      ),
      navigationRailTheme: const NavigationRailThemeData(
        backgroundColor: AppColors.sidebar,
        indicatorColor: AppColors.brandSubtle,
        selectedIconTheme: IconThemeData(color: AppColors.brand, size: 18),
        unselectedIconTheme:
            IconThemeData(color: AppColors.textMuted, size: 18),
        selectedLabelTextStyle: AppTextStyles.caption,
        unselectedLabelTextStyle: AppTextStyles.caption,
        elevation: 0,
        useIndicator: true,
      ),
      textSelectionTheme: const TextSelectionThemeData(
        cursorColor: AppColors.brand,
        selectionColor: AppColors.brandSubtle,
        selectionHandleColor: AppColors.brand,
      ),
      tooltipTheme: TooltipThemeData(
        decoration: BoxDecoration(
          color: AppColors.textPrimary,
          borderRadius: AppRadius.controlBorder,
        ),
        textStyle: AppTextStyles.caption.copyWith(color: AppColors.canvas),
      ),
    );
  }
}
