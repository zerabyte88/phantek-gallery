import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:phantek_gallery/core/services/settings_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannel('com.phantek.gallery/secure_storage');
  final secureStore = <String, String>{};

  setUp(() {
    SettingsService.debugForceSecureChannel = true;
    secureStore.clear();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
      final args = Map<String, dynamic>.from(call.arguments as Map);
      final key = args['key'] as String;
      switch (call.method) {
        case 'read':
          return secureStore[key];
        case 'write':
          secureStore[key] = args['value'] as String;
          return true;
        case 'delete':
          secureStore.remove(key);
          return true;
      }
      return null;
    });
  });

  tearDown(() {
    SettingsService.debugForceSecureChannel = false;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  test('migrates legacy plaintext API key to secure storage and removes it',
      () async {
    SharedPreferences.setMockInitialValues(
        {'lmStudioApiKey': 'PLACEHOLDER_LEGACY_KEY'});
    final service = await SettingsService.init();

    expect(service.settings.lmStudioApiKey, 'PLACEHOLDER_LEGACY_KEY');
    expect(secureStore['lmStudioApiKey'], 'PLACEHOLDER_LEGACY_KEY');

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('lmStudioApiKey'), isNull);

    await service.save(
      service.settings.copyWith(lmStudioApiKey: 'PLACEHOLDER_NEW_KEY'),
    );
    expect(service.settings.lmStudioApiKey, 'PLACEHOLDER_NEW_KEY');
    expect(secureStore['lmStudioApiKey'], 'PLACEHOLDER_NEW_KEY');
    expect(prefs.getString('lmStudioApiKey'), isNull);

    await service.setLmStudioApiKey('');
    expect(service.settings.lmStudioApiKey, '');
    expect(secureStore.containsKey('lmStudioApiKey'), isFalse);
  });
}
