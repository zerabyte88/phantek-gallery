import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import '../../../../core/models/album.dart';
import '../../../../core/models/media_item.dart';
import '../../../../core/services/psd_service.dart';
import '../../../../core/services/thumbnail_service.dart';
import 'grid_hi_res_scope.dart';
import 'media_grid_item.dart';
import 'shimmer_loading_tile.dart';

/// Single cell in the albums grid (3 items per row).
/// Shows album cover thumbnail, album folder name, and total item count.
class AlbumGridItem extends StatefulWidget {
  const AlbumGridItem({
    super.key,
    required this.album,
    required this.onTap,
    this.gridColumns = 3,
    this.isSelected = false,
    this.isSelecting = false,
    this.onLongPress,
  });

  final Album album;
  final VoidCallback onTap;
  final int gridColumns;
  final bool isSelected;
  final bool isSelecting;
  final VoidCallback? onLongPress;

  @override
  State<AlbumGridItem> createState() => _AlbumGridItemState();
}

class _AlbumGridItemState extends State<AlbumGridItem> {
  Future<Uint8List?>? _thumbFuture;
  GridHiResController? _hiResController;
  bool _hiResActive = false;
  bool _hiResInFlight = false;
  int _hiResWidth = 768;
  int _hiResToken = 0;
  ImageProvider? _activeHiResProvider;

