import 'dart:io';
import 'package:path/path.dart' as p;
import '../models/media_item.dart';
import 'share_service.dart';
import 'thumbnail_service.dart';

enum MediaTransferMode { copy, move }

class MediaFileOpsResult {
  const MediaFileOpsResult({
    required this.succeeded,
    required this.skipped,
    required this.failed,
    required this.movedIds,
    required this.newPaths,
  });

  final int succeeded;
  final int skipped;
  final int failed;
  final List<String> movedIds;
  final List<String> newPaths;
}

class MediaFileOpsService {
  MediaFileOpsService._();

  static const String defaultAlbumsRoot = '/storage/emulated/0/Pictures';
  static final RegExp _illegalChars = RegExp(r'[\\/:*?"<>|\x00-\x1F]');

  static String? sanitizeAlbumName(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty || trimmed == '.' || trimmed == '..') return null;
    if (_illegalChars.hasMatch(trimmed)) return null;
    return trimmed;
  }

  static String resolveNewAlbumPath(
    String albumName, {
    String rootDir = defaultAlbumsRoot,
  }) {
    return p.join(rootDir, albumName);
  }

  static Future<String> resolveUniquePath(
    String targetDirPath,
    String fileName,
  ) async {
    var candidate = p.join(targetDirPath, fileName);
    if (!await File(candidate).exists()) return candidate;

    final base = p.basenameWithoutExtension(fileName);
    final ext = p.extension(fileName);
    var counter = 1;
    while (true) {
      candidate = p.join(targetDirPath, '$base ($counter)$ext');
      if (!await File(candidate).exists()) return candidate;
      counter++;
    }
  }

  static Future<MediaFileOpsResult> transferItems({
    required List<MediaItem> items,
    required String targetDirPath,
    required MediaTransferMode mode,
    bool notifyMediaStore = true,
  }) async {
    if (items.isEmpty) {
      return const MediaFileOpsResult(
        succeeded: 0,
        skipped: 0,
        failed: 0,
        movedIds: [],
        newPaths: [],
      );
    }

    final targetDir = Directory(targetDirPath);
    final normalizedTarget = p.normalize(targetDirPath);

    var succeeded = 0;
    var skipped = 0;
    var failed = 0;
    final movedIds = <String>[];
    final oldMovedPaths = <String>[];
    final newPaths = <String>[];

    for (final item in items) {
      try {
        final src = File(item.path);
        if (!await src.exists()) {
          failed++;
          continue;
        }
        final normalizedSrcDir = p.normalize(p.dirname(item.path));
        if (mode == MediaTransferMode.move &&
            normalizedSrcDir == normalizedTarget) {
          skipped++;
          continue;
        }
        if (!await targetDir.exists()) {
          await targetDir.create(recursive: true);
        }

        final destPath = await resolveUniquePath(
          targetDirPath,
          p.basename(item.path),
        );

        if (mode == MediaTransferMode.copy) {
          await src.copy(destPath);
        } else {
          try {
            await src.rename(destPath);
          } catch (_) {
            final srcLen = await src.length();
            await src.copy(destPath);
            final destFile = File(destPath);
            if (!await destFile.exists() ||
                (srcLen > 0 && await destFile.length() == 0)) {
              throw FileSystemException('Copy verification failed', destPath);
            }
            await src.delete();
          }
          ThumbnailService.instance.invalidate(item.id);
          movedIds.add(item.id);
          oldMovedPaths.add(item.path);
        }

        newPaths.add(destPath);
        succeeded++;
      } catch (_) {
        failed++;
      }
    }

    if (notifyMediaStore && Platform.isAndroid) {
      // Never deleteWithIds after rename(): Android 11+ FUSE keeps the same _ID
      // and would delete the moved file at destPath.
      final toScan = <String>[...oldMovedPaths, ...newPaths];
      if (toScan.isNotEmpty) {
        await ShareService.scanFiles(toScan);
      }
    }

    return MediaFileOpsResult(
      succeeded: succeeded,
      skipped: skipped,
      failed: failed,
      movedIds: movedIds,
      newPaths: newPaths,
    );
  }
}
