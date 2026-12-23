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
}
