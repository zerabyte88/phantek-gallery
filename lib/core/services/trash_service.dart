import 'dart:convert';
import 'dart:io';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:photo_manager/photo_manager.dart';
import '../models/trash_item.dart';
import 'media_file_ops_service.dart';
import 'share_service.dart';
import 'thumbnail_service.dart';

const _kTrashFolder = '.trash/PhantekGallery';

class TrashService {
  TrashService();

  // ponytail: flat JSON is fine for < 10k items; migrate to SQLite if needed.
  final List<TrashItem> _items = [];
  bool _loaded = false;

  Future<List<TrashItem>> getItems({int? maxDays = 30}) async {
    await _ensureLoaded();
    if (maxDays != null) {
      await purgeExpired(maxDays: maxDays);
    }
    return List.unmodifiable(_items);
  }

  Future<void> purgeExpired({int maxDays = 30}) async {
    await _ensureLoaded();
    final now = DateTime.now();
    final expired = _items.where((item) {
      return now.difference(item.deletedDate).inDays >= maxDays;
    }).toList();

    if (expired.isEmpty) return;

    for (final item in expired) {
      try {
        final f = File(item.trashPath);
        if (await f.exists()) await f.delete();
      } catch (_) {}
      ThumbnailService.instance.invalidate(item.id);
      _items.remove(item);
    }
    await _persist();
  }

  Future<TrashItem> moveToTrash({
    required String id,
    required String sourcePath,
    required bool isVideo,
  }) async {
    final src = File(sourcePath);
    if (!await src.exists()) {
      throw FileSystemException('File not found', sourcePath);
    }

    final trashDir = await _getTrashDir();
    final name = p.basename(sourcePath);
    final trashName = '${DateTime.now().millisecondsSinceEpoch}_$name';
    final trashPath = p.join(trashDir.path, trashName);

    try {
      await src.rename(trashPath);
    } catch (_) {
      // Cross-filesystem fallback (EXDEV).
      await src.copy(trashPath);
      await src.delete();
    }

    try {
      await PhotoManager.editor.deleteWithIds([id]);
    } catch (_) {}

    final item = TrashItem(
      id: id,
      originalPath: sourcePath,
      trashPath: trashPath,
      name: name,
      deletedDate: DateTime.now(),
      isVideo: isVideo,
      size: await File(trashPath).length(),
    );

    await _ensureLoaded();
    _items.add(item);
    await _persist();
    return item;
  }

  Future<String> restore(String trashItemId) async {
    await _ensureLoaded();
    final idx = _items.indexWhere((e) => e.id == trashItemId);
    if (idx == -1) throw StateError('TrashItem $trashItemId not found');

    final item = _items[idx];
    final originalDir = p.dirname(item.originalPath);
    await Directory(originalDir).create(recursive: true);
    final restorePath = await MediaFileOpsService.resolveUniquePath(
      originalDir,
      p.basename(item.originalPath),
    );
    final trashFile = File(item.trashPath);
    try {
      await trashFile.rename(restorePath);
    } catch (_) {
      await trashFile.copy(restorePath);
      await trashFile.delete();
    }

    _items.removeAt(idx);
    await _persist();
    await ShareService.scanFiles([restorePath]);
    return restorePath;
  }

  Future<void> permanentDelete(String trashItemId) async {
    await _ensureLoaded();
    final idx = _items.indexWhere((e) => e.id == trashItemId);
    if (idx == -1) throw StateError('TrashItem $trashItemId not found');

    final item = _items[idx];
    final f = File(item.trashPath);
    if (await f.exists()) await f.delete();

    _items.removeAt(idx);
    await _persist();
  }

  Future<void> emptyTrash() async {
    await _ensureLoaded();
    for (final item in List.of(_items)) {
      final f = File(item.trashPath);
      if (await f.exists()) await f.delete();
    }
    _items.clear();
    await _persist();
  }

  Future<Directory> _getTrashDir() async {
    String? basePath;
    try {
      if (Platform.isAndroid) {
        final external = await getExternalStorageDirectory();
        basePath = external?.path;
      }
    } catch (_) {}

    if (basePath == null) {
      try {
        basePath = (await getApplicationDocumentsDirectory()).path;
      } catch (_) {
        basePath = Directory.systemTemp.path;
      }
    }

    final dir = Directory(p.join(basePath, _kTrashFolder));
    await dir.create(recursive: true);
    return dir;
  }

  Future<File> _indexFile() async {
    final dir = await _getTrashDir();
    return File(p.join(dir.path, '_index.json'));
  }

  Future<void> _ensureLoaded() async {
    if (_loaded) return;
    _loaded = true;
    final f = await _indexFile();
    if (!await f.exists()) return;
    try {
      final content = await f.readAsString();
      if (content.trim().isEmpty) return;
      final list = (jsonDecode(content) as List);
      _items.addAll(list.map((e) => _fromJson(e as Map<String, dynamic>)));
    } catch (_) {
      _items.clear();
    }
  }

  Future<void> _persist() async {
    final f = await _indexFile();
    await f.writeAsString(jsonEncode(_items.map(_toJson).toList()));
  }

  static Map<String, dynamic> _toJson(TrashItem e) => {
        'id': e.id,
        'originalPath': e.originalPath,
        'trashPath': e.trashPath,
        'name': e.name,
        'deletedDate': e.deletedDate.toIso8601String(),
        'isVideo': e.isVideo,
        'size': e.size,
      };

  static TrashItem _fromJson(Map<String, dynamic> m) => TrashItem(
        id: m['id'] as String,
        originalPath: m['originalPath'] as String,
        trashPath: m['trashPath'] as String,
        name: m['name'] as String,
        deletedDate: DateTime.parse(m['deletedDate'] as String),
        isVideo: m['isVideo'] as bool,
        size: m['size'] as int?,
      );
}
