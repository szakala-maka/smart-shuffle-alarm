import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'core/presentation/providers.dart';
import 'core/presentation/routes.dart';
import 'core/presentation/widgets.dart';
import 'features/alarms/application/application.dart';
import 'features/alarms/domain/alarm.dart';
import 'features/alarms/presentation/active_alarm_screen.dart';
import 'features/alarms/presentation/alarm_editor.dart';
import 'features/alarms/presentation/alarms_page.dart';
import 'features/audio/presentation/sounds_page.dart';
import 'features/history/presentation/history_page.dart';
import 'features/settings/presentation/global_settings_editor.dart';
import 'features/settings/presentation/settings_page.dart';

export 'core/presentation/providers.dart';
export 'core/presentation/routes.dart';

/// [service] is caller-owned when injected (including disposal).
/// [onlineAudioBuilder] adds a discover action and the /sounds/online route.
/// That screen shares alarmServiceProvider and alarmSnapshotProvider with the UI.
class SmartShuffleApp extends StatelessWidget {
  const SmartShuffleApp({super.key, this.service, this.onlineAudioBuilder});
  final AlarmService? service;
  final WidgetBuilder? onlineAudioBuilder;
  @override
  Widget build(BuildContext context) => ProviderScope(
    overrides: [
      if (service != null) alarmServiceProvider.overrideWithValue(service!),
    ],
    child: _App(onlineAudioBuilder: onlineAudioBuilder),
  );
}

class _App extends ConsumerStatefulWidget {
  const _App({this.onlineAudioBuilder});
  final WidgetBuilder? onlineAudioBuilder;
  @override
  ConsumerState<_App> createState() => _AppState();
}

class _AppState extends ConsumerState<_App> {
  final _navigatorKey = GlobalKey<NavigatorState>();
  ThemeData _theme(Brightness brightness) {
    final colors = ColorScheme.fromSeed(
      seedColor: const Color(0xFF176B69),
      brightness: brightness,
      secondary: brightness == Brightness.light
          ? const Color(0xFF805600)
          : const Color(0xFFF3C461),
    );
    return ThemeData(
      colorScheme: colors,
      scaffoldBackgroundColor: brightness == Brightness.light
          ? const Color(0xFFF8F9F5)
          : const Color(0xFF111A19),
      appBarTheme: AppBarTheme(
        centerTitle: false,
        backgroundColor: Colors.transparent,
        scrolledUnderElevation: 0,
        systemOverlayStyle: brightness == Brightness.light
            ? SystemUiOverlayStyle.dark
            : SystemUiOverlayStyle.light,
      ),
      cardTheme: CardThemeData(
        elevation: 0,
        margin: const EdgeInsets.symmetric(vertical: 4),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      ),
      inputDecorationTheme: InputDecorationTheme(
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(16)),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 18,
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(48, 52),
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(48, 52),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
        ),
      ),
      visualDensity: VisualDensity.standard,
      materialTapTargetSize: MaterialTapTargetSize.padded,
    );
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(alarmSnapshotProvider, (previous, next) {
      if (previous?.asData?.value.activeEntry == null &&
          next.asData?.value.activeEntry != null) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) {
            _navigatorKey.currentState?.popUntil((route) => route.isFirst);
          }
        });
      }
    });
    final state = ref.watch(alarmSnapshotProvider);
    final theme = state.asData?.value.theme ?? 'system';
    return MaterialApp(
      navigatorKey: _navigatorKey,
      title: 'Smart Shuffle Alarm',
      debugShowCheckedModeBanner: false,
      theme: _theme(Brightness.light),
      darkTheme: _theme(Brightness.dark),
      themeMode: theme == 'dark'
          ? ThemeMode.dark
          : theme == 'light'
          ? ThemeMode.light
          : ThemeMode.system,
      onGenerateRoute: (settings) {
        if (settings.name == AppRoutes.onlineAudio &&
            widget.onlineAudioBuilder != null) {
          return MaterialPageRoute<void>(
            settings: settings,
            builder: widget.onlineAudioBuilder!,
          );
        }
        final snapshot = ref.read(alarmSnapshotProvider).asData?.value;
        if (snapshot == null) return null;
        if (settings.name == AppRoutes.alarmEditor) {
          return MaterialPageRoute<void>(
            settings: settings,
            builder: (_) => AlarmEditor(
              snapshot: snapshot,
              alarm: settings.arguments as Alarm?,
            ),
          );
        }
        if (settings.name == AppRoutes.globalSettings) {
          return MaterialPageRoute<void>(
            settings: settings,
            builder: (_) => GlobalSettingsEditor(snapshot: snapshot),
          );
        }
        return null;
      },
      home: state.when(
        loading: () => const Scaffold(
          body: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                CircularProgressIndicator(),
                SizedBox(height: 20),
                Text('Getting your mornings ready…'),
              ],
            ),
          ),
        ),
        error: (error, stack) => Scaffold(
          body: SafeArea(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 480),
                child: EmptyState(
                  icon: Icons.cloud_off_rounded,
                  title: 'Couldn’t open your alarms',
                  message: 'Your alarm library could not be loaded. Please try again.',
                  action: FilledButton.icon(
                    onPressed: () => ref.invalidate(alarmSnapshotProvider),
                    icon: const Icon(Icons.refresh),
                    label: const Text('Try again'),
                  ),
                ),
              ),
            ),
          ),
        ),
        data: (snapshot) => _Home(
          snapshot: snapshot,
          hasOnlineAudio: widget.onlineAudioBuilder != null,
        ),
      ),
    );
  }
}

