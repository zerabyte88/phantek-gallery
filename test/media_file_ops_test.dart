import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:phantek_gallery/core/localization/app_localizations.dart';
import 'package:phantek_gallery/core/models/media_item.dart';
import 'package:phantek_gallery/core/providers/media_provider.dart';
import 'package:phantek_gallery/core/providers/trash_provider.dart';
import 'package:phantek_gallery/core/services/media_file_ops_service.dart';
import 'package:phantek_gallery/core/services/settings_service.dart';
import 'package:phantek_gallery/core/services/trash_service.dart';
import 'package:phantek_gallery/features/gallery/presentation/widgets/move_copy_album_sheet.dart';
import 'package:phantek_gallery/features/gallery/presentation/widgets/selection_action_bar.dart';

class _FakeMediaNotifier extends MediaListNotifier {
  _FakeMediaNotifier(this._items);
  final List<MediaItem> _items;
  int refreshCalls = 0;

  @override
  Future<List<MediaItem>> build() async => _items;

  @override
  Future<void> refresh({bool forceNew = false}) async {
    refreshCalls++;
  }
}

class _FakeTrashService extends TrashService {
  final List<String> restoredIds = [];

  @override
  Future<String> restore(String trashItemId) async {
    restoredIds.add(trashItemId);
    return '/tmp/restored_$trashItemId.jpg';
  }
}

