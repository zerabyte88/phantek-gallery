import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:phantek_gallery/app/theme.dart';
import 'package:phantek_gallery/core/providers/settings_provider.dart';
import 'package:phantek_gallery/core/services/settings_service.dart';
import 'package:phantek_gallery/features/settings/presentation/settings_screen.dart';

void main() {
  test('AppTheme.applyCustomizations applies custom accent and high contrast',
      () {
    const emerald = 0xFF10B981;
    final customizedDark = AppTheme.applyCustomizations(
      AppTheme.amoledPure,
      customAccentColor: emerald,
      highContrast: true,
    );
    expect(customizedDark.scaffoldBackgroundColor, Colors.black);
    expect(customizedDark.colorScheme.onSurface, Colors.white);
    expect(customizedDark.colorScheme.primary,
        isNot(AppTheme.amoledPure.colorScheme.primary));

    final customizedLight = AppTheme.applyCustomizations(
      AppTheme.cleanLight,
      customAccentColor: emerald,
      highContrast: true,
    );
    expect(customizedLight.scaffoldBackgroundColor, Colors.white);
    expect(customizedLight.colorScheme.onSurface, Colors.black);
  });

  testWidgets(
      'SettingsScreen toggles High Contrast and customizes/resets theme color',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    await SettingsService.init();

    final container = ProviderContainer();
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(home: SettingsScreen()),
      ),
    );
    await tester.pumpAndSettle();

    expect(container.read(settingsNotifierProvider).highContrast, isFalse);
    expect(container.read(settingsNotifierProvider).customAccentColor, isNull);

    // Toggle High Contrast ON.
    await tester.ensureVisible(find.text('High Contrast'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('High Contrast'));
    await tester.pumpAndSettle();
    expect(container.read(settingsNotifierProvider).highContrast, isTrue);
    expect(SettingsService.instance.settings.highContrast, isTrue);

    // Open Customize Theme Color dialog and save.
    await tester.ensureVisible(find.text('Customize Theme Color'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Customize Theme Color'));
    await tester.pumpAndSettle();

    expect(find.byType(Dialog), findsOneWidget);
    expect(find.byType(Slider), findsOneWidget);

    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(
        container.read(settingsNotifierProvider).customAccentColor, isNotNull);
    expect(SettingsService.instance.settings.customAccentColor, isNotNull);

    // Reset back to default.
    await tester.tap(find.text('Customize Theme Color'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Reset to Default'));
    await tester.pumpAndSettle();

    expect(container.read(settingsNotifierProvider).customAccentColor, isNull);
    expect(SettingsService.instance.settings.customAccentColor, isNull);
  });
}
