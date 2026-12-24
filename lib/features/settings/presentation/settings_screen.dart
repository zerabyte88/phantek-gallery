import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import '../../../core/services/translation/lm_studio_translation_engine.dart';
import '../../../core/localization/app_language.dart';
import '../../../core/localization/app_localizations.dart';
import '../../../core/models/settings_model.dart';
import '../../../core/enums/thumbnail_crop_style.dart';
import '../../../core/enums/timeline_grouping.dart';
import '../../../core/enums/trash_cleanup_interval.dart';
import '../../../core/enums/startup_screen.dart';
import '../../../core/enums/video_double_tap_action.dart';
import '../../../core/providers/media_provider.dart';
import '../../../core/providers/settings_provider.dart';
import '../../../core/services/app_identity_service.dart';
import '../../../core/services/app_lock_service.dart';
import '../../../core/services/folder_picker_service.dart';
import '../../../core/services/permission_service.dart';
import '../../../core/services/thumbnail_service.dart';
import '../../../core/services/translation/translation_models.dart';
import '../../../core/widgets/bouncy_tap.dart';
import 'widgets/developer_about_card.dart';
import 'widgets/modern_theme_grid.dart';
import 'widgets/translation_overlay_preview.dart';

class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen>
    with WidgetsBindingObserver {
  String _cacheSizeStr = 'Calculating...';
  CacheSizeBreakdown _cacheBreakdown = const CacheSizeBreakdown(
    thumbnailBytes: 0,
    previewBytes: 0,
    psdBytes: 0,
  );
  bool _hasManageStorage = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _loadCacheSize();
    _checkManageStoragePermission();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _checkManageStoragePermission();
      _loadCacheSize();
    }
  }

  Future<void> _checkManageStoragePermission() async {
    final granted =
        await PermissionService.instance.hasManageStoragePermission();
    if (mounted && _hasManageStorage != granted) {
      setState(() => _hasManageStorage = granted);
    }
  }

  Future<void> _loadCacheSize() async {
    final breakdown = await ThumbnailService.instance.getCacheSizeBreakdown();
    final sizeStr = ThumbnailService.formatBytes(breakdown.totalBytes);
    if (mounted) {
      setState(() {
        _cacheBreakdown = breakdown;
        _cacheSizeStr = sizeStr;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final settings = ref.watch(settingsNotifierProvider);

    void patch(SettingsModel Function(SettingsModel) fn) {
      ref.read(settingsNotifierProvider.notifier).update(fn);
    }

    const availableThemeModes = [
      AppThemeMode.system,
      AppThemeMode.cleanLight,
      AppThemeMode.light,
      AppThemeMode.amoledPure,
      AppThemeMode.amoledSnowfall,
      AppThemeMode.amoledMidnight,
      AppThemeMode.amoledSakura,
    ];

    return Scaffold(
      appBar: AppBar(
        leading: Navigator.of(context).canPop()
            ? BouncyTap(
                scaleDown: 0.88,
                child: IconButton(
                  icon: const Icon(Icons.arrow_back),
                  onPressed: () => Navigator.of(context).maybePop(),
                ),
              )
            : null,
        title: Text(
          context.tr.settings,
          style: const TextStyle(fontWeight: FontWeight.w600),
        ),
        centerTitle: false,
        scrolledUnderElevation: 0,
      ),
      body: Theme(
        data: Theme.of(context).copyWith(
          splashFactory: NoSplash.splashFactory,
          splashColor: Colors.transparent,
          highlightColor: Colors.transparent,
          hoverColor: Colors.transparent,
        ),
        child: ListView(
          cacheExtent: 600.0,
          padding: const EdgeInsets.only(top: 4, bottom: 32),
          children: [
            _SectionHeader(title: context.tr.appearance),
            _SettingsCard(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      BouncyTap(
                        scaleDown: 0.985,
                        onTap: () async {
                          final chosen = await _showModernThemeDialog(
                            context,
                            settings.themeMode,
                            availableThemeModes,
                          );
                          if (chosen != null) {
                            patch((s) => s.copyWith(themeMode: chosen));
                          }
                        },
                        child: Row(
                          children: [
                            Container(
                              width: 34,
                              height: 34,
                              decoration: BoxDecoration(
                                color: cs.surfaceContainerHighest
                                    .withValues(alpha: isDark ? 0.50 : 0.65),
                                borderRadius: BorderRadius.circular(9),
                              ),
                              child: Icon(
                                Icons.palette_outlined,
                                color: cs.onSurfaceVariant,
                                size: 18,
                              ),
                            ),
                            const SizedBox(width: 14),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    context.tr.theme,
                                    style: TextStyle(
                                      fontSize: 15,
                                      fontWeight: FontWeight.w500,
                                      color: cs.onSurface,
                                    ),
                                  ),
                                  const SizedBox(height: 1),
                                  Text(
                                    context.tr
                                        .themeModeLabel(settings.themeMode),
                                    style: TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w600,
                                      color: cs.primary,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Icon(
                              Icons.chevron_right_rounded,
                              size: 20,
                              color:
                                  cs.onSurfaceVariant.withValues(alpha: 0.38),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),
                      ModernThemeGrid(
                        currentTheme: settings.themeMode,
                        onThemeSelected: (chosen) {
                          patch((s) => s.copyWith(themeMode: chosen));
                        },
                      ),
                    ],
                  ),
                ),
                const _CardDivider(),
                _ModernTile(
                  icon: Icons.color_lens_outlined,
                  title: context.tr.customizeThemeColor,
                  subtitle: settings.customAccentColor == null
                      ? context.tr.themeColorDefault
                      : '#${(settings.customAccentColor! & 0xFFFFFF).toRadixString(16).toUpperCase().padLeft(6, '0')}',
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 20,
                        height: 20,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: settings.customAccentColor != null
                              ? Color(settings.customAccentColor!)
                              : cs.primary,
                          border: Border.all(
                            color: cs.onSurface.withValues(alpha: 0.24),
                            width: 1.2,
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Icon(
                        Icons.chevron_right_rounded,
                        size: 20,
                        color: cs.onSurfaceVariant.withValues(alpha: 0.38),
                      ),
                    ],
                  ),
                  onTap: () async {
                    final result = await _showCustomizeThemeColorDialog(
                      context,
                      currentColor: settings.customAccentColor,
                      fallbackColor: cs.primary,
                    );
                    if (result == null) return;
                    if (result == 0) {
                      patch((s) => s.copyWith(clearCustomAccentColor: true));
                    } else {
                      patch((s) => s.copyWith(customAccentColor: result));
                    }
                  },
                ),
                const _CardDivider(),
                _ModernSwitchTile(
                  icon: Icons.contrast_rounded,
                  title: context.tr.highContrast,
                  subtitle: context.tr.highContrastSubtitle,
                  value: settings.highContrast,
                  onChanged: (v) => patch((s) => s.copyWith(highContrast: v)),
                ),
                const _CardDivider(),
                _ModernTile(
                  key: const ValueKey('app_launcher_name_tile'),
                  icon: Icons.badge_outlined,
                  title: context.tr.appLauncherName,
                  subtitle: settings.appLauncherName.label,
                  onTap: () async {
                    final chosen = await _showAppLauncherNameDialog(
                      context,
                      currentValue: settings.appLauncherName,
                    );
                    if (chosen == null ||
                        chosen == settings.appLauncherName ||
                        !context.mounted) {
                      return;
                    }
                    final cs = Theme.of(context).colorScheme;
                    final confirmed = await showDialog<bool>(
                      context: context,
                      builder: (ctx) => AlertDialog(
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(20),
                        ),
                        title: Text(context.tr.appLauncherNameConfirmTitle),
                        content: Text(
                          context.tr.appLauncherNameConfirmBody(chosen.label),
                        ),
                        actions: [
                          TextButton(
                            onPressed: () => Navigator.of(ctx).pop(false),
                            child: Text(context.tr.cancel),
                          ),
                          FilledButton(
                            style: FilledButton.styleFrom(
                              backgroundColor: cs.primary,
                              foregroundColor: cs.onPrimary,
                            ),
                            onPressed: () => Navigator.of(ctx).pop(true),
                            child: Text(context.tr.save),
                          ),
                        ],
                      ),
                    );
                    if (confirmed != true || !context.mounted) return;
                    patch((s) => s.copyWith(appLauncherName: chosen));
                    await AppIdentityService.setAppName(chosen);
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(
                            context.tr.appLauncherNameApplied(chosen.label),
                            textAlign: TextAlign.center,
                          ),
                        ),
                      );
                    }
                  },
                ),
                const _CardDivider(),
                _ModernTile(
                  icon: Icons.translate_rounded,
                  title: context.tr.language,
                  subtitle: settings.language.nativeName,
                  onTap: () async {
                    final chosen = await _showModernLanguageDialog(
                      context,
                      settings.language,
                    );
                    if (chosen != null) {
                      patch((s) => s.copyWith(language: chosen));
                    }
                  },
                ),
              ],
            ),
            _SectionHeader(title: context.tr.gridAndLayout),
            _SettingsCard(
              children: [
                _ModernTile(
                  icon: Icons.grid_view_rounded,
                  leadingIcon: _GridPreviewIcon(
                    columns: settings.gridColumns,
                    isAlbum: false,
                    size: 18,
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                    compact: true,
                  ),
                  title: context.tr.gridColumns,
                  subtitle: context.tr.columnsCount(settings.gridColumns),
                  onTap: () async {
                    final chosen = await _showModernGridColumnsDialog(
                      context,
                      settings.gridColumns,
                      isAlbum: false,
                    );
                    if (chosen != null) {
                      patch((s) => s.copyWith(gridColumns: chosen));
                    }
                  },
                ),
                const _CardDivider(),
                _ModernTile(
                  icon: Icons.photo_library_outlined,
                  leadingIcon: _GridPreviewIcon(
                    columns: settings.albumGridColumns,
                    isAlbum: true,
                    size: 18,
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                    compact: true,
                  ),
                  title: context.tr.albumsGridColumns,
                  subtitle: context.tr.columnsCount(settings.albumGridColumns),
                  onTap: () async {
                    final chosen = await _showModernGridColumnsDialog(
                      context,
                      settings.albumGridColumns,
                      isAlbum: true,
                    );
                    if (chosen != null) {
                      patch((s) => s.copyWith(albumGridColumns: chosen));
                    }
                  },
                ),
                const _CardDivider(),
                _ModernTile(
                  icon: Icons.aspect_ratio_rounded,
                  title: context.tr.thumbnailCropStyle,
                  subtitle: context.tr
                      .thumbnailCropStyleLabel(settings.thumbnailCropStyle),
                  onTap: () async {
                    final chosen =
                        await _showModernOptionDialog<ThumbnailCropStyle>(
                      context,
                      title: context.tr.thumbnailCropStyle,
                      subtitle: context.tr.chooseVisualMode,
                      headerIcon: Icons.aspect_ratio_rounded,
                      currentValue: settings.thumbnailCropStyle,
                      options: [
                        _OptionItem(
                          value: ThumbnailCropStyle.square,
                          title: context.tr.cropSquare,
                          icon: Icons.crop_square_rounded,
                        ),
                        _OptionItem(
                          value: ThumbnailCropStyle.adaptive,
                          title: context.tr.cropAdaptive,
                          icon: Icons.aspect_ratio_rounded,
                        ),
                      ],
                    );
                    if (chosen != null) {
                      patch((s) => s.copyWith(thumbnailCropStyle: chosen));
                    }
                  },
                ),
                const _CardDivider(),
                _ModernTile(
                  icon: Icons.view_agenda_outlined,
                  title: context.tr.timelineGrouping,
                  subtitle: context.tr
                      .timelineGroupingLabel(settings.timelineGrouping),
                  onTap: () async {
                    final chosen =
                        await _showModernOptionDialog<TimelineGrouping>(
                      context,
                      title: context.tr.timelineGrouping,
                      subtitle: context.tr.chooseVisualMode,
                      headerIcon: Icons.view_agenda_outlined,
                      currentValue: settings.timelineGrouping,
                      options: [
                        _OptionItem(
                          value: TimelineGrouping.continuous,
                          title: context.tr.groupContinuous,
                          icon: Icons.view_agenda_outlined,
                        ),
                        _OptionItem(
                          value: TimelineGrouping.daily,
                          title: context.tr.groupDaily,
                          icon: Icons.calendar_today_outlined,
                        ),
                        _OptionItem(
                          value: TimelineGrouping.monthly,
                          title: context.tr.groupMonthly,
                          icon: Icons.calendar_month_outlined,
                        ),
                      ],
                    );
                    if (chosen != null) {
                      patch((s) => s.copyWith(timelineGrouping: chosen));
                    }
                  },
                ),
                const _CardDivider(),
                _ModernSwitchTile(
                  icon: Icons.badge_outlined,
                  title: context.tr.showDurationBadges,
                  subtitle: context.tr.showDurationBadgesSubtitle,
                  value: settings.showBadges,
                  onChanged: (v) => patch((s) => s.copyWith(showBadges: v)),
                ),
              ],
            ),
            _SectionHeader(title: context.tr.playback),
            _SettingsCard(
              children: [
                _ModernSwitchTile(
                  icon: Icons.play_circle_outline_rounded,
                  title: context.tr.autoPlayVideo,
                  subtitle: context.tr.autoPlayVideoSubtitle,
                  value: settings.autoPlayVideo,
                  onChanged: (v) => patch((s) => s.copyWith(autoPlayVideo: v)),
                ),
                const _CardDivider(),
                _ModernSwitchTile(
                  icon: Icons.volume_off_outlined,
                  title: context.tr.startMuted,
                  subtitle: context.tr.startMutedDesc,
                  value: settings.startMuted,
                  onChanged: (v) => patch((s) => s.copyWith(startMuted: v)),
                ),
                const _CardDivider(),
                _ModernTile(
                  icon: Icons.touch_app_outlined,
                  title: context.tr.videoDoubleTapAction,
                  subtitle: context.tr
                      .videoDoubleTapActionLabel(settings.videoDoubleTapAction),
                  onTap: () async {
                    final chosen =
                        await _showModernOptionDialog<VideoDoubleTapAction>(
                      context,
                      title: context.tr.videoDoubleTapAction,
                      subtitle: context.tr.playback,
                      headerIcon: Icons.touch_app_outlined,
                      currentValue: settings.videoDoubleTapAction,
                      options: [
                        _OptionItem(
                          value: VideoDoubleTapAction.smart,
                          title: context.tr.doubleTapActionSmart,
                          icon: Icons.auto_awesome_rounded,
                        ),
                        _OptionItem(
                          value: VideoDoubleTapAction.seekOnly,
                          title: context.tr.doubleTapActionSeekOnly,
                          icon: Icons.fast_forward_rounded,
                        ),
                        _OptionItem(
                          value: VideoDoubleTapAction.zoomOnly,
                          title: context.tr.doubleTapActionZoomOnly,
                          icon: Icons.zoom_in_rounded,
                        ),
                      ],
                    );
                    if (chosen != null) {
                      patch((s) => s.copyWith(videoDoubleTapAction: chosen));
                    }
                  },
                ),
                const _CardDivider(),
                _ModernSliderTile(
                  icon: Icons.fast_forward_rounded,
                  title: context.tr.doubleTapSeek,
                  valueLabel:
                      context.tr.secondsCount(settings.doubleTapSeekInterval),
                  value: settings.doubleTapSeekInterval.toDouble(),
                  min: 5,
                  max: 60,
                  divisions: 11,
                  onChanged: (v) {
                    HapticFeedback.selectionClick();
                    patch((s) => s.copyWith(doubleTapSeekInterval: v.round()));
                  },
                ),
                const _CardDivider(),
                _ModernSwitchTile(
                  icon: Icons.replay_rounded,
                  title: context.tr.resumeVideoPlayback,
                  subtitle: context.tr.resumeVideoPlaybackDesc,
                  value: settings.resumeVideoPlayback,
                  onChanged: (v) =>
                      patch((s) => s.copyWith(resumeVideoPlayback: v)),
                ),
                const _CardDivider(),
                _ModernSwitchTile(
                  icon: Icons.memory_rounded,
                  title: context.tr.hardwareAcceleration,
                  subtitle: context.tr.hardwareAccelerationSubtitle,
                  value: settings.hardwareAcceleration,
                  onChanged: (v) =>
                      patch((s) => s.copyWith(hardwareAcceleration: v)),
                ),
              ],
            ),
            _SectionHeader(title: context.tr.displayAndSlideshow),
            _SettingsCard(
              children: [
                _ModernSwitchTile(
                  icon: Icons.brightness_high_rounded,
                  title: context.tr.maxBrightnessOnMedia,
                  subtitle: context.tr.maxBrightnessOnMediaDesc,
                  value: settings.maxBrightnessOnMedia,
                  onChanged: (v) =>
                      patch((s) => s.copyWith(maxBrightnessOnMedia: v)),
                ),
                const _CardDivider(),
                _ModernSwitchTile(
                  icon: Icons.light_mode_outlined,
                  title: context.tr.keepScreenOn,
                  subtitle: context.tr.keepScreenOnSubtitle,
                  value: settings.keepScreenOn,
                  onChanged: (v) => patch((s) => s.copyWith(keepScreenOn: v)),
                ),
                const _CardDivider(),
                _ModernSliderTile(
                  icon: Icons.slideshow_rounded,
                  title: context.tr.slideshowInterval,
                  valueLabel:
                      context.tr.secondsCount(settings.slideshowInterval),
                  value: settings.slideshowInterval.toDouble(),
                  min: 1,
                  max: 10,
                  divisions: 9,
                  onChanged: (v) {
                    HapticFeedback.selectionClick();
                    patch((s) => s.copyWith(slideshowInterval: v.round()));
                  },
                ),
              ],
            ),
            _SectionHeader(title: context.tr.browsingAndNavigation),
            _SettingsCard(
              children: [
                _ModernTile(
                  icon: Icons.home_outlined,
                  title: context.tr.startupScreen,
                  subtitle:
                      context.tr.startupScreenLabel(settings.startupScreen),
                  onTap: () async {
                    final chosen = await _showModernOptionDialog<StartupScreen>(
                      context,
                      title: context.tr.startupScreen,
                      subtitle: context.tr.browsingAndNavigation,
                      headerIcon: Icons.home_outlined,
                      currentValue: settings.startupScreen,
                      options: [
                        _OptionItem(
                          value: StartupScreen.all,
                          title: context.tr.all,
                          icon: Icons.grid_view_rounded,
                        ),
                        _OptionItem(
                          value: StartupScreen.photosOnly,
                          title: context.tr.photos,
                          icon: Icons.photo_outlined,
                        ),
                        _OptionItem(
                          value: StartupScreen.videosOnly,
                          title: context.tr.videos,
                          icon: Icons.videocam_outlined,
                        ),
                        _OptionItem(
                          value: StartupScreen.albums,
                          title: context.tr.albums,
                          icon: Icons.photo_library_outlined,
                        ),
                      ],
                    );
                    if (chosen != null) {
                      patch((s) => s.copyWith(startupScreen: chosen));
                    }
                  },
                ),
                const _CardDivider(),
                _ModernSwitchTile(
                  icon: Icons.filter_alt_outlined,
                  title: context.tr.filterSmallImages,
                  subtitle: context.tr.filterSmallImagesDesc,
                  value: settings.filterSmallImages,
                  onChanged: (v) =>
                      patch((s) => s.copyWith(filterSmallImages: v)),
                ),
                const _CardDivider(),
                _ModernSwitchTile(
                  icon: Icons.visibility_outlined,
                  title: context.tr.showHiddenFiles,
                  subtitle: context.tr.showHiddenFilesDesc,
                  value: settings.showHiddenFiles,
                  onChanged: (v) =>
                      patch((s) => s.copyWith(showHiddenFiles: v)),
                ),
                const _CardDivider(),
                _ModernTile(
                  icon: Icons.folder_off_outlined,
                  title: context.tr.excludedFolders,
                  subtitle: context.tr.excludedFoldersDescription,
                  onTap: () =>
                      _showExcludedFoldersDialog(context, ref, settings),
                ),
              ],
            ),
            _SectionHeader(title: context.tr.storageAndCache),
            _SettingsCard(
              children: [
                _ModernSwitchTile(
                  icon: Icons.delete_outline_rounded,
                  title: context.tr.trashBin,
                  subtitle: context.tr.trashBinSubtitle,
                  value: settings.enableTrash,
                  onChanged: (v) => patch((s) => s.copyWith(enableTrash: v)),
                ),
                const _CardDivider(),
                _ModernTile(
                  icon: Icons.auto_delete_outlined,
                  title: context.tr.autoTrashCleanup,
                  subtitle: context.tr
                      .trashCleanupIntervalLabel(settings.autoTrashCleanup),
                  onTap: () async {
                    final chosen =
                        await _showModernOptionDialog<TrashCleanupInterval>(
                      context,
                      title: context.tr.autoTrashCleanup,
                      subtitle: context.tr.storageAndCache,
                      headerIcon: Icons.auto_delete_outlined,
                      currentValue: settings.autoTrashCleanup,
                      options: [
                        _OptionItem(
                          value: TrashCleanupInterval.never,
                          title: context.tr.cleanupNever,
                          icon: Icons.block_rounded,
                        ),
                        _OptionItem(
                          value: TrashCleanupInterval.days7,
                          title: context.tr.cleanup7Days,
                          icon: Icons.schedule_rounded,
                        ),
                        _OptionItem(
                          value: TrashCleanupInterval.days14,
                          title: context.tr.cleanup14Days,
                          icon: Icons.schedule_rounded,
                        ),
                        _OptionItem(
                          value: TrashCleanupInterval.days30,
                          title: context.tr.cleanup30Days,
                          icon: Icons.schedule_rounded,
                        ),
                      ],
                    );
                    if (chosen != null) {
                      patch((s) => s.copyWith(autoTrashCleanup: chosen));
                    }
                  },
                ),
                const _CardDivider(),
                _ModernTile(
                  icon: Icons.cleaning_services_rounded,
                  title: context.tr.clearThumbnailCache,
                  subtitle: context.tr.diskSize(_cacheSizeStr),
                  onTap: () async {
                    final confirmed = await showDialog<bool>(
                      context: context,
                      builder: (ctx) {
                        final dTheme = Theme.of(ctx);
                        final dCs = dTheme.colorScheme;
                        final dIsDark = dTheme.brightness == Brightness.dark;
                        return AlertDialog(
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(20),
                            side: BorderSide(
                              color: dCs.outlineVariant
                                  .withValues(alpha: dIsDark ? 0.12 : 0.18),
                              width: 1,
                            ),
                          ),
                          title: Text(
                            context.tr.clearThumbnailCache,
                            style: TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.w600,
                              color: dCs.onSurface,
                            ),
                          ),
                          content: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                context.tr.clearCacheConfirm,
                                style: TextStyle(
                                  fontSize: 13.5,
                                  color: dCs.onSurfaceVariant,
                                  height: 1.4,
                                ),
                              ),
                              const SizedBox(height: 14),
                              Container(
                                padding: const EdgeInsets.all(12),
                                decoration: BoxDecoration(
                                  color: dCs.surfaceContainerHighest
                                      .withValues(alpha: dIsDark ? 0.35 : 0.55),
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(
                                    color: dCs.outlineVariant
                                        .withValues(alpha: 0.2),
                                  ),
                                ),
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    _CacheBreakdownRow(
                                      label: context.tr.cacheThumbnails,
                                      sizeText: ThumbnailService.formatBytes(
                                          _cacheBreakdown.thumbnailBytes),
                                    ),
                                    const SizedBox(height: 6),
                                    _CacheBreakdownRow(
                                      label: context.tr.cacheScreenPreviews,
                                      sizeText: ThumbnailService.formatBytes(
                                          _cacheBreakdown.previewBytes),
                                    ),
                                    const SizedBox(height: 6),
                                    _CacheBreakdownRow(
                                      label: context.tr.cachePsdPreviews,
                                      sizeText: ThumbnailService.formatBytes(
                                          _cacheBreakdown.psdBytes),
                                    ),
                                    Divider(
                                      height: 16,
                                      thickness: 1,
                                      color: dCs.outlineVariant
                                          .withValues(alpha: 0.25),
                                    ),
                                    _CacheBreakdownRow(
                                      label: context.tr.cacheTotal,
                                      sizeText: ThumbnailService.formatBytes(
                                          _cacheBreakdown.totalBytes),
                                      bold: true,
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                          actionsAlignment: MainAxisAlignment.spaceBetween,
                          actionsPadding: const EdgeInsets.symmetric(
                              horizontal: 16, vertical: 12),
                          actions: [
                            TextButton(
                              style: TextButton.styleFrom(
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                padding: const EdgeInsets.symmetric(
                                    vertical: 10, horizontal: 16),
                              ),
                              onPressed: () => Navigator.pop(ctx, false),
                              child: Text(context.tr.cancel),
                            ),
                            FilledButton(
                              style: FilledButton.styleFrom(
                                backgroundColor: dCs.primary,
                                foregroundColor: dCs.onPrimary,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                padding: const EdgeInsets.symmetric(
                                    vertical: 10, horizontal: 16),
                              ),
                              onPressed: () => Navigator.pop(ctx, true),
                              child: Text(context.tr.clearCache),
                            ),
                          ],
                        );
                      },
                    );
                    if (confirmed == true) {
                      await ThumbnailService.instance.clearAll();
                      await _loadCacheSize();
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(
                              context.tr.cacheCleared,
                              textAlign: TextAlign.center,
                            ),
                          ),
                        );
                      }
                    }
                  },
                ),
              ],
            ),
            _SectionHeader(title: context.tr.mangaTranslation),
            _SettingsCard(
              children: [
                _ModernTile(
                  icon: Icons.dns_outlined,
                  title: context.tr.lmStudioConfigTitle,
                  subtitle: settings.lmStudioModel.isNotEmpty
                      ? '${settings.lmStudioModel} (${settings.lmStudioServerUrl})'
                      : settings.lmStudioServerUrl,
                  onTap: () =>
                      _showLmStudioConfigDialog(context, ref, settings),
                ),
                const _CardDivider(),
                _ModernTile(
                  icon: Icons.subtitles_outlined,
                  title: context.tr.translationOverlaySettings,
                  subtitle:
                      '${context.tr.overlayStyleLabel(settings.translationOverlayStyle)} · ${(settings.translationFontScale * 100).round()}%',
                  onTap: () => _showTranslationOverlayDialog(context, ref),
                ),
              ],
            ),
            _SectionHeader(title: context.tr.privacyAndSecurity),
            _SettingsCard(
              children: [
                _ModernSwitchTile(
                  icon: Icons.fingerprint_rounded,
                  title: context.tr.appLock,
                  subtitle: context.tr.appLockDesc,
                  value: settings.appLockEnabled,
                  onChanged: (v) async {
                    if (v) {
                      final available =
                          await AppLockService.instance.isDeviceAuthAvailable();
                      if (!available) {
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                context.tr.appLockUnavailable,
                                textAlign: TextAlign.center,
                              ),
                            ),
                          );
                        }
                        return;
                      }
                    }
                    if (!context.mounted) return;
                    final ok = await AppLockService.instance.authenticate(
                      title: context.tr.appLockTitle,
                      subtitle: context.tr.appLockToggleReason,
                    );
                    if (ok) {
                      patch((s) => s.copyWith(appLockEnabled: v));
                    }
                  },
                ),
                if (settings.appLockEnabled) ...[
                  const _CardDivider(),
                  _ModernTile(
                    icon: Icons.timer_outlined,
                    title: context.tr.appLockTimeout,
                    subtitle: context.tr
                        .appLockTimeoutLabel(settings.appLockTimeoutSeconds),
                    onTap: () async {
                      final chosen = await _showModernOptionDialog<int>(
                        context,
                        title: context.tr.appLockTimeout,
                        subtitle: context.tr.privacyAndSecurity,
                        headerIcon: Icons.timer_outlined,
                        currentValue: settings.appLockTimeoutSeconds,
                        options: [
                          _OptionItem(
                            value: 0,
                            title: context.tr.appLockTimeoutImmediate,
                            icon: Icons.flash_on_rounded,
                          ),
                          _OptionItem(
                            value: 30,
                            title: context.tr.appLockTimeout30s,
                            icon: Icons.schedule_rounded,
                          ),
                          _OptionItem(
                            value: 60,
                            title: context.tr.appLockTimeout1m,
                            icon: Icons.schedule_rounded,
                          ),
                          _OptionItem(
                            value: 300,
                            title: context.tr.appLockTimeout5m,
                            icon: Icons.schedule_rounded,
                          ),
                        ],
                      );
                      if (chosen != null) {
                        patch((s) => s.copyWith(appLockTimeoutSeconds: chosen));
                      }
                    },
                  ),
                ],
                const _CardDivider(),
                _ModernSwitchTile(
                  icon: Icons.security_rounded,
                  title: context.tr.secureScreen,
                  subtitle: context.tr.secureScreenDesc,
                  value: settings.secureScreen,
                  onChanged: (v) => patch((s) => s.copyWith(secureScreen: v)),
                ),
                const _CardDivider(),
                _ModernTile(
                  icon: _hasManageStorage
                      ? Icons.verified_user_rounded
                      : Icons.folder_shared_outlined,
                  iconColor: _hasManageStorage ? const Color(0xFF10B981) : null,
                  title: context.tr.allFilesAccess,
                  subtitle: _hasManageStorage
                      ? context.tr.allFilesGranted
                      : context.tr.allFilesAccessSubtitle,
                  trailing: _hasManageStorage
                      ? const Icon(
                          Icons.check_circle_rounded,
                          size: 18,
                          color: Color(0xFF10B981),
                        )
                      : null,
                  onTap: () async {
                    if (_hasManageStorage) {
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(
                              context.tr.allFilesGranted,
                              textAlign: TextAlign.center,
                            ),
                          ),
                        );
                      }
                      return;
                    }
                    final granted =
                        await PermissionService.instance.requestManageStorage();
                    await _checkManageStoragePermission();
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(
                            granted
                                ? context.tr.allFilesGranted
                                : context.tr.allFilesNotGranted,
                            textAlign: TextAlign.center,
                          ),
                        ),
                      );
                    }
                  },
                ),
              ],
            ),
            const DeveloperAboutCard(),
          ],
        ),
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({
    required this.title,
  });

  final String title;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 22, 20, 8),
      child: Text(
        title,
        style: TextStyle(
          fontSize: 12.5,
          fontWeight: FontWeight.w600,
          letterSpacing: 0.6,
          color: cs.onSurfaceVariant,
        ),
      ),
    );
  }
}

