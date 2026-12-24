import 'package:flutter/services.dart';
import '../models/settings_model.dart';

/// Switches the Android launcher activity-alias and Recent Apps task label.
class AppIdentityService {
  AppIdentityService._();

  static const _channel = MethodChannel('com.phantek.gallery/app_identity');

  static Future<bool> setAppName(AppLauncherName preset) async {
    try {
      final ok = await _channel.invokeMethod<bool>(
        'setAppName',
        {'preset': preset.name},
      );
      return ok ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<void> syncTaskLabel(AppLauncherName preset) async {
    try {
      await _channel.invokeMethod<void>(
        'setTaskLabel',
        {'label': preset.label},
      );
    } catch (_) {}
  }
}
