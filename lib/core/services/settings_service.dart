import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/settings_model.dart';
import '../enums/sort_option.dart';
import '../enums/filter_option.dart';
import '../enums/thumbnail_crop_style.dart';
import '../enums/timeline_grouping.dart';
import '../enums/trash_cleanup_interval.dart';
import '../enums/startup_screen.dart';
import '../enums/video_double_tap_action.dart';
import '../localization/app_language.dart';
import 'translation/translation_models.dart';

class _K {
  static const themeMode = 'themeMode';
  static const highContrast = 'highContrast';
  static const customAccentColor = 'customAccentColor';
  static const language = 'language';
  static const gridColumns = 'gridColumns';
  static const albumGridColumns = 'albumGridColumns';
  static const showBadges = 'showBadges';
  static const enableTrash = 'enableTrash';
  static const hardwareAccel = 'hardwareAcceleration';
  static const autoPlayVideo = 'autoPlayVideo';
  static const keepScreenOn = 'keepScreenOn';
  static const excludedFolders = 'excludedFolders';
  static const defaultSort = 'defaultSort';
  static const defaultFilter = 'defaultFilter';
  static const favoriteIds = 'favoriteIds';
  static const thumbnailCropStyle = 'thumbnailCropStyle';
  static const timelineGrouping = 'timelineGrouping';
  static const startupScreen = 'startupScreen';
  static const autoTrashCleanup = 'autoTrashCleanup';
  static const maxBrightnessOnMedia = 'maxBrightnessOnMedia';
  static const slideshowInterval = 'slideshowInterval';
  static const startMuted = 'startMuted';
  static const doubleTapSeekInterval = 'doubleTapSeekInterval';
  static const videoDoubleTapAction = 'videoDoubleTapAction';
  static const resumeVideoPlayback = 'resumeVideoPlayback';
  static const filterSmallImages = 'filterSmallImages';
  static const showHiddenFiles = 'showHiddenFiles';
  static const secureScreen = 'secureScreen';
  static const appLockEnabled = 'appLockEnabled';
  static const appLockTimeoutSeconds = 'appLockTimeoutSeconds';
  static const appLauncherName = 'appLauncherName';
  static const lmStudioServerUrl = 'lmStudioServerUrl';
  static const lmStudioApiKey = 'lmStudioApiKey';
  static const lmStudioModel = 'lmStudioModel';
  static const translationEngineType = 'translationEngineType';
  static const translationSourceLanguage = 'translationSourceLanguage';
  static const translationFontScale = 'translationFontScale';
  static const translationOverlayStyle = 'translationOverlayStyle';
}

/// Typed SharedPreferences wrapper; call [SettingsService.init()] before use.
class SettingsService {
  SettingsService._(this._prefs, this._cachedApiKey);

  static const _secureChannel =
      MethodChannel('com.phantek.gallery/secure_storage');

  @visibleForTesting
  static bool debugForceSecureChannel = false;

  static bool get _secureStorageSupported =>
      Platform.isAndroid || debugForceSecureChannel;

  static SettingsService? _instance;
  static bool get hasInstance => _instance != null;
  static SettingsService get instance {
    assert(_instance != null, 'Call SettingsService.init() first');
    return _instance!;
  }

  final SharedPreferences _prefs;
  String _cachedApiKey;

  static Future<SettingsService> init() async {
    final prefs = await SharedPreferences.getInstance();
    var apiKey = await _readSecure(_K.lmStudioApiKey);
    final legacyKey = prefs.getString(_K.lmStudioApiKey);

    if (apiKey != null) {
      if (legacyKey != null) {
        await prefs.remove(_K.lmStudioApiKey);
      }
    } else if (legacyKey != null && legacyKey.isNotEmpty) {
      apiKey = legacyKey;
      final migrated = await _writeSecure(_K.lmStudioApiKey, legacyKey);
      if (migrated) {
        await prefs.remove(_K.lmStudioApiKey);
      }
    }

    _instance = SettingsService._(prefs, apiKey ?? '');
    return _instance!;
  }