class _SettingsCard extends StatelessWidget {
  const _SettingsCard({required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 0),
      decoration: BoxDecoration(
        color: isDark ? cs.surfaceContainerLow : cs.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: cs.outlineVariant.withValues(alpha: isDark ? 0.12 : 0.18),
          width: 1,
        ),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: children,
        ),
      ),
    );
  }
}

class _ModernTile extends StatelessWidget {
  const _ModernTile({
    super.key,
    required this.icon,
    this.leadingIcon,
    this.iconColor,
    required this.title,
    this.subtitle,
    this.trailing,
    this.onTap,
  });

  final IconData icon;
  final Widget? leadingIcon;
  final Color? iconColor;
  final String title;
  final String? subtitle;
  final Widget? trailing;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;

    return BouncyTap(
      scaleDown: onTap != null ? 0.985 : 1.0,
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 52),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: Row(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: iconColor != null
                      ? iconColor!.withValues(alpha: isDark ? 0.14 : 0.10)
                      : cs.surfaceContainerHighest
                          .withValues(alpha: isDark ? 0.50 : 0.65),
                  borderRadius: BorderRadius.circular(9),
                ),
                child: Center(
                  child: leadingIcon ??
                      Icon(
                        icon,
                        color: iconColor ?? cs.onSurfaceVariant,
                        size: 18,
                      ),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w500,
                        color: cs.onSurface,
                      ),
                    ),
                    if (subtitle != null) ...[
                      const SizedBox(height: 2),
                      Text(
                        subtitle!,
                        style: TextStyle(
                          fontSize: 12.5,
                          color: cs.onSurfaceVariant,
                          height: 1.25,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              if (trailing != null) ...[
                const SizedBox(width: 8),
                trailing!,
              ] else if (onTap != null) ...[
                const SizedBox(width: 8),
                Icon(
                  Icons.chevron_right_rounded,
                  size: 20,
                  color: cs.onSurfaceVariant.withValues(alpha: 0.38),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _ModernSwitchTile extends StatelessWidget {
  const _ModernSwitchTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.value,
    required this.onChanged,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;

    return BouncyTap(
      scaleDown: 0.99,
      onTap: () => onChanged(!value),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 52),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: Row(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: cs.surfaceContainerHighest
                      .withValues(alpha: isDark ? 0.50 : 0.65),
                  borderRadius: BorderRadius.circular(9),
                ),
                child: Icon(
                  icon,
                  color: cs.onSurfaceVariant,
                  size: 18,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w500,
                        color: cs.onSurface,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: TextStyle(
                        fontSize: 12.5,
                        color: cs.onSurfaceVariant,
                        height: 1.25,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Switch(
                value: value,
                onChanged: onChanged,
                trackColor: WidgetStateProperty.resolveWith((states) {
                  if (states.contains(WidgetState.selected)) {
                    return cs.primary;
                  }
                  return Colors.transparent;
                }),
                trackOutlineColor: WidgetStateProperty.resolveWith((states) {
                  if (states.contains(WidgetState.selected)) {
                    return Colors.transparent;
                  }
                  return cs.onSurfaceVariant
                      .withValues(alpha: isDark ? 0.38 : 0.35);
                }),
                trackOutlineWidth: const WidgetStatePropertyAll(1.5),
                thumbColor: WidgetStateProperty.resolveWith((states) {
                  if (states.contains(WidgetState.selected)) {
                    return isDark ? Colors.white : cs.onPrimary;
                  }
                  return cs.onSurfaceVariant
                      .withValues(alpha: isDark ? 0.85 : 0.65);
                }),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ModernSliderTile extends StatelessWidget {
  const _ModernSliderTile({
    required this.icon,
    required this.title,
    required this.valueLabel,
    required this.value,
    required this.min,
    required this.max,
    required this.divisions,
    required this.onChanged,
  });

  final IconData icon;
  final String title;
  final String valueLabel;
  final double value;
  final double min;
  final double max;
  final int divisions;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: cs.surfaceContainerHighest
                      .withValues(alpha: isDark ? 0.50 : 0.65),
                  borderRadius: BorderRadius.circular(9),
                ),
                child: Icon(
                  icon,
                  color: cs.onSurfaceVariant,
                  size: 18,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Text(
                  title,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w500,
                    color: cs.onSurface,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: cs.surfaceContainerHighest
                      .withValues(alpha: isDark ? 0.6 : 0.7),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  valueLabel,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    fontFeatures: const [FontFeature.tabularFigures()],
                    color: cs.onSurface,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          SliderTheme(
            data: SliderTheme.of(context).copyWith(
              activeTrackColor: cs.primary,
              inactiveTrackColor:
                  cs.outlineVariant.withValues(alpha: isDark ? 0.25 : 0.35),
              thumbColor: cs.primary,
              overlayColor: cs.primary.withValues(alpha: 0.12),
              trackHeight: 3.0,
              thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6),
              overlayShape: const RoundSliderOverlayShape(overlayRadius: 14),
            ),
            child: Slider(
              value: value.clamp(min, max),
              min: min,
              max: max,
              divisions: divisions,
              onChanged: onChanged,
            ),
          ),
        ],
      ),
    );
  }
}

class _CardDivider extends StatelessWidget {
  const _CardDivider();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;

    return Divider(
      height: 1,
      thickness: 1,
      indent: 64,
      endIndent: 0,
      color: cs.outlineVariant.withValues(alpha: isDark ? 0.12 : 0.18),
    );
  }
}

Future<void> _showLmStudioConfigDialog(
  BuildContext context,
  WidgetRef ref,
  SettingsModel settings,
) async {
  final urlController = TextEditingController(text: settings.lmStudioServerUrl);
  final keyController = TextEditingController(text: settings.lmStudioApiKey);
  final modelController = TextEditingController(text: settings.lmStudioModel);

  bool isTesting = false;
  String? testMessage;
  bool? testSuccess;
  List<String> discoveredModels = [];

  await showDialog<void>(
    context: context,
    builder: (ctx) {
      final dTheme = Theme.of(ctx);
      final cs = dTheme.colorScheme;
      final isDark = dTheme.brightness == Brightness.dark;

      return StatefulBuilder(
        builder: (ctx, setSt) {
          return AlertDialog(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
              side: BorderSide(
                color:
                    cs.outlineVariant.withValues(alpha: isDark ? 0.12 : 0.18),
                width: 1,
              ),
            ),
            title: Row(
              children: [
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: cs.primary.withValues(alpha: isDark ? 0.14 : 0.10),
                    borderRadius: BorderRadius.circular(9),
                  ),
                  child: Icon(Icons.dns_outlined, color: cs.primary, size: 20),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    context.tr.lmStudioConfigTitle,
                    style: const TextStyle(
                        fontSize: 16, fontWeight: FontWeight.w600),
                  ),
                ),
              ],
            ),
            content: SizedBox(
              width: double.maxFinite,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    TextField(
                      controller: urlController,
                      decoration: InputDecoration(
                        labelText: context.tr.serverUrl,
                        hintText: 'https://api.openai.com/v1',
                        prefixIcon: const Icon(Icons.link_rounded),
                        isDense: true,
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: modelController,
                      decoration: InputDecoration(
                        labelText: context.tr.modelIdentifier,
                        hintText: 'gpt-4o-mini / qwen2.5-7b-instruct',
                        prefixIcon: const Icon(Icons.smart_toy_outlined),
                        isDense: true,
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: keyController,
                      obscureText: true,
                      decoration: InputDecoration(
                        labelText: context.tr.apiKeyOptional,
                        hintText: context.tr.apiKeyHint,
                        prefixIcon: const Icon(Icons.key_outlined),
                        isDense: true,
                      ),
                    ),
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        FilledButton.tonalIcon(
                          onPressed: isTesting
                              ? null
                              : () async {
                                  setSt(() {
                                    isTesting = true;
                                    testMessage = null;
                                  });
                                  final res = await LmStudioTranslationEngine
                                      .instance
                                      .testConnection(
                                    baseUrl: urlController.text.trim(),
                                    apiKey: keyController.text.trim(),
                                  );
                                  setSt(() {
                                    isTesting = false;
                                    testSuccess = res.isSuccess;
                                    testMessage = res.message;
                                    discoveredModels = res.availableModels;
                                  });
                                },
                          icon: isTesting
                              ? const SizedBox(
                                  width: 14,
                                  height: 14,
                                  child:
                                      CircularProgressIndicator(strokeWidth: 2),
                                )
                              : const Icon(Icons.wifi_tethering_rounded,
                                  size: 16),
                          label: Text(
                            isTesting
                                ? context.tr.testingConnection
                                : context.tr.testConnection,
                          ),
                        ),
                      ],
                    ),
                    if (testMessage != null) ...[
                      const SizedBox(height: 10),
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: (testSuccess == true
                                  ? Colors.green
                                  : Colors.redAccent)
                              .withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: testSuccess == true
                                ? Colors.green
                                : Colors.redAccent,
                            width: 0.8,
                          ),
                        ),
                        child: Text(
                          testMessage!,
                          style: TextStyle(
                            fontSize: 12,
                            color: testSuccess == true
                                ? Colors.green
                                : Colors.redAccent,
                          ),
                        ),
                      ),
                    ],
                    if (discoveredModels.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      Text(
                        context.tr.availableModels,
                        style: const TextStyle(
                            fontSize: 12, fontWeight: FontWeight.bold),
                      ),
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        children: discoveredModels.map((m) {
                          return ActionChip(
                            label:
                                Text(m, style: const TextStyle(fontSize: 11)),
                            onPressed: () {
                              setSt(() {
                                modelController.text = m;
                              });
                            },
                          );
                        }).toList(),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: Text(context.tr.cancel),
              ),
              FilledButton(
                onPressed: () {
                  ref.read(settingsNotifierProvider.notifier).update(
                        (s) => s.copyWith(
                          lmStudioServerUrl: urlController.text.trim(),
                          lmStudioApiKey: keyController.text.trim(),
                          lmStudioModel: modelController.text.trim(),
                        ),
                      );
                  Navigator.pop(ctx);
                },
                child: const Text('Save'),
              ),
            ],
          );
        },
      );
    },
  );
}

