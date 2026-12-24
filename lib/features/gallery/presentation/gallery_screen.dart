import 'dart:async';
import 'dart:io';
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:photo_manager/photo_manager.dart' hide FilterOption;
import '../../../core/enums/filter_option.dart';
import '../../../core/enums/sort_option.dart';
import '../../../core/enums/startup_screen.dart';
import '../../../core/enums/thumbnail_crop_style.dart';
import '../../../core/enums/timeline_grouping.dart';
import '../../../core/models/album.dart';
import '../../../core/models/media_item.dart';
import '../../../core/models/settings_model.dart';
import '../../../core/providers/media_provider.dart';
import '../../../core/providers/settings_provider.dart';
import '../../../core/providers/trash_provider.dart';
import '../../../core/services/permission_service.dart';
import '../../../core/localization/app_localizations.dart';
import '../../../core/services/share_service.dart';
import '../../../app/router.dart';
import '../../../core/utils/media_utils.dart';
import '../../../core/widgets/bouncy_tap.dart';
import '../../../core/widgets/styled_popup_menu.dart';
import '../../../core/widgets/theme_header_background.dart';
import 'widgets/album_grid_item.dart';
import 'widgets/drag_select_grid.dart';
import 'widgets/fast_scroll_handle.dart';
import 'widgets/filter_sort_bar.dart';
import 'widgets/grid_hi_res_scope.dart';
import 'widgets/media_grid_item.dart';
import 'widgets/delete_confirmation_sheet.dart';
import 'widgets/manga_folder_picker_sheet.dart';
import 'widgets/move_copy_album_sheet.dart';
import 'widgets/selection_action_bar.dart';
import '../../../core/widgets/feedback_pill.dart';

class GalleryScreen extends ConsumerStatefulWidget {
  const GalleryScreen({super.key});

  @override
  ConsumerState<GalleryScreen> createState() => _GalleryScreenState();
}

