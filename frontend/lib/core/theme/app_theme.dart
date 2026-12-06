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
  static const double container = 20;
  static const double control = 14;
  static const double pill = 999;

  static final containerBorder = BorderRadius.circular(container);
  static final controlBorder = BorderRadius.circular(control);
  static final pillBorder = BorderRadius.circular(pill);
}

abstract final class AppShadows {
  static const card = [
    BoxShadow(
      color: Color(0x0A0F172A),
      blurRadius: 24,
      offset: Offset(0, 8),
    ),
    BoxShadow(
      color: Color(0x050F172A),
      blurRadius: 6,
      offset: Offset(0, 2),
    ),
  ];

  static const floating = [
    BoxShadow(
      color: Color(0x140071E3),
      blurRadius: 28,
      offset: Offset(0, 10),
    ),
  ];
}

abstract final class AppTextStyles {
  static const _tabularFigures = [FontFeature.tabularFigures()];

  static const display = TextStyle(
    fontFamily: 'Inter',
    fontSize: 26,
    fontWeight: FontWeight.w700,
    letterSpacing: -0.5,
    color: AppColors.textPrimary,
    fontFeatures: _tabularFigures,
  );

  static const title = TextStyle(
    fontFamily: 'Inter',
    fontSize: 21,
    fontWeight: FontWeight.w600,
    letterSpacing: -0.3,
    color: AppColors.textPrimary,
    fontFeatures: _tabularFigures,
  );

  static const label = TextStyle(
    fontFamily: 'Inter',
    fontSize: 17,
    fontWeight: FontWeight.w600,
    color: AppColors.textPrimary,
    fontFeatures: _tabularFigures,
  );

  static const body = TextStyle(
    fontFamily: 'Inter',
    fontSize: 16,
    fontWeight: FontWeight.w400,
    height: 1.55,
    color: AppColors.textPrimary,
    fontFeatures: _tabularFigures,
  );

  static const caption = TextStyle(
    fontFamily: 'Inter',
    fontSize: 14,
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
      onPrimary: AppColors.surface,
      primaryContainer: AppColors.brandSubtle,
      onPrimaryContainer: AppColors.textPrimary,
      primaryFixed: AppColors.brandSubtle,
      primaryFixedDim: AppColors.brandBorder,
      onPrimaryFixed: AppColors.textPrimary,
      onPrimaryFixedVariant: AppColors.textSecondary,
      secondary: AppColors.brand,
      onSecondary: AppColors.surface,
      secondaryContainer: AppColors.subtle,
      onSecondaryContainer: AppColors.textPrimary,
      secondaryFixed: AppColors.subtle,
      secondaryFixedDim: AppColors.border,
      onSecondaryFixed: AppColors.textPrimary,
      onSecondaryFixedVariant: AppColors.textSecondary,
      tertiary: AppColors.textSecondary,
      onTertiary: AppColors.surface,
      tertiaryContainer: AppColors.subtle,
      onTertiaryContainer: AppColors.textPrimary,
      tertiaryFixed: AppColors.subtle,
      tertiaryFixedDim: AppColors.border,
      onTertiaryFixed: AppColors.textPrimary,
      onTertiaryFixedVariant: AppColors.textSecondary,
      error: AppColors.alert,
      onError: AppColors.surface,
      errorContainer: AppColors.alertSubtle,
      onErrorContainer: AppColors.alert,
      surface: AppColors.surface,
      onSurface: AppColors.textPrimary,
      surfaceDim: AppColors.subtle,
      surfaceBright: AppColors.surface,
      surfaceContainerLowest: AppColors.surface,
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
      onInverseSurface: AppColors.surface,
      inversePrimary: AppColors.brandSubtle,
      surfaceTint: AppColors.surface,
    );

    const textTheme = TextTheme(
      headlineSmall: AppTextStyles.display,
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
          states.contains(WidgetState.focused) ||
          states.contains(WidgetState.hovered)) {
        return AppColors.brandSubtle;
      }
      return Colors.transparent;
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
            : AppColors.surface;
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
        backgroundColor: AppColors.surface,
        foregroundColor: AppColors.textPrimary,
        surfaceTintColor: AppColors.surface,
        elevation: 0,
        scrolledUnderElevation: 0,
      ),
      cardTheme: base.cardTheme.copyWith(
        color: AppColors.surface,
        surfaceTintColor: AppColors.surface,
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
        size: 20,
      ),
      primaryIconTheme: const IconThemeData(
        color: AppColors.textPrimary,
        size: 20,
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
        backgroundColor: AppColors.surface,
        selectedItemColor: AppColors.brand,
        unselectedItemColor: AppColors.textMuted,
        selectedIconTheme: IconThemeData(color: AppColors.brand, size: 22),
        unselectedIconTheme:
            IconThemeData(color: AppColors.textMuted, size: 22),
        selectedLabelStyle: AppTextStyles.caption,
        unselectedLabelStyle: AppTextStyles.caption,
        elevation: 0,
        type: BottomNavigationBarType.fixed,
        landscapeLayout: BottomNavigationBarLandscapeLayout.spread,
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
        textStyle: AppTextStyles.caption.copyWith(color: AppColors.surface),
      ),
    );
  }
}
