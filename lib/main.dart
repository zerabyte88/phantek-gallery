import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'app/router.dart';
import 'app/theme.dart';
import 'core/enums/trash_cleanup_interval.dart';
import 'core/localization/app_language.dart';
import 'core/localization/app_localizations.dart';
import 'core/models/settings_model.dart';
import 'core/providers/settings_provider.dart';
import 'core/services/app_identity_service.dart';
import 'core/services/app_lock_service.dart';
import 'core/services/license_service.dart';
import 'core/services/screen_keeper_service.dart';
import 'core/services/settings_service.dart';
import 'core/services/thumbnail_service.dart';
import 'core/services/trash_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Lock portrait orientation by default.
  await SystemChrome.setPreferredOrientations([
    DeviceOrientation.portraitUp,
    DeviceOrientation.portraitDown,
  ]);

  LicenseService.registerLicenses();
  await SettingsService.init();
  await ThumbnailService.init();

  final initialCleanup =
      SettingsService.instance.settings.autoTrashCleanup.inDays;
  if (initialCleanup != null) {
    TrashService().purgeExpired(maxDays: initialCleanup).catchError((_) {});
  }

  // High-capacity imageCache for fast swiping.
  PaintingBinding.instance.imageCache.maximumSizeBytes = 192 * 1024 * 1024;
  PaintingBinding.instance.imageCache.maximumSize = 500;

  runApp(const ProviderScope(child: PhantekGalleryApp()));
}

class PhantekGalleryApp extends ConsumerStatefulWidget {
  const PhantekGalleryApp({super.key});

  @override
  ConsumerState<PhantekGalleryApp> createState() => _PhantekGalleryAppState();
}

