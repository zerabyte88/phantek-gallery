import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:phantek_gallery/core/providers/settings_provider.dart';
import 'package:phantek_gallery/core/services/settings_service.dart';
import 'package:phantek_gallery/features/gallery/presentation/gallery_screen.dart';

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
      'PinchZoomGridListener works on empty space below a sparse 1-item GridView and fades on step',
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
    final fading = tester.widget<Opacity>(
      find.descendant(
        of: find.byType(PinchZoomGridListener),
        matching: find.byType(Opacity),
      ),
    );
    expect(fading.opacity, lessThan(1.0));

    await p1.up();
    await p2.up();
    await tester.pumpAndSettle();

    final settledOpacity = tester.widget<Opacity>(
      find.descendant(
        of: find.byType(PinchZoomGridListener),
        matching: find.byType(Opacity),
      ),
    );
    expect(settledOpacity.opacity, closeTo(1.0, 0.001));
  });
}