class _GalleryScreenState extends ConsumerState<GalleryScreen>
    with WidgetsBindingObserver, SingleTickerProviderStateMixin {
  static const _tabs = [
    FilterOption.all,
    FilterOption.photosOnly,
    FilterOption.videosOnly,
    FilterOption.albums,
  ];

  late final PageController _pageController;
  late final AnimationController _searchAnimController;
  late final CurvedAnimation _searchCurvedAnim;
  final FocusNode _searchFocusNode = FocusNode();
  late int _currentPage;
  bool _isTabTapTransition = false;
  int? _pendingTapTargetPage;
  Timer? _tabTapTimer;
  Timer? _searchDebounce;
  final Set<String> _selected = {};
  bool _selecting = false;
  bool _isPinching = false;
  bool _isPinchBusy = false;
  bool _isSearching = false;
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';
  DateTime _lastAutoRefresh = DateTime.fromMillisecondsSinceEpoch(0);

  final Map<FilterOption, ScrollController> _scrollControllers = {
    FilterOption.all: ScrollController(),
    FilterOption.photosOnly: ScrollController(),
    FilterOption.videosOnly: ScrollController(),
    FilterOption.albums: ScrollController(),
  };

  List<MediaItem>? _cachedAllItemsRef;
  SortOption? _cachedSort;
  String? _cachedSearchQuery;
  List<String>? _cachedFavoriteIds;
  bool? _cachedFilterSmall;
  bool? _cachedShowHidden;

  List<MediaItem> _cachedFilteredItems = const [];
  List<MediaItem> _memoizedAll = const [];
  List<MediaItem> _memoizedPhotos = const [];
  List<MediaItem> _memoizedVideos = const [];
  List<Album> _memoizedAlbums = const [];
  bool _albumsDirty = true;

  Map<String, int> _memoizedAllIndex = const {};
  Map<String, int> _memoizedPhotosIndex = const {};
  Map<String, int> _memoizedVideosIndex = const {};

  final Map<FilterOption, List<MediaItem>> _cachedGroupItems = {};
  final Map<FilterOption, TimelineGrouping> _cachedGroupTimelineGrouping = {};
  final Map<FilterOption, int> _cachedGroupDay = {};
  final Map<FilterOption, int> _cachedGroupColumns = {};
  final Map<FilterOption, String> _cachedGroupLocale = {};
  final Map<FilterOption, List<_TimelineRow>> _cachedTimelineRows = {};
  final Map<FilterOption, Map<String, int>> _cachedTimelineRowIndexMaps = {};
  final Map<FilterOption, Map<String, int>> _cachedMediaRowMaps = {};
  final Map<FilterOption, List<int>> _cachedTimelineOrderedIndices = {};

  // Single-entry cache so pinch offset sync and preview share one timeline build.
  List<MediaItem>? _previewTlItems;
  TimelineGrouping? _previewTlGrouping;
  int? _previewTlCols;
  int? _previewTlDay;
  String? _previewTlLocale;
  ({
    List<_TimelineRow> rows,
    Map<String, int> rowIndexMap,
    Map<String, int> mediaRowMap,
    List<int> orderedItemIndices,
  })? _previewTlData;

  ({
    List<_TimelineRow> rows,
    Map<String, int> rowIndexMap,
    Map<String, int> mediaRowMap,
    List<int> orderedItemIndices,
  }) _getOrBuildPreviewTimelineData(
    List<MediaItem> items,
    SettingsModel settings,
    int targetCols,
  ) {
    final now = DateTime.now();
    final dayKey = now.year * 10000 + now.month * 100 + now.day;
    final localeCode = Localizations.localeOf(context).toString();
    if (_previewTlData != null &&
        identical(_previewTlItems, items) &&
        _previewTlGrouping == settings.timelineGrouping &&
        _previewTlCols == targetCols &&
        _previewTlDay == dayKey &&
        _previewTlLocale == localeCode) {
      return _previewTlData!;
    }
    final todayDate = DateTime(now.year, now.month, now.day);
    final built = _buildTimelineData(items, settings, targetCols, todayDate);
    _previewTlItems = items;
    _previewTlGrouping = settings.timelineGrouping;
    _previewTlCols = targetCols;
    _previewTlDay = dayKey;
    _previewTlLocale = localeCode;
    _previewTlData = built;
    return built;
  }

  static const List<String> _monthNames = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];

  static double _timelineHeaderHeight(double textScale) =>
      18.0 + 6.0 + (13.0 * 1.4 * textScale);

  static double _timelineRowHeight(
    _TimelineRow row,
    double tileHeight,
    double headerHeight,
  ) =>
      row.isHeader
          ? headerHeight
          : tileHeight + (row.isLastInGroup ? 0.0 : 3.0);

  static Map<String, int> _buildIndexMap(List<MediaItem> items) {
    final map = <String, int>{};
    for (var i = 0; i < items.length; i++) {
      map[items[i].id] = i;
    }
    return map;
  }

  void _updateMemoizedTabs(List<MediaItem> allItems, SettingsModel settings) {
    final favoritesChanged = _cachedFavoriteIds != settings.favoriteIds;
    final tabsUnchanged = identical(_cachedAllItemsRef, allItems) &&
        _cachedSort == settings.defaultSort &&
        _cachedSearchQuery == _searchQuery &&
        _cachedFilterSmall == settings.filterSmallImages &&
        _cachedShowHidden == settings.showHiddenFiles;
    if (tabsUnchanged) {
      if (favoritesChanged) {
        _cachedFavoriteIds = settings.favoriteIds;
        _albumsDirty = true;
      }
      return;
    }

    _cachedAllItemsRef = allItems;
    _cachedSort = settings.defaultSort;
    _cachedSearchQuery = _searchQuery;
    _cachedFavoriteIds = settings.favoriteIds;
    _cachedFilterSmall = settings.filterSmallImages;
    _cachedShowHidden = settings.showHiddenFiles;

    var filteredItems = allItems;
    if (!settings.showHiddenFiles) {
      filteredItems =
          filteredItems.where((e) => !MediaUtils.isHiddenPath(e.path)).toList();
    }
    if (settings.filterSmallImages) {
      filteredItems =
          filteredItems.where((e) => e.isVideo || e.size >= 50 * 1024).toList();
    }

    _cachedFilteredItems = filteredItems;
    _memoizedAll = applyFiltersAndSort(
      _filterBySearch(filteredItems),
      sort: settings.defaultSort,
      filter: FilterOption.all,
    );
    _memoizedPhotos = _memoizedAll.where((e) => !e.isVideo).toList();
    _memoizedVideos = _memoizedAll.where((e) => e.isVideo).toList();
    _memoizedAllIndex = _buildIndexMap(_memoizedAll);
    _memoizedPhotosIndex = _buildIndexMap(_memoizedPhotos);
    _memoizedVideosIndex = _buildIndexMap(_memoizedVideos);
    _albumsDirty = true;
  }

  List<Album> _getMemoizedAlbums(SettingsModel settings) {
    if (_albumsDirty) {
      _memoizedAlbums = _filterAlbumsBySearch(
        groupMediaIntoAlbums(
          _cachedFilteredItems,
          sort: settings.defaultSort,
          favoriteIds: settings.favoriteIds,
        ),
      );
      _albumsDirty = false;
    }
    return _memoizedAlbums;
  }

  List<MediaItem> get _currentTabItems {
    if (_currentPage >= 0 && _currentPage < _tabs.length) {
      switch (_tabs[_currentPage]) {
        case FilterOption.photosOnly:
          return _memoizedPhotos;
        case FilterOption.videosOnly:
          return _memoizedVideos;
        case FilterOption.all:
        case FilterOption.albums:
          return _memoizedAll;
      }
    }
    return _memoizedAll;
  }

  void _setPinching(bool pinching) {
    if (_isPinching == pinching) return;
    if (pinching && _pageController.hasClients) {
      _pageController.jumpTo(_pageController.offset);
    }
    setState(() => _isPinching = pinching);
  }

  void _setPinchBusy(bool busy) {
    if (_isPinchBusy == busy) return;
    setState(() => _isPinchBusy = busy);
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _searchAnimController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 350),
    );
    _searchCurvedAnim = CurvedAnimation(
      parent: _searchAnimController,
      curve: Curves.easeOutCubic,
      reverseCurve: Curves.easeInCubic,
    );
    final settings = ref.read(settingsNotifierProvider);
    final startupFilter = switch (settings.startupScreen) {
      StartupScreen.all => FilterOption.all,
      StartupScreen.photosOnly => FilterOption.photosOnly,
      StartupScreen.videosOnly => FilterOption.videosOnly,
      StartupScreen.albums => FilterOption.albums,
    };
    final tabIdx = _tabs.indexOf(startupFilter);
    _currentPage = tabIdx >= 0 ? tabIdx : 0;
    _pageController = PageController(initialPage: _currentPage);
    WidgetsBinding.instance.addPostFrameCallback((_) => _bootstrap());
    _initMediaChangeObserver();
  }

  void _onMediaStoreChanged(MethodCall _) {
    _triggerAutoRefresh();
  }

  void _initMediaChangeObserver() {
    try {
      PhotoManager.addChangeCallback(_onMediaStoreChanged);
      PhotoManager.startChangeNotify().catchError((_) {});
    } catch (_) {}
  }

  void _triggerAutoRefresh() {
    final now = DateTime.now();
    if (now.difference(_lastAutoRefresh).inMilliseconds < 1000) return;
    _lastAutoRefresh = now;
    if (mounted) {
      ref.read(mediaListProvider.notifier).refresh();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _triggerAutoRefresh();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _tabTapTimer?.cancel();
    _searchDebounce?.cancel();
    try {
      PhotoManager.removeChangeCallback(_onMediaStoreChanged);
      PhotoManager.stopChangeNotify().catchError((_) {});
    } catch (_) {}
    _searchCurvedAnim.dispose();
    _searchAnimController.dispose();
    _searchFocusNode.dispose();
    _searchController.dispose();
    _pageController.dispose();
    for (final c in _scrollControllers.values) {
      c.dispose();
    }
    super.dispose();
  }

  void _scrollToActiveMedia(String mediaId) {
    if (!mounted) return;
    final currentTab = _tabs[_currentPage];
    final controller = _scrollControllers[currentTab];
    if (controller == null || !controller.hasClients) return;

    final List<MediaItem> currentItems;
    switch (currentTab) {
      case FilterOption.photosOnly:
        currentItems = _memoizedPhotos;
        break;
      case FilterOption.videosOnly:
        currentItems = _memoizedVideos;
        break;
      default:
        currentItems = _memoizedAll;
        break;
    }

    final settings = ref.read(settingsNotifierProvider);
    if (settings.timelineGrouping != TimelineGrouping.continuous) {
      final timeline =
          _getOrBuildTimelineData(currentItems, currentTab, settings);
      final targetRowIdx = timeline.mediaRowMap[mediaId];
      if (targetRowIdx == null) return;

      final screenWidth = MediaQuery.sizeOf(context).width;
      final cols = settings.gridColumns.clamp(1, 12);
      final aspectRatio =
          settings.thumbnailCropStyle == ThumbnailCropStyle.adaptive
              ? 0.8
              : 1.0;
      final tileWidth = (screenWidth - 6.0 - (cols - 1) * 3.0) / cols;
      final tileHeight = tileWidth / aspectRatio;
      final headerHeight = _timelineHeaderHeight(
        MediaQuery.textScalerOf(context).scale(1.0),
      );

      var y = 0.0;
      for (var i = 0; i < targetRowIdx; i++) {
        y += _timelineRowHeight(timeline.rows[i], tileHeight, headerHeight);
      }

      final rowTop = y;
      final rowBottom = rowTop + tileHeight;
      final viewportHeight = controller.position.viewportDimension;
      final viewportTop = controller.offset;
      final viewportBottom = viewportTop + viewportHeight;
      final effectiveTopThreshold =
          viewportTop <= 0.0 ? 0.0 : viewportTop + 10.0;
      if (rowTop >= effectiveTopThreshold &&
          rowBottom <= viewportBottom - 10.0) {
        return;
      }
      final ideal = (rowTop - (viewportHeight - tileHeight) / 2.0)
          .clamp(0.0, controller.position.maxScrollExtent);
      if ((ideal - controller.offset).abs() > 1.0) {
        controller.jumpTo(ideal);
      }
      return;
    }

    final index = currentItems.indexWhere((e) => e.id == mediaId);
    if (index < 0) return;

    final targetOffset = MediaUtils.calculateGridScrollOffset(
      index: index,
      crossAxisCount: settings.gridColumns,
      screenWidth: MediaQuery.sizeOf(context).width,
      viewportHeight: controller.position.viewportDimension,
      currentScrollOffset: controller.offset,
      maxScrollExtent: controller.position.maxScrollExtent,
      paddingHorizontal: 6.0,
      paddingTop: 2.0,
      spacing: 3.0,
    );

    if ((targetOffset - controller.offset).abs() > 1.0) {
      controller.jumpTo(targetOffset);
    }
  }

  void _openSearch() {
    setState(() {
      _isSearching = true;
    });
    _searchAnimController.forward().then((_) {
      if (mounted && _isSearching) {
        _searchFocusNode.requestFocus();
      }
    });
  }

  void _clearSearch() {
    _searchDebounce?.cancel();
    _searchFocusNode.unfocus();
    _searchAnimController.reverse().then((_) {
      if (mounted) {
        setState(() {
          _isSearching = false;
          _searchController.clear();
          _searchQuery = '';
        });
      }
    });
  }

  void _onSearchChanged(String raw, int sourceCount) {
    final q = raw.trim();
    if (q.isEmpty || sourceCount <= 250) {
      _searchDebounce?.cancel();
      if (_searchQuery != q) {
        setState(() => _searchQuery = q);
      }
      return;
    }
    _searchDebounce?.cancel();
    _searchDebounce = Timer(const Duration(milliseconds: 120), () {
      if (mounted && _searchQuery != q) {
        setState(() => _searchQuery = q);
      }
    });
  }

  List<MediaItem> _filterBySearch(List<MediaItem> items) {
    if (_searchQuery.isEmpty) return items;
    final q = _searchQuery.toLowerCase();
    return items.where((e) {
      return e.name.toLowerCase().contains(q) ||
          e.path.toLowerCase().contains(q) ||
          e.albumName.toLowerCase().contains(q);
    }).toList();
  }

  List<Album> _filterAlbumsBySearch(List<Album> albums) {
    if (_searchQuery.isEmpty) return albums;
    final q = _searchQuery.toLowerCase();
    return albums.where((a) => a.name.toLowerCase().contains(q)).toList();
  }

  Future<void> _bootstrap() async {
    var alreadyHadPermission = false;
    try {
      alreadyHadPermission =
          await PermissionService.instance.hasMediaPermission();
    } catch (_) {
      alreadyHadPermission = false;
    }
    if (!mounted) return;

    final granted = alreadyHadPermission ||
        await PermissionService.instance.requestMediaPermissions();
    if (!mounted || !granted) return;

    final mediaState = ref.read(mediaListProvider);
    final needsRefresh = !alreadyHadPermission ||
        mediaState.hasError ||
        (mediaState.hasValue && mediaState.value!.isEmpty);
    if (needsRefresh) {
      ref.read(mediaListProvider.notifier).refresh();
    }
  }

  void _onTabSelected(FilterOption f) {
    final targetIdx = _tabs.indexOf(f);
    if (targetIdx != -1 && targetIdx != _currentPage) {
      _tabTapTimer?.cancel();
      setState(() {
        _currentPage = targetIdx;
        _isTabTapTransition = true;
        _pendingTapTargetPage = targetIdx;
        if (_selected.isNotEmpty) {
          _selected.clear();
          _selecting = false;
        }
      });
      _tabTapTimer = Timer(const Duration(milliseconds: 300), () {
        if (!mounted) return;
        setState(() {
          _isTabTapTransition = false;
          _pendingTapTargetPage = null;
        });
      });
      if (_pageController.hasClients) {
        _pageController.jumpToPage(targetIdx);
      }
    }
  }

  void _onPageChanged(int index) {
    if (_pendingTapTargetPage != null && index != _pendingTapTargetPage) {
      return;
    }
    if (index == _pendingTapTargetPage) {
      _pendingTapTargetPage = null;
    }
    if (_currentPage != index) {
      setState(() {
        _currentPage = index;
        if (_selected.isNotEmpty) {
          _selected.clear();
          _selecting = false;
        }
      });
    }
  }

  void _toggleSelect(String id) {
    setState(() {
      if (_selected.contains(id)) {
        _selected.remove(id);
        if (_selected.isEmpty) _selecting = false;
      } else {
        _selected.add(id);
      }
    });
  }

  void _startSelect(String id) {
    HapticFeedback.mediumImpact();
    setState(() {
      _selecting = true;
      _selected.add(id);
    });
  }

  void _clearSelection() {
    setState(() {
      _selected.clear();
      _selecting = false;
    });
  }

  void _onDragSelectionChanged(Set<String> ids, bool select) {
    if (ids.isEmpty) return;
    setState(() {
      if (select) {
        _selected.addAll(ids);
        _selecting = true;
      } else {
        _selected.removeAll(ids);
      }
    });
  }

  Future<void> _deleteSelected(List<MediaItem> allItems) async {
    final settings = ref.read(settingsNotifierProvider);
    final toDelete = allItems.where((e) => _selected.contains(e.id)).toList();

    final confirm = await _confirmDelete(toDelete.length);
    if (!confirm || !mounted) return;

    final hasPerm = await PermissionService.instance.ensureManageStorage();
    if (!hasPerm) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
                'Manage All Files permission is required to delete or move items to trash.'),
          ),
        );
      }
      return;
    }

    final toDeleteIds = toDelete.map((e) => e.id).toSet();
    ref.read(mediaListProvider.notifier).removeItems(toDeleteIds);
    _clearSelection();

    final trashedIds = <String>[];
    var successCount = 0;
    for (final item in toDelete) {
      try {
        if (settings.enableTrash) {
          await ref
              .read(trashProvider.notifier)
              .moveToTrash(id: item.id, path: item.path, isVideo: item.isVideo);
          trashedIds.add(item.id);
        } else {
          final f = File(item.path);
          if (await f.exists()) await f.delete();
          try {
            await PhotoManager.editor.deleteWithIds([item.id]);
          } catch (_) {}
        }
        successCount++;
      } catch (e) {
        debugPrint('Delete/trash error on ${item.path}: $e');
      }
    }
    if (mounted) {
      ref.read(mediaListProvider.notifier).refresh();
      if (settings.enableTrash && trashedIds.isNotEmpty) {
        final msg = trashedIds.length == 1
            ? context.tr.itemMovedToTrash(toDelete.first.name)
            : context.tr.itemsMovedToTrashCount(trashedIds.length);
        showTrashUndoSnackBar(
          context: context,
          ref: ref,
          trashedIds: trashedIds,
          message: msg,
        );
      } else if (successCount < toDelete.length) {
        showFeedbackPill(
          context,
          message: 'Processed $successCount of ${toDelete.length} items.',
          icon: Icons.info_outline_rounded,
        );
      } else {
        showFeedbackPill(
          context,
          message: context.tr.delete,
          icon: Icons.delete_forever_rounded,
        );
      }
    }
  }

  void _toggleFavoriteSelected(List<MediaItem> allItems) {
    final ids =
        allItems.where((e) => _selected.contains(e.id)).map((e) => e.id).toList();
    if (ids.isEmpty) return;
    final currentFavs = ref.read(settingsNotifierProvider).favoriteIds;
    final allFav = ids.every((id) => currentFavs.contains(id));
    final updated = List<String>.from(currentFavs);
    if (allFav) {
      updated.removeWhere((id) => ids.contains(id));
    } else {
      for (final id in ids) {
        if (!updated.contains(id)) updated.add(id);
      }
    }
    ref
        .read(settingsNotifierProvider.notifier)
        .update((s) => s.copyWith(favoriteIds: updated));
    _clearSelection();
  }

  Future<void> _moveCopySelected(List<MediaItem> allItems) async {
    final chosen = allItems.where((e) => _selected.contains(e.id)).toList();
    if (chosen.isEmpty) return;
    final outcome = await showMoveCopyFlow(context, ref, chosen);
    if (outcome != null && mounted) {
      _clearSelection();
    }
  }

  Future<bool> _confirmDelete(int count) async {
    final settings = ref.read(settingsNotifierProvider);
    final isTrash = settings.enableTrash;
    final itemText = context.tr.itemsCount(count);
    final title = isTrash
        ? context.tr.moveToTrashTitle
        : context.tr.deletePermanentlyTitle;
    final contentText = isTrash
        ? context.tr.moveToTrashConfirm(itemText)
        : context.tr.deletePermanentlyConfirm(itemText);

    return showDeleteConfirmationSheet(
      context,
      title: title,
      contentText: contentText,
      isTrash: isTrash,
    );
  }

  Future<void> _deleteSelectedAlbums(
    List<MediaItem> allItems,
    List<Album> allAlbums,
  ) async {
    final settings = ref.read(settingsNotifierProvider);
    final selectedAlbums =
        allAlbums.where((a) => _selected.contains(a.name)).toList();
    if (selectedAlbums.isEmpty) return;

    final toDelete = allItems.where((item) {
      if (_selected.contains(item.albumName)) return true;
      if (_selected.contains('Favorites') &&
          settings.favoriteIds.contains(item.id)) {
        return true;
      }
      return false;
    }).toList();

    final albumCount = selectedAlbums.length;
    final albumText = albumCount == 1 ? '1 album' : '$albumCount albums';
    final mediaText =
        toDelete.length == 1 ? '1 item' : '${toDelete.length} items';

    final isTrash = settings.enableTrash;
    final title = isTrash
        ? 'Move $albumText to Trash?'
        : 'Delete $albumText Permanently?';
    final contentText = isTrash
        ? 'All $mediaText inside $albumText will be moved to trash.'
        : 'All $mediaText inside $albumText will be permanently deleted. This action cannot be undone.';

    final confirm = await showDeleteConfirmationSheet(
      context,
      title: title,
      contentText: contentText,
      isTrash: isTrash,
    );

    if (confirm != true || !mounted) return;

    final hasPerm = await PermissionService.instance.ensureManageStorage();
    if (!hasPerm) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(context.tr.manageFilesPermissionRequired),
          ),
        );
      }
      return;
    }

    final toDeleteIds = toDelete.map((e) => e.id).toSet();
    ref.read(mediaListProvider.notifier).removeItems(toDeleteIds);
    _clearSelection();

    final trashedIds = <String>[];
    var successCount = 0;
    for (final item in toDelete) {
      try {
        if (settings.enableTrash) {
          await ref.read(trashProvider.notifier).moveToTrash(
                id: item.id,
                path: item.path,
                isVideo: item.isVideo,
              );
          trashedIds.add(item.id);
        } else {
          final f = File(item.path);
          if (await f.exists()) await f.delete();
          try {
            await PhotoManager.editor.deleteWithIds([item.id]);
          } catch (_) {}
        }
        successCount++;
      } catch (e) {
        debugPrint('Delete/trash error on ${item.path}: $e');
      }
    }
    if (mounted) {
      ref.read(mediaListProvider.notifier).refresh();
      if (isTrash && trashedIds.isNotEmpty) {
        final msg = trashedIds.length == 1
            ? context.tr.itemMovedToTrash(toDelete.first.name)
            : context.tr.itemsMovedToTrashCount(trashedIds.length);
        showTrashUndoSnackBar(
          context: context,
          ref: ref,
          trashedIds: trashedIds,
          message: msg,
        );
      } else if (successCount < toDelete.length) {
        showFeedbackPill(
          context,
          message: 'Processed $successCount of ${toDelete.length} items.',
          icon: Icons.info_outline_rounded,
        );
      } else {
        showFeedbackPill(
          context,
          message: successCount == 1
              ? context.tr.itemDeleted(toDelete.first.name)
              : context.tr.itemsDeletedCount(successCount),
          icon: Icons.delete_forever_rounded,
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<String?>(activeViewerMediaIdProvider, (_, nextId) {
      if (nextId != null) {
        _scrollToActiveMedia(nextId);
      }
    });

    final mediaAsync = ref.watch(mediaListProvider);
    final settings = ref.watch(settingsNotifierProvider);
    final isAlbums = _tabs[_currentPage] == FilterOption.albums;
    if (mediaAsync.hasValue) {
      _updateMemoizedTabs(mediaAsync.value!, settings);
    }

    return PopScope(
      canPop: !_selecting && !_isSearching,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) {
          if (_isSearching) {
            _clearSearch();
          } else if (_selecting) {
            _clearSelection();
          }
        }
      },
      child: Scaffold(
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          elevation: 0,
          flexibleSpace: Stack(
            fit: StackFit.expand,
            children: [
              const RepaintBoundary(
                child: ThemeHeaderBackground(),
              ),
              DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Theme.of(context)
                          .scaffoldBackgroundColor
                          .withValues(alpha: 0.56),
                      Theme.of(context)
                          .scaffoldBackgroundColor
                          .withValues(alpha: 0.36),
                      Theme.of(context)
                          .scaffoldBackgroundColor
                          .withValues(alpha: 0.06),
                    ],
                    stops: const [0.0, 0.46, 1.0],
                  ),
                ),
              ),
              AnimatedBuilder(
                animation: _searchAnimController,
                builder: (context, _) {
                  final progress = _searchAnimController.value;
                  if (progress == 0.0 && !_isSearching) {
                    return const SizedBox.shrink();
                  }

                  final curvedProgress = _searchCurvedAnim.value;

                  final cs = Theme.of(context).colorScheme;

                  final topPadding = MediaQuery.paddingOf(context).top;
                  final clampedProgress = curvedProgress.clamp(0.0, 1.0);
                  final blurSigma = 20.0 * clampedProgress;
                  return Positioned(
                    top: 0,
                    left: 0,
                    right: 0,
                    height: topPadding + kToolbarHeight,
                    child: SafeArea(
                      bottom: false,
                      child: SizedBox(
                        height: kToolbarHeight,
                        child: Center(
                          child: Transform.translate(
                            offset: Offset(20.0 * (1.0 - curvedProgress), 0.0),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 16.0,
                              ),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: ClipRRect(
                                      borderRadius: BorderRadius.circular(20),
                                      child: BackdropFilter(
                                        filter: ImageFilter.blur(
                                          sigmaX: blurSigma,
                                          sigmaY: blurSigma,
                                        ),
                                        child: Container(
                                          height: 40,
                                          padding: const EdgeInsets.symmetric(
                                              horizontal: 12),
                                          decoration: BoxDecoration(
                                            color: cs.surfaceContainerHighest
                                                .withValues(
                                                    alpha:
                                                        0.68 * clampedProgress),
                                            borderRadius:
                                                BorderRadius.circular(20),
                                          ),
                                          child: Opacity(
                                            opacity: clampedProgress,
                                            child: Row(
                                              children: [
                                                Icon(
                                                  Icons.search_rounded,
                                                  size: 18,
                                                  color: cs.onSurfaceVariant,
                                                ),
                                                const SizedBox(width: 8),
                                                Expanded(
                                                  child: TextField(
                                                    controller:
                                                        _searchController,
                                                    focusNode: _searchFocusNode,
                                                    style: TextStyle(
                                                      fontSize: 14,
                                                      color: cs.onSurface,
                                                    ),
                                                    textInputAction:
                                                        TextInputAction.search,
                                                    decoration: InputDecoration(
                                                      hintText:
                                                          context.tr.searchHint,
                                                      isDense: true,
                                                      contentPadding:
                                                          const EdgeInsets
                                                              .symmetric(
                                                              vertical: 8),
                                                      border: InputBorder.none,
                                                      hintStyle: TextStyle(
                                                        color:
                                                            cs.onSurfaceVariant,
                                                        fontSize: 14,
                                                      ),
                                                    ),
                                                    onChanged: (q) =>
                                                        _onSearchChanged(
                                                      q,
                                                      (mediaAsync.valueOrNull ??
                                                              const [])
                                                          .length,
                                                    ),
                                                    onSubmitted: (raw) {
                                                      _searchDebounce?.cancel();
                                                      final q = raw.trim();
                                                      if (_searchQuery != q) {
                                                        setState(() =>
                                                            _searchQuery = q);
                                                      }
                                                    },
                                                  ),
                                                ),
                                                ValueListenableBuilder<
                                                    TextEditingValue>(
                                                  valueListenable:
                                                      _searchController,
                                                  builder: (context, value, _) {
                                                    if (value.text.isEmpty) {
                                                      return const SizedBox
                                                          .shrink();
                                                    }
                                                    return BouncyTap(
                                                      scaleDown: 0.88,
                                                      onTap: () {
                                                        _searchDebounce
                                                            ?.cancel();
                                                        _searchController
                                                            .clear();
                                                        if (_searchQuery
                                                            .isNotEmpty) {
                                                          setState(() =>
                                                              _searchQuery =
                                                                  '');
                                                        }
                                                      },
                                                      child: Padding(
                                                        padding:
                                                            const EdgeInsets
                                                                .only(left: 4),
                                                        child: Icon(
                                                          Icons.close_rounded,
                                                          size: 18,
                                                          color: cs
                                                              .onSurfaceVariant,
                                                        ),
                                                      ),
                                                    );
                                                  },
                                                ),
                                              ],
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Opacity(
                                    opacity: clampedProgress,
                                    child: BouncyTap(
                                      key: const ValueKey(
                                          'search_cancel_button'),
                                      scaleDown: 0.92,
                                      onTap: _clearSearch,
                                      child: Padding(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 6.0,
                                          vertical: 6.0,
                                        ),
                                        child: Text(
                                          context.tr.cancel,
                                          style: TextStyle(
                                            color: cs.primary,
                                            fontSize: 14,
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),
            ],
          ),
          automaticallyImplyLeading: false,
          leading: _selecting
              ? SelectionSelectAllButton(
                  selectedCount: _selected.length,
                  totalCount: isAlbums
                      ? (mediaAsync.hasValue
                          ? _getMemoizedAlbums(settings).length
                          : 0)
                      : _currentTabItems.length,
                  onPressed: () {
                    if (isAlbums) {
                      final allAlbums = mediaAsync.hasValue
                          ? _getMemoizedAlbums(settings)
                          : const <Album>[];
                      setState(() {
                        if (_selected.length == allAlbums.length) {
                          _selected.clear();
                        } else {
                          _selected.addAll(allAlbums.map((e) => e.name));
                        }
                      });
                    } else {
                      final all = _currentTabItems;
                      setState(() {
                        if (_selected.length == all.length) {
                          _selected.clear();
                        } else {
                          _selected.addAll(all.map((e) => e.id));
                        }
                      });
                    }
                  },
                )
              : null,
          titleSpacing: 16.0,
          centerTitle: true,
          title: AnimatedBuilder(
            animation: _searchAnimController,
            builder: (context, child) {
              final normalOpacity =
                  (1.0 - _searchAnimController.value * 1.5).clamp(0.0, 1.0);
              return Opacity(
                opacity: normalOpacity,
                child: IgnorePointer(
                  ignoring: _searchAnimController.value > 0.0 || _isSearching,
                  child: child,
                ),
              );
            },
            child: _selecting
                ? Text(
                    '${_selected.length} ${context.tr.selected}',
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w600,
                    ),
                  )
                : const SizedBox.shrink(),
          ),
          actions: [
            AnimatedBuilder(
              animation: _searchAnimController,
              builder: (context, child) {
                final normalOpacity =
                    (1.0 - _searchAnimController.value * 1.5).clamp(0.0, 1.0);
                return Opacity(
                  opacity: normalOpacity,
                  child: IgnorePointer(
                    ignoring: _searchAnimController.value > 0.0 || _isSearching,
                    child: child,
                  ),
                );
              },
              child:
                  _buildNormalActions(context, mediaAsync, settings, isAlbums),
            ),
          ],
          bottom: FilterSortBar(
            currentFilter: _tabs[_currentPage],
            onFilterChanged: _onTabSelected,
            pageController: _pageController,
            isDirectTabTransition: _isTabTapTransition,
          ),
        ),
        body: Builder(
          builder: (context) {
            final allItems = mediaAsync.valueOrNull;
            if (allItems == null) {
              if (mediaAsync.isLoading) {
                return const Center(child: CircularProgressIndicator());
              }
              if (mediaAsync.hasError) {
                return _ErrorState(
                  error: mediaAsync.error!,
                  onRetry: _bootstrap,
                );
              }
              return const Center(child: CircularProgressIndicator());
            }

            if (allItems.isEmpty) {
              return _EmptyState(onRefresh: _bootstrap);
            }

            _updateMemoizedTabs(allItems, settings);

            final activeTab = _tabs[_currentPage];

            return PinchZoomGridListener(
              scrollController: _scrollControllers[activeTab],
              onPinchChanged: _setPinching,
              onBusyChanged: _setPinchBusy,
              isAlbumGrid: activeTab == FilterOption.albums,
              previewBuilder: (ctx, targetCols, previewController) =>
                  _buildPinchPreview(
                activeTab: activeTab,
                settings: settings,
                targetCols: targetCols,
                previewController: previewController,
              ),
              targetScrollOffsetBuilder: (fromCols, toCols, currentOffset) =>
                  _estimatePinchTargetOffset(
                activeTab: activeTab,
                settings: settings,
                fromCols: fromCols,
                toCols: toCols,
                currentOffset: currentOffset,
              ),
              child: NotificationListener<ScrollNotification>(
                onNotification: (notification) {
                  if (notification is ScrollStartNotification &&
                      notification.dragDetails != null &&
                      (_isTabTapTransition || _pendingTapTargetPage != null)) {
                    _tabTapTimer?.cancel();
                    setState(() {
                      _isTabTapTransition = false;
                      _pendingTapTargetPage = null;
                    });
                  }
                  return false;
                },
                child: PageView.builder(
                  controller: _pageController,
                  physics: (_selecting || _isPinching)
                      ? const NeverScrollableScrollPhysics()
                      : const PageScrollPhysics(),
                  onPageChanged: _onPageChanged,
                  itemCount: _tabs.length,
                  itemBuilder: (context, index) {
                    final tab = _tabs[index];
                    if (tab == FilterOption.albums) {
                      return _KeepAlivePage(
                        child: GridHiResScope(
                          enabled: _currentPage == index && !_isPinchBusy,
                          child: _buildAlbumsGrid(
                            albums: _getMemoizedAlbums(settings),
                            settings: settings,
                            storageKey: 'gallery_tab_albums',
                          ),
                        ),
                      );
                    }
                    final List<MediaItem> tabItems;
                    switch (tab) {
                      case FilterOption.photosOnly:
                        tabItems = _memoizedPhotos;
                        break;
                      case FilterOption.videosOnly:
                        tabItems = _memoizedVideos;
                        break;
                      default:
                        tabItems = _memoizedAll;
                        break;
                    }
                    return _KeepAlivePage(
                      child: HeroMode(
                        enabled: _currentPage == index,
                        child: GridHiResScope(
                          enabled: _currentPage == index && !_isPinchBusy,
                          child: _buildMediaGrid(
                            items: tabItems,
                            tab: tab,
                            settings: settings,
                            storageKey: 'gallery_tab_${tab.name}',
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
            );
          },
        ),
        bottomNavigationBar: isAlbums
            ? SelectionActionBar(
                visible: _selecting,
                enabled: _selected.isNotEmpty,
                onDelete: () {
                  final allItems = mediaAsync.valueOrNull ?? const [];
                  final allAlbums = mediaAsync.hasValue
                      ? _getMemoizedAlbums(settings)
                      : const <Album>[];
                  _deleteSelectedAlbums(allItems, allAlbums);
                },
              )
            : Builder(
                builder: (_) {
                  final allItems = mediaAsync.valueOrNull ?? const [];
                  final selectedIds = _selected;
                  final allFavorited = selectedIds.isNotEmpty &&
                      selectedIds
                          .every((id) => settings.favoriteIds.contains(id));
                  return SelectionActionBar(
                    visible: _selecting,
                    enabled: selectedIds.isNotEmpty,
                    isAllFavorited: allFavorited,
                    onShare: () {
                      final paths = allItems
                          .where((e) => selectedIds.contains(e.id))
                          .map((e) => e.path)
                          .toList();
                      if (paths.isNotEmpty) {
                        ShareService.shareFiles(paths);
                      }
                    },
                    onFavorite: () => _toggleFavoriteSelected(allItems),
                    onMoveCopy: () => _moveCopySelected(allItems),
                    onDelete: () => _deleteSelected(allItems),
                  );
                },
              ),
      ),
    );
  }

  Widget _buildNormalActions(
    BuildContext context,
    AsyncValue<List<MediaItem>> mediaAsync,
    SettingsModel settings,
    bool isAlbums,
  ) {
    if (_selecting) {
      return BouncyTap(
        scaleDown: 0.88,
        child: IconButton(
          key: const ValueKey('selection_close_button'),
          icon: const Icon(Icons.close_rounded),
          onPressed: _clearSelection,
        ),
      );
    }

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        BouncyTap(
          scaleDown: 0.88,
          child: IconButton(
            icon: Icon(
              Icons.search,
              semanticLabel: context.tr.searchTooltip,
            ),
            onPressed: _openSearch,
          ),
        ),
        BouncyTap(
          scaleDown: 0.88,
          child: StyledMoreMenuButton<String>(
            splashRadius: 20,
            disableSplash: true,
            placement: StyledMenuPlacement.topBar,
            icon: Icon(
              Icons.more_vert,
              semanticLabel: context.tr.moreOptions,
            ),
            onSelected: (value) {
              if (value == 'slideshow') {
                final items = _currentTabItems;
                if (items.isNotEmpty) {
                  final hasVideos = items.any((e) => e.isVideo);
                  if (hasVideos) {
                    Navigator.of(context)
                        .openVideo(items, 0, startSlideshow: true);
                  } else {
                    Navigator.of(context)
                        .openImage(items, 0, startSlideshow: true);
                  }
                }
              } else if (value == 'manga') {
                MangaFolderPickerSheet.show(
                  context,
                  allItems: mediaAsync.value ?? [],
                );
              } else if (value == 'select') {
                setState(() {
                  _selecting = true;
                });
              } else if (value == 'trash') {
                Navigator.of(context).openTrash();
              } else if (value == 'settings') {
                Navigator.of(context).openSettings();
              }
            },
            actions: [
              StyledMenuAction(
                value: 'slideshow',
                icon: Icons.slideshow_rounded,
                label: context.tr.slideshow,
              ),
              StyledMenuAction(
                value: 'manga',
                icon: Icons.auto_stories_rounded,
                label: context.tr.readAsManga,
              ),
              StyledMenuAction(
                value: 'select',
                icon: Icons.checklist_rounded,
                label: context.tr.select,
              ),
              StyledMenuAction(
                value: 'trash',
                icon: Icons.delete_sweep_outlined,
                label: context.tr.trashBin,
              ),
              StyledMenuAction(
                value: 'settings',
                icon: Icons.settings_outlined,
                label: context.tr.settings,
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildMediaGrid({
    required List<MediaItem> items,
    required FilterOption tab,
    required SettingsModel settings,
    required String storageKey,
  }) {
    if (items.isEmpty) {
      final cs = Theme.of(context).colorScheme;
      return RefreshIndicator(
        onRefresh: () => ref.read(mediaListProvider.notifier).refresh(),
        child: LayoutBuilder(
          builder: (context, constraints) => SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: constraints.maxHeight),
              child: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      _searchQuery.isNotEmpty
                          ? Icons.search_off_outlined
                          : (tab == FilterOption.videosOnly
                              ? Icons.videocam_outlined
                              : Icons.photo_library_outlined),
                      size: 64,
                      color: cs.onSurfaceVariant.withValues(alpha: 0.45),
                    ),
                    const SizedBox(height: 12),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 24),
                      child: Text(
                        _searchQuery.isNotEmpty
                            ? context.tr.noMediaMatching(_searchQuery)
                            : (tab == FilterOption.videosOnly
                                ? context.tr.noVideosFound
                                : context.tr.noPhotosFound),
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 16,
                          color: cs.onSurfaceVariant,
                        ),
                      ),
                    ),
                    if (_searchQuery.isNotEmpty) ...[
                      const SizedBox(height: 16),
                      OutlinedButton.icon(
                        key: const ValueKey('gallery_clear_search_button'),
                        onPressed: _clearSearch,
                        icon: const Icon(Icons.close_rounded, size: 16),
                        label: Text(context.tr.clearSearch),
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

    final controller = _scrollControllers[tab]!;
    final aspectRatio =
        settings.thumbnailCropStyle == ThumbnailCropStyle.adaptive ? 0.8 : 1.0;
    final isDateSorted =
        settings.defaultSort.criterion == SortCriterion.timeAdded ||
            settings.defaultSort.criterion == SortCriterion.shootingTime;

    if (settings.timelineGrouping == TimelineGrouping.continuous) {
      final indexMap = switch (tab) {
        FilterOption.photosOnly => _memoizedPhotosIndex,
        FilterOption.videosOnly => _memoizedVideosIndex,
        _ => _memoizedAllIndex,
      };
      return FastScrollHandle(
        controller: controller,
        labelBuilder: isDateSorted
            ? (fraction) {
                if (items.isEmpty) return null;
                final idx = (fraction * (items.length - 1))
                    .round()
                    .clamp(0, items.length - 1);
                final dt =
                    settings.defaultSort.criterion == SortCriterion.shootingTime
                        ? items[idx].date
                        : items[idx].timeAdded;
                return _formatMonthYear(dt);
              }
            : null,
        child: RefreshIndicator(
          onRefresh: () => ref.read(mediaListProvider.notifier).refresh(),
          child: DragSelectGrid(
            isSelecting: _selecting,
            itemCount: items.length,
            crossAxisCount: settings.gridColumns,
            childAspectRatio: aspectRatio,
            crossAxisSpacing: 3,
            mainAxisSpacing: 3,
            padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 2),
            scrollController: controller,
            idAt: (i) => items[i].id,
            isSelected: (id) => _selected.contains(id),
            onRangeSelectionChanged: _onDragSelectionChanged,
            child: GridView.builder(
              key: PageStorageKey(storageKey),
              controller: controller,
              physics: _isPinching
                  ? const NeverScrollableScrollPhysics()
                  : const AlwaysScrollableScrollPhysics(),
              cacheExtent: 350.0,
              addAutomaticKeepAlives: false,
              padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 2),
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: settings.gridColumns,
                crossAxisSpacing: 3,
                mainAxisSpacing: 3,
                childAspectRatio: aspectRatio,
              ),
              itemCount: items.length,
              findChildIndexCallback: (Key key) {
                if (key is ValueKey<String>) {
                  return indexMap[key.value];
                }
                return null;
              },
              itemBuilder: (_, i) =>
                  _buildMediaGridItem(items, i, tab, settings),
            ),
          ),
        ),
      );
    }

    final timeline = _getOrBuildTimelineData(items, tab, settings);
    final rows = timeline.rows;
    final rowIndexMap = timeline.rowIndexMap;
    final orderedIndices = timeline.orderedItemIndices;
    final cols = settings.gridColumns.clamp(1, 12);
    final cs = Theme.of(context).colorScheme;
    final textScale = MediaQuery.textScalerOf(context).scale(1.0);

    return FastScrollHandle(
      controller: controller,
      labelBuilder: isDateSorted
          ? (fraction) {
              if (rows.isEmpty) return null;
              final rowIdx = (fraction * (rows.length - 1))
                  .round()
                  .clamp(0, rows.length - 1);
              return _formatMonthYear(rows[rowIdx].date);
            }
          : null,
      child: RefreshIndicator(
        onRefresh: () => ref.read(mediaListProvider.notifier).refresh(),
        child: DragSelectGrid(
          isSelecting: _selecting,
          itemCount: orderedIndices.length,
          crossAxisCount: cols,
          childAspectRatio: aspectRatio,
          crossAxisSpacing: 3,
          mainAxisSpacing: 3,
          padding: const EdgeInsets.symmetric(horizontal: 3),
          scrollController: controller,
          idAt: (i) => items[orderedIndices[i]].id,
          isSelected: (id) => _selected.contains(id),
          onRangeSelectionChanged: _onDragSelectionChanged,
          indexAt: (localPos, viewportSize, requireExactItem) =>
              _resolveTimelineDragIndex(
            localPosition: localPos,
            viewportSize: viewportSize,
            requireExactItem: requireExactItem,
            rows: rows,
            totalCount: orderedIndices.length,
            controller: controller,
            cols: cols,
            aspectRatio: aspectRatio,
            textScale: textScale,
          ),
          child: ListView.builder(
            key: PageStorageKey(storageKey),
            controller: controller,
            physics: _isPinching
                ? const NeverScrollableScrollPhysics()
                : const AlwaysScrollableScrollPhysics(),
            cacheExtent: 350.0,
            addAutomaticKeepAlives: false,
            padding: const EdgeInsets.only(bottom: 16),
            itemCount: rows.length,
            findChildIndexCallback: (Key key) {
              if (key is ValueKey<String>) {
                return rowIndexMap[key.value];
              }
              return null;
            },
            itemBuilder: (ctx, rowIdx) {
              final row = rows[rowIdx];
              if (row.isHeader) {
                return Padding(
                  key: ValueKey<String>(row.keyId),
                  padding: const EdgeInsets.fromLTRB(14, 18, 14, 6),
                  child: Text(
                    row.header!,
                    style: TextStyle(
                      fontSize: 13,
                      height: 1.4,
                      fontWeight: FontWeight.bold,
                      letterSpacing: 0.2,
                      color: cs.primary,
                    ),
                  ),
                );
              }
              final rowIndices = row.itemIndices!;
              return Padding(
                key: ValueKey<String>(row.keyId),
                padding: EdgeInsets.fromLTRB(
                  3,
                  0,
                  3,
                  row.isLastInGroup ? 0 : 3,
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (var col = 0; col < cols; col++) ...[
                      if (col > 0) const SizedBox(width: 3),
                      Expanded(
                        child: col < rowIndices.length
                            ? AspectRatio(
                                aspectRatio: aspectRatio,
                                child: _buildMediaGridItem(
                                  items,
                                  rowIndices[col],
                                  tab,
                                  settings,
                                ),
                              )
                            : const SizedBox.shrink(),
                      ),
                    ],
                  ],
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  int? _resolveTimelineDragIndex({
    required Offset localPosition,
    required Size viewportSize,
    required bool requireExactItem,
    required List<_TimelineRow> rows,
    required int totalCount,
    required ScrollController controller,
    required int cols,
    required double aspectRatio,
    required double textScale,
  }) {
    if (rows.isEmpty || totalCount <= 0 || viewportSize.width <= 0) {
      return null;
    }
    final contentWidth = viewportSize.width - 6.0;
    if (contentWidth <= 0) return null;
    final tileWidth = (contentWidth - (cols - 1) * 3.0) / cols;
    if (tileWidth <= 0 || aspectRatio <= 0) return null;
    final tileHeight = tileWidth / aspectRatio;
    final headerHeight = _timelineHeaderHeight(textScale);

    final scrollOffset = controller.hasClients ? controller.offset : 0.0;
    final y = localPosition.dy + scrollOffset;
    final x = localPosition.dx - 3.0;
    final stepX = tileWidth + 3.0;
    final dir = Directionality.maybeOf(context) ?? TextDirection.ltr;

    if (requireExactItem && (x < 0 || x > contentWidth || y < 0)) {
      return null;
    }
    if (y < 0) return 0;

    var curY = 0.0;
    for (var i = 0; i < rows.length; i++) {
      final row = rows[i];
      final rowHeight = _timelineRowHeight(row, tileHeight, headerHeight);
      if (y < curY + rowHeight) {
        if (row.isHeader) {
          if (requireExactItem) return null;
          return row.firstDisplayIndex.clamp(0, totalCount - 1);
        }
        final indices = row.itemIndices!;
        final rawCol = (x / stepX).floor().clamp(0, cols - 1);
        final logicalCol =
            dir == TextDirection.rtl ? (cols - 1 - rawCol) : rawCol;
        if (logicalCol >= indices.length) {
          if (requireExactItem) return null;
          return (row.firstDisplayIndex + indices.length - 1)
              .clamp(0, totalCount - 1);
        }
        return (row.firstDisplayIndex + logicalCol).clamp(0, totalCount - 1);
      }
      curY += rowHeight;
    }

    if (requireExactItem) return null;
    return totalCount - 1;
  }

  ({
    List<_TimelineRow> rows,
    Map<String, int> rowIndexMap,
    Map<String, int> mediaRowMap,
    List<int> orderedItemIndices,
  }) _buildTimelineData(
    List<MediaItem> items,
    SettingsModel settings,
    int cols,
    DateTime todayDate,
  ) {
    final groups = <String, List<int>>{};
    for (var i = 0; i < items.length; i++) {
      final key = _formatTimelineGroupKey(
        items[i].date,
        settings.timelineGrouping,
        today: todayDate,
      );
      groups.putIfAbsent(key, () => []).add(i);
    }

    final rows = <_TimelineRow>[];
    final rowIndexMap = <String, int>{};
    final mediaRowMap = <String, int>{};
    final orderedItemIndices = <int>[];

    for (final entry in groups.entries) {
      final indices = entry.value;
      final headerKey = 'h:${entry.key}';
      rowIndexMap[headerKey] = rows.length;
      rows.add(_TimelineRow.header(
        keyId: headerKey,
        header: entry.key,
        date: items[indices.first].date,
        firstDisplayIndex: orderedItemIndices.length,
      ));

      for (var start = 0; start < indices.length; start += cols) {
        final end =
            (start + cols < indices.length) ? start + cols : indices.length;
        final slice = indices.sublist(start, end);
        final isLastInGroup = end == indices.length;
        final rowKey = 'r:${items[slice.first].id}';
        final rowIdx = rows.length;
        final firstDisplayIndex = orderedItemIndices.length;
        orderedItemIndices.addAll(slice);
        rowIndexMap[rowKey] = rowIdx;
        for (final itemIdx in slice) {
          mediaRowMap[items[itemIdx].id] = rowIdx;
        }
        rows.add(_TimelineRow.media(
          keyId: rowKey,
          itemIndices: slice,
          isLastInGroup: isLastInGroup,
          date: items[slice.first].date,
          firstDisplayIndex: firstDisplayIndex,
        ));
      }
    }

    return (
      rows: rows,
      rowIndexMap: rowIndexMap,
      mediaRowMap: mediaRowMap,
      orderedItemIndices: orderedItemIndices,
    );
  }

  ({
    List<_TimelineRow> rows,
    Map<String, int> rowIndexMap,
    Map<String, int> mediaRowMap,
    List<int> orderedItemIndices,
  }) _getOrBuildTimelineData(
    List<MediaItem> items,
    FilterOption tab,
    SettingsModel settings,
  ) {
    final now = DateTime.now();
    final todayDate = DateTime(now.year, now.month, now.day);
    final todayKey = now.year * 10000 + now.month * 100 + now.day;
    final cols = settings.gridColumns.clamp(1, 12);
    final localeTag = Localizations.localeOf(context).toString();

    if (identical(_cachedGroupItems[tab], items) &&
        _cachedGroupTimelineGrouping[tab] == settings.timelineGrouping &&
        _cachedGroupDay[tab] == todayKey &&
        _cachedGroupColumns[tab] == cols &&
        _cachedGroupLocale[tab] == localeTag &&
        _cachedTimelineRows[tab] != null &&
        _cachedTimelineRowIndexMaps[tab] != null &&
        _cachedMediaRowMaps[tab] != null &&
        _cachedTimelineOrderedIndices[tab] != null) {
      return (
        rows: _cachedTimelineRows[tab]!,
        rowIndexMap: _cachedTimelineRowIndexMaps[tab]!,
        mediaRowMap: _cachedMediaRowMaps[tab]!,
        orderedItemIndices: _cachedTimelineOrderedIndices[tab]!,
      );
    }

    final built = _buildTimelineData(items, settings, cols, todayDate);

    _cachedGroupItems[tab] = items;
    _cachedGroupTimelineGrouping[tab] = settings.timelineGrouping;
    _cachedGroupDay[tab] = todayKey;
    _cachedGroupColumns[tab] = cols;
    _cachedGroupLocale[tab] = localeTag;
    _cachedTimelineRows[tab] = built.rows;
    _cachedTimelineRowIndexMaps[tab] = built.rowIndexMap;
    _cachedMediaRowMaps[tab] = built.mediaRowMap;
    _cachedTimelineOrderedIndices[tab] = built.orderedItemIndices;

    return built;
  }

  List<MediaItem> _itemsForTab(FilterOption tab) {
    switch (tab) {
      case FilterOption.photosOnly:
        return _memoizedPhotos;
      case FilterOption.videosOnly:
        return _memoizedVideos;
      default:
        return _memoizedAll;
    }
  }

  double _estimatePinchTargetOffset({
    required FilterOption activeTab,
    required SettingsModel settings,
    required int fromCols,
    required int toCols,
    required double currentOffset,
  }) {
    if (currentOffset <= 0.0) return 0.0;
    final width = MediaQuery.sizeOf(context).width;
    if (activeTab == FilterOption.albums) {
      return estimateGridPinchScrollOffset(
        currentOffset: currentOffset,
        viewportWidth: width,
        fromCols: fromCols,
        toCols: toCols,
        paddingHorizontal: 24.0,
        paddingTop: 8.0,
        crossAxisSpacing: 12.0,
        mainAxisSpacing: 16.0,
        childAspectRatio: 0.74,
      );
    }

    final aspectRatio =
        settings.thumbnailCropStyle == ThumbnailCropStyle.adaptive ? 0.8 : 1.0;
    if (settings.timelineGrouping == TimelineGrouping.continuous) {
      return estimateGridPinchScrollOffset(
        currentOffset: currentOffset,
        viewportWidth: width,
        fromCols: fromCols,
        toCols: toCols,
        paddingHorizontal: 6.0,
        paddingTop: 2.0,
        crossAxisSpacing: 3.0,
        mainAxisSpacing: 3.0,
        childAspectRatio: aspectRatio,
      );
    }

    final items = _itemsForTab(activeTab);
    if (items.isEmpty || width <= 6.0) return 0.0;
    final textScale = MediaQuery.textScalerOf(context).scale(1.0);
    final headerHeight = _timelineHeaderHeight(textScale);
    final fromTileH =
        ((width - 6.0 - (fromCols - 1) * 3.0) / fromCols) / aspectRatio;
    final toTileH =
        ((width - 6.0 - (toCols - 1) * 3.0) / toCols) / aspectRatio;
    if (fromTileH <= 0.0 || toTileH <= 0.0) return currentOffset;

    final fromData = _getOrBuildTimelineData(items, activeTab, settings);
    final toData = _getOrBuildPreviewTimelineData(items, settings, toCols);

    String? anchorId;
    var y = 0.0;
    for (final row in fromData.rows) {
      final h = _timelineRowHeight(row, fromTileH, headerHeight);
      if (y + h > currentOffset) {
        if (!row.isHeader && row.itemIndices!.isNotEmpty) {
          anchorId = items[row.itemIndices!.first].id;
          break;
        }
      }
      y += h;
    }
    if (anchorId == null) return 0.0;
    final targetRowIdx = toData.mediaRowMap[anchorId];
    if (targetRowIdx == null) return 0.0;

    var targetY = 0.0;
    for (var i = 0; i < targetRowIdx; i++) {
      targetY += _timelineRowHeight(toData.rows[i], toTileH, headerHeight);
    }
    return targetY;
  }

  Widget _buildPinchPreview({
    required FilterOption activeTab,
    required SettingsModel settings,
    required int targetCols,
    required ScrollController previewController,
  }) {
    if (activeTab == FilterOption.albums) {
      final albums = _getMemoizedAlbums(settings);
      if (albums.isEmpty) return const SizedBox.shrink();
      return GridView.builder(
        key: ValueKey('pinch_preview_albums_$targetCols'),
        controller: previewController,
        physics: const NeverScrollableScrollPhysics(),
        cacheExtent: 120.0,
        addAutomaticKeepAlives: false,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: targetCols,
          crossAxisSpacing: 12,
          mainAxisSpacing: 16,
          childAspectRatio: 0.74,
        ),
        itemCount: albums.length,
        itemBuilder: (_, i) {
          final album = albums[i];
          return PinchPreviewAlbumTile(
            key: ValueKey(album.name),
            name: album.name,
            itemCount: album.itemCount,
            coverItem: album.coverItem,
          );
        },
      );
    }

    final items = _itemsForTab(activeTab);
    if (items.isEmpty) return const SizedBox.shrink();
    final aspectRatio =
        settings.thumbnailCropStyle == ThumbnailCropStyle.adaptive ? 0.8 : 1.0;

    if (settings.timelineGrouping == TimelineGrouping.continuous) {
      return GridView.builder(
        key: ValueKey('pinch_preview_${activeTab.name}_$targetCols'),
        controller: previewController,
        physics: const NeverScrollableScrollPhysics(),
        cacheExtent: 120.0,
        addAutomaticKeepAlives: false,
        padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 2),
        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: targetCols,
          crossAxisSpacing: 3,
          mainAxisSpacing: 3,
          childAspectRatio: aspectRatio,
        ),
        itemCount: items.length,
        itemBuilder: (_, i) => PinchPreviewTile(
          key: ValueKey(items[i].id),
          item: items[i],
        ),
      );
    }

    final rows =
        _getOrBuildPreviewTimelineData(items, settings, targetCols).rows;
    final cs = Theme.of(context).colorScheme;

    return ListView.builder(
      key: ValueKey('pinch_preview_tl_${activeTab.name}_$targetCols'),
      controller: previewController,
      physics: const NeverScrollableScrollPhysics(),
      cacheExtent: 120.0,
      addAutomaticKeepAlives: false,
      padding: const EdgeInsets.only(bottom: 16),
      itemCount: rows.length,
      itemBuilder: (_, rowIdx) {
        final row = rows[rowIdx];
        if (row.isHeader) {
          return Padding(
            key: ValueKey<String>(row.keyId),
            padding: const EdgeInsets.fromLTRB(14, 18, 14, 6),
            child: Text(
              row.header!,
              style: TextStyle(
                fontSize: 13,
                height: 1.4,
                fontWeight: FontWeight.bold,
                letterSpacing: 0.2,
                color: cs.primary,
              ),
            ),
          );
        }
        final rowIndices = row.itemIndices!;
        return Padding(
          key: ValueKey<String>(row.keyId),
          padding: EdgeInsets.fromLTRB(3, 0, 3, row.isLastInGroup ? 0 : 3),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (var col = 0; col < targetCols; col++) ...[
                if (col > 0) const SizedBox(width: 3),
                Expanded(
                  child: col < rowIndices.length
                      ? AspectRatio(
                          aspectRatio: aspectRatio,
                          child: PinchPreviewTile(
                            key: ValueKey(items[rowIndices[col]].id),
                            item: items[rowIndices[col]],
                          ),
                        )
                      : const SizedBox.shrink(),
                ),
              ],
            ],
          ),
        );
      },
    );
  }

  String _formatMonthYear(DateTime date) =>
      '${_monthNames[date.month - 1]} ${date.year}';

  String _formatTimelineGroupKey(
    DateTime date,
    TimelineGrouping grouping, {
    DateTime? today,
  }) {
    if (grouping == TimelineGrouping.monthly) {
      return _formatMonthYear(date);
    }
    final effectiveToday = today ??
        () {
          final now = DateTime.now();
          return DateTime(now.year, now.month, now.day);
        }();
    final target = DateTime(date.year, date.month, date.day);
    final diff = effectiveToday.difference(target).inDays;
    if (diff == 0) return context.tr.today;
    if (diff == 1) return context.tr.yesterday;
    return '${_monthNames[date.month - 1]} ${date.day}, ${date.year}';
  }

  Widget _buildMediaGridItem(
    List<MediaItem> items,
    int index,
    FilterOption tab,
    SettingsModel settings, {
    int? gridColumnsOverride,
  }) {
    final item = items[index];
    return MediaGridItem(
      key: ValueKey(item.id),
      item: item,
      cropStyle: settings.thumbnailCropStyle,
      gridColumns: gridColumnsOverride ?? settings.gridColumns,
      isSelected: _selected.contains(item.id),
      isSelecting: _selecting,
      showBadges: settings.showBadges,
      onTap: () {
        if (_selecting) {
          _toggleSelect(item.id);
          return;
        }
        if (item.isVideo) {
          Navigator.of(context).openVideo(items, index);
        } else {
          Navigator.of(context).openImage(items, index);
        }
      },
      onLongPress: () {
        if (!_selecting) {
          _startSelect(item.id);
        } else {
          _toggleSelect(item.id);
        }
      },
    );
  }

  Widget _buildAlbumsGrid({
    required List<Album> albums,
    required SettingsModel settings,
    required String storageKey,
  }) {
    if (albums.isEmpty) {
      final cs = Theme.of(context).colorScheme;
      return RefreshIndicator(
        onRefresh: () => ref.read(mediaListProvider.notifier).refresh(),
        child: LayoutBuilder(
          builder: (context, constraints) => SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: constraints.maxHeight),
              child: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      _searchQuery.isNotEmpty
                          ? Icons.search_off_outlined
                          : Icons.folder_open_outlined,
                      size: 64,
                      color: cs.onSurfaceVariant.withValues(alpha: 0.45),
                    ),
                    const SizedBox(height: 12),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 24),
                      child: Text(
                        _searchQuery.isNotEmpty
                            ? context.tr.noAlbumsMatching(_searchQuery)
                            : context.tr.noAlbumsFound,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 16,
                          color: cs.onSurfaceVariant,
                        ),
                      ),
                    ),
                    if (_searchQuery.isNotEmpty) ...[
                      const SizedBox(height: 16),
                      OutlinedButton.icon(
                        key: const ValueKey('albums_clear_search_button'),
                        onPressed: _clearSearch,
                        icon: const Icon(Icons.close_rounded, size: 16),
                        label: Text(context.tr.clearSearch),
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

    final controller = _scrollControllers[FilterOption.albums]!;

    return FastScrollHandle(
      controller: controller,
      child: RefreshIndicator(
        onRefresh: () => ref.read(mediaListProvider.notifier).refresh(),
        child: GridView.builder(
          key: PageStorageKey(storageKey),
          controller: controller,
          physics: _isPinching
              ? const NeverScrollableScrollPhysics()
              : const AlwaysScrollableScrollPhysics(),
          addAutomaticKeepAlives: false,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: settings.albumGridColumns,
            crossAxisSpacing: 12,
            mainAxisSpacing: 16,
            childAspectRatio: 0.74,
          ),
          itemCount: albums.length,
          itemBuilder: (_, i) {
            final album = albums[i];
            return AlbumGridItem(
              key: ValueKey(album.name),
              album: album,
              gridColumns: settings.albumGridColumns,
              isSelected: _selected.contains(album.name),
              isSelecting: _selecting,
              onTap: () {
                if (_selecting) {
                  _toggleSelect(album.name);
                  return;
                }
                Navigator.of(context).openAlbum(album.name);
              },
              onLongPress: () {
                if (!_selecting) {
                  _startSelect(album.name);
                } else {
                  _toggleSelect(album.name);
                }
              },
            );
          },
        ),
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState({required this.onRefresh});
  final VoidCallback onRefresh;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.photo_library_outlined,
            size: 80,
            color: cs.onSurfaceVariant.withValues(alpha: 0.45),
          ),
          const SizedBox(height: 16),
          const Text('No media found',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w500)),
          const SizedBox(height: 8),
          Text(
            'Grant storage permission or add photos/videos.',
            textAlign: TextAlign.center,
            style: TextStyle(color: cs.onSurfaceVariant),
          ),
          const SizedBox(height: 24),
          FilledButton.icon(
            onPressed: onRefresh,
            icon: const Icon(Icons.refresh),
            label: const Text('Retry'),
          ),
        ],
      ),
    );
  }
}

class _ErrorState extends StatelessWidget {
  const _ErrorState({required this.error, required this.onRetry});
  final Object error;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.error_outline, size: 60, color: cs.error),
          const SizedBox(height: 12),
          const Text('Could not load media'),
          const SizedBox(height: 8),
          Text(
            '$error',
            style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: onRetry,
            icon: const Icon(Icons.refresh),
            label: const Text('Retry'),
          ),
        ],
      ),
    );
  }
}

class _KeepAlivePage extends StatefulWidget {
  const _KeepAlivePage({required this.child});
  final Widget child;

  @override
  State<_KeepAlivePage> createState() => _KeepAlivePageState();
}

class _KeepAlivePageState extends State<_KeepAlivePage>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return RepaintBoundary(child: widget.child);
  }
}

/// Maps scroll offset across column counts so top visible items stay aligned.
double estimateGridPinchScrollOffset({
  required double currentOffset,
  required double viewportWidth,
  required int fromCols,
  required int toCols,
  required double paddingHorizontal,
  required double paddingTop,
  required double crossAxisSpacing,
  required double mainAxisSpacing,
  required double childAspectRatio,
}) {
  if (currentOffset <= 0.0 ||
      viewportWidth <= 0.0 ||
      fromCols <= 0 ||
      toCols <= 0 ||
      fromCols == toCols) {
    return currentOffset.clamp(0.0, double.infinity);
  }
  final fromTileW =
      (viewportWidth - paddingHorizontal - (fromCols - 1) * crossAxisSpacing) /
          fromCols;
  final toTileW =
      (viewportWidth - paddingHorizontal - (toCols - 1) * crossAxisSpacing) /
          toCols;
  if (fromTileW <= 0.0 || toTileW <= 0.0 || childAspectRatio <= 0.0) {
    return currentOffset;
  }
  final fromRowH = (fromTileW / childAspectRatio) + mainAxisSpacing;
  final toRowH = (toTileW / childAspectRatio) + mainAxisSpacing;
  final topRow =
      ((currentOffset - paddingTop).clamp(0.0, double.infinity)) / fromRowH;
  final approxItem = topRow * fromCols;
  final targetRow = approxItem / toCols;
  return (paddingTop + targetRow * toRowH).clamp(0.0, double.infinity);
}

class _PinchVisual {
  const _PinchVisual({
    this.fromScale = 1.0,
    this.fromOpacity = 1.0,
    this.toScale = 1.0,
    this.toOpacity = 0.0,
  });

  final double fromScale;
  final double fromOpacity;
  final double toScale;
  final double toOpacity;
}

class _PinchPreviewLayer extends StatefulWidget {
  const _PinchPreviewLayer({
    super.key,
    required this.targetColumns,
    required this.initialScrollOffset,
    required this.builder,
  });

  final int targetColumns;
  final double initialScrollOffset;
  final Widget Function(
    BuildContext context,
    int targetColumns,
    ScrollController controller,
  ) builder;

  @override
  State<_PinchPreviewLayer> createState() => _PinchPreviewLayerState();
}

class _PinchPreviewLayerState extends State<_PinchPreviewLayer> {
  late final ScrollController _controller;

  @override
  void initState() {
    super.initState();
    _controller = ScrollController(
      initialScrollOffset: widget.initialScrollOffset,
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: HeroMode(
        enabled: false,
        child: GridHiResScope(
          enabled: false,
          child: widget.builder(context, widget.targetColumns, _controller),
        ),
      ),
    );
  }
}

/// 2-finger pinch to continuously crossfade and step grid columns with scroll lock.
class PinchZoomGridListener extends ConsumerStatefulWidget {
  const PinchZoomGridListener({
    super.key,
    required this.child,
    this.scrollController,
    this.onPinchChanged,
    this.onBusyChanged,
    this.isAlbumGrid = false,
    this.previewBuilder,
    this.targetScrollOffsetBuilder,
  });

  final Widget child;
  final ScrollController? scrollController;
  final ValueChanged<bool>? onPinchChanged;
  final ValueChanged<bool>? onBusyChanged;
  final bool isAlbumGrid;
  final Widget Function(
    BuildContext context,
    int targetColumns,
    ScrollController previewController,
  )? previewBuilder;
  final double Function(int fromCols, int toCols, double currentOffset)?
      targetScrollOffsetBuilder;

  @override
  ConsumerState<PinchZoomGridListener> createState() =>
      _PinchZoomGridListenerState();
}

class _PinchZoomGridListenerState extends ConsumerState<PinchZoomGridListener>
    with SingleTickerProviderStateMixin {
  static const double _zoomInThreshold = 1.32;
  static const double _zoomOutThreshold = 0.72;
  static const double _snapThreshold = 0.40;
  static const double _minStepDeltaPx = 18.0;
  static const double _previewDeadzonePx = 4.0;
  static const double _maxLimitDelta = 0.02;

  final Map<int, Offset> _pointers = {};
  double? _baseDistance;
  bool _pinching = false;
  bool _limitHapticFired = false;
  bool _hiResPaused = false;
  GridHiResController? _hiResController;

  int _fromColsAtPinch = 3;
  int? _targetCols;
  double _progress = 0.0;
  double _previewInitialOffset = 0.0;

  late final AnimationController _animController;
  double _snapStartProgress = 0.0;
  double _snapEndProgress = 0.0;
  double _snapStartLimitScale = 1.0;
  bool _isSnappingLimit = false;

  final ValueNotifier<_PinchVisual> _visual =
      ValueNotifier<_PinchVisual>(const _PinchVisual());

  @override
  void initState() {
    super.initState();
    _animController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 220),
    )
      ..addListener(_onAnimTick)
      ..addStatusListener(_onAnimStatus);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final next = GridHiResScope.maybeOf(context);
    if (next != _hiResController) {
      if (_hiResPaused) {
        _hiResController?.setExternalScrolling(false);
        next?.setExternalScrolling(true);
      }
      _hiResController = next;
    }
  }

  void _applyCols(int nextCols) {
    ref.read(settingsNotifierProvider.notifier).update(
          (s) => widget.isAlbumGrid
              ? s.copyWith(albumGridColumns: nextCols)
              : s.copyWith(gridColumns: nextCols),
        );
  }

  double _currentScrollOffset() {
    final sc = widget.scrollController;
    if (sc != null && sc.hasClients) {
      return sc.offset.clamp(0.0, double.infinity);
    }
    return 0.0;
  }

  double _computeTargetScrollOffset(int fromCols, int toCols) {
    final current = _currentScrollOffset();
    final builder = widget.targetScrollOffsetBuilder;
    if (builder == null) return current;
    return builder(fromCols, toCols, current).clamp(0.0, double.infinity);
  }

  void _commitTargetCols(int fromCols, int toCols) {
    final syncBuilder = widget.targetScrollOffsetBuilder;
    final sc = widget.scrollController;
    final currentOffset = _currentScrollOffset();
    final targetOffset = syncBuilder != null && sc != null && currentOffset > 0
        ? syncBuilder(fromCols, toCols, currentOffset)
            .clamp(0.0, double.infinity)
        : null;

    _applyCols(toCols);

    if (targetOffset != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || !sc!.hasClients) return;
        final clamped = targetOffset.clamp(0.0, sc.position.maxScrollExtent);
        if ((sc.offset - clamped).abs() > 0.5) {
          sc.jumpTo(clamped);
        }
      });
    }
  }

  void _updateCrossfadeVisual({
    required int fromCols,
    required int toCols,
    required double p,
  }) {
    final clamped = p.clamp(0.0, 1.0);
    final ratioToTarget = fromCols / toCols;
    final startTargetScale = toCols / fromCols;
    final fromScale = 1.0 + (ratioToTarget - 1.0) * clamped;
    final toScale = startTargetScale + (1.0 - startTargetScale) * clamped;
    final hasPreview = widget.previewBuilder != null;
    _visual.value = _PinchVisual(
      fromScale: fromScale,
      fromOpacity:
          hasPreview ? (1.0 - clamped * clamped).clamp(0.0, 1.0) : 1.0,
      toScale: toScale,
      toOpacity: clamped,
    );
  }

  void _clearPreview() {
    final hadTarget = _targetCols != null;
    _targetCols = null;
    _progress = 0.0;
    _previewInitialOffset = 0.0;
    _visual.value = const _PinchVisual();
    if (hadTarget && mounted) {
      setState(() {});
    }
  }

  void _syncHiResPause() {
    final shouldPause = _pinching || _animController.isAnimating;
    if (_hiResPaused == shouldPause) return;
    _hiResPaused = shouldPause;
    _hiResController?.setExternalScrolling(shouldPause);
    widget.onBusyChanged?.call(shouldPause);
  }

  void _onAnimTick() {
    final t = Curves.easeOutCubic.transform(_animController.value);
    if (_isSnappingLimit) {
      final scale = _snapStartLimitScale + (1.0 - _snapStartLimitScale) * t;
      _visual.value = _PinchVisual(fromScale: scale);
      return;
    }
    final targetCols = _targetCols;
    if (targetCols == null) return;
    final p = _snapStartProgress + (_snapEndProgress - _snapStartProgress) * t;
    _progress = p;
    _updateCrossfadeVisual(
      fromCols: _fromColsAtPinch,
      toCols: targetCols,
      p: p,
    );
  }

  void _onAnimStatus(AnimationStatus status) {
    if (status != AnimationStatus.completed) return;
    if (!_isSnappingLimit &&
        _targetCols != null &&
        _snapEndProgress >= 1.0 &&
        mounted) {
      HapticFeedback.selectionClick();
      _commitTargetCols(_fromColsAtPinch, _targetCols!);
    }
    _isSnappingLimit = false;
    _clearPreview();
    _syncHiResPause();
  }

  void _onPointerRemoved(int pointer) {
    _pointers.remove(pointer);
    if (_pointers.length < 2) {
      _baseDistance = null;
      _limitHapticFired = false;
      if (!_animController.isAnimating) {
        final reducedMotion = MediaQuery.disableAnimationsOf(context);
        if (_targetCols != null) {
          if (reducedMotion) {
            if (_progress >= _snapThreshold) {
              HapticFeedback.selectionClick();
              _commitTargetCols(_fromColsAtPinch, _targetCols!);
            }
            _clearPreview();
          } else {
            final shouldCommit = _progress >= _snapThreshold;
            _isSnappingLimit = false;
            _snapStartProgress = _progress;
            _snapEndProgress = shouldCommit ? 1.0 : 0.0;
            final dist = (_snapEndProgress - _snapStartProgress).abs();
            final ms = (130 + dist * 120).round().clamp(130, 250);
            _animController.duration = Duration(milliseconds: ms);
            _animController.forward(from: 0.0);
            _syncHiResPause();
          }
        } else if ((_visual.value.fromScale - 1.0).abs() > 0.0005) {
          if (reducedMotion) {
            _visual.value = const _PinchVisual();
          } else {
            _isSnappingLimit = true;
            _snapStartLimitScale = _visual.value.fromScale;
            _animController.duration = const Duration(milliseconds: 220);
            _animController.forward(from: 0.0);
            _syncHiResPause();
          }
        }
      }
    }
    if (_pointers.isEmpty && _pinching) {
      _pinching = false;
      widget.onPinchChanged?.call(false);
      _syncHiResPause();
    }
  }

  @override
  void dispose() {
    if (_hiResPaused) {
      _hiResPaused = false;
      _hiResController?.setExternalScrolling(false);
    }
    _animController.dispose();
    _visual.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reducedMotion = MediaQuery.disableAnimationsOf(context);

    final mainLayer = ValueListenableBuilder<_PinchVisual>(
      valueListenable: _visual,
      builder: (_, v, child) => FadeTransition(
        opacity: AlwaysStoppedAnimation<double>(v.fromOpacity),
        child: Transform.scale(
          scale: v.fromScale,
          alignment: Alignment.topCenter,
          child: child,
        ),
      ),
      child: RepaintBoundary(child: widget.child),
    );

    final Widget? previewLayer =
        (_targetCols != null && widget.previewBuilder != null)
            ? ValueListenableBuilder<_PinchVisual>(
                valueListenable: _visual,
                builder: (_, v, child) => FadeTransition(
                  opacity: AlwaysStoppedAnimation<double>(v.toOpacity),
                  child: Transform.scale(
                    scale: v.toScale,
                    alignment: Alignment.topCenter,
                    child: child,
                  ),
                ),
                child: RepaintBoundary(
                  child: _PinchPreviewLayer(
                    key: ValueKey<int>(_targetCols!),
                    targetColumns: _targetCols!,
                    initialScrollOffset: _previewInitialOffset,
                    builder: widget.previewBuilder!,
                  ),
                ),
              )
            : null;

    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: (e) {
        _pointers[e.pointer] = e.position;
        if (_pointers.length >= 2) {
          if (_pointers.length == 2) {
            if (_animController.isAnimating) {
              _animController.stop();
              if (!_isSnappingLimit &&
                  _targetCols != null &&
                  _snapEndProgress >= 1.0) {
                _commitTargetCols(_fromColsAtPinch, _targetCols!);
              }
              _isSnappingLimit = false;
              _clearPreview();
            }
            final pts = _pointers.values.toList();
            _baseDistance = (pts[0] - pts[1]).distance;
            _limitHapticFired = false;
          }
          if (!_pinching) {
            _pinching = true;
            _syncHiResPause();
            final sc = widget.scrollController;
            if (sc != null && sc.hasClients) {
              sc.jumpTo(sc.offset);
            }
            widget.onPinchChanged?.call(true);
          }
        }
      },
      onPointerMove: (e) {
        _pointers[e.pointer] = e.position;
        if (_pointers.length == 2 &&
            _baseDistance != null &&
            _baseDistance! > 1.0 &&
            !_animController.isAnimating) {
          final pts = _pointers.values.toList();
          final currentDist = (pts[0] - pts[1]).distance;
          final ratio = currentDist / _baseDistance!;
          final deltaPx = (currentDist - _baseDistance!).abs();
          final settings = ref.read(settingsNotifierProvider);
          final cols = normalizeGridColumns(
            widget.isAlbumGrid
                ? settings.albumGridColumns
                : settings.gridColumns,
          );
          final idx = kGridColumnOptions.indexOf(cols);

          if (deltaPx >= _minStepDeltaPx &&
              ratio >= _zoomInThreshold &&
              idx > 0) {
            HapticFeedback.selectionClick();
            _commitTargetCols(cols, kGridColumnOptions[idx - 1]);
            _baseDistance = currentDist;
            _limitHapticFired = false;
            _clearPreview();
          } else if (deltaPx >= _minStepDeltaPx &&
              ratio <= _zoomOutThreshold &&
              idx < kGridColumnOptions.length - 1) {
            HapticFeedback.selectionClick();
            _commitTargetCols(cols, kGridColumnOptions[idx + 1]);
            _baseDistance = currentDist;
            _limitHapticFired = false;
            _clearPreview();
          } else if (!reducedMotion) {
            final atMinLimit = idx == 0 && ratio > 1.0;
            final atMaxLimit =
                idx == kGridColumnOptions.length - 1 && ratio < 1.0;

            if (atMinLimit || atMaxLimit) {
              if (_targetCols != null) _clearPreview();
              final raw = ratio - 1.0;
              final resisted = (raw / (1.0 + raw.abs() * 3.5)) * 0.085;
              final targetScale =
                  1.0 + resisted.clamp(-_maxLimitDelta, _maxLimitDelta);
              final curScale = _visual.value.fromScale;
              _visual.value = _PinchVisual(
                fromScale: curScale + (targetScale - curScale) * 0.42,
              );
              if (!_limitHapticFired && (ratio > 1.22 || ratio < 0.80)) {
                _limitHapticFired = true;
                HapticFeedback.lightImpact();
              }
            } else {
              _limitHapticFired = false;
              int? nextCols;
              double p = 0.0;
              if (ratio > 1.0 && idx > 0) {
                nextCols = kGridColumnOptions[idx - 1];
                p = ((ratio - 1.0) / (_zoomInThreshold - 1.0)).clamp(0.0, 1.0);
              } else if (ratio < 1.0 && idx < kGridColumnOptions.length - 1) {
                nextCols = kGridColumnOptions[idx + 1];
                p = ((1.0 - ratio) / (1.0 - _zoomOutThreshold)).clamp(0.0, 1.0);
              }

              if (nextCols != null &&
                  (deltaPx >= _previewDeadzonePx || _targetCols != null)) {
                if (_targetCols != nextCols || _fromColsAtPinch != cols) {
                  _previewInitialOffset =
                      _computeTargetScrollOffset(cols, nextCols);
                  setState(() {
                    _fromColsAtPinch = cols;
                    _targetCols = nextCols;
                  });
                }
                _progress = p;
                _updateCrossfadeVisual(fromCols: cols, toCols: nextCols, p: p);
              } else if (_targetCols != null) {
                _progress = 0.0;
                _updateCrossfadeVisual(
                  fromCols: _fromColsAtPinch,
                  toCols: _targetCols!,
                  p: 0.0,
                );
              }
            }
          }
        }
      },
      onPointerUp: (e) => _onPointerRemoved(e.pointer),
      onPointerCancel: (e) => _onPointerRemoved(e.pointer),
      child: ClipRect(
        child: Stack(
          fit: StackFit.expand,
          children: [
            mainLayer,
            if (previewLayer != null) previewLayer,
          ],
        ),
      ),
    );
  }
}

class _TimelineRow {
  const _TimelineRow.header({
    required this.keyId,
    required this.header,
    required this.date,
    required this.firstDisplayIndex,
  })  : itemIndices = null,
        isLastInGroup = false;

  const _TimelineRow.media({
    required this.keyId,
    required this.itemIndices,
    required this.isLastInGroup,
    required this.date,
    required this.firstDisplayIndex,
  }) : header = null;

  final String keyId;
  final String? header;
  final List<int>? itemIndices;
  final bool isLastInGroup;
  final DateTime date;
  final int firstDisplayIndex;

  bool get isHeader => header != null;
}