class _CacheBreakdownRow extends StatelessWidget {
  const _CacheBreakdownRow({
    required this.label,
    required this.sizeText,
    this.bold = false,
  });

  final String label;
  final String sizeText;
  final bool bold;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          label,
          style: TextStyle(
            fontSize: 13,
            fontWeight: bold ? FontWeight.w600 : FontWeight.w400,
            color: bold ? cs.onSurface : cs.onSurfaceVariant,
          ),
        ),
        Text(
          sizeText,
          style: TextStyle(
            fontSize: 13,
            fontWeight: bold ? FontWeight.w700 : FontWeight.w600,
            color: bold ? cs.primary : cs.onSurface,
          ),
        ),
      ],
    );
  }
}

Future<void> _showTranslationOverlayDialog(
  BuildContext context,
  WidgetRef ref,
) async {
  await showDialog<void>(
    context: context,
    builder: (ctx) {
      return Consumer(
        builder: (ctx, dialogRef, _) {
          final dTheme = Theme.of(ctx);
          final cs = dTheme.colorScheme;
          final isDark = dTheme.brightness == Brightness.dark;
          final settings = dialogRef.watch(settingsNotifierProvider);
          final currentScale = settings.translationFontScale;
          final currentStyle = settings.translationOverlayStyle;

          void updateOverlay({
            double? fontScale,
            TranslationOverlayStyle? overlayStyle,
          }) {
            dialogRef.read(settingsNotifierProvider.notifier).update(
                  (s) => s.copyWith(
                    translationFontScale: fontScale,
                    translationOverlayStyle: overlayStyle,
                  ),
                );
          }

          return AlertDialog(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
              side: BorderSide(
                color:
                    cs.outlineVariant.withValues(alpha: isDark ? 0.12 : 0.18),
                width: 1,
              ),
            ),
            title: Row(
              children: [
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: cs.primary.withValues(alpha: isDark ? 0.14 : 0.10),
                    borderRadius: BorderRadius.circular(9),
                  ),
                  child: Icon(Icons.subtitles_outlined,
                      color: cs.primary, size: 20),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    ctx.tr.translationOverlaySettings,
                    style: const TextStyle(
                        fontSize: 16, fontWeight: FontWeight.w600),
                  ),
                ),
              ],
            ),
            content: SizedBox(
              width: double.maxFinite,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    TranslationOverlayPreview(
                      fontScale: currentScale,
                      overlayStyle: currentStyle,
                    ),
                    const SizedBox(height: 16),
                    Text(
                      ctx.tr.translationOverlayStyle,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: cs.onSurface,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Container(
                      height: 46,
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      decoration: BoxDecoration(
                        color:
                            cs.surfaceContainerHighest.withValues(alpha: 0.45),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: cs.outlineVariant.withValues(alpha: 0.7),
                        ),
                      ),
                      child: DropdownButtonHideUnderline(
                        child: DropdownButton<TranslationOverlayStyle>(
                          value: currentStyle,
                          isExpanded: true,
                          borderRadius: BorderRadius.circular(12),
                          dropdownColor: cs.surfaceContainerHigh,
                          iconEnabledColor: cs.onSurfaceVariant,
                          style: TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w500,
                            color: cs.onSurface,
                          ),
                          items: [
                            for (final style in TranslationOverlayStyle.values)
                              DropdownMenuItem<TranslationOverlayStyle>(
                                value: style,
                                child: Text(
                                  ctx.tr.overlayStyleLabel(style),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                          ],
                          onChanged: (style) {
                            if (style == null) return;
                            HapticFeedback.selectionClick();
                            updateOverlay(overlayStyle: style);
                          },
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          ctx.tr.translationTextSize,
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: cs.onSurface,
                          ),
                        ),
                        Text(
                          '${(currentScale * 100).round()}%',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: cs.primary,
                          ),
                        ),
                      ],
                    ),
                    Slider(
                      value: currentScale,
                      min: 0.8,
                      max: 1.3,
                      divisions: 10,
                      label: '${(currentScale * 100).round()}%',
                      onChanged: (v) {
                        final snapped = (v * 20).round() / 20.0;
                        updateOverlay(fontScale: snapped);
                      },
                    ),
                  ],
                ),
              ),
            ),
            actionsAlignment: MainAxisAlignment.spaceBetween,
            actionsPadding:
                const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            actions: [
              TextButton(
                onPressed: () {
                  updateOverlay(
                    fontScale: 1.0,
                    overlayStyle: TranslationOverlayStyle.googleLens,
                  );
                },
                child: Text(ctx.tr.resetToDefault),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(ctx),
                child: Text(ctx.tr.save),
              ),
            ],
          );
        },
      );
    },
  );
}