void main() {
  test(
      'MediaFileOpsService sanitizes names, resolves collisions, copies and moves cleanly',
      () async {
    expect(MediaFileOpsService.sanitizeAlbumName('  Vacation 2026  '),
        'Vacation 2026');
    expect(MediaFileOpsService.sanitizeAlbumName(''), isNull);
    expect(MediaFileOpsService.sanitizeAlbumName('..'), isNull);
    expect(MediaFileOpsService.sanitizeAlbumName('bad/name'), isNull);

    final tempRoot = await Directory.systemTemp.createTemp('phantek_ops_test_');
    addTearDown(() => tempRoot.delete(recursive: true));

    final srcDir = Directory(p.join(tempRoot.path, 'Camera'))..createSync();
    final dstDir = Directory(p.join(tempRoot.path, 'Favorites'));

    final file1 = File(p.join(srcDir.path, 'page1.jpg'))
      ..writeAsBytesSync([1, 2, 3, 4]);
    final item = MediaItem(
      id: 'id_1',
      path: file1.path,
      name: 'page1.jpg',
      date: DateTime(2026, 1, 1),
      size: 4,
      isVideo: false,
      album: 'Camera',
    );

    // Copy creates target directory and keeps source intact.
    final copy1 = await MediaFileOpsService.transferItems(
      items: [item],
      targetDirPath: dstDir.path,
      mode: MediaTransferMode.copy,
      notifyMediaStore: false,
    );
    expect(copy1.succeeded, 1);
    expect(await file1.exists(), isTrue);
    expect(await File(p.join(dstDir.path, 'page1.jpg')).exists(), isTrue);

    // Second copy resolves filename collision to "page1 (1).jpg".
    final copy2 = await MediaFileOpsService.transferItems(
      items: [item],
      targetDirPath: dstDir.path,
      mode: MediaTransferMode.copy,
      notifyMediaStore: false,
    );
    expect(copy2.succeeded, 1);
    expect(await File(p.join(dstDir.path, 'page1 (1).jpg')).exists(), isTrue);

    // Move to same directory is skipped without error.
    final moveSame = await MediaFileOpsService.transferItems(
      items: [item],
      targetDirPath: srcDir.path,
      mode: MediaTransferMode.move,
      notifyMediaStore: false,
    );
    expect(moveSame.skipped, 1);
    expect(moveSame.succeeded, 0);
    expect(await file1.exists(), isTrue);

    // Move to destination removes source and creates "page1 (2).jpg".
    final moveOther = await MediaFileOpsService.transferItems(
      items: [item],
      targetDirPath: dstDir.path,
      mode: MediaTransferMode.move,
      notifyMediaStore: false,
    );
    expect(moveOther.succeeded, 1);
    expect(await file1.exists(), isFalse);
    expect(await File(p.join(dstDir.path, 'page1 (2).jpg')).exists(), isTrue);
  });

  testWidgets(
      'SelectionActionBar renders Share | Favorite | Move/Copy | Delete in exact order',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: const [AppLocalizations.delegate],
        supportedLocales: const [Locale('en')],
        home: Scaffold(
          bottomNavigationBar: SelectionActionBar(
            enabled: true,
            onShare: () {},
            onFavorite: () {},
            onMoveCopy: () {},
            onDelete: () {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final shareX =
        tester.getCenter(find.byKey(const ValueKey('selection_bar_share'))).dx;
    final favX = tester
        .getCenter(find.byKey(const ValueKey('selection_bar_favorite')))
        .dx;
    final moveCopyX = tester
        .getCenter(find.byKey(const ValueKey('selection_bar_move_copy')))
        .dx;
    final deleteX =
        tester.getCenter(find.byKey(const ValueKey('selection_bar_delete'))).dx;

    expect(shareX, lessThan(favX));
    expect(favX, lessThan(moveCopyX));
    expect(moveCopyX, lessThan(deleteX));
  });

  testWidgets(
      'Move/Copy New album flow cancels cleanly without creating empty folder',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    await SettingsService.init();

    final tempRoot = Directory.systemTemp.createTempSync('phantek_cancel_test_');
    addTearDown(() {
      if (tempRoot.existsSync()) tempRoot.deleteSync(recursive: true);
    });

    final sample = MediaItem(
      id: 'm1',
      path: p.join(tempRoot.path, 'Camera', 'doc.jpg'),
      name: 'doc.jpg',
      date: DateTime(2026, 1, 1),
      size: 10,
      isVideo: false,
      album: 'Camera',
    );
    final mediaNotifier = _FakeMediaNotifier([sample]);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          mediaListProvider.overrideWith(() => mediaNotifier),
        ],
        child: MaterialApp(
          localizationsDelegates: const [AppLocalizations.delegate],
          supportedLocales: const [Locale('en')],
          home: Scaffold(
            body: Consumer(
              builder: (context, ref, _) => ElevatedButton(
                onPressed: () => showMoveCopyFlow(
                  context,
                  ref,
                  [sample],
                  newAlbumRootDir: tempRoot.path,
                ),
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();

    expect(find.text('Move/Copy'), findsOneWidget);
    expect(find.byKey(const ValueKey('move_copy_new_album_row')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('move_copy_new_album_row')));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('new_album_name_input')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('new_album_ok_button')));
    await tester.pumpAndSettle();

    // Method sheet appears with Copy, Move, Cancel.
    expect(find.text('Select a method to add'), findsOneWidget);
    expect(find.byKey(const ValueKey('move_copy_method_copy')), findsOneWidget);
    expect(find.byKey(const ValueKey('move_copy_method_move')), findsOneWidget);

    // Cancel returns to Move/Copy list and does NOT create "New album" directory.
    await tester.tap(find.byKey(const ValueKey('move_copy_method_cancel')));
    await tester.pumpAndSettle();

    expect(find.text('Move/Copy'), findsOneWidget);
    expect(Directory(p.join(tempRoot.path, 'New album')).existsSync(), isFalse);
  });

  testWidgets('showTrashUndoSnackBar restores trashed items when Undo tapped',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    await SettingsService.init();

    final fakeTrash = _FakeTrashService();
    final fakeMedia = _FakeMediaNotifier(const []);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          trashServiceProvider.overrideWithValue(fakeTrash),
          mediaListProvider.overrideWith(() => fakeMedia),
        ],
        child: MaterialApp(
          localizationsDelegates: const [AppLocalizations.delegate],
          supportedLocales: const [Locale('en')],
          home: Scaffold(
            body: Consumer(
              builder: (context, ref, _) => ElevatedButton(
                onPressed: () {
                  ref.read(mediaListProvider.notifier).removeItems({'t1', 't2'});
                  showTrashUndoSnackBar(
                    context: context,
                    ref: ref,
                    trashedIds: const ['t1', 't2'],
                    message: 'Moved 2 items to Trash',
                  );
                },
                child: const Text('Trash'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Trash'));
    await tester.pumpAndSettle();
    expect(fakeMedia.deletedIds, containsAll(['t1', 't2']));

    expect(find.text('Undo'), findsOneWidget);
    await tester.tap(find.text('Undo'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();

    expect(fakeTrash.restoredIds, ['t1', 't2']);
    expect(fakeMedia.deletedIds, isEmpty);
    expect(fakeMedia.refreshCalls, 1);

    // Trigger again without tapping Undo -> must auto-dismiss after 5 seconds.
    await tester.tap(find.text('Trash'));
    await tester.pumpAndSettle();
    expect(find.text('Undo'), findsOneWidget);
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    expect(find.text('Undo'), findsNothing);
  });
}
