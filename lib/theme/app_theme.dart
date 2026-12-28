import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Corner radii. Nothing in the app chrome uses another value.
abstract final class AppRadius {
  static const s = 8.0;
  static const m = 12.0;
  static const l = 16.0;
  static const sheet = 20.0;
  static const pill = 999.0;
}

/// Spacing steps (4 pt grid). [page] is the side margin of every screen.
abstract final class AppSpace {
  static const xs = 4.0;
  static const s = 8.0;
  static const m = 12.0;
  static const l = 16.0;
  static const xl = 24.0;
  static const xxl = 32.0;
  static const page = 20.0;
}

/// Type scale. The face is the platform's own (SF / Roboto, with the system
/// Korean, Japanese and Chinese faces), so mixed scripts sit on one weight.
abstract final class AppType {
  static const largeTitle = TextStyle(
    fontSize: 30,
    height: 1.2,
    fontWeight: FontWeight.w700,
    letterSpacing: -0.4,
    color: AppTheme.ink,
  );
  static const title = TextStyle(
    fontSize: 20,
    height: 1.25,
    fontWeight: FontWeight.w700,
    letterSpacing: -0.2,
    color: AppTheme.ink,
  );
  static const headline = TextStyle(
    fontSize: 16,
    letterSpacing: 0,
    height: 1.3,
    fontWeight: FontWeight.w600,
    color: AppTheme.ink,
  );
  static const body = TextStyle(
    fontSize: 15,
    letterSpacing: 0,
    height: 1.4,
    fontWeight: FontWeight.w400,
    color: AppTheme.ink,
  );
  static const caption = TextStyle(
    fontSize: 13,
    letterSpacing: 0,
    height: 1.35,
    fontWeight: FontWeight.w400,
    color: AppTheme.muted,
  );

  /// Icon labels and dense numeric strips.
  static const micro = TextStyle(
    fontSize: 11,
    letterSpacing: 0,
    height: 1.2,
    fontWeight: FontWeight.w500,
    color: AppTheme.muted,
  );
}

/// App colours: neutral surfaces so the user's video is the only colourful
/// thing on screen, plus one [accent] for the main action and the selection.
abstract final class AppTheme {
  static const background = Color(0xFF0B0B0D);
  static const surface = Color(0xFF17171A);
  static const surfaceElevated = Color(0xFF242428);

  /// Editor preview stage around the canvas: a step lighter than the black
  /// canvas so the video's frame (what gets exported) reads at a glance.
  static const previewStage = Color(0xFF1E1E22);
  static const ink = Color(0xFFF5F5F7);
  static const muted = Color(0xFF9C9CA4);
  static const hairline = Color(0x17FFFFFF);

  /// Primary action and current selection. One filled use per screen.
  static const accent = Color(0xFFE5318F);

