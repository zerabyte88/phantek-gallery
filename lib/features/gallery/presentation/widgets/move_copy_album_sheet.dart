import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import '../../../../core/localization/app_localizations.dart';
import '../../../../core/models/media_item.dart';
import '../../../../core/providers/media_provider.dart';
import '../../../../core/services/media_file_ops_service.dart';
import '../../../../core/services/permission_service.dart';
import '../../../../core/widgets/feedback_pill.dart';

class MoveCopyOutcome {
  const MoveCopyOutcome({
    required this.mode,
    required this.albumName,
    required this.targetDirPath,
    required this.result,
  });

  final MediaTransferMode mode;
  final String albumName;
  final String targetDirPath;
  final MediaFileOpsResult result;
}

class _AlbumTarget {
  const _AlbumTarget({
    required this.name,
    required this.dirPath,
    required this.count,
    this.coverPath,
  });

  final String name;
  final String dirPath;
  final int count;
  final String? coverPath;
}

/// Full-screen Move/Copy album picker flow (album list -> Copy/Move sheet).
Future<MoveCopyOutcome?> showMoveCopyFlow(
  BuildContext context,
  WidgetRef ref,
  List<MediaItem> items, {
  String? newAlbumRootDir,
}) async {
  if (items.isEmpty) return null;

  final allMedia = ref.read(mediaListProvider).valueOrNull ?? const [];
  final albumsByDir = <String, List<MediaItem>>{};
  for (final m in allMedia) {
    final dir = p.normalize(p.dirname(m.path));
    albumsByDir.putIfAbsent(dir, () => []).add(m);
  }

  final targets = albumsByDir.entries.map((e) {
    final first = e.value.first;
    final folderName =
        first.albumName.isNotEmpty ? first.albumName : p.basename(e.key);
    return _AlbumTarget(
      name: folderName,
      dirPath: e.key,
      count: e.value.length,
      coverPath: first.isVideo ? null : first.path,
    );
  }).toList()
    ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));

  final selection = await Navigator.of(context).push<_PendingTransfer>(
    PageRouteBuilder<_PendingTransfer>(
      pageBuilder: (_, __, ___) => _MoveCopyAlbumPage(
        targets: targets,
        newAlbumRootDir: newAlbumRootDir,
      ),
      transitionsBuilder: (_, anim, __, child) {
        final curved = CurvedAnimation(parent: anim, curve: Curves.easeOutCubic);
        return SlideTransition(
          position: Tween<Offset>(
            begin: const Offset(0, 0.06),
            end: Offset.zero,
          ).animate(curved),
          child: FadeTransition(opacity: curved, child: child),
        );
      },
      transitionDuration: const Duration(milliseconds: 220),
      reverseTransitionDuration: const Duration(milliseconds: 180),
    ),
  );

  if (selection == null || !context.mounted) return null;

  final hasPerm = await PermissionService.instance.ensureManageStorage();
  if (!hasPerm) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(context.tr.manageFilesPermissionRequired)),
      );
    }
    return null;
  }

  final result = await MediaFileOpsService.transferItems(
    items: items,
    targetDirPath: selection.targetDirPath,
    mode: selection.mode,
  );

  // Skip removeItems(): Android 11+ FUSE rename() preserves MediaStore _ID.
  await ref.read(mediaListProvider.notifier).refresh(forceNew: true);

  if (context.mounted && result.succeeded > 0) {
    final msg = selection.mode == MediaTransferMode.move
        ? context.tr.movedToAlbumCount(result.succeeded, selection.albumName)
        : context.tr.copiedToAlbumCount(result.succeeded, selection.albumName);
    showFeedbackPill(
      context,
      message: msg,
      icon: selection.mode == MediaTransferMode.move
          ? Icons.drive_file_move_outlined
          : Icons.copy_rounded,
    );
  }

  return MoveCopyOutcome(
    mode: selection.mode,
    albumName: selection.albumName,
    targetDirPath: selection.targetDirPath,
    result: result,
  );
}

class _PendingTransfer {
  const _PendingTransfer({
    required this.albumName,
    required this.targetDirPath,
    required this.mode,
  });

  final String albumName;
  final String targetDirPath;
  final MediaTransferMode mode;
}

