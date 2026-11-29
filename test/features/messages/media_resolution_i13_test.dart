import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gymder/core/dependencies.dart';
import 'package:gymder/core/preferences/app_preferences.dart';
import 'package:gymder/core/theme/app_theme.dart';
import 'package:gymder/domain/auth/app_user.dart';
import 'package:gymder/domain/services/media_storage.dart';
import 'package:gymder/features/coach/widgets/coach_photo_box.dart';
import 'package:gymder/features/messages/messages.dart';
import 'package:provider/provider.dart';

import '../../support/fixtures.dart';

// PNG válido de 1x1 píxel (transparente).
final _validPngBytes = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==',
);

void main() {
  group('I13: resolución real de bytes subidos y diferenciación de errores del picker', () {
    testWidgets('MockMediaStorage conserva bytes y CoachPhotoBox y ChatPage los renderizan con Image.memory', (tester) async {
      final prefs = InMemoryAppPreferences();
      final deps = AppDependencies.forTesting(preferences: prefs);

      final uploaded = await tester.runAsync(
        () => deps.mediaStorage.uploadMedia(
          ownerId: carlosProfile,
          fileName: 'portada.png',
          mediaType: MediaType.image,
          bytes: _validPngBytes,
          folder: 'coach-gallery',
        ),
      );
      expect(uploaded, isNotNull);
      expect(deps.mediaStorage.resolveLocalBytes(uploaded!.url), isNotNull);

      // 1) Galería (CoachPhotoBox) renderiza Image con MemoryImage (no marcador)
      await tester.pumpWidget(
        Provider<AppDependencies>.value(
          value: deps,
          child: MaterialApp(
            theme: buildAppTheme(),
            home: Scaffold(
              body: SizedBox(
                width: 160,
                height: 200,
                child: CoachPhotoBox(
                  url: uploaded.url,
                  fallbackLabel: 'Portada',
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final galleryImage = tester.widget<Image>(find.byType(Image));
      expect(galleryImage.image, isA<MemoryImage>());
      expect(find.text('Portada'), findsNothing);

      // 2) ChatPage renderiza la foto enviada con MemoryImage
      await tester.pumpWidget(
        Provider<AppDependencies>.value(
          value: deps,
          child: MaterialApp(
            theme: buildAppTheme(),
            home: ChatPage(
              conversationId: convJorgeCarlos,
              role: UserRole.coach,
              preferences: prefs,
              pickImage: () async =>
                  PickedMediaFile(fileName: 'foto.png', bytes: _validPngBytes),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('Enviar imagen'));
      await tester.pumpAndSettle();

      final chatImages = tester
          .widgetList<Image>(find.byType(Image))
          .where((img) => img.image is MemoryImage)
          .toList();
      expect(chatImages, isNotEmpty);
    });

    testWidgets('un error del picker muestra aviso de error y no se confunde con cancelación', (tester) async {
      final prefs = InMemoryAppPreferences();
      final deps = AppDependencies.forTesting(preferences: prefs);

      final pickResult = await runMediaPicker(
        () async => throw StateError('permiso denegado'),
        fallback: defaultPickImageResult,
      );
      expect(pickResult.isError, isTrue);
      expect(pickResult.isCancelled, isFalse);

      final cancelResult = await runMediaPicker(
        () async => null,
        fallback: defaultPickImageResult,
      );
      expect(cancelResult.isCancelled, isTrue);
      expect(cancelResult.isError, isFalse);

      await tester.pumpWidget(
        Provider<AppDependencies>.value(
          value: deps,
          child: MaterialApp(
            theme: buildAppTheme(),
            home: ChatPage(
              conversationId: convJorgeCarlos,
              role: UserRole.coach,
              preferences: prefs,
              pickImage: () async => throw StateError('fallo de galería'),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('Enviar imagen'));
      await tester.pumpAndSettle();
      expect(find.textContaining('No pudimos abrir el selector'), findsOneWidget);
    });
  });
}