Future<void> _showExcludedFoldersDialog(
  BuildContext context,
  WidgetRef ref,
  SettingsModel settings,
) async {
  final current = List<String>.from(settings.excludedFolders);
  final mediaItems = ref.read(mediaListProvider).valueOrNull ?? [];
  final detectedFolders = mediaItems
      .map((e) => p.dirname(e.path))
      .where(
          (path) => path.isNotEmpty && path != '/' && !path.contains('.trash'))
      .toSet()
      .toList()
    ..sort();

  await showDialog<void>(
    context: context,
    builder: (ctx) {
      final dTheme = Theme.of(ctx);
      final cs = dTheme.colorScheme;
      final isDark = dTheme.brightness == Brightness.dark;

      return StatefulBuilder(
        builder: (ctx, setSt) {
          final availableAlbums =
              detectedFolders.where((f) => !current.contains(f)).toList();

          return AlertDialog(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
              side: BorderSide(
                color:
                    cs.outlineVariant.withValues(alpha: isDark ? 0.12 : 0.18),
                width: 1,
              ),
            ),
            titlePadding: const EdgeInsets.fromLTRB(20, 20, 20, 8),
            contentPadding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
            title: Row(
              children: [
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: cs.primary.withValues(alpha: isDark ? 0.14 : 0.10),
                    borderRadius: BorderRadius.circular(9),
                  ),
                  child: Icon(
                    Icons.folder_off_outlined,
                    color: cs.primary,
                    size: 18,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    context.tr.excludedFolders,
                    style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w600,
                      color: cs.onSurface,
                    ),
                  ),
                ),
              ],
            ),
            content: SizedBox(
              width: double.maxFinite,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      context.tr.excludedFoldersDescription,
                      style: TextStyle(
                        fontSize: 12.5,
                        color: cs.onSurfaceVariant,
                        height: 1.35,
                      ),
                    ),
                    const SizedBox(height: 14),
                    SizedBox(
                      width: double.infinity,
                      child: BouncyTap(
                        scaleDown: 0.98,
                        child: FilledButton.icon(
                          icon: const Icon(Icons.folder_open_rounded, size: 18),
                          label: Text(
                            context.tr.pickFromManager,
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              fontWeight: FontWeight.w600,
                              fontSize: 13.5,
                            ),
                          ),
                          style: FilledButton.styleFrom(
                            alignment: Alignment.center,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                            padding: const EdgeInsets.symmetric(
                                vertical: 12, horizontal: 16),
                          ),
                          onPressed: () async {
                            final path =
                                await FolderPickerService.instance.pickFolder();
                            if (path != null &&
                                path.isNotEmpty &&
                                !current.contains(path)) {
                              setSt(() => current.add(path));
                            }
                          },
                        ),
                      ),
                    ),
                    if (availableAlbums.isNotEmpty) ...[
                      const SizedBox(height: 14),
                      Text(
                        context.tr.pickFromAlbums,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: cs.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 8),
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxHeight: 120),
                        child: SingleChildScrollView(
                          child: Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: availableAlbums.map((folder) {
                              final folderName = p.basename(folder);
                              return ActionChip(
                                avatar: const Icon(Icons.add, size: 15),
                                label: Text(
                                  folderName.isEmpty ? folder : folderName,
                                  style: const TextStyle(fontSize: 12),
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                tooltip: folder,
                                onPressed: () {
                                  setSt(() => current.add(folder));
                                },
                              );
                            }).toList(),
                          ),
                        ),
                      ),
                    ],
                    if (current.isNotEmpty) ...[
                      const SizedBox(height: 14),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          Text(
                            '${context.tr.excludedFolders} (${current.length})',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: cs.onSurfaceVariant,
                            ),
                          ),
                          BouncyTap(
                            scaleDown: 0.96,
                            onTap: () {
                              HapticFeedback.lightImpact();
                              setSt(() => current.clear());
                            },
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 6, vertical: 4),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.delete_sweep_outlined,
                                    size: 16,
                                    color: cs.primary,
                                  ),
                                  const SizedBox(width: 4),
                                  Text(
                                    context.tr.clearAll,
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                      color: cs.primary,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Divider(
                        height: 1,
                        thickness: 1,
                        color: cs.outlineVariant
                            .withValues(alpha: isDark ? 0.12 : 0.18),
                      ),
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxHeight: 160),
                        child: ListView.builder(
                          shrinkWrap: true,
                          itemCount: current.length,
                          itemBuilder: (ctx, i) {
                            final item = current[i];
                            return ListTile(
                              dense: true,
                              contentPadding: EdgeInsets.zero,
                              leading: Icon(
                                Icons.folder_off_outlined,
                                size: 18,
                                color: cs.primary,
                              ),
                              title: Text(
                                item,
                                style: const TextStyle(fontSize: 12),
                              ),
                              trailing: IconButton(
                                icon: const Icon(Icons.close, size: 16),
                                onPressed: () =>
                                    setSt(() => current.remove(item)),
                              ),
                            );
                          },
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            actionsPadding:
                const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            actions: [
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                    style: TextButton.styleFrom(
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                      padding: const EdgeInsets.symmetric(
                          vertical: 10, horizontal: 16),
                    ),
                    onPressed: () => Navigator.pop(ctx),
                    child: Text(context.tr.cancel),
                  ),
                  const SizedBox(width: 8),
                  FilledButton(
                    style: FilledButton.styleFrom(
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                      padding: const EdgeInsets.symmetric(
                          vertical: 10, horizontal: 16),
                    ),
                    onPressed: () {
                      ref
                          .read(settingsNotifierProvider.notifier)
                          .update((s) => s.copyWith(excludedFolders: current));
                      Navigator.pop(ctx);
                    },
                    child: Text(context.tr.save),
                  ),
                ],
              ),
            ],
          );
        },
      );
    },
  );
}