class _Home extends ConsumerStatefulWidget {
  const _Home({required this.snapshot, required this.hasOnlineAudio});
  final AlarmSnapshot snapshot;
  final bool hasOnlineAudio;
  @override
  ConsumerState<_Home> createState() => _HomeState();
}

class _HomeState extends ConsumerState<_Home> with WidgetsBindingObserver {
  static const _nativeChannel = MethodChannel('org.smartshuffle/alarm');
  int _tab = 0;
  bool _refreshing = false;
  bool _refreshAgain = false;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _nativeChannel.setMethodCallHandler((call) async {
      if (call.method != 'alarmStateChanged') throw MissingPluginException();
      if (mounted) unawaited(_refresh());
      // This is an invalidation hint, not an RPC waiting for database/OS work.
      return null;
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _nativeChannel.setMethodCallHandler(null);
    _refreshAgain = false;
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(_refresh());
    }
  }

  Future<void> _refresh() async {
    if (!mounted) return;
    _refreshAgain = true;
    if (_refreshing) return;
    _refreshing = true;
    // Collapse a burst into one follow-up, retaining a signal that arrives
    // after an in-flight refresh has already read the old native state.
    try {
      do {
        _refreshAgain = false;
        await performAction(context, ref.read(alarmServiceProvider).refresh);
      } while (mounted && _refreshAgain);
    } finally {
      _refreshing = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    if (widget.snapshot.activeEntry != null) {
      return ActiveAlarmScreen(snapshot: widget.snapshot);
    }
    return Scaffold(
      appBar: AppBar(
        title: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.alarm_rounded,
              color: Theme.of(context).colorScheme.primary,
            ),
            const SizedBox(width: 10),
            const Flexible(
              child: Text(
                'Smart Shuffle',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Refresh alarms',
            onPressed: _refresh,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: SafeArea(
        bottom: false,
        // Keep scroll targets clear of the floating action button. Padding the
        // list's contents alone still lets ensureVisible/user scrolling place a
        // switch directly underneath the button on short screens.
        child: Padding(
          padding: EdgeInsets.only(bottom: _tab == 0 ? 80 : 0),
          child: switch (_tab) {
            0 => AlarmsPage(
              snapshot: widget.snapshot,
              openSettings: () => setState(() => _tab = 3),
            ),
            1 => SoundsPage(
              snapshot: widget.snapshot,
              openOnlineAudio: widget.hasOnlineAudio
                  ? () => Navigator.pushNamed(context, AppRoutes.onlineAudio)
                  : null,
            ),
            2 => HistoryPage(snapshot: widget.snapshot),
            _ => SettingsPage(snapshot: widget.snapshot),
          },
        ),
      ),
      floatingActionButton: _tab == 0
          ? FloatingActionButton.extended(
              onPressed: () =>
                  Navigator.pushNamed(context, AppRoutes.alarmEditor),
              tooltip: 'Add alarm',
              icon: const Icon(Icons.add),
              label: const Text('Add alarm'),
            )
          : null,
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: (index) => setState(() => _tab = index),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.alarm_outlined),
            selectedIcon: Icon(Icons.alarm_rounded),
            label: 'Alarms',
          ),
          NavigationDestination(
            icon: Icon(Icons.library_music_outlined),
            selectedIcon: Icon(Icons.library_music),
            label: 'Sounds',
          ),
          NavigationDestination(
            icon: Icon(Icons.history_outlined),
            selectedIcon: Icon(Icons.history),
            label: 'History',
          ),
          NavigationDestination(
            icon: Icon(Icons.settings_outlined),
            selectedIcon: Icon(Icons.settings),
            label: 'Settings',
          ),
        ],
      ),
    );
  }
}
