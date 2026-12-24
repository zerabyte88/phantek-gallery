import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:phantek_gallery/core/localization/app_localizations.dart';
import 'package:phantek_gallery/core/models/settings_model.dart';
import 'package:phantek_gallery/core/providers/settings_provider.dart';
import 'package:phantek_gallery/core/services/settings_service.dart';
import 'package:phantek_gallery/features/settings/presentation/settings_screen.dart';

void main() {
  const channel = MethodChannel('com.phantek.gallery/app_identity');

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  test('AppLauncherName persists in SettingsService and maps labels cleanly',
      () async {
    SharedPreferences.setMockInitialValues({});
    await SettingsService.init();

    expect(
      SettingsService.instance.settings.appLauncherName,
      AppLauncherName.phantekGallery,
    );
    expect(AppLauncherName.phantekGallery.label, 'Phantek Gallery');
    expect(AppLauncherName.gallery.label, 'Gallery');
    expect(AppLauncherName.albums.label, 'Albums');

    await SettingsService.instance.save(
      const SettingsModel(appLauncherName: AppLauncherName.albums),
    );
    expect(
      SettingsService.instance.settings.appLauncherName,
      AppLauncherName.albums,
    );
  });

  testWidgets(
      'Settings App Name picker confirms, persists, and invokes native alias channel',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    await SettingsService.init();

    final calls = <MethodCall>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      return true;
    });

    final container = ProviderContainer();
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(
          localizationsDelegates: [AppLocalizations.delegate],
          supportedLocales: [Locale('en')],
          home: SettingsScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final tileFinder = find.byKey(const ValueKey('app_launcher_name_tile'));
    await tester.scrollUntilVisible(
      tileFinder,
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();

    await tester.tap(tileFinder);
    await tester.pumpAndSettle();

    expect(find.text('App name settings'), findsOneWidget);
    // Checkmark is on the right of the selected label.
    final defaultTextX = tester.getCenter(find.text('Phantek Gallery').last).dx;
    final checkX = tester
        .getCenter(find.byKey(const ValueKey('app_name_check_phantekGallery')))
        .dx;
    expect(checkX, greaterThan(defaultTextX));

    await tester.tap(find.byKey(const ValueKey('app_name_option_gallery')));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('app_name_check_gallery')),
      findsOneWidget,
    );
    await tester.tap(find.byKey(const ValueKey('app_name_ok_button')));
    await tester.pumpAndSettle();

    // Confirm dialog appears; tap Save to apply.
    expect(find.text('Change App Name?'), findsOneWidget);
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(
      container.read(settingsNotifierProvider).appLauncherName,
      AppLauncherName.gallery,
    );
    expect(calls, hasLength(1));
    expect(calls.first.method, 'setAppName');
    expect(calls.first.arguments, {'preset': 'gallery'});

    // Switch to Albums via OK, then Reset back to Phantek Gallery.
    await tester.tap(tileFinder);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('app_name_option_albums')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('app_name_ok_button')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(
      container.read(settingsNotifierProvider).appLauncherName,
      AppLauncherName.albums,
    );
    expect(calls, hasLength(2));
    expect(calls.last.arguments, {'preset': 'albums'});

    // Reset button restores Phantek Gallery.
    await tester.tap(tileFinder);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('app_name_reset_button')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(
      container.read(settingsNotifierProvider).appLauncherName,
      AppLauncherName.phantekGallery,
    );
    expect(calls, hasLength(3));
    expect(calls.last.arguments, {'preset': 'phantekGallery'});
  });
}
