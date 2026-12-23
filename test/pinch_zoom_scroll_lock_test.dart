import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:phantek_gallery/core/models/media_item.dart';
import 'package:phantek_gallery/core/providers/media_provider.dart';
import 'package:phantek_gallery/core/providers/settings_provider.dart';
import 'package:phantek_gallery/core/services/settings_service.dart';
import 'package:phantek_gallery/features/gallery/presentation/album_detail_screen.dart';
import 'package:phantek_gallery/features/gallery/presentation/gallery_screen.dart';

class _SingleItemMediaNotifier extends MediaListNotifier {
  @override
  Future<List<MediaItem>> build() async => [
        MediaItem(
          id: 'p1',
          path: '/storage/emulated/0/DCIM/Camera/img1.jpg',
          name: 'img1.jpg',
          date: DateTime(2026, 1, 1),
          size: 1024,
          isVideo: false,
        ),
      ];
}

void main() {
  testWidgets(
      'PinchZoomGridListener locks vertical scroll during 2-finger pinch',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    await SettingsService.init();

    final container = ProviderContainer();
    addTearDown(container.dispose);

    final scrollController = ScrollController(initialScrollOffset: 200);
    addTearDown(scrollController.dispose);

    bool isPinching = false;

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          home: Scaffold(
            body: StatefulBuilder(
              builder: (context, setState) {
                return PinchZoomGridListener(
                  scrollController: scrollController,
                  onPinchChanged: (v) => setState(() => isPinching = v),
                  child: GridView.builder(
                    controller: scrollController,
                    physics: isPinching
                        ? const NeverScrollableScrollPhysics()
                        : null,
                    gridDelegate:
                        const SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: 3,
                    ),
                    itemCount: 90,
                    itemBuilder: (_, i) => Text('Item $i'),
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );

    expect(scrollController.offset, 200.0);
    expect(container.read(settingsNotifierProvider).gridColumns, 3);

    final p1 = await tester.startGesture(const Offset(100, 260), pointer: 1);
    final p2 = await tester.startGesture(const Offset(300, 340), pointer: 2);
    await tester.pump();

    await p1.moveBy(const Offset(60, -100));
    await p2.moveBy(const Offset(-60, -100));
    await tester.pump();

    expect(container.read(settingsNotifierProvider).gridColumns, 4);
    expect(scrollController.offset, 200.0);

    await p1.up();
    await tester.pump();
    await p2.moveBy(const Offset(0, -80));
    await tester.pump();
    expect(scrollController.offset, 200.0);

    await p2.up();
    await tester.pumpAndSettle();

    await tester.drag(find.byType(GridView), const Offset(0, -120));
    await tester.pumpAndSettle();
    expect(scrollController.offset, greaterThan(200.0));
  });

  testWidgets('PinchZoomGridListener updates albumGridColumns when isAlbumGrid',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    await SettingsService.init();

    final container = ProviderContainer();
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(
          home: Scaffold(
            body: PinchZoomGridListener(
              isAlbumGrid: true,
              child: ColoredBox(
                  color: Colors.transparent, child: SizedBox.expand()),
            ),
          ),
        ),
      ),
    );

    expect(container.read(settingsNotifierProvider).albumGridColumns, 3);

    final p1 = await tester.startGesture(const Offset(100, 260), pointer: 1);
    final p2 = await tester.startGesture(const Offset(300, 340), pointer: 2);
    await tester.pump();
    await p1.moveBy(const Offset(60, -100));
    await p2.moveBy(const Offset(-60, -100));
    await tester.pump();
    await p1.up();
    await p2.up();
    await tester.pumpAndSettle();

    expect(container.read(settingsNotifierProvider).albumGridColumns, 4);
    expect(container.read(settingsNotifierProvider).gridColumns, 3);
  });

  testWidgets(
      'PinchZoomGridListener gives subtle bounded nudge at min column limit',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    await SettingsService.init();

    final container = ProviderContainer();
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(
          home: Scaffold(
            body: PinchZoomGridListener(
              child: ColoredBox(
                color: Colors.transparent,
                child: SizedBox.expand(),
              ),
            ),
          ),
        ),
      ),
    );

    // Already at minimum (3 columns); pinching outward should stay at 3 with a tiny scale nudge.
    final p1 = await tester.startGesture(const Offset(180, 300), pointer: 1);
    final p2 = await tester.startGesture(const Offset(220, 300), pointer: 2);
    await tester.pump();
    await p1.moveBy(const Offset(-120, 0));
    await p2.moveBy(const Offset(120, 0));
    await tester.pump();

    expect(container.read(settingsNotifierProvider).gridColumns, 3);
    final transform = tester.widget<Transform>(
      find.descendant(
        of: find.byType(PinchZoomGridListener),
        matching: find.byType(Transform),
      ),
    );
    final scale = transform.transform.getMaxScaleOnAxis();
    expect(scale, greaterThan(1.0));
    expect(scale, lessThanOrEqualTo(1.02));

    await p1.up();
    await p2.up();
    await tester.pumpAndSettle();

    final settled = tester.widget<Transform>(
      find.descendant(
        of: find.byType(PinchZoomGridListener),
        matching: find.byType(Transform),
      ),
    );
    expect(settled.transform.getMaxScaleOnAxis(), closeTo(1.0, 0.001));
  });

  testWidgets(
      'PinchZoomGridListener works on empty space below a sparse 1-item GridView without dimming whole screen',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    await SettingsService.init();

    final container = ProviderContainer();
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          home: Scaffold(
            body: PinchZoomGridListener(
              child: GridView.builder(
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 3,
                ),
                itemCount: 1,
                itemBuilder: (_, i) => Text('Only Item $i'),
              ),
            ),
          ),
        ),
      ),
    );

    // Pinch on empty area well below the single top-row item (y=450).
    final p1 = await tester.startGesture(const Offset(100, 450), pointer: 1);
    final p2 = await tester.startGesture(const Offset(300, 450), pointer: 2);
    await tester.pump();
    await p1.moveBy(const Offset(40, 0));
    await p2.moveBy(const Offset(-40, 0));
    await tester.pump();

    expect(container.read(settingsNotifierProvider).gridColumns, 4);
    // Whole-screen listener no longer wraps the entire grid in Opacity.
    expect(
      find.descendant(
        of: find.byType(PinchZoomGridListener),
        matching: find.byType(Opacity),
      ),
      findsNothing,
    );

    await p1.up();
    await p2.up();
    await tester.pumpAndSettle();
  });

  testWidgets(
      'Pinch on empty space works inside real GalleryScreen and AlbumDetailScreen',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    await SettingsService.init();

    Future<void> verifyEmptySpacePinch(Widget screen) async {
      final container = ProviderContainer(
        overrides: [
          mediaListProvider.overrideWith(_SingleItemMediaNotifier.new),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(home: screen),
        ),
      );
      await tester.pump(const Duration(milliseconds: 200));
      expect(container.read(settingsNotifierProvider).gridColumns, 3);

      final p1 = await tester.startGesture(const Offset(100, 500), pointer: 1);
      final p2 = await tester.startGesture(const Offset(300, 500), pointer: 2);
      await tester.pump();
      await p1.moveBy(const Offset(45, 0));
      await p2.moveBy(const Offset(-45, 0));
      await tester.pump();
      await p1.up();
      await p2.up();
      await tester.pump(const Duration(milliseconds: 400));

      expect(container.read(settingsNotifierProvider).gridColumns, 4);

      await container
          .read(settingsNotifierProvider.notifier)
          .update((s) => s.copyWith(gridColumns: 3));
    }

    await verifyEmptySpacePinch(const GalleryScreen());
    await verifyEmptySpacePinch(const AlbumDetailScreen(albumName: 'Camera'));
  });

  testWidgets(
      '2-layer crossfade mounts preview only during pinch and snaps on release',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    await SettingsService.init();

    final container = ProviderContainer();
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          home: Scaffold(
            body: PinchZoomGridListener(
              previewBuilder: (_, targetCols, __) => SizedBox.expand(
                key: ValueKey('preview_$targetCols'),
              ),
              child: const ColoredBox(
                color: Colors.transparent,
                child: SizedBox.expand(),
              ),
            ),
          ),
        ),
      ),
    );

    expect(container.read(settingsNotifierProvider).gridColumns, 3);
    // Preview layer is not mounted when idle.
    expect(find.byKey(const ValueKey('preview_4')), findsNothing);

    // Partial pinch (< 40% progress: 300px -> 276px, ratio 0.92, p ~ 0.28).
    final p1 = await tester.startGesture(const Offset(50, 300), pointer: 1);
    final p2 = await tester.startGesture(const Offset(350, 300), pointer: 2);
    await tester.pump();
    await p1.moveBy(const Offset(12, 0));
    await p2.moveBy(const Offset(-12, 0));
    await tester.pump();

    expect(find.byKey(const ValueKey('preview_4')), findsOneWidget);
    expect(container.read(settingsNotifierProvider).gridColumns, 3);

    // Releasing below snap threshold returns to 3 and unmounts preview.
    await p1.up();
    await p2.up();
    await tester.pumpAndSettle();
    expect(container.read(settingsNotifierProvider).gridColumns, 3);
    expect(find.byKey(const ValueKey('preview_4')), findsNothing);

    // Partial pinch (>= 40% progress: 300px -> 250px, ratio 0.833, p ~ 0.59).
    final p3 = await tester.startGesture(const Offset(50, 300), pointer: 3);
    final p4 = await tester.startGesture(const Offset(350, 300), pointer: 4);
    await tester.pump();
    await p3.moveBy(const Offset(25, 0));
    await p4.moveBy(const Offset(-25, 0));
    await tester.pump();

    expect(find.byKey(const ValueKey('preview_4')), findsOneWidget);
    expect(container.read(settingsNotifierProvider).gridColumns, 3);

    // Releasing past snap threshold finishes transition to 4 and unmounts preview.
    await p3.up();
    await p4.up();
    await tester.pumpAndSettle();
    expect(container.read(settingsNotifierProvider).gridColumns, 4);
    expect(find.byKey(const ValueKey('preview_4')), findsNothing);

    // Pinching back out (4 -> 3) past snap threshold commits cleanly on release.
    final p5 = await tester.startGesture(const Offset(120, 300), pointer: 5);
    final p6 = await tester.startGesture(const Offset(280, 300), pointer: 6);
    await tester.pump();
    await p5.moveBy(const Offset(-16, 0));
    await p6.moveBy(const Offset(16, 0)); // 160px -> 192px, ratio 1.20, p ~ 0.625
    await tester.pump();
    expect(find.byKey(const ValueKey('preview_3')), findsOneWidget);
    await p5.up();
    await p6.up();
    await tester.pumpAndSettle();
    expect(container.read(settingsNotifierProvider).gridColumns, 3);
    expect(find.byKey(const ValueKey('preview_3')), findsNothing);
  });

  testWidgets(
      'Holding 2 fingers continues stepping across grid levels without lifting',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    await SettingsService.init();

    final container = ProviderContainer();
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(
          home: Scaffold(
            body: PinchZoomGridListener(
              child: ColoredBox(
                color: Colors.transparent,
                child: SizedBox.expand(),
              ),
            ),
          ),
        ),
      ),
    );

    expect(container.read(settingsNotifierProvider).gridColumns, 3);

    // Hold 2 fingers and pinch continuously: 3 -> 4 -> 6 -> 4 without lifting.
    final p1 = await tester.startGesture(const Offset(40, 300), pointer: 1);
    final p2 = await tester.startGesture(const Offset(360, 300), pointer: 2);
    await tester.pump();

    // Step 1: 320px -> 220px (3 -> 4)
    await p1.moveBy(const Offset(50, 0));
    await p2.moveBy(const Offset(-50, 0));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 240));
    expect(container.read(settingsNotifierProvider).gridColumns, 4);

    // Step 2 while still holding: 220px -> 140px (4 -> 6)
    await p1.moveBy(const Offset(40, 0));
    await p2.moveBy(const Offset(-40, 0));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 240));
    expect(container.read(settingsNotifierProvider).gridColumns, 6);

    // Reverse direction while still holding: 140px -> 220px (6 -> 4)
    await p1.moveBy(const Offset(-40, 0));
    await p2.moveBy(const Offset(40, 0));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    expect(container.read(settingsNotifierProvider).gridColumns, 4);

    await p1.up();
    await p2.up();
    await tester.pumpAndSettle();
    expect(container.read(settingsNotifierProvider).gridColumns, 4);
  });
}