Future<AppLanguage?> _showModernLanguageDialog(
  BuildContext context,
  AppLanguage currentLanguage,
) {
  final dTheme = Theme.of(context);
  final cs = dTheme.colorScheme;
  final isDark = dTheme.brightness == Brightness.dark;

  return showDialog<AppLanguage>(
    context: context,
    builder: (ctx) => Dialog(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(
          color: cs.outlineVariant.withValues(alpha: isDark ? 0.12 : 0.18),
          width: 1,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: cs.primary.withValues(alpha: isDark ? 0.14 : 0.10),
                    borderRadius: BorderRadius.circular(9),
                  ),
                  child: Icon(
                    Icons.translate_rounded,
                    color: cs.primary,
                    size: 18,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        context.tr.chooseLanguage,
                        style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w600,
                          color: cs.onSurface,
                        ),
                      ),
                      const SizedBox(height: 1),
                      Text(
                        context.tr.supportedLanguagesCount,
                        style: TextStyle(
                          fontSize: 12,
                          color: cs.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Flexible(
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: AppLanguage.sortedLanguages
                      .map(
                        (lang) => _ModernLanguageOptionCard(
                          language: lang,
                          selected: currentLanguage == lang,
                          onTap: () async {
                            await Future.delayed(
                                const Duration(milliseconds: 100));
                            if (ctx.mounted) Navigator.pop(ctx, lang);
                          },
                        ),
                      )
                      .toList(),
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

class _ModernLanguageOptionCard extends StatelessWidget {
  const _ModernLanguageOptionCard({
    required this.language,
    required this.selected,
    required this.onTap,
  });

  final AppLanguage language;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;

    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: BouncyTap(
        scaleDown: 0.98,
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: selected
                ? cs.primary.withValues(alpha: isDark ? 0.12 : 0.08)
                : (isDark ? cs.surfaceContainerLow : cs.surfaceContainerLowest),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: selected
                  ? cs.primary
                  : cs.outlineVariant.withValues(alpha: isDark ? 0.12 : 0.18),
              width: selected ? 1.5 : 1,
            ),
          ),
          child: Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: cs.surfaceContainerHighest
                      .withValues(alpha: isDark ? 0.45 : 0.55),
                  borderRadius: BorderRadius.circular(8),
                ),
                alignment: Alignment.center,
                child: language.flagEmoji != null
                    ? Text(
                        language.flagEmoji!,
                        style: const TextStyle(fontSize: 20),
                      )
                    : Icon(
                        Icons.language_rounded,
                        size: 20,
                        color: selected ? cs.primary : cs.onSurfaceVariant,
                      ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      language.nativeName,
                      style: TextStyle(
                        fontSize: 14.5,
                        fontWeight:
                            selected ? FontWeight.w600 : FontWeight.w500,
                        color: selected ? cs.primary : cs.onSurface,
                      ),
                    ),
                    const SizedBox(height: 1),
                    Text(
                      language.englishName,
                      style: TextStyle(
                        fontSize: 12,
                        color: cs.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              AnimatedContainer(
                duration: const Duration(milliseconds: 150),
                width: 20,
                height: 20,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: selected ? cs.primary : Colors.transparent,
                  border: Border.all(
                    color: selected
                        ? cs.primary
                        : cs.outlineVariant.withValues(alpha: 0.6),
                    width: selected ? 2 : 1.5,
                  ),
                ),
                child: selected
                    ? Icon(Icons.check, size: 13, color: cs.onPrimary)
                    : null,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

Future<AppThemeMode?> _showModernThemeDialog(
  BuildContext context,
  AppThemeMode currentTheme,
  List<AppThemeMode> availableThemeModes,
) {
  final dTheme = Theme.of(context);
  final cs = dTheme.colorScheme;
  final isDark = dTheme.brightness == Brightness.dark;

  return showDialog<AppThemeMode>(
    context: context,
    builder: (ctx) => Dialog(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(
          color: cs.outlineVariant.withValues(alpha: isDark ? 0.12 : 0.18),
          width: 1,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: cs.primary.withValues(alpha: isDark ? 0.14 : 0.10),
                      borderRadius: BorderRadius.circular(9),
                    ),
                    child: Icon(
                      Icons.palette_outlined,
                      color: cs.primary,
                      size: 18,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          context.tr.selectTheme,
                          style: TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w600,
                            color: cs.onSurface,
                          ),
                        ),
                        const SizedBox(height: 1),
                        Text(
                          context.tr.chooseVisualMode,
                          style: TextStyle(
                            fontSize: 12,
                            color: cs.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              ...availableThemeModes.map(
                (m) => _ThemeOptionCard(
                  mode: m,
                  selected: currentTheme == m,
                  onTap: () async {
                    await Future.delayed(const Duration(milliseconds: 100));
                    if (ctx.mounted) Navigator.pop(ctx, m);
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

class _ThemeOptionCard extends StatelessWidget {
  const _ThemeOptionCard({
    required this.mode,
    required this.selected,
    required this.onTap,
  });

  final AppThemeMode mode;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;

    final (icon, iconColor, bgPreview, description) = switch (mode) {
      AppThemeMode.system => (
          Icons.brightness_auto_rounded,
          const Color(0xFF2563EB),
          const LinearGradient(
            colors: [Color(0xFFF8FAFC), Color(0xFF000000)],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          context.tr.themeSystemDesc,
        ),
      AppThemeMode.light => (
          Icons.wb_sunny_rounded,
          const Color(0xFFF59E0B),
          const LinearGradient(
            colors: [Color(0xFFFFFBEB), Color(0xFFFEF3C7)],
          ),
          context.tr.themeLightDesc,
        ),
      AppThemeMode.cleanLight => (
          Icons.light_mode_rounded,
          const Color(0xFF2563EB),
          const LinearGradient(
            colors: [Color(0xFFFFFFFF), Color(0xFFEDF2FA)],
          ),
          context.tr.themeCleanLightDesc,
        ),
      AppThemeMode.amoledSnowfall => (
          Icons.ac_unit_rounded,
          const Color(0xFF38BDF8),
          const LinearGradient(
            colors: [Color(0xFF000000), Color(0xFF0D1830)],
          ),
          context.tr.themeDarkDesc,
        ),
      AppThemeMode.amoledMidnight => (
          Icons.nights_stay_rounded,
          const Color(0xFFA78BFA),
          const LinearGradient(
            colors: [Color(0xFF000000), Color(0xFF130E20)],
          ),
          context.tr.themeAmoledDesc,
        ),
      AppThemeMode.amoledPure => (
          Icons.dark_mode_rounded,
          const Color(0xFF3B82F6),
          const LinearGradient(
            colors: [Color(0xFF000000), Color(0xFF111620)],
          ),
          context.tr.themeAmoledPureDesc,
        ),
      AppThemeMode.amoledSakura => (
          Icons.local_florist_rounded,
          const Color(0xFFF472B6),
          const LinearGradient(
            colors: [Color(0xFF000000), Color(0xFF140D13)],
          ),
          context.tr.themeSakuraDesc,
        ),
    };

    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: BouncyTap(
        scaleDown: 0.98,
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: selected
                ? cs.primary.withValues(alpha: isDark ? 0.12 : 0.08)
                : (isDark ? cs.surfaceContainerLow : cs.surfaceContainerLowest),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: selected
                  ? cs.primary
                  : cs.outlineVariant.withValues(alpha: isDark ? 0.12 : 0.18),
              width: selected ? 1.5 : 1,
            ),
          ),
          child: Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  gradient: bgPreview,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: cs.outlineVariant.withValues(alpha: 0.3),
                    width: 1,
                  ),
                ),
                child: Icon(icon, color: iconColor, size: 18),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      context.tr.themeModeLabel(mode),
                      style: TextStyle(
                        fontSize: 14.5,
                        fontWeight:
                            selected ? FontWeight.w600 : FontWeight.w500,
                        color: selected ? cs.primary : cs.onSurface,
                      ),
                    ),
                    const SizedBox(height: 1),
                    Text(
                      description,
                      style: TextStyle(
                        fontSize: 12,
                        color: cs.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              AnimatedContainer(
                duration: const Duration(milliseconds: 150),
                width: 20,
                height: 20,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: selected ? cs.primary : Colors.transparent,
                  border: Border.all(
                    color: selected
                        ? cs.primary
                        : cs.outlineVariant.withValues(alpha: 0.6),
                    width: selected ? 2 : 1.5,
                  ),
                ),
                child: selected
                    ? Icon(Icons.check, size: 13, color: cs.onPrimary)
                    : null,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

@visibleForTesting
Future<int?> showGridColumnsDialogForTesting(
  BuildContext context,
  int currentCols, {
  required bool isAlbum,
}) =>
    _showModernGridColumnsDialog(context, currentCols, isAlbum: isAlbum);

Future<int?> _showModernGridColumnsDialog(
  BuildContext context,
  int currentCols, {
  required bool isAlbum,
}) {
  final dTheme = Theme.of(context);
  final cs = dTheme.colorScheme;
  final isDark = dTheme.brightness == Brightness.dark;
  final title = isAlbum
      ? context.tr.selectAlbumsGridColumns
      : context.tr.selectGridColumns;
  final subtitle = isAlbum
      ? context.tr.chooseAlbumDensity
      : context.tr.chooseThumbnailDensity;

  Widget buildOptionCard(BuildContext ctx, int c) {
    return Expanded(
      child: _ColumnOptionCard(
        columns: c,
        selected: currentCols == c,
        isAlbum: isAlbum,
        onTap: () async {
          await Future.delayed(const Duration(milliseconds: 100));
          if (ctx.mounted) Navigator.pop(ctx, c);
        },
      ),
    );
  }

  return showDialog<int>(
    context: context,
    builder: (ctx) => Dialog(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(
          color: cs.onSurface.withValues(alpha: isDark ? 0.10 : 0.08),
          width: 1,
        ),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 300),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        color:
                            cs.primary.withValues(alpha: isDark ? 0.14 : 0.10),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: cs.primary
                              .withValues(alpha: isDark ? 0.24 : 0.18),
                          width: 1,
                        ),
                      ),
                      child: Center(
                        child: _GridPreviewIcon(
                          columns: currentCols,
                          isAlbum: isAlbum,
                          size: 20,
                          color: cs.primary,
                          compact: true,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            title,
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w600,
                              color: cs.onSurface,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            subtitle,
                            style: TextStyle(
                              fontSize: 12,
                              color: cs.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      buildOptionCard(ctx, kGridColumnOptions[0]),
                      const SizedBox(width: 8),
                      buildOptionCard(ctx, kGridColumnOptions[1]),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
                IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      buildOptionCard(ctx, kGridColumnOptions[2]),
                      const SizedBox(width: 8),
                      buildOptionCard(ctx, kGridColumnOptions[3]),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

class _ColumnOptionCard extends StatelessWidget {
  const _ColumnOptionCard({
    required this.columns,
    required this.selected,
    required this.onTap,
    required this.isAlbum,
  });

  final int columns;
  final bool selected;
  final VoidCallback onTap;
  final bool isAlbum;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final reducedMotion = MediaQuery.disableAnimationsOf(context);
    final animDuration =
        reducedMotion ? Duration.zero : const Duration(milliseconds: 160);
    const animCurve = Cubic(0.22, 1, 0.36, 1);

    final label = context.tr.columnsCount(columns);

    return Semantics(
      button: true,
      selected: selected,
      label: label,
      child: BouncyTap(
        scaleDown: 0.98,
        onTap: onTap,
        child: AnimatedContainer(
          duration: animDuration,
          curve: animCurve,
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: selected
                ? cs.primary.withValues(alpha: isDark ? 0.14 : 0.10)
                : (isDark ? cs.surfaceContainerLow : cs.surfaceContainerLowest),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: selected
                  ? cs.primary
                  : cs.onSurface.withValues(alpha: isDark ? 0.10 : 0.08),
              width: selected ? 1.5 : 1,
            ),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: cs.surfaceContainerHighest
                      .withValues(alpha: isDark ? 0.35 : 0.45),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: selected
                        ? cs.primary.withValues(alpha: isDark ? 0.28 : 0.22)
                        : cs.onSurface.withValues(alpha: isDark ? 0.08 : 0.06),
                    width: 1,
                  ),
                ),
                child: Center(
                  child: _GridPreviewIcon(
                    columns: columns,
                    isAlbum: isAlbum,
                    size: 48,
                    color: selected
                        ? cs.primary
                        : cs.onSurface.withValues(alpha: isDark ? 0.36 : 0.28),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Text(
                label,
                textAlign: TextAlign.center,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                  color: cs.onSurface,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _GridPreviewIcon extends StatelessWidget {
  const _GridPreviewIcon({
    required this.columns,
    required this.isAlbum,
    required this.size,
    required this.color,
    this.compact = false,
  });

  final int columns;
  final bool isAlbum;
  final double size;
  final Color color;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final safeCols = normalizeGridColumns(columns);
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(
        painter: _GridPreviewPainter(
          columns: safeCols,
          isAlbum: isAlbum,
          color: color,
          labelColor: color.withValues(alpha: color.a * 0.48),
          compact: compact,
        ),
      ),
    );
  }
}

class _GridPreviewPainter extends CustomPainter {
  const _GridPreviewPainter({
    required this.columns,
    required this.isAlbum,
    required this.color,
    required this.labelColor,
    required this.compact,
  });

  final int columns;
  final bool isAlbum;
  final Color color;
  final Color labelColor;
  final bool compact;

  @override
  void paint(Canvas canvas, Size size) {
    final cellPaint = Paint()
      ..color = color
      ..isAntiAlias = true;

    if (!isAlbum) {
      final rows = compact ? math.min(columns, 5) : math.min(columns, 6);
      final gap = compact
          ? switch (columns) {
              >= 8 => 0.8,
              >= 6 => 1.0,
              >= 4 => 1.4,
              _ => 1.8,
            }
          : switch (columns) {
              >= 8 => 1.5,
              >= 6 => 2.0,
              >= 4 => 3.0,
              _ => 3.5,
            };
      final maxCellW = (size.width - gap * (columns - 1)) / columns;
      final maxCellH = (size.height - gap * (rows - 1)) / rows;
      final cell = math.min(maxCellW, maxCellH);
      if (cell <= 0) return;
      final totalW = columns * cell + (columns - 1) * gap;
      final totalH = rows * cell + (rows - 1) * gap;
      final startX = (size.width - totalW) / 2;
      final startY = (size.height - totalH) / 2;
      final radius = Radius.circular((cell * 0.22).clamp(0.4, 4.0));

      for (var r = 0; r < rows; r++) {
        for (var c = 0; c < columns; c++) {
          final x = startX + c * (cell + gap);
          final y = startY + r * (cell + gap);
          canvas.drawRRect(
            RRect.fromRectAndRadius(Rect.fromLTWH(x, y, cell, cell), radius),
            cellPaint,
          );
        }
      }
      return;
    }

    const rows = 2;
    final gapX = compact
        ? switch (columns) {
            >= 8 => 0.8,
            >= 6 => 1.0,
            >= 4 => 1.4,
            _ => 1.8,
          }
        : switch (columns) {
            >= 8 => 1.5,
            >= 6 => 2.0,
            >= 4 => 3.2,
            _ => 4.0,
          };
    final gapY = compact ? 2.2 : 5.0;
    final labelH = compact
        ? 1.2
        : switch (columns) {
            >= 8 => 1.4,
            >= 6 => 1.8,
            _ => 2.4,
          };
    final labelGap = compact ? 0.9 : (columns >= 6 ? 1.6 : 2.2);

    final maxCoverW = (size.width - gapX * (columns - 1)) / columns;
    final maxCoverH =
        (size.height - gapY * (rows - 1)) / rows - labelH - labelGap;
    final cover = math.min(maxCoverW, maxCoverH);
    if (cover <= 0) return;

    final cardH = cover + labelGap + labelH;
    final totalW = columns * cover + (columns - 1) * gapX;
    final totalH = rows * cardH + (rows - 1) * gapY;
    final startX = (size.width - totalW) / 2;
    final startY = (size.height - totalH) / 2;
    final coverRadius = Radius.circular((cover * 0.22).clamp(0.4, 4.0));
    final labelRadius = Radius.circular(labelH / 2);
    final labelPaint = Paint()
      ..color = labelColor
      ..isAntiAlias = true;

    for (var r = 0; r < rows; r++) {
      for (var c = 0; c < columns; c++) {
        final x = startX + c * (cover + gapX);
        final y = startY + r * (cardH + gapY);
        canvas.drawRRect(
          RRect.fromRectAndRadius(
              Rect.fromLTWH(x, y, cover, cover), coverRadius),
          cellPaint,
        );
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(x, y + cover + labelGap, cover * 0.72, labelH),
            labelRadius,
          ),
          labelPaint,
        );
      }
    }
  }

  @override
  bool shouldRepaint(covariant _GridPreviewPainter oldDelegate) =>
      oldDelegate.columns != columns ||
      oldDelegate.isAlbum != isAlbum ||
      oldDelegate.color != color ||
      oldDelegate.labelColor != labelColor ||
      oldDelegate.compact != compact;
}

Future<AppLauncherName?> _showAppLauncherNameDialog(
  BuildContext context, {
  required AppLauncherName currentValue,
}) {
  return showDialog<AppLauncherName>(
    context: context,
    builder: (ctx) {
      var selected = currentValue;
      return StatefulBuilder(
        builder: (ctx, setModalState) {
          final theme = Theme.of(ctx);
          final cs = theme.colorScheme;
          final isDark = theme.brightness == Brightness.dark;
          final surfaceBg = isDark ? const Color(0xFF0A0A0C) : cs.surface;
          final secondaryPillBg = isDark
              ? Colors.white.withValues(alpha: 0.12)
              : cs.surfaceContainerHighest;
          final primaryPillBg = cs.primary;
          final primaryPillFg = cs.onPrimary;

          return Dialog(
            backgroundColor: surfaceBg,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(24),
              side: BorderSide(
                color: cs.outlineVariant.withValues(alpha: isDark ? 0.18 : 0.3),
                width: 0.8,
              ),
            ),
            insetPadding: const EdgeInsets.symmetric(horizontal: 24),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(18, 22, 18, 18),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    ctx.tr.appLauncherNameSettings,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                      color: cs.onSurface,
                    ),
                  ),
                  const SizedBox(height: 16),
                  for (final option in AppLauncherName.values)
                    InkWell(
                      key: ValueKey('app_name_option_${option.name}'),
                      borderRadius: BorderRadius.circular(14),
                      onTap: () => setModalState(() => selected = option),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 14,
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                option.label,
                                style: TextStyle(
                                  fontSize: 16,
                                  fontWeight: selected == option
                                      ? FontWeight.w600
                                      : FontWeight.w400,
                                  color: cs.onSurface,
                                ),
                              ),
                            ),
                            if (selected == option)
                              Icon(
                                Icons.check_rounded,
                                key: ValueKey('app_name_check_${option.name}'),
                                size: 20,
                                color: cs.onSurface,
                              ),
                          ],
                        ),
                      ),
                    ),
                  const SizedBox(height: 18),
                  Row(
                    children: [
                      Expanded(
                        child: FilledButton(
                          key: const ValueKey('app_name_reset_button'),
                          style: FilledButton.styleFrom(
                            backgroundColor: secondaryPillBg,
                            foregroundColor: cs.onSurface,
                            elevation: 0,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 12,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(24),
                            ),
                          ),
                          onPressed: () => Navigator.of(ctx)
                              .pop(AppLauncherName.phantekGallery),
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              ctx.tr.reset,
                              style: const TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: FilledButton(
                          key: const ValueKey('app_name_cancel_button'),
                          style: FilledButton.styleFrom(
                            backgroundColor: secondaryPillBg,
                            foregroundColor: cs.onSurface,
                            elevation: 0,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 12,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(24),
                            ),
                          ),
                          onPressed: () => Navigator.of(ctx).pop(),
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              ctx.tr.cancel,
                              style: const TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: FilledButton(
                          key: const ValueKey('app_name_ok_button'),
                          style: FilledButton.styleFrom(
                            backgroundColor: primaryPillBg,
                            foregroundColor: primaryPillFg,
                            elevation: 0,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 12,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(24),
                            ),
                          ),
                          onPressed: () => Navigator.of(ctx).pop(selected),
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              ctx.tr.ok,
                              style: const TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          );
        },
      );
    },
  );
}

class _OptionItem<T> {
  const _OptionItem({
    required this.value,
    required this.title,
    this.subtitle,
    required this.icon,
  });

  final T value;
  final String title;
  final String? subtitle;
  final IconData icon;
}

Future<T?> _showModernOptionDialog<T>(
  BuildContext context, {
  required String title,
  String? subtitle,
  IconData? headerIcon,
  Color? headerColor,
  required T currentValue,
  required List<_OptionItem<T>> options,
}) {
  final dTheme = Theme.of(context);
  final cs = dTheme.colorScheme;
  final isDark = dTheme.brightness == Brightness.dark;

  return showDialog<T>(
    context: context,
    builder: (ctx) => AlertDialog(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(
          color: cs.outlineVariant.withValues(alpha: isDark ? 0.12 : 0.18),
          width: 1,
        ),
      ),
      titlePadding: const EdgeInsets.fromLTRB(20, 20, 20, 8),
      contentPadding: const EdgeInsets.symmetric(vertical: 8),
      title: Row(
        children: [
          if (headerIcon != null) ...[
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: (headerColor ?? cs.primary)
                    .withValues(alpha: isDark ? 0.14 : 0.10),
                borderRadius: BorderRadius.circular(9),
              ),
              child: Icon(
                headerIcon,
                size: 18,
                color: headerColor ?? cs.primary,
              ),
            ),
            const SizedBox(width: 12),
          ],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w600,
                    color: cs.onSurface,
                  ),
                ),
                if (subtitle != null) ...[
                  const SizedBox(height: 1),
                  Text(
                    subtitle,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.normal,
                      color: cs.onSurfaceVariant,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: options.map((item) {
            final isSelected = item.value == currentValue;
            return InkWell(
              onTap: () => Navigator.pop(ctx, item.value),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 20,
                  vertical: 10,
                ),
                child: Row(
                  children: [
                    Container(
                      width: 34,
                      height: 34,
                      decoration: BoxDecoration(
                        color: isSelected
                            ? cs.primary.withValues(alpha: isDark ? 0.18 : 0.12)
                            : cs.surfaceContainerHighest
                                .withValues(alpha: isDark ? 0.45 : 0.55),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Icon(
                        item.icon,
                        size: 18,
                        color: isSelected ? cs.primary : cs.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            item.title,
                            style: TextStyle(
                              fontSize: 14.5,
                              fontWeight: isSelected
                                  ? FontWeight.w600
                                  : FontWeight.w500,
                              color: isSelected ? cs.primary : cs.onSurface,
                            ),
                          ),
                          if (item.subtitle != null) ...[
                            const SizedBox(height: 1),
                            Text(
                              item.subtitle!,
                              style: TextStyle(
                                fontSize: 12,
                                color: cs.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    if (isSelected)
                      Icon(Icons.check_circle_rounded,
                          color: cs.primary, size: 20)
                    else
                      Icon(
                        Icons.circle_outlined,
                        color: cs.outlineVariant.withValues(alpha: 0.6),
                        size: 20,
                      ),
                  ],
                ),
              ),
            );
          }).toList(),
        ),
      ),
      actionsPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx),
          child: Text(context.tr.cancel),
        ),
      ],
    ),
  );
}

const _kThemeAccentSwatches = <Color>[
  Color(0xFF3B82F6),
  Color(0xFF0EA5E9),
  Color(0xFF06B6D4),
  Color(0xFF10B981),
  Color(0xFF22C55E),
  Color(0xFFEAB308),
  Color(0xFFF59E0B),
  Color(0xFFF97316),
  Color(0xFFEF4444),
  Color(0xFFEC4899),
  Color(0xFFA855F7),
  Color(0xFF6366F1),
];

/// Returns chosen ARGB int, `0` to reset to theme default, or `null` on cancel.
Future<int?> _showCustomizeThemeColorDialog(
  BuildContext context, {
  required int? currentColor,
  required Color fallbackColor,
}) {
  final initial = currentColor != null ? Color(currentColor) : fallbackColor;
  final initialHsl = HSLColor.fromColor(initial);

  Color selected = initial;
  double hue = initialHsl.hue;

  return showDialog<int>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setSt) {
        final theme = Theme.of(ctx);
        final cs = theme.colorScheme;
        final isDark = theme.brightness == Brightness.dark;
        final onSelected =
            ThemeData.estimateBrightnessForColor(selected) == Brightness.dark
                ? Colors.white
                : Colors.black;
        final hex =
            '#${(selected.toARGB32() & 0xFFFFFF).toRadixString(16).toUpperCase().padLeft(6, '0')}';

        return Dialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
            side: BorderSide(
              color: cs.onSurface.withValues(alpha: isDark ? 0.12 : 0.08),
              width: 1,
            ),
          ),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 320),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 36,
                          height: 36,
                          decoration: BoxDecoration(
                            color: selected.withValues(
                                alpha: isDark ? 0.18 : 0.14),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Icon(
                            Icons.color_lens_outlined,
                            color: selected,
                            size: 20,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                context.tr.customizeThemeColor,
                                style: TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w600,
                                  color: cs.onSurface,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                context.tr.customizeThemeColorSubtitle,
                                style: TextStyle(
                                  fontSize: 12,
                                  color: cs.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 10,
                      ),
                      decoration: BoxDecoration(
                        color: selected,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            hex,
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                              color: onSelected,
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                            ),
                          ),
                          Icon(
                            Icons.check_circle_rounded,
                            color: onSelected,
                            size: 18,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                    GridView.count(
                      crossAxisCount: 6,
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      mainAxisSpacing: 10,
                      crossAxisSpacing: 10,
                      children: _kThemeAccentSwatches.map((swatch) {
                        final isActive = (selected.toARGB32() & 0xFFFFFF) ==
                            (swatch.toARGB32() & 0xFFFFFF);
                        final checkColor =
                            ThemeData.estimateBrightnessForColor(swatch) ==
                                    Brightness.dark
                                ? Colors.white
                                : Colors.black;
                        return GestureDetector(
                          onTap: () {
                            HapticFeedback.selectionClick();
                            setSt(() {
                              selected = swatch;
                              hue = HSLColor.fromColor(swatch).hue;
                            });
                          },
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 140),
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: swatch,
                              border: Border.all(
                                color: isActive
                                    ? cs.onSurface
                                    : cs.onSurface.withValues(alpha: 0.16),
                                width: isActive ? 2.4 : 1,
                              ),
                            ),
                            child: isActive
                                ? Icon(
                                    Icons.check_rounded,
                                    size: 16,
                                    color: checkColor,
                                  )
                                : null,
                          ),
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 14),
                    Text(
                      context.tr.customColorHue,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: cs.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Stack(
                      alignment: Alignment.center,
                      children: [
                        Container(
                          height: 10,
                          margin: const EdgeInsets.symmetric(horizontal: 10),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(5),
                            gradient: const LinearGradient(
                              colors: [
                                Color(0xFFFF3B30),
                                Color(0xFFFFCC00),
                                Color(0xFF34C759),
                                Color(0xFF00C7BE),
                                Color(0xFF007AFF),
                                Color(0xFFAF52DE),
                                Color(0xFFFF2D55),
                                Color(0xFFFF3B30),
                              ],
                            ),
                          ),
                        ),
                        SliderTheme(
                          data: SliderTheme.of(ctx).copyWith(
                            trackHeight: 10,
                            activeTrackColor: Colors.transparent,
                            inactiveTrackColor: Colors.transparent,
                            thumbColor: selected,
                            overlayColor: selected.withValues(alpha: 0.16),
                          ),
                          child: Slider(
                            value: hue.clamp(0.0, 360.0),
                            min: 0.0,
                            max: 360.0,
                            onChanged: (v) {
                              setSt(() {
                                hue = v;
                                selected = HSLColor.fromAHSL(
                                  1.0,
                                  v,
                                  0.78,
                                  isDark ? 0.58 : 0.48,
                                ).toColor();
                              });
                            },
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Align(
                      alignment: Alignment.centerRight,
                      child: Wrap(
                        alignment: WrapAlignment.end,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: 4,
                        runSpacing: 6,
                        children: [
                          TextButton(
                            onPressed: () => Navigator.pop(ctx, 0),
                            child: Text(context.tr.resetToDefault),
                          ),
                          TextButton(
                            onPressed: () => Navigator.pop(ctx),
                            child: Text(context.tr.cancel),
                          ),
                          FilledButton(
                            onPressed: () =>
                                Navigator.pop(ctx, selected.toARGB32()),
                            style: FilledButton.styleFrom(
                              backgroundColor: selected,
                              foregroundColor: onSelected,
                            ),
                            child: Text(context.tr.save),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    ),
  );
}