class _MoveCopyAlbumPage extends StatelessWidget {
  const _MoveCopyAlbumPage({
    required this.targets,
    this.newAlbumRootDir,
  });

  final List<_AlbumTarget> targets;
  final String? newAlbumRootDir;

  Future<void> _handleSelectTarget(
    BuildContext context, {
    required String albumName,
    required String dirPath,
  }) async {
    final mode = await _showMethodSheet(context);
    if (mode == null || !context.mounted) return;
    Navigator.of(context).pop(
      _PendingTransfer(
        albumName: albumName,
        targetDirPath: dirPath,
        mode: mode,
      ),
    );
  }

  Future<void> _handleNewAlbum(BuildContext context) async {
    final albumName = await _showNewAlbumDialog(context);
    if (albumName == null || !context.mounted) return;
    final dirPath = MediaFileOpsService.resolveNewAlbumPath(
      albumName,
      rootDir: newAlbumRootDir ?? MediaFileOpsService.defaultAlbumsRoot,
    );
    await _handleSelectTarget(
      context,
      albumName: albumName,
      dirPath: dirPath,
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;

    return Scaffold(
      backgroundColor: isDark ? Colors.black : cs.surface,
      appBar: AppBar(
        backgroundColor: isDark ? Colors.black : cs.surface,
        elevation: 0,
        centerTitle: true,
        leading: IconButton(
          key: const ValueKey('move_copy_close_button'),
          icon: const Icon(Icons.close_rounded),
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: Text(
          context.tr.moveOrCopy,
          style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
        ),
      ),
      body: ListView.builder(
        padding: const EdgeInsets.symmetric(vertical: 8),
        itemCount: targets.length + 1,
        itemBuilder: (context, index) {
          if (index == 0) {
            return _AlbumRowTile(
              key: const ValueKey('move_copy_new_album_row'),
              title: context.tr.newAlbum,
              leading: Container(
                width: 56,
                height: 56,
                decoration: BoxDecoration(
                  color: isDark
                      ? Colors.white.withValues(alpha: 0.10)
                      : cs.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(
                  Icons.add_rounded,
                  size: 26,
                  color: cs.onSurface.withValues(alpha: 0.72),
                ),
              ),
              onTap: () => _handleNewAlbum(context),
            );
          }

          final album = targets[index - 1];
          return _AlbumRowTile(
            key: ValueKey('move_copy_album_${album.name}'),
            title: album.name,
            subtitle: context.tr.itemsCount(album.count),
            leading: ClipRRect(
              borderRadius: BorderRadius.circular(14),
              child: SizedBox(
                width: 56,
                height: 56,
                child: album.coverPath != null
                    ? Image.file(
                        File(album.coverPath!),
                        fit: BoxFit.cover,
                        cacheWidth: 160,
                        errorBuilder: (_, __, ___) => _fallbackCover(cs),
                      )
                    : _fallbackCover(cs),
              ),
            ),
            onTap: () => _handleSelectTarget(
              context,
              albumName: album.name,
              dirPath: album.dirPath,
            ),
          );
        },
      ),
    );
  }

  Widget _fallbackCover(ColorScheme cs) {
    return Container(
      color: cs.surfaceContainerHighest,
      alignment: Alignment.center,
      child: Icon(
        Icons.photo_library_outlined,
        size: 24,
        color: cs.onSurfaceVariant,
      ),
    );
  }
}

class _AlbumRowTile extends StatelessWidget {
  const _AlbumRowTile({
    super.key,
    required this.title,
    this.subtitle,
    required this.leading,
    required this.onTap,
  });

  final String title;
  final String? subtitle;
  final Widget leading;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
        child: Row(
          children: [
            leading,
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w500,
                      color: cs.onSurface,
                    ),
                  ),
                  if (subtitle != null) ...[
                    const SizedBox(height: 2),
                    Text(
                      subtitle!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12.5,
                        color: cs.onSurfaceVariant,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

Future<String?> _showNewAlbumDialog(BuildContext context) {
  return showDialog<String>(
    context: context,
    builder: (_) => _NewAlbumDialog(initialName: context.tr.newAlbum),
  );
}

class _NewAlbumDialog extends StatefulWidget {
  const _NewAlbumDialog({required this.initialName});

  final String initialName;

  @override
  State<_NewAlbumDialog> createState() => _NewAlbumDialogState();
}

class _NewAlbumDialogState extends State<_NewAlbumDialog> {
  late final TextEditingController _controller;
  String? _errorText;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialName)
      ..selection = TextSelection(
        baseOffset: 0,
        extentOffset: widget.initialName.length,
      );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final sanitized = MediaFileOpsService.sanitizeAlbumName(_controller.text);
    if (sanitized == null) {
      setState(() => _errorText = context.tr.invalidAlbumName);
      return;
    }
    Navigator.of(context).pop(sanitized);
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Dialog(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(24),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(22, 22, 22, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              context.tr.newAlbum,
              style: const TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 16),
            TextField(
              key: const ValueKey('new_album_name_input'),
              controller: _controller,
              autofocus: true,
              textInputAction: TextInputAction.done,
              onSubmitted: (_) => _submit(),
              onChanged: (_) {
                if (_errorText != null) {
                  setState(() => _errorText = null);
                }
              },
              decoration: InputDecoration(
                errorText: _errorText,
                isDense: true,
                suffixIcon: ValueListenableBuilder<TextEditingValue>(
                  valueListenable: _controller,
                  builder: (_, val, __) => val.text.isEmpty
                      ? const SizedBox.shrink()
                      : IconButton(
                          icon: const Icon(Icons.cancel_rounded, size: 18),
                          onPressed: () {
                            _controller.clear();
                            setState(() => _errorText = null);
                          },
                        ),
                ),
              ),
            ),
            const SizedBox(height: 20),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                key: const ValueKey('new_album_ok_button'),
                style: FilledButton.styleFrom(
                  backgroundColor: cs.primary,
                  foregroundColor: cs.onPrimary,
                  padding: const EdgeInsets.symmetric(vertical: 13),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(24),
                  ),
                ),
                onPressed: _submit,
                child: Text(
                  context.tr.ok,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
              ),
            ),
            const SizedBox(height: 6),
            SizedBox(
              width: double.infinity,
              child: TextButton(
                key: const ValueKey('new_album_cancel_button'),
                onPressed: () => Navigator.of(context).pop(),
                child: Text(context.tr.cancel),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

Future<MediaTransferMode?> _showMethodSheet(BuildContext context) {
  final cs = Theme.of(context).colorScheme;
  return showModalBottomSheet<MediaTransferMode>(
    context: context,
    backgroundColor: Colors.transparent,
    builder: (ctx) {
      final isDark = Theme.of(ctx).brightness == Brightness.dark;
      final sheetBg = isDark ? const Color(0xFF1C1C1E) : cs.surface;
      return SafeArea(
        child: Container(
          margin: const EdgeInsets.fromLTRB(12, 0, 12, 12),
          decoration: BoxDecoration(
            color: sheetBg,
            borderRadius: BorderRadius.circular(24),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 18, 20, 10),
                child: Text(
                  ctx.tr.selectMethodToAdd,
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w500,
                    color: cs.onSurfaceVariant,
                  ),
                ),
              ),
              _MethodOptionButton(
                key: const ValueKey('move_copy_method_copy'),
                label: ctx.tr.copy,
                color: cs.primary,
                onTap: () => Navigator.of(ctx).pop(MediaTransferMode.copy),
              ),
              _MethodOptionButton(
                key: const ValueKey('move_copy_method_move'),
                label: ctx.tr.move,
                color: cs.primary,
                onTap: () => Navigator.of(ctx).pop(MediaTransferMode.move),
              ),
              _MethodOptionButton(
                key: const ValueKey('move_copy_method_cancel'),
                label: ctx.tr.cancel,
                color: cs.onSurface,
                onTap: () => Navigator.of(ctx).pop(),
              ),
              const SizedBox(height: 8),
            ],
          ),
        ),
      );
    },
  );
}

class _MethodOptionButton extends StatelessWidget {
  const _MethodOptionButton({
    super.key,
    required this.label,
    required this.color,
    required this.onTap,
  });

  final String label;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: SizedBox(
        width: double.infinity,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 15),
          child: Text(
            label,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w500,
              color: color,
            ),
          ),
        ),
      ),
    );
  }
}
