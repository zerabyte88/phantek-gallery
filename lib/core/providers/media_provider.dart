import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/media_item.dart';
import '../enums/sort_option.dart';
import '../enums/filter_option.dart';
import '../utils/natural_sort.dart';
import '../services/media_scanner_service.dart';
import '../services/media_cache_service.dart';
import 'settings_provider.dart';

final mediaScannerProvider = Provider<MediaScannerService>(
  (_) => MediaScannerService(),
);

class MediaListNotifier extends AsyncNotifier<List<MediaItem>> {
  final Set<String> _deletedIds = {};
  bool _backgroundRefreshing = false;
  Future<List<MediaItem>>? _inFlightScan;
  String? _inFlightExcludedKey;

  @override
  Future<List<MediaItem>> build() async {
    final excludedFolders = ref.watch(
      settingsNotifierProvider.select((s) => s.excludedFolders),
    );

    final cached = await MediaCacheService.instance.load();
    if (cached != null && cached.isNotEmpty) {
      final visible = cached
          .where((e) => !excludedFolders.any((f) => e.path.startsWith(f)))
          .where((e) => !_deletedIds.contains(e.id))
          .toList();

      Future.microtask(() => _backgroundRefresh(excludedFolders));
      return visible;
    }

    return _scan(excludedFolders);
  }

  String _excludedKey(List<String> excludedFolders) =>
      excludedFolders.join('\u0000');

  Future<List<MediaItem>> _scan(
    List<String> excludedFolders, {
    bool forceNew = false,
  }) async {
    final key = _excludedKey(excludedFolders);
    Future<List<MediaItem>> scanFuture;

    if (!forceNew && _inFlightScan != null && _inFlightExcludedKey == key) {
      scanFuture = _inFlightScan!;
    } else {
      final previous = _inFlightScan;
      if (previous != null) {
        // Serialize overlapping scans; start a fresh one when forceNew is set.
        try {
          await previous;
        } catch (_) {}
        if (!forceNew && _inFlightScan != null && _inFlightExcludedKey == key) {
          scanFuture = _inFlightScan!;
        } else {
          scanFuture = _startScan(excludedFolders, key);
        }
      } else {
        scanFuture = _startScan(excludedFolders, key);
      }
    }

    final items = await scanFuture;
    if (_deletedIds.isEmpty) return items;
    return items.where((e) => !_deletedIds.contains(e.id)).toList();
  }

  Future<List<MediaItem>> _startScan(
    List<String> excludedFolders,
    String key,
  ) {
    final scanner = ref.read(mediaScannerProvider);
    late final Future<List<MediaItem>> future;
    future = () async {
      try {
        final items = await scanner.scanAll(excludedFolders: excludedFolders);
        MediaCacheService.instance.save(items);
        return items;
      } finally {
        if (identical(_inFlightScan, future)) {
          _inFlightScan = null;
          _inFlightExcludedKey = null;
        }
      }
    }();
    _inFlightScan = future;
    _inFlightExcludedKey = key;
    return future;
  }

  Future<void> _backgroundRefresh(List<String> excludedFolders) async {
    if (_backgroundRefreshing) return;
    _backgroundRefreshing = true;
    try {
      final fresh = await _scan(excludedFolders);
      if (state.hasValue) {
        state = AsyncData(fresh);
      }
    } catch (_) {
    } finally {
      _backgroundRefreshing = false;
    }
  }

  Set<String> get deletedIds => Set.unmodifiable(_deletedIds);

  void removeItems(Iterable<String> ids) {
    _deletedIds.addAll(ids);
    state = state.whenData(
      (items) => items.where((e) => !_deletedIds.contains(e.id)).toList(),
    );
  }

  void restoreItems(Iterable<String> ids) {
    _deletedIds.removeAll(ids);
  }

  void updateItem(MediaItem updated) {
    state = state.whenData(
      (items) => items.map((e) => e.id == updated.id ? updated : e).toList(),
    );
  }

  Future<void> refresh({bool forceNew = false}) async {
    final settings = ref.read(settingsNotifierProvider);
    final updated = await AsyncValue.guard(
      () => _scan(settings.excludedFolders, forceNew: forceNew),
    );
    if (updated.hasValue) {
      state = updated;
    }
  }
}

final mediaListProvider =
    AsyncNotifierProvider<MediaListNotifier, List<MediaItem>>(
        MediaListNotifier.new);

final filteredMediaProvider = Provider<AsyncValue<List<MediaItem>>>((ref) {
  final raw = ref.watch(mediaListProvider);
  final settings = ref.watch(settingsNotifierProvider);
  return raw.whenData((items) => applyFiltersAndSort(
        items,
        sort: settings.defaultSort,
        filter: settings.defaultFilter,
      ));
});

List<MediaItem> applyFiltersAndSort(
  List<MediaItem> items, {
  required SortOption sort,
  required FilterOption filter,
}) {
  var result = switch (filter) {
    FilterOption.all || FilterOption.albums => items,
    FilterOption.photosOnly => items.where((e) => !e.isVideo).toList(),
    FilterOption.videosOnly => items.where((e) => e.isVideo).toList(),
  };

  return switch (sort) {
    SortOption.newest => [...result]
      ..sort((a, b) => b.timeAdded.compareTo(a.timeAdded)),
    SortOption.oldest => [...result]
      ..sort((a, b) => a.timeAdded.compareTo(b.timeAdded)),
    SortOption.shootingTimeDesc => [...result]
      ..sort((a, b) => b.date.compareTo(a.date)),
    SortOption.shootingTimeAsc => [...result]
      ..sort((a, b) => a.date.compareTo(b.date)),
    SortOption.nameAZ => [...result]
      ..sort((a, b) => naturalCompare(a.name, b.name)),
    SortOption.nameZA => [...result]
      ..sort((a, b) => naturalCompare(b.name, a.name)),
    SortOption.sizeDesc => [...result]
      ..sort((a, b) => b.size.compareTo(a.size)),
    SortOption.sizeAsc => [...result]..sort((a, b) => a.size.compareTo(b.size)),
    SortOption.albumAZ => [...result]
      ..sort((a, b) {
        final c = naturalCompare(a.albumName, b.albumName);
        return c != 0 ? c : naturalCompare(a.name, b.name);
      }),
    SortOption.albumZA => [...result]
      ..sort((a, b) {
        final c = naturalCompare(b.albumName, a.albumName);
        return c != 0 ? c : naturalCompare(a.name, b.name);
      }),
  };
}

/// Active media ID in viewer, used by grids to keep scroll aligned.
final activeViewerMediaIdProvider = StateProvider<String?>((ref) => null);
