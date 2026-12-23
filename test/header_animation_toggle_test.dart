import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:phantek_gallery/core/models/settings_model.dart';
import 'package:phantek_gallery/core/providers/settings_provider.dart';
import 'package:phantek_gallery/core/services/settings_service.dart';
import 'package:phantek_gallery/core/widgets/animated_flame_title.dart';

void main() {
  testWidgets('AnimatedFlameTitle toggles flame border painter with setting',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    await SettingsService.init();

    final container = ProviderContainer();
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(
          home: Scaffold(body: Center(child: AnimatedFlameTitle())),
        ),
      ),
    );

    expect(const SettingsModel().animateHeaderTitle, isTrue);
    expect(
      find.descendant(
        of: find.byType(AnimatedFlameTitle),
        matching: find.byType(CustomPaint),
      ),
      findsOneWidget,
    );

    await container
        .read(settingsNotifierProvider.notifier)
        .update((s) => s.copyWith(animateHeaderTitle: false));
    await tester.pump();

    expect(
      find.descendant(
        of: find.byType(AnimatedFlameTitle),
        matching: find.byType(CustomPaint),
      ),
      findsNothing,
    );
    expect(SettingsService.instance.settings.animateHeaderTitle, isFalse);
  });
}