  static Future<String?> _readSecure(String key) async {
    if (!_secureStorageSupported) return null;
    try {
      return await _secureChannel.invokeMethod<String>('read', {'key': key});
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    }
  }

  static Future<bool> _writeSecure(String key, String value) async {
    if (!_secureStorageSupported) return false;
    try {
      if (value.isEmpty) {
        await _secureChannel.invokeMethod<bool>('delete', {'key': key});
      } else {
        await _secureChannel.invokeMethod<bool>(
          'write',
          {'key': key, 'value': value},
        );
      }
      return true;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  SettingsModel get settings {
    final rawTheme = _prefs.getString(_K.themeMode);
    final themeMode = switch (rawTheme) {
      'dark' => AppThemeMode.amoledSnowfall,
      'amoled' => AppThemeMode.amoledMidnight,
      _ => _readEnum(_K.themeMode, AppThemeMode.values, AppThemeMode.system),
    };
    return SettingsModel(
      themeMode: themeMode,
      highContrast: _prefs.getBool(_K.highContrast) ?? false,
      customAccentColor: _prefs.getInt(_K.customAccentColor),
      language: _readEnum(_K.language, AppLanguage.values, AppLanguage.en),
      gridColumns: normalizeGridColumns(_prefs.getInt(_K.gridColumns) ?? 3),
      albumGridColumns:
          normalizeGridColumns(_prefs.getInt(_K.albumGridColumns) ?? 3),
      showBadges: _prefs.getBool(_K.showBadges) ?? true,
      keepScreenOn: _prefs.getBool(_K.keepScreenOn) ?? false,
      enableTrash: _prefs.getBool(_K.enableTrash) ?? true,
      hardwareAcceleration: _prefs.getBool(_K.hardwareAccel) ?? true,
      autoPlayVideo: _prefs.getBool(_K.autoPlayVideo) ?? false,
      excludedFolders: _readStringList(_K.excludedFolders),
      defaultSort:
          _readEnum(_K.defaultSort, SortOption.values, SortOption.newest),
      defaultFilter:
          _readEnum(_K.defaultFilter, FilterOption.values, FilterOption.all),
      favoriteIds: _readStringList(_K.favoriteIds),
      thumbnailCropStyle: _readEnum(_K.thumbnailCropStyle,
          ThumbnailCropStyle.values, ThumbnailCropStyle.square),
      timelineGrouping: _readEnum(
          _K.timelineGrouping, TimelineGrouping.values, TimelineGrouping.daily),
      startupScreen:
          _readEnum(_K.startupScreen, StartupScreen.values, StartupScreen.all),
      autoTrashCleanup: _readEnum(_K.autoTrashCleanup,
          TrashCleanupInterval.values, TrashCleanupInterval.never),
      maxBrightnessOnMedia: _prefs.getBool(_K.maxBrightnessOnMedia) ?? false,
      slideshowInterval: _prefs.getInt(_K.slideshowInterval) ?? 3,
      startMuted: _prefs.getBool(_K.startMuted) ?? false,
      doubleTapSeekInterval: _prefs.getInt(_K.doubleTapSeekInterval) ?? 10,
      videoDoubleTapAction: _readEnum(_K.videoDoubleTapAction,
          VideoDoubleTapAction.values, VideoDoubleTapAction.smart),
      resumeVideoPlayback: _prefs.getBool(_K.resumeVideoPlayback) ?? false,
      filterSmallImages: _prefs.getBool(_K.filterSmallImages) ?? false,
      showHiddenFiles: _prefs.getBool(_K.showHiddenFiles) ?? false,
      secureScreen: _prefs.getBool(_K.secureScreen) ?? false,
      appLockEnabled: _prefs.getBool(_K.appLockEnabled) ?? false,
      appLockTimeoutSeconds: _prefs.getInt(_K.appLockTimeoutSeconds) ?? 0,
      appLauncherName: _readEnum(
        _K.appLauncherName,
        AppLauncherName.values,
        AppLauncherName.phantekGallery,
      ),
      lmStudioServerUrl: _prefs.getString(_K.lmStudioServerUrl) ??
          'http://192.168.1.2:1234/v1',
      lmStudioApiKey: _cachedApiKey,
      lmStudioModel: _prefs.getString(_K.lmStudioModel) ?? '',
      translationEngineType: _readEnum(
        _K.translationEngineType,
        TranslationEngineType.values,
        TranslationEngineType.lmStudio,
      ),
      translationSourceLanguage: _readEnum(
        _K.translationSourceLanguage,
        TranslationSourceLanguage.values,
        TranslationSourceLanguage.japanese,
      ),
      translationFontScale:
          (_prefs.getDouble(_K.translationFontScale) ?? 1.0).clamp(0.8, 1.3),
      translationOverlayStyle: _readEnum(
        _K.translationOverlayStyle,
        TranslationOverlayStyle.values,
        TranslationOverlayStyle.googleLens,
      ),
    );
  }

  Future<void> save(SettingsModel model) async {
    _cachedApiKey = model.lmStudioApiKey;
    await Future.wait([
      _prefs.setString(_K.themeMode, model.themeMode.name),
      _prefs.setBool(_K.highContrast, model.highContrast),
      if (model.customAccentColor != null)
        _prefs.setInt(_K.customAccentColor, model.customAccentColor!)
      else
        _prefs.remove(_K.customAccentColor),
      _prefs.setString(_K.language, model.language.name),
      _prefs.setInt(_K.gridColumns, model.gridColumns),
      _prefs.setInt(_K.albumGridColumns, model.albumGridColumns),
      _prefs.setBool(_K.showBadges, model.showBadges),
      _prefs.setBool(_K.keepScreenOn, model.keepScreenOn),
      _prefs.setBool(_K.enableTrash, model.enableTrash),
      _prefs.setBool(_K.hardwareAccel, model.hardwareAcceleration),
      _prefs.setBool(_K.autoPlayVideo, model.autoPlayVideo),
      _prefs.setString(_K.excludedFolders, jsonEncode(model.excludedFolders)),
      _prefs.setString(_K.defaultSort, model.defaultSort.name),
      _prefs.setString(_K.defaultFilter, model.defaultFilter.name),
      _prefs.setString(_K.favoriteIds, jsonEncode(model.favoriteIds)),
      _prefs.setString(_K.thumbnailCropStyle, model.thumbnailCropStyle.name),
      _prefs.setString(_K.timelineGrouping, model.timelineGrouping.name),
      _prefs.setString(_K.startupScreen, model.startupScreen.name),
      _prefs.setString(_K.autoTrashCleanup, model.autoTrashCleanup.name),
      _prefs.setBool(_K.maxBrightnessOnMedia, model.maxBrightnessOnMedia),
      _prefs.setInt(_K.slideshowInterval, model.slideshowInterval),
      _prefs.setBool(_K.startMuted, model.startMuted),
      _prefs.setInt(_K.doubleTapSeekInterval, model.doubleTapSeekInterval),
      _prefs.setString(
          _K.videoDoubleTapAction, model.videoDoubleTapAction.name),
      _prefs.setBool(_K.resumeVideoPlayback, model.resumeVideoPlayback),
      _prefs.setBool(_K.filterSmallImages, model.filterSmallImages),
      _prefs.setBool(_K.showHiddenFiles, model.showHiddenFiles),
      _prefs.setBool(_K.secureScreen, model.secureScreen),
      _prefs.setBool(_K.appLockEnabled, model.appLockEnabled),
      _prefs.setInt(_K.appLockTimeoutSeconds, model.appLockTimeoutSeconds),
      _prefs.setString(_K.appLauncherName, model.appLauncherName.name),
      _prefs.setString(_K.lmStudioServerUrl, model.lmStudioServerUrl),
      _writeSecure(_K.lmStudioApiKey, model.lmStudioApiKey),
      _prefs.remove(_K.lmStudioApiKey),
      _prefs.setString(_K.lmStudioModel, model.lmStudioModel),
      _prefs.setString(
          _K.translationEngineType, model.translationEngineType.name),
      _prefs.setString(
          _K.translationSourceLanguage, model.translationSourceLanguage.name),
      _prefs.setDouble(
          _K.translationFontScale, model.translationFontScale.clamp(0.8, 1.3)),
      _prefs.setString(
          _K.translationOverlayStyle, model.translationOverlayStyle.name),
    ]);
  }

  Future<void> reset() => save(const SettingsModel());

  Future<void> setLmStudioApiKey(String key) async {
    _cachedApiKey = key;
    await _writeSecure(_K.lmStudioApiKey, key);
    await _prefs.remove(_K.lmStudioApiKey);
  }

  String _posKey(String path) {
    final normalized = path.replaceAll(r'\', '/');
    return 'playback_pos_${base64Url.encode(utf8.encode(normalized))}';
  }

  Duration? getVideoPlaybackPosition(String path) {
    if (!settings.resumeVideoPlayback) return null;
    final normalized = path.replaceAll(r'\', '/');
    final key = _posKey(normalized);
    final posMs = _prefs.getInt(key) ??
        _prefs.getInt('playback_pos_${normalized.hashCode}') ??
        _prefs.getInt('playback_pos_${path.hashCode}');
    if (posMs != null && posMs > 500) {
      return Duration(milliseconds: posMs);
    }
    return null;
  }

  void saveVideoPlaybackPosition(
      String path, Duration position, Duration duration) {
    if (!settings.resumeVideoPlayback) return;
    final posMs = position.inMilliseconds;
    if (posMs <= 0) return;
    final normalized = path.replaceAll(r'\', '/');
    final key = _posKey(normalized);
    final legacyKey = 'playback_pos_${normalized.hashCode}';
    final rawLegacyKey = 'playback_pos_${path.hashCode}';
    final durMs = duration.inMilliseconds;
    final isShortVideo = durMs > 0 && durMs < 15000;
    final minStartMs = isShortVideo ? 500 : 2000;
    final nearEndMarginMs = isShortVideo ? 500 : 3000;
    if (durMs > nearEndMarginMs && durMs - posMs < nearEndMarginMs) {
      _prefs.remove(key);
      _prefs.remove(legacyKey);
      _prefs.remove(rawLegacyKey);
    } else if (posMs > minStartMs) {
      _prefs.setInt(key, posMs);
    } else if (posMs > 0 && posMs <= minStartMs) {
      _prefs.remove(key);
      _prefs.remove(legacyKey);
      _prefs.remove(rawLegacyKey);
    }
  }

  void clearVideoPlaybackPosition(String path) {
    final normalized = path.replaceAll(r'\', '/');
    _prefs.remove(_posKey(normalized));
    _prefs.remove('playback_pos_${normalized.hashCode}');
    _prefs.remove('playback_pos_${path.hashCode}');
  }

  String _psdLayerKey(String path) {
    final normalized = path.replaceAll(r'\', '/').toLowerCase();
    return 'psd_hidden_layers_${normalized.hashCode}';
  }

  Set<int>? getSavedPsdHiddenLayers(String path) {
    final key = _psdLayerKey(path);
    final raw = _prefs.getString(key);
    if (raw == null) return null;
    try {
      final list = jsonDecode(raw) as List;
      return list.map((e) => (e as num).toInt()).toSet();
    } catch (_) {
      return null;
    }
  }

  Future<void> savePsdHiddenLayers(String path, Set<int> hiddenIndices) async {
    final key = _psdLayerKey(path);
    await _prefs.setString(key, jsonEncode(hiddenIndices.toList()));
  }

  Future<void> clearSavedPsdHiddenLayers(String path) async {
    final key = _psdLayerKey(path);
    await _prefs.remove(key);
  }

  T _readEnum<T extends Enum>(String key, List<T> values, T fallback) {
    final name = _prefs.getString(key);
    if (name == null) return fallback;
    return values.firstWhere((e) => e.name == name, orElse: () => fallback);
  }

  List<String> _readStringList(String key) {
    final raw = _prefs.getString(key);
    if (raw == null) return const [];
    try {
      return List<String>.from(jsonDecode(raw) as List);
    } catch (_) {
      return const [];
    }
  }
}