  @override
  void initState() {
    super.initState();
    _initThumbnail();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final next = GridHiResScope.maybeOf(context);
    if (next != _hiResController) {
      _hiResController?.removeListener(_onHiResStateChanged);
      _hiResController = next;
      _hiResController?.addListener(_onHiResStateChanged);
      if (next?.value.active == true) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _onHiResStateChanged();
        });
      } else {
        _downgradeToLowRes(triggerRebuild: false);
      }
    }
  }

  @override
  void didUpdateWidget(covariant AlbumGridItem oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.album.coverItem.id != widget.album.coverItem.id ||
        oldWidget.album.coverItem.path != widget.album.coverItem.path) {
      _downgradeToLowRes(triggerRebuild: false);
      _initThumbnail();
      if (_hiResController?.value.active == true) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _onHiResStateChanged();
        });
      }
    } else if (oldWidget.gridColumns != widget.gridColumns &&
        _hiResController?.value.active == true) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _onHiResStateChanged();
      });
    }
  }

  @override
  void dispose() {
    _hiResController?.removeListener(_onHiResStateChanged);
    _downgradeToLowRes(triggerRebuild: false);
    super.dispose();
  }

  void _evictHiResProvider() {
    _activeHiResProvider?.evict();
    _activeHiResProvider = null;
  }

  void _downgradeToLowRes({required bool triggerRebuild}) {
    _hiResToken++;
    _hiResInFlight = false;
    final wasActive = _hiResActive || _activeHiResProvider != null;
    _evictHiResProvider();
    _hiResActive = false;
    if (triggerRebuild && mounted && wasActive) {
      setState(() {});
    }
  }

  void _onHiResStateChanged() {
    if (!mounted) return;
    final controller = _hiResController;
    if (controller == null ||
        !controller.value.active ||
        !controller.isTileVisibleInViewport(context)) {
      _downgradeToLowRes(triggerRebuild: true);
      return;
    }

    final (hiMin, hiMax) = switch (widget.gridColumns) {
      <= 2 => (960, 1280),
      3 => (768, 960),
      4 => (512, 640),
      _ => (384, 448),
    };
    final targetWidth = controller.computeTargetCacheWidth(
      context,
      minWidth: hiMin,
      maxWidth: hiMax,
    );
    if (_hiResActive &&
        _hiResWidth == targetWidth &&
        (_activeHiResProvider != null || _hiResInFlight)) {
      return;
    }

    final cover = widget.album.coverItem;
    if (cover.path.isEmpty) return;

    // Only upgrade after low-res cover is cached so hi-res never competes
    // with cold-start low-res decoding.
    final hasLowRes =
        ThumbnailService.instance.getMemoryThumbnail(cover.id) != null ||
            ThumbnailService.instance.hasDiskCache(cover.id);
    if (!hasLowRes) {
      return;
    }

    if (!cover.isVideo && !PsdService.isPsd(cover.path)) {
      final token = ++_hiResToken;
      _hiResWidth = targetWidth;
      _hiResActive = true;
      _hiResInFlight = true;
      ThumbnailService.instance
          .getGridHiResPhotoThumbnail(
        cover.id,
        filePath: cover.path,
        size: targetWidth,
        isCancelled: () =>
            !mounted ||
            _hiResToken != token ||
            !(_hiResController?.value.active ?? false),
      )
          .then((bytes) {
        if (!mounted ||
            _hiResToken != token ||
            !(_hiResController?.value.active ?? false)) {
          return;
        }
        _hiResInFlight = false;
        if (bytes == null || bytes.isEmpty) return;
        _evictHiResProvider();
        _activeHiResProvider = MemoryImage(bytes);
        setState(() {});
      });
      return;
    }

    // Video & PSD: decode full cached 512px thumbnail up to targetWidth so
    // video covers never jump to a different frame on idle hi-res upgrade.
    final mem = ThumbnailService.instance.getMemoryThumbnail(cover.id);
    if (mem != null && mem.isNotEmpty) {
      _hiResToken++;
      _hiResInFlight = false;
      _evictHiResProvider();
      _hiResWidth = targetWidth;
      _activeHiResProvider = ResizeImage(
        MemoryImage(mem),
        width: targetWidth,
        height: targetWidth,
        policy: ResizeImagePolicy.fit,
      );
      setState(() => _hiResActive = true);
      return;
    }

    final diskFile = ThumbnailService.instance.getIndexedDiskFile(cover.id);
    if (diskFile != null) {
      _hiResToken++;
      _hiResInFlight = false;
      _evictHiResProvider();
      _hiResWidth = targetWidth;
      _activeHiResProvider = ResizeImage(
        FileImage(diskFile),
        width: targetWidth,
        height: targetWidth,
        policy: ResizeImagePolicy.fit,
      );
      setState(() => _hiResActive = true);
    }
  }

  void _startThumbnailFetch() {
    final requestedId = widget.album.coverItem.id;
    final future = ThumbnailService.instance.getThumbnail(
      requestedId,
      filePath: widget.album.coverItem.path,
      isVideo: widget.album.coverItem.isVideo,
      isCancelled: () => !mounted || widget.album.coverItem.id != requestedId,
    );
    _thumbFuture = future;
    future.then((bytes) {
      if (!mounted || widget.album.coverItem.id != requestedId) return;
      if (bytes != null &&
          bytes.isNotEmpty &&
          _hiResController?.value.active == true) {
        _onHiResStateChanged();
      }
    });
  }

  void _initThumbnail() {
    if (ThumbnailService.instance
                .getMemoryThumbnail(widget.album.coverItem.id) !=
            null ||
        ThumbnailService.instance.hasDiskCache(widget.album.coverItem.id)) {
      _thumbFuture = null;
      return;
    }
    _startThumbnailFetch();
  }

  Widget _buildPlaceholder(ColorScheme cs) {
    return ColoredBox(
      color: cs.surfaceContainerHighest,
      child: const Icon(
        Icons.photo_library_outlined,
        size: 32,
        color: Colors.white38,
      ),
    );
  }

  Widget _buildCover(ColorScheme cs) {
    final lowRes = _buildLowResCover(cs);
    final hiResProvider = _activeHiResProvider;
    if (!_hiResActive || hiResProvider == null) {
      return lowRes;
    }

    return Stack(
      fit: StackFit.expand,
      children: [
        lowRes,
        Image(
          image: hiResProvider,
          fit: BoxFit.cover,
          gaplessPlayback: true,
          filterQuality: FilterQuality.medium,
          frameBuilder: (context, child, frame, wasSynchronouslyLoaded) {
            if (wasSynchronouslyLoaded || frame != null) {
              return child;
            }
            return const SizedBox.shrink();
          },
          errorBuilder: (_, __, ___) => const SizedBox.shrink(),
        ),
      ],
    );
  }

  Widget _lowResFrameBuilder(
    ColorScheme cs,
    BuildContext context,
    Widget child,
    int? frame,
    bool wasSynchronouslyLoaded,
  ) {
    if (wasSynchronouslyLoaded || frame != null) return child;
    return ColoredBox(color: cs.surfaceContainerHighest);
  }

  Widget _buildLowResCover(ColorScheme cs) {
    final (int? cachedDecodeWidth, int rawFallbackDecodeWidth, FilterQuality quality) =
        switch (widget.gridColumns) {
      <= 2 => (null, 512, FilterQuality.medium),
      3 => (448, 448, FilterQuality.medium),
      4 => (320, 320, FilterQuality.low),
      _ => (256, 256, FilterQuality.low),
    };

    final mem =
        ThumbnailService.instance.getMemoryThumbnail(widget.album.coverItem.id);
    if (mem != null) {
      return Image.memory(
        mem,
        cacheWidth: cachedDecodeWidth,
        fit: BoxFit.cover,
        gaplessPlayback: true,
        filterQuality: quality,
        frameBuilder: (ctx, child, frame, sync) =>
            _lowResFrameBuilder(cs, ctx, child, frame, sync),
      );
    }

    final diskFile =
        ThumbnailService.instance.getIndexedDiskFile(widget.album.coverItem.id);
    if (diskFile != null) {
      return Image.file(
        diskFile,
        cacheWidth: cachedDecodeWidth,
        fit: BoxFit.cover,
        gaplessPlayback: true,
        filterQuality: quality,
        frameBuilder: (ctx, child, frame, sync) =>
            _lowResFrameBuilder(cs, ctx, child, frame, sync),
        errorBuilder: (_, __, ___) {
          ThumbnailService.instance
              .evictDiskCacheIndex(widget.album.coverItem.id);
          return _buildPlaceholder(cs);
        },
      );
    }

    if (_thumbFuture == null) {
      _startThumbnailFetch();
    }

    return FutureBuilder<Uint8List?>(
      future: _thumbFuture,
      builder: (_, snap) {
        if (snap.data != null && snap.data!.isNotEmpty) {
          return Image.memory(
            snap.data!,
            cacheWidth: cachedDecodeWidth,
            fit: BoxFit.cover,
            gaplessPlayback: true,
            filterQuality: quality,
            frameBuilder: (ctx, child, frame, sync) =>
                _lowResFrameBuilder(cs, ctx, child, frame, sync),
          );
        }
        if (snap.connectionState == ConnectionState.done) {
          final currentMem = ThumbnailService.instance
              .getMemoryThumbnail(widget.album.coverItem.id);
          if (currentMem != null) {
            return Image.memory(
              currentMem,
              cacheWidth: cachedDecodeWidth,
              fit: BoxFit.cover,
              gaplessPlayback: true,
              filterQuality: quality,
              frameBuilder: (ctx, child, frame, sync) =>
                  _lowResFrameBuilder(cs, ctx, child, frame, sync),
            );
          }
          final currentDisk = ThumbnailService.instance
              .getIndexedDiskFile(widget.album.coverItem.id);
          if (currentDisk != null) {
            return Image.file(
              currentDisk,
              cacheWidth: cachedDecodeWidth,
              fit: BoxFit.cover,
              gaplessPlayback: true,
              filterQuality: quality,
              frameBuilder: (ctx, child, frame, sync) =>
                  _lowResFrameBuilder(cs, ctx, child, frame, sync),
              errorBuilder: (_, __, ___) {
                ThumbnailService.instance
                    .evictDiskCacheIndex(widget.album.coverItem.id);
                return _buildPlaceholder(cs);
              },
            );
          }
          if (!widget.album.coverItem.isVideo &&
              !PsdService.isPsd(widget.album.coverItem.path) &&
              widget.album.coverItem.path.isNotEmpty) {
            return Image.file(
              File(widget.album.coverItem.path),
              cacheWidth: rawFallbackDecodeWidth,
              fit: BoxFit.cover,
              gaplessPlayback: true,
              filterQuality: quality,
              frameBuilder: (ctx, child, frame, sync) =>
                  _lowResFrameBuilder(cs, ctx, child, frame, sync),
              errorBuilder: (_, __, ___) => _buildPlaceholder(cs),
            );
          }
        }
        return const ShimmerLoadingTile(icon: Icons.photo_library_rounded);
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final selected = widget.isSelecting && widget.isSelected;

    return RepaintBoundary(
      child: InkWell(
        onTap: widget.onTap,
        onLongPress: widget.onLongPress,
        borderRadius: BorderRadius.circular(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: RepaintBoundary(
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    AnimatedScale(
                      scale: selected ? 0.93 : 1.0,
                      duration: const Duration(milliseconds: 200),
                      curve: Curves.easeOutCubic,
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(14),
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            _buildCover(cs),
                            if (widget.album.name == 'Favorites')
                              Positioned(
                                top: 8,
                                right: 8,
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 6, vertical: 3.5),
                                  decoration: BoxDecoration(
                                    color: Colors.black.withValues(alpha: 0.6),
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(
                                      color:
                                          Colors.white.withValues(alpha: 0.18),
                                      width: 0.8,
                                    ),
                                  ),
                                  child: const Icon(
                                    Icons.favorite_rounded,
                                    size: 13,
                                    color: Color(0xFFFF5277),
                                  ),
                                ),
                              ),
                            if (widget.isSelecting)
                              IgnorePointer(
                                child: AnimatedOpacity(
                                  opacity: selected ? 1.0 : 0.0,
                                  duration: const Duration(milliseconds: 180),
                                  curve: Curves.easeOutCubic,
                                  child: DecoratedBox(
                                    decoration: BoxDecoration(
                                      color: cs.primary.withValues(alpha: 0.28),
                                      border: Border.all(
                                          color: cs.primary, width: 2.5),
                                      borderRadius: BorderRadius.circular(14),
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                    if (widget.isSelecting)
                      Positioned(
                        top: 8,
                        left: 8,
                        child: IgnorePointer(
                          child: TweenAnimationBuilder<double>(
                            tween: Tween<double>(begin: 0.0, end: 1.0),
                            duration: const Duration(milliseconds: 180),
                            curve: Curves.easeOutCubic,
                            builder: (_, t, child) => Opacity(
                              opacity: t,
                              child: Transform.scale(
                                scale: 0.65 + 0.35 * t,
                                child: child,
                              ),
                            ),
                            child: AnimatedContainer(
                              key: ValueKey(selected ? 'checked' : 'unchecked'),
                              duration: const Duration(milliseconds: 160),
                              curve: Curves.easeOutCubic,
                              width: 22,
                              height: 22,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: selected ? cs.primary : Colors.black38,
                                border: Border.all(
                                  color: selected
                                      ? cs.primary
                                      : Colors.white.withValues(alpha: 0.78),
                                  width: 1.6,
                                ),
                              ),
                              alignment: Alignment.center,
                              child: AnimatedScale(
                                scale: selected ? 1.0 : 0.0,
                                duration: const Duration(milliseconds: 160),
                                curve: Curves.easeOutBack,
                                child: const Icon(
                                  Icons.check_rounded,
                                  size: 14,
                                  color: Colors.white,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          const SizedBox(height: 7),
          Text(
            widget.album.name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w600,
              letterSpacing: 0.1,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            '${widget.album.itemCount} items',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 11.5,
              color: cs.onSurfaceVariant.withValues(alpha: 0.85),
            ),
          ),
          ],
        ),
      ),
    );
  }
}

/// Ultra-lightweight stateless album card used only in the 2-layer pinch preview.
class PinchPreviewAlbumTile extends StatelessWidget {
  const PinchPreviewAlbumTile({
    super.key,
    required this.name,
    required this.itemCount,
    required this.coverItem,
  });

  final String name;
  final int itemCount;
  final MediaItem coverItem;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: SizedBox.expand(
            child: PinchPreviewTile(item: coverItem, borderRadius: 14),
          ),
        ),
        const SizedBox(height: 7),
        Text(
          name,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            fontSize: 13.5,
            fontWeight: FontWeight.w600,
            letterSpacing: 0.1,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          '$itemCount items',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 11.5,
            color: cs.onSurfaceVariant.withValues(alpha: 0.85),
          ),
        ),
      ],
    );
  }
}
