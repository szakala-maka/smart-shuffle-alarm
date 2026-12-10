import 'dart:async';

import 'package:dynamic_color/dynamic_color.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// Keeps the OS palette current when returning from wallpaper/appearance settings.
/// Uses a separate plugin channel, leaving alarm invalidation handling untouched.
class SystemColors extends StatefulWidget {
  const SystemColors({super.key, required this.builder});

  final Widget Function(ColorScheme light, ColorScheme dark) builder;

  @override
  State<SystemColors> createState() => _SystemColorsState();
}

class _SystemColorsState extends State<SystemColors>
    with WidgetsBindingObserver {
  ColorScheme? _light;
  ColorScheme? _dark;
  int _request = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(_load());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) unawaited(_load());
  }

  @override
  void didChangePlatformBrightness() => unawaited(_load());

  Future<void> _load() async {
    final request = ++_request;
    ColorScheme? light;
    ColorScheme? dark;
    try {
      final palette = await DynamicColorPlugin.getCorePalette();
      if (palette != null) {
        // dynamic_color exposes the legacy Flutter Material ColorScheme;
        // the app uses the extracted material_ui package. Copy OS roles without
        // regenerating its secondary/neutral colours from a brand seed.
        ColorScheme convert(Brightness brightness) {
          final colors = palette.toColorScheme(brightness: brightness);
          return ColorScheme(
            brightness: brightness,
            primary: colors.primary,
            onPrimary: colors.onPrimary,
            primaryContainer: colors.primaryContainer,
            onPrimaryContainer: colors.onPrimaryContainer,
            secondary: colors.secondary,
            onSecondary: colors.onSecondary,
            secondaryContainer: colors.secondaryContainer,
            onSecondaryContainer: colors.onSecondaryContainer,
            tertiary: colors.tertiary,
            onTertiary: colors.onTertiary,
            tertiaryContainer: colors.tertiaryContainer,
            onTertiaryContainer: colors.onTertiaryContainer,
            error: colors.error,
            onError: colors.onError,
            errorContainer: colors.errorContainer,
            onErrorContainer: colors.onErrorContainer,
            surface: colors.surface,
            onSurface: colors.onSurface,
            onSurfaceVariant: colors.onSurfaceVariant,
            surfaceDim: colors.surfaceDim,
            surfaceBright: colors.surfaceBright,
            surfaceContainerLowest: colors.surfaceContainerLowest,
            surfaceContainerLow: colors.surfaceContainerLow,
            surfaceContainer: colors.surfaceContainer,
            surfaceContainerHigh: colors.surfaceContainerHigh,
            surfaceContainerHighest: colors.surfaceContainerHighest,
            outline: colors.outline,
            outlineVariant: colors.outlineVariant,
            inverseSurface: colors.inverseSurface,
            onInverseSurface: colors.onInverseSurface,
            inversePrimary: colors.inversePrimary,
            surfaceTint: colors.primary,
            shadow: colors.shadow,
            scrim: colors.scrim,
          );
        }

        light = convert(Brightness.light);
        dark = convert(Brightness.dark);
      } else {
        final accent = await DynamicColorPlugin.getAccentColor();
        if (accent != null) {
          light = ColorScheme.fromSeed(seedColor: accent);
          dark = ColorScheme.fromSeed(
            seedColor: accent,
            brightness: Brightness.dark,
          );
        }
      }
    } on PlatformException {
      // Older OS versions can have no dynamic palette. Keep a readable fallback.
    } on MissingPluginException {
      // Also supports platform previews with no registered native plugins.
    }
    if (!mounted || request != _request) return;
    setState(() {
      _light = light;
      _dark = dark;
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(
    _light ?? ColorScheme.fromSeed(seedColor: const Color(0xFF007AFF)),
    _dark ??
        ColorScheme.fromSeed(
          seedColor: const Color(0xFF007AFF),
          brightness: Brightness.dark,
        ),
  );
}
