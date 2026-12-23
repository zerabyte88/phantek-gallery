import 'dart:async';
import 'dart:io';
import 'dart:ui';
import 'package:flutter/foundation.dart';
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
import '../../../core/widgets/animated_flame_title.dart';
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

  // Memoized tab items for smooth tab transitions.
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

    var successCount = 0;
    for (final item in toDelete) {
      try {
        if (settings.enableTrash) {
          await ref
              .read(trashProvider.notifier)
              .moveToTrash(id: item.id, path: item.path, isVideo: item.isVideo);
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
      if (successCount < toDelete.length) {
        showFeedbackPill(
          context,
          message: 'Processed $successCount of ${toDelete.length} items.',
          icon: Icons.info_outline_rounded,
        );
      } else {
        showFeedbackPill(
          context,
          message:
              settings.enableTrash ? context.tr.moveToTrash : context.tr.delete,
          icon: settings.enableTrash
              ? Icons.delete_outline_rounded
              : Icons.delete_forever_rounded,
        );
      }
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

    var successCount = 0;
    for (final item in toDelete) {
      try {
        if (settings.enableTrash) {
          await ref.read(trashProvider.notifier).moveToTrash(
                id: item.id,
                path: item.path,
                isVideo: item.isVideo,
              );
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
      if (successCount < toDelete.length) {
        showFeedbackPill(
          context,
          message: 'Processed $successCount of ${toDelete.length} items.',
          icon: Icons.info_outline_rounded,
        );
      } else {
        showFeedbackPill(
          context,
          message: isTrash
              ? (successCount == 1
                  ? context.tr.itemMovedToTrash(toDelete.first.name)
                  : context.tr.itemsMovedToTrashCount(successCount))
              : (successCount == 1
                  ? context.tr.itemDeleted(toDelete.first.name)
                  : context.tr.itemsDeletedCount(successCount)),
          icon: isTrash
              ? Icons.delete_outline_rounded
              : Icons.delete_forever_rounded,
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
          leading: null,
          titleSpacing: 16.0,
          centerTitle: !_selecting,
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
                ? Text('${_selected.length} ${context.tr.selected}')
                : (settings.animateHeaderTitle
                    ? const AnimatedFlameTitle(title: 'Phantek')
                    : const SizedBox.shrink()),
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
      if (isAlbums) {
        final allItems = mediaAsync.value ?? [];
        final allAlbums = mediaAsync.hasValue
            ? _getMemoizedAlbums(settings)
            : const <Album>[];
        return Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            BouncyTap(
              scaleDown: 0.88,
              child: IconButton(
                icon: const Icon(Icons.select_all),
                tooltip: context.tr.selectAll,
                onPressed: () {
                  setState(() {
                    if (_selected.length == allAlbums.length) {
                      _selected.clear();
                    } else {
                      _selected.addAll(allAlbums.map((e) => e.name));
                    }
                  });
                },
              ),
            ),
            BouncyTap(
              scaleDown: 0.88,
              child: IconButton(
                icon: const Icon(Icons.delete_outline),
                tooltip: context.tr.deleteSelectedAlbums,
                onPressed: () => _deleteSelectedAlbums(allItems, allAlbums),
              ),
            ),
            BouncyTap(
              scaleDown: 0.88,
              child: IconButton(
                icon: const Icon(Icons.close),
                onPressed: _clearSelection,
              ),
            ),
          ],
        );
      } else {
        return Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            BouncyTap(
              scaleDown: 0.88,
              child: IconButton(
                icon: const Icon(Icons.share_outlined),
                tooltip: context.tr.share,
                onPressed: () {
                  final paths = (mediaAsync.value ?? [])
                      .where((e) => _selected.contains(e.id))
                      .map((e) => e.path)
                      .toList();
                  if (paths.isNotEmpty) {
                    ShareService.shareFiles(paths);
                  }
                },
              ),
            ),
            BouncyTap(
              scaleDown: 0.88,
              child: IconButton(
                icon: const Icon(Icons.select_all),
                tooltip: context.tr.selectAll,
                onPressed: () {
                  final all = _currentTabItems;
                  setState(() {
                    if (_selected.length == all.length) {
                      _selected.clear();
                    } else {
                      _selected.addAll(all.map((e) => e.id));
                    }
                  });
                },
              ),
            ),
            BouncyTap(
              scaleDown: 0.88,
              child: IconButton(
                icon: const Icon(Icons.delete_outline),
                tooltip: context.tr.deleteSelected,
                onPressed: () => _deleteSelected(mediaAsync.value ?? []),
              ),
            ),
            BouncyTap(
              scaleDown: 0.88,
              child: IconButton(
                icon: const Icon(Icons.close),
                onPressed: _clearSelection,
              ),
            ),
          ],
        );
      }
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
              physics:
                  _isPinching ? const NeverScrollableScrollPhysics() : null,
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
            physics: _isPinching ? const NeverScrollableScrollPhysics() : null,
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

    _cachedGroupItems[tab] = items;
    _cachedGroupTimelineGrouping[tab] = settings.timelineGrouping;
    _cachedGroupDay[tab] = todayKey;
    _cachedGroupColumns[tab] = cols;
    _cachedGroupLocale[tab] = localeTag;
    _cachedTimelineRows[tab] = rows;
    _cachedTimelineRowIndexMaps[tab] = rowIndexMap;
    _cachedMediaRowMaps[tab] = mediaRowMap;
    _cachedTimelineOrderedIndices[tab] = orderedItemIndices;

    return (
      rows: rows,
      rowIndexMap: rowIndexMap,
      mediaRowMap: mediaRowMap,
      orderedItemIndices: orderedItemIndices,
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
    SettingsModel settings,
  ) {
    final item = items[index];
    return MediaGridItem(
      key: ValueKey(item.id),
      item: item,
      cropStyle: settings.thumbnailCropStyle,
      gridColumns: settings.gridColumns,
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
          physics: _isPinching ? const NeverScrollableScrollPhysics() : null,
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

/// Keeps PageView children alive in memory.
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

/// Transition state shared with descendant tiles for selective per-tile fading.
class PinchTileTransition {
  const PinchTileTransition.idle()
      : fadeOutProgress = 0.0,
        keepViewportFraction = 1.0,
        gridTop = 0.0,
        gridHeight = 0.0,
        fadeInProgress = 1.0,
        stableIds = null;

  const PinchTileTransition({
    required this.fadeOutProgress,
    required this.keepViewportFraction,
    required this.gridTop,
    required this.gridHeight,
    required this.fadeInProgress,
    required this.stableIds,
  });

  final double fadeOutProgress;
  final double keepViewportFraction;
  final double gridTop;
  final double gridHeight;
  final double fadeInProgress;
  final Set<String>? stableIds;

  bool get isIdle => fadeOutProgress <= 0.0 && stableIds == null;
}

class PinchZoomGridScope extends InheritedWidget {
  const PinchZoomGridScope({
    super.key,
    required this.transition,
    required this.registerTile,
    required this.unregisterTile,
    required super.child,
  });

  final ValueListenable<PinchTileTransition> transition;
  final void Function(String id, BuildContext context) registerTile;
  final void Function(String id, BuildContext context) unregisterTile;

  static PinchZoomGridScope? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<PinchZoomGridScope>();

  @override
  bool updateShouldNotify(covariant PinchZoomGridScope oldWidget) =>
      transition != oldWidget.transition;
}

/// 2-finger pinch to step grid columns with scale animation and scroll lock.
class PinchZoomGridListener extends ConsumerStatefulWidget {
  const PinchZoomGridListener({
    super.key,
    required this.child,
    this.scrollController,
    this.onPinchChanged,
    this.onBusyChanged,
    this.isAlbumGrid = false,
  });

  final Widget child;
  final ScrollController? scrollController;
  final ValueChanged<bool>? onPinchChanged;
  final ValueChanged<bool>? onBusyChanged;
  final bool isAlbumGrid;

  @override
  ConsumerState<PinchZoomGridListener> createState() =>
      _PinchZoomGridListenerState();
}

class _PinchZoomGridListenerState extends ConsumerState<PinchZoomGridListener>
    with SingleTickerProviderStateMixin {
  static const double _zoomInThreshold = 1.26;
  static const double _zoomOutThreshold = 0.77;
  static const double _maxLiveDelta = 0.08;
  static const double _maxLimitDelta = 0.022;
  static const double _stepZoomInDelta = 0.065;
  static const double _stepZoomOutDelta = 0.065;

  final Map<int, Offset> _pointers = {};
  final Map<String, BuildContext> _tileContexts = {};
  double? _baseDistance;
  bool _pinching = false;
  bool _steppedInGesture = false;
  bool _limitHapticFired = false;
  bool _hiResPaused = false;
  GridHiResController? _hiResController;

  late final AnimationController _animController;
  final ValueNotifier<double> _visualScale = ValueNotifier<double>(1.0);
  final ValueNotifier<PinchTileTransition> _tileTransition =
      ValueNotifier<PinchTileTransition>(const PinchTileTransition.idle());

  double _animStartScale = 1.0;
  double _animTargetScale = 1.0;
  double _animStartFadeOut = 0.0;
  double _animTargetFadeOut = 0.0;
  double _animKeepFraction = 1.0;
  double _animGridTop = 0.0;
  double _animGridHeight = 0.0;
  Set<String>? _animFadeInStableIds;
  int? _pendingZoomInCols;

  @override
  void initState() {
    super.initState();
    _animController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 460),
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

  void _registerTile(String id, BuildContext tileContext) {
    _tileContexts[id] = tileContext;
  }

  void _unregisterTile(String id, BuildContext tileContext) {
    if (_tileContexts[id] == tileContext) {
      _tileContexts.remove(id);
    }
  }

  (double top, double height) _gridBounds() {
    final ro = context.findRenderObject();
    if (ro is RenderBox && ro.hasSize && ro.attached) {
      return (ro.localToGlobal(Offset.zero).dy, ro.size.height);
    }
    return (0.0, MediaQuery.sizeOf(context).height);
  }

  Set<String> _collectVisibleTileIds() {
    final (gridTop, gridHeight) = _gridBounds();
    final gridBottom = gridTop + gridHeight;
    final visible = <String>{};
    for (final entry in _tileContexts.entries) {
      final ctx = entry.value;
      if (!ctx.mounted) continue;
      final ro = ctx.findRenderObject();
      if (ro is RenderBox && ro.hasSize && ro.attached) {
        final top = ro.localToGlobal(Offset.zero).dy;
        final bottom = top + ro.size.height;
        if (bottom > gridTop + 4 && top < gridBottom - 4) {
          visible.add(entry.key);
        }
      }
    }
    return visible;
  }

  void _applyCols(int nextCols) {
    ref.read(settingsNotifierProvider.notifier).update(
          (s) => widget.isAlbumGrid
              ? s.copyWith(albumGridColumns: nextCols)
              : s.copyWith(gridColumns: nextCols),
        );
  }

  void _syncHiResPause() {
    final shouldPause = _pinching || _animController.isAnimating;
    if (_hiResPaused == shouldPause) return;
    _hiResPaused = shouldPause;
    _hiResController?.setExternalScrolling(shouldPause);
    widget.onBusyChanged?.call(shouldPause);
  }

  void _onAnimStatus(AnimationStatus status) {
    if (status == AnimationStatus.completed) {
      final pendingCols = _pendingZoomInCols;
      if (pendingCols != null) {
        _pendingZoomInCols = null;
        if (mounted) {
          _applyCols(pendingCols);
          _animatePhase(
            fromScale: 1.0 - _stepZoomInDelta,
            toScale: 1.0,
            durationMs: 360,
          );
          return;
        }
      }
    }
    if (status == AnimationStatus.completed ||
        status == AnimationStatus.dismissed) {
      _animFadeInStableIds = null;
      _animStartFadeOut = 0.0;
      _animTargetFadeOut = 0.0;
      if (!_tileTransition.value.isIdle) {
        _tileTransition.value = const PinchTileTransition.idle();
      }
      _syncHiResPause();
    }
  }

  void _onAnimTick() {
    final curve = _pendingZoomInCols != null
        ? Curves.easeInOutCubic
        : Curves.easeOutCubic;
    final t = curve.transform(_animController.value);
    _visualScale.value =
        _animStartScale + (_animTargetScale - _animStartScale) * t;

    if (_animFadeInStableIds != null) {
      _tileTransition.value = PinchTileTransition(
        fadeOutProgress: 0.0,
        keepViewportFraction: 1.0,
        gridTop: _animGridTop,
        gridHeight: _animGridHeight,
        fadeInProgress: t,
        stableIds: _animFadeInStableIds,
      );
    } else if (_animStartFadeOut > 0.0 || _animTargetFadeOut > 0.0) {
      final fade =
          _animStartFadeOut + (_animTargetFadeOut - _animStartFadeOut) * t;
      _tileTransition.value = PinchTileTransition(
        fadeOutProgress: fade,
        keepViewportFraction: _animKeepFraction,
        gridTop: _animGridTop,
        gridHeight: _animGridHeight,
        fadeInProgress: 1.0,
        stableIds: null,
      );
    }
  }

  void _animatePhase({
    required double fromScale,
    required double toScale,
    Set<String>? fadeInStableIds,
    double fromFadeOut = 0.0,
    double toFadeOut = 0.0,
    double keepFraction = 1.0,
    int durationMs = 460,
  }) {
    if (MediaQuery.disableAnimationsOf(context)) {
      final pendingCols = _pendingZoomInCols;
      _pendingZoomInCols = null;
      if (pendingCols != null) _applyCols(pendingCols);
      _visualScale.value = 1.0;
      _animFadeInStableIds = null;
      _animStartFadeOut = 0.0;
      _animTargetFadeOut = 0.0;
      _tileTransition.value = const PinchTileTransition.idle();
      return;
    }
    final (gridTop, gridHeight) = _gridBounds();
    _animStartScale = fromScale;
    _animTargetScale = toScale;
    _animFadeInStableIds = fadeInStableIds;
    _animStartFadeOut = fromFadeOut;
    _animTargetFadeOut = toFadeOut;
    _animKeepFraction = keepFraction;
    _animGridTop = gridTop;
    _animGridHeight = gridHeight;
    _visualScale.value = fromScale;

    if (fadeInStableIds != null) {
      _tileTransition.value = PinchTileTransition(
        fadeOutProgress: 0.0,
        keepViewportFraction: 1.0,
        gridTop: gridTop,
        gridHeight: gridHeight,
        fadeInProgress: 0.0,
        stableIds: fadeInStableIds,
      );
    } else if (fromFadeOut > 0.0 || toFadeOut > 0.0) {
      _tileTransition.value = PinchTileTransition(
        fadeOutProgress: fromFadeOut,
        keepViewportFraction: keepFraction,
        gridTop: gridTop,
        gridHeight: gridHeight,
        fadeInProgress: 1.0,
        stableIds: null,
      );
    } else {
      _tileTransition.value = const PinchTileTransition.idle();
    }
    _animController.duration = Duration(milliseconds: durationMs);
    _animController.forward(from: 0.0);
    _syncHiResPause();
  }

  void _onPointerRemoved(int pointer) {
    _pointers.remove(pointer);
    if (_pointers.length < 2) {
      _baseDistance = null;
      _steppedInGesture = false;
      _limitHapticFired = false;
      final curScale = _visualScale.value;
      final curFadeOut = _tileTransition.value.fadeOutProgress;
      if (((curScale - 1.0).abs() > 0.0005 || curFadeOut > 0.002) &&
          !_animController.isAnimating &&
          _pendingZoomInCols == null) {
        _animatePhase(
          fromScale: curScale,
          toScale: 1.0,
          fromFadeOut: curFadeOut,
          toFadeOut: 0.0,
          keepFraction: _tileTransition.value.keepViewportFraction,
          durationMs: 320,
        );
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
    _pendingZoomInCols = null;
    if (_hiResPaused) {
      _hiResPaused = false;
      _hiResController?.setExternalScrolling(false);
    }
    _animController.dispose();
    _visualScale.dispose();
    _tileTransition.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reducedMotion = MediaQuery.disableAnimationsOf(context);

    return PinchZoomGridScope(
      transition: _tileTransition,
      registerTile: _registerTile,
      unregisterTile: _unregisterTile,
      child: Listener(
        behavior: HitTestBehavior.translucent,
        onPointerDown: (e) {
          _pointers[e.pointer] = e.position;
          if (_pointers.length >= 2) {
            if (_pointers.length == 2) {
              final pts = _pointers.values.toList();
              _baseDistance = (pts[0] - pts[1]).distance;
              _steppedInGesture = false;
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
              _baseDistance! > 20 &&
              !_steppedInGesture &&
              _pendingZoomInCols == null) {
            final pts = _pointers.values.toList();
            final currentDist = (pts[0] - pts[1]).distance;
            final ratio = currentDist / _baseDistance!;
            final settings = ref.read(settingsNotifierProvider);
            final cols = normalizeGridColumns(
              widget.isAlbumGrid
                  ? settings.albumGridColumns
                  : settings.gridColumns,
            );
            final idx = kGridColumnOptions.indexOf(cols);

            if (ratio >= _zoomInThreshold && idx > 0) {
              HapticFeedback.selectionClick();
              _steppedInGesture = true;
              _limitHapticFired = false;
              final nextCols = kGridColumnOptions[idx - 1];
              final keepFraction =
                  ((nextCols / cols) * (nextCols / cols)).clamp(0.35, 0.80);
              _pendingZoomInCols = nextCols;
              // Phase 1: finish fading out exiting tiles before swapping columns.
              _animatePhase(
                fromScale: _visualScale.value,
                toScale: 1.055,
                fromFadeOut: _tileTransition.value.fadeOutProgress,
                toFadeOut: 1.0,
                keepFraction: keepFraction,
                durationMs: 180,
              );
            } else if (ratio <= _zoomOutThreshold &&
                idx < kGridColumnOptions.length - 1) {
              HapticFeedback.selectionClick();
              _steppedInGesture = true;
              _limitHapticFired = false;
              final visibleIds = _collectVisibleTileIds();
              _applyCols(kGridColumnOptions[idx + 1]);
              _animatePhase(
                fromScale: 1.0 + _stepZoomOutDelta,
                toScale: 1.0,
                fadeInStableIds: visibleIds,
                durationMs: 480,
              );
            } else if (!reducedMotion && !_animController.isAnimating) {
              final atMinLimit = idx == 0 && ratio > 1.0;
              final atMaxLimit =
                  idx == kGridColumnOptions.length - 1 && ratio < 1.0;
              final curScale = _visualScale.value;

              if (atMinLimit || atMaxLimit) {
                final raw = ratio - 1.0;
                // Asymptotic rubber-band resistance at column limits.
                final resisted = (raw / (1.0 + raw.abs() * 3.5)) * 0.085;
                final targetScale =
                    1.0 + resisted.clamp(-_maxLimitDelta, _maxLimitDelta);
                _visualScale.value = curScale + (targetScale - curScale) * 0.42;
                if (!_tileTransition.value.isIdle) {
                  _tileTransition.value = const PinchTileTransition.idle();
                }
                if (!_limitHapticFired && (ratio > 1.22 || ratio < 0.80)) {
                  _limitHapticFired = true;
                  HapticFeedback.lightImpact();
                }
              } else {
                _limitHapticFired = false;
                final targetScale = 1.0 +
                    ((ratio - 1.0) * 0.28).clamp(-_maxLiveDelta, _maxLiveDelta);
                _visualScale.value = curScale + (targetScale - curScale) * 0.45;

                // Live fade-out of trailing tiles that will leave when zooming in.
                if (ratio > 1.0 && idx > 0) {
                  final nextCols = kGridColumnOptions[idx - 1];
                  final keepFraction =
                      ((nextCols / cols) * (nextCols / cols)).clamp(0.35, 0.80);
                  final (gridTop, gridHeight) = _gridBounds();
                  final targetFade = ((ratio - 1.0) / (_zoomInThreshold - 1.0))
                      .clamp(0.0, 0.85);
                  final curFade = _tileTransition.value.fadeOutProgress;
                  _tileTransition.value = PinchTileTransition(
                    fadeOutProgress: curFade + (targetFade - curFade) * 0.45,
                    keepViewportFraction: keepFraction,
                    gridTop: gridTop,
                    gridHeight: gridHeight,
                    fadeInProgress: 1.0,
                    stableIds: null,
                  );
                } else if (!_tileTransition.value.isIdle) {
                  _tileTransition.value = const PinchTileTransition.idle();
                }
              }
            }
          }
        },
        onPointerUp: (e) => _onPointerRemoved(e.pointer),
        onPointerCancel: (e) => _onPointerRemoved(e.pointer),
        child: ValueListenableBuilder<double>(
          valueListenable: _visualScale,
          builder: (_, scale, child) => Transform.scale(
            scale: scale,
            alignment: Alignment.center,
            child: child,
          ),
          child: widget.child,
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