  /// Marks the one tool that does the work by itself (auto cut on the home
  /// screen): [accent] running into violet. Tints and icons, never a full fill.
  static const magic = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFFFF7AB8), Color(0xFF9B8CFF)],
  );
  static const danger = Color(0xFFFF453A);
  static const warning = Color(0xFFFFB340);
  static const success = Color(0xFF32D074);

  /// Timeline lanes: calm, and different enough to tell the kinds apart.
  static const laneText = Color(0xFF6A3559);
  static const laneSticker = Color(0xFF7A6128);
  static const laneEffect = Color(0xFF46408A);
  static const laneAudio = Color(0xFF14272B);
  static const laneAudioWave = Color(0xFF5FB0BA);
  static const laneAudioPeak = Color(0xFFB9E4E8);

  /// Status / navigation bars drawn over the dark app background: transparent,
  /// light icons, and no system scrim behind the 3-button navigation bar
  /// (Android otherwise lays a black band there, edge-to-edge since API 35).
  static const systemOverlay = SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    statusBarIconBrightness: Brightness.light,
    statusBarBrightness: Brightness.dark,
    systemNavigationBarColor: Colors.transparent,
    systemNavigationBarDividerColor: Colors.transparent,
    systemNavigationBarIconBrightness: Brightness.light,
    systemNavigationBarContrastEnforced: false,
  );

  static ThemeData dark() {
    const buttonText = TextStyle(
      fontSize: 16,
      fontWeight: FontWeight.w600,
      letterSpacing: 0,
    );
    final buttonShape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(AppRadius.m),
    );
    const buttonPadding = EdgeInsets.symmetric(horizontal: 20, vertical: 14);
    final scheme =
        ColorScheme.fromSeed(
          seedColor: accent,
          brightness: Brightness.dark,
        ).copyWith(
          primary: accent,
          onPrimary: Colors.white,
          secondary: ink,
          tertiary: muted,
          error: danger,
          surface: surface,
          onSurface: ink,
          onSurfaceVariant: muted,
          surfaceContainerLowest: background,
          surfaceContainerLow: surface,
          surfaceContainer: surface,
          surfaceContainerHigh: surfaceElevated,
          surfaceContainerHighest: surfaceElevated,
          outline: muted,
          outlineVariant: hairline,
          surfaceTint: Colors.transparent,
        );
    return ThemeData(
      brightness: Brightness.dark,
      useMaterial3: true,
      colorScheme: scheme,
      scaffoldBackgroundColor: background,
      splashFactory: InkSparkle.splashFactory,
      dividerTheme: const DividerThemeData(
        color: hairline,
        thickness: 1,
        space: 1,
      ),
      cardTheme: CardThemeData(
        color: surface,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.l),
        ),
      ),
      appBarTheme: const AppBarTheme(
        // AppBar re-applies the overlay per route; keep it on ours.
        systemOverlayStyle: systemOverlay,
        backgroundColor: background,
        foregroundColor: ink,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: true,
        titleTextStyle: AppType.headline,
      ),
      progressIndicatorTheme: const ProgressIndicatorThemeData(
        color: accent,
        linearTrackColor: hairline,
      ),
      textTheme: const TextTheme(
        titleLarge: AppType.title,
        titleMedium: AppType.headline,
        bodyLarge: AppType.body,
        bodyMedium: AppType.body,
        bodySmall: AppType.caption,
        labelLarge: buttonText,
        labelMedium: AppType.caption,
        labelSmall: AppType.micro,
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: accent,
          foregroundColor: Colors.white,
          disabledBackgroundColor: surfaceElevated,
          disabledForegroundColor: muted,
          padding: buttonPadding,
          textStyle: buttonText,
          shape: buttonShape,
        ),
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: ButtonStyle(
          backgroundColor: WidgetStateProperty.resolveWith(
            (states) =>
                states.contains(WidgetState.selected) ? ink : surfaceElevated,
          ),
          foregroundColor: WidgetStateProperty.resolveWith(
            (states) => states.contains(WidgetState.selected)
                ? background
                : states.contains(WidgetState.disabled)
                ? muted.withValues(alpha: 0.5)
                : ink,
          ),
          side: const WidgetStatePropertyAll(BorderSide.none),
          textStyle: WidgetStatePropertyAll(buttonText.copyWith(fontSize: 15)),
          minimumSize: const WidgetStatePropertyAll(Size(0, 46)),
          shape: WidgetStatePropertyAll(buttonShape),
        ),
      ),
      inputDecorationTheme: InputDecorationThemeData(
        hintStyle: AppType.body.copyWith(color: muted),
      ),
      // Secondary actions are quiet fills, not outlines.
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: ink,
          backgroundColor: surfaceElevated,
          side: BorderSide.none,
          padding: buttonPadding,
          textStyle: buttonText,
          shape: buttonShape,
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: ink,
          textStyle: buttonText.copyWith(fontSize: 15),
        ),
      ),
      iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(
          foregroundColor: ink,
          disabledForegroundColor: muted.withValues(alpha: 0.4),
        ),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: const WidgetStatePropertyAll(Colors.white),
        trackColor: WidgetStateProperty.resolveWith(
          (states) =>
              states.contains(WidgetState.selected) ? accent : surfaceElevated,
        ),
        trackOutlineColor: const WidgetStatePropertyAll(Colors.transparent),
      ),
      checkboxTheme: CheckboxThemeData(
        fillColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? accent
              : Colors.transparent,
        ),
        checkColor: const WidgetStatePropertyAll(Colors.white),
        side: const BorderSide(color: muted, width: 1.5),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(5)),
      ),
      sliderTheme: const SliderThemeData(
        trackHeight: 3,
        activeTrackColor: ink,
        inactiveTrackColor: surfaceElevated,
        thumbColor: Colors.white,
        overlayColor: hairline,
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: surfaceElevated,
        elevation: 0,
        titleTextStyle: AppType.headline.copyWith(fontSize: 17),
        contentTextStyle: AppType.body.copyWith(color: muted),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.sheet),
        ),
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: surface,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(
            top: Radius.circular(AppRadius.sheet),
          ),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        elevation: 0,
        backgroundColor: surfaceElevated,
        contentTextStyle: AppType.body.copyWith(fontSize: 14),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.m),
        ),
      ),
    );
  }
}