class _PhantekGalleryAppState extends ConsumerState<PhantekGalleryApp>
    with WidgetsBindingObserver {
  late bool _isLocked;
  DateTime? _backgroundedAt;
  bool _authInProgress = false;
  String? _lockStatusMessage;

  @override
  void initState() {
    super.initState();
    _isLocked = ref.read(settingsNotifierProvider).appLockEnabled;
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final settings = ref.read(settingsNotifierProvider);
      if (settings.secureScreen) {
        ScreenKeeperService.setSecure(true);
      }
      if (settings.appLauncherName != AppLauncherName.phantekGallery) {
        AppIdentityService.syncTaskLabel(settings.appLauncherName);
      }
      if (_isLocked) {
        _promptUnlock();
      }
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final settings = ref.read(settingsNotifierProvider);
    final appLockEnabled = settings.appLockEnabled;
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden) {
      if (appLockEnabled && !AppLockService.instance.isPromptActive) {
        _backgroundedAt ??= DateTime.now();
      }
    } else if (state == AppLifecycleState.resumed) {
      if (appLockEnabled) {
        final bgAt = _backgroundedAt;
        if (bgAt != null &&
            DateTime.now().difference(bgAt).inSeconds >=
                settings.appLockTimeoutSeconds &&
            !AppLockService.instance.isPromptActive &&
            !_isLocked) {
          setState(() {
            _isLocked = true;
            _lockStatusMessage = null;
          });
          _promptUnlock();
        }
      }
      _backgroundedAt = null;
    }
  }

  Future<void> _promptUnlock() async {
    if (_authInProgress || !mounted) return;
    _authInProgress = true;
    if (_lockStatusMessage != null) {
      setState(() => _lockStatusMessage = null);
    }
    try {
      final locale = ref.read(settingsNotifierProvider).language.locale ??
          const Locale('en');
      final loc = AppLocalizations(locale);
      final authenticated = await AppLockService.instance.authenticate(
        title: loc.appLockTitle,
        subtitle: loc.appLockAuthReason,
      );
      if (!mounted) return;
      if (authenticated) {
        setState(() {
          _isLocked = false;
          _lockStatusMessage = null;
        });
      } else {
        setState(() => _lockStatusMessage = loc.appLockCanceledHint);
      }
    } finally {
      _authInProgress = false;
    }
  }

  @override
  void didHaveMemoryPressure() {
    ThumbnailService.instance.trimMemory();
    PaintingBinding.instance.imageCache.clear();
    super.didHaveMemoryPressure();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<bool>(
      settingsNotifierProvider.select((s) => s.secureScreen),
      (_, secure) => ScreenKeeperService.setSecure(secure),
    );
    ref.listen<bool>(
      settingsNotifierProvider.select((s) => s.appLockEnabled),
      (_, enabled) {
        if (!enabled && _isLocked) {
          setState(() {
            _isLocked = false;
            _lockStatusMessage = null;
          });
        }
      },
    );

    final themeMode = ref.watch(
      settingsNotifierProvider.select((s) => s.themeMode),
    );
    final highContrast = ref.watch(
      settingsNotifierProvider.select((s) => s.highContrast),
    );
    final customAccentColor = ref.watch(
      settingsNotifierProvider.select((s) => s.customAccentColor),
    );
    final language = ref.watch(
      settingsNotifierProvider.select((s) => s.language),
    );
    final appLockEnabled = ref.watch(
      settingsNotifierProvider.select((s) => s.appLockEnabled),
    );
    final appLauncherName = ref.watch(
      settingsNotifierProvider.select((s) => s.appLauncherName),
    );

    final baseDarkTheme = switch (themeMode) {
      AppThemeMode.amoledMidnight => AppTheme.amoledMidnight,
      AppThemeMode.amoledSnowfall => AppTheme.amoledSnowfall,
      AppThemeMode.amoledSakura => AppTheme.amoledSakura,
      AppThemeMode.amoledPure ||
      AppThemeMode.system ||
      _ =>
        AppTheme.amoledPure,
    };

    final baseLightTheme = switch (themeMode) {
      AppThemeMode.light => AppTheme.light,
      AppThemeMode.cleanLight ||
      AppThemeMode.system ||
      _ =>
        AppTheme.cleanLight,
    };

    final darkTheme = AppTheme.applyCustomizations(
      baseDarkTheme,
      customAccentColor: customAccentColor,
      highContrast: highContrast,
    );
    final lightTheme = AppTheme.applyCustomizations(
      baseLightTheme,
      customAccentColor: customAccentColor,
      highContrast: highContrast,
    );

    final flutterThemeMode = switch (themeMode) {
      AppThemeMode.light || AppThemeMode.cleanLight => ThemeMode.light,
      AppThemeMode.system => ThemeMode.system,
      AppThemeMode.amoledSnowfall ||
      AppThemeMode.amoledMidnight ||
      AppThemeMode.amoledPure ||
      AppThemeMode.amoledSakura =>
        ThemeMode.dark,
    };

    return MaterialApp(
      navigatorKey: rootNavigatorKey,
      title: appLauncherName.label,
      debugShowCheckedModeBanner: false,
      locale: language.locale ?? const Locale('en'),
      supportedLocales: AppLanguage.supportedLocales,
      localizationsDelegates: const [
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      theme: lightTheme,
      darkTheme: darkTheme,
      themeMode: flutterThemeMode,
      onGenerateRoute: generateRoute,
      initialRoute: AppRoutes.gallery,
      builder: (context, child) {
        final showLock = _isLocked && appLockEnabled;
        return AnimatedTheme(
          data: Theme.of(context),
          duration: const Duration(milliseconds: 350),
          curve: Curves.easeInOut,
          child: Stack(
            children: [
              child ?? const SizedBox.shrink(),
              if (showLock)
                Positioned.fill(
                  child: _AppLockOverlay(
                    key: const ValueKey('app_lock_overlay'),
                    onUnlock: _promptUnlock,
                    statusMessage: _lockStatusMessage,
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

class _AppLockOverlay extends StatelessWidget {
  const _AppLockOverlay({
    super.key,
    required this.onUnlock,
    this.statusMessage,
  });

  final VoidCallback onUnlock;
  final String? statusMessage;

  void _handleUnlockTap() {
    HapticFeedback.lightImpact();
    onUnlock();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final hairline = cs.onSurface.withValues(alpha: 0.08);

    return Material(
      color: theme.scaffoldBackgroundColor,
      child: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 320),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Semantics(
                    button: true,
                    label: context.tr.unlock,
                    child: Material(
                      color: cs.surfaceContainer,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(20),
                        side: BorderSide(color: hairline, width: 1),
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: InkWell(
                        onTap: _handleUnlockTap,
                        child: SizedBox(
                          width: 72,
                          height: 72,
                          child: Icon(
                            Icons.fingerprint_rounded,
                            size: 32,
                            color: cs.onSurface,
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    context.tr.appLockAuthReason,
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: cs.onSurfaceVariant,
                      fontWeight: FontWeight.w400,
                      height: 1.45,
                    ),
                  ),
                  const SizedBox(height: 24),
                  FilledButton.tonal(
                    onPressed: _handleUnlockTap,
                    style: FilledButton.styleFrom(
                      backgroundColor: cs.surfaceContainer,
                      foregroundColor: cs.onSurface,
                      minimumSize: const Size(120, 48),
                      padding: const EdgeInsets.symmetric(horizontal: 24),
                      side: BorderSide(color: hairline, width: 1),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      textStyle: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    child: Text(context.tr.unlock),
                  ),
                  if (statusMessage != null && statusMessage!.isNotEmpty) ...[
                    const SizedBox(height: 16),
                    Text(
                      statusMessage!,
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: cs.onSurfaceVariant,
                        height: 1.4,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
