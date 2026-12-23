import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:phantek_gallery/core/models/settings_model.dart';
import 'package:phantek_gallery/core/providers/media_provider.dart';
import 'package:phantek_gallery/core/providers/settings_provider.dart';
import 'package:phantek_gallery/core/services/settings_service.dart';
import 'package:phantek_gallery/core/widgets/animated_flame_title.dart';
import 'package:phantek_gallery/features/gallery/presentation/gallery_screen.dart';
import 'package:phantek_gallery/core/models/media_item.dart';

class _EmptyMediaNotifier extends MediaListNotifier {
  @override
  Future<List<MediaItem>> build() async => const [];
}

void main() {
  testWidgets('GalleryScreen hides AnimatedFlameTitle when toggle is OFF',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    await SettingsService.init();

    final container = ProviderContainer(
      overrides: [
        mediaListProvider.overrideWith(_EmptyMediaNotifier.new),
      ],
    );
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(home: GalleryScreen()),
      ),
    );
    await tester.pump();

    expect(const SettingsModel().animateHeaderTitle, isTrue);
    expect(find.byType(AnimatedFlameTitle), findsOneWidget);

    await container
        .read(settingsNotifierProvider.notifier)
        .update((s) => s.copyWith(animateHeaderTitle: false));
    await tester.pump();

    expect(find.byType(AnimatedFlameTitle), findsNothing);
    expect(SettingsService.instance.settings.animateHeaderTitle, isFalse);
  });
}
