import 'package:flutter_test/flutter_test.dart';
import 'package:gymder/domain/services/media_storage.dart';
import 'package:gymder/infrastructure/aws/aws_api_client.dart';
import 'package:gymder/infrastructure/aws/aws_media_storage.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

class _MediaApi extends AwsApiClient {
  _MediaApi(this.handler) : super(apiUrl: 'https://api.example.test');
  final Object? Function(String path, AwsJson arguments) handler;

  @override
  Future<String?> get currentUserId async => 'persona';

  @override
  Future<Object?> call(
    String port,
    String method, [
    AwsJson arguments = const {},
  ]) async => handler('$port/$method', arguments);
}

void main() {
  test(
    'avatar usa URL prefirmada, bytes y MIME exacto y devuelve CloudFront',
    () async {
      final progress = <AwsUploadProgress>[];
      String? path;
      final media = AwsMediaStorage(
        _MediaApi((route, args) {
          expect(route, 'media/presign');
          expect(args['bucket'], 'avatars');
          expect(args['contentType'], 'image/jpeg');
          expect(args['sizeBytes'], 4);
          path = args['path'] as String;
          expect(path, matches(r'^avatars/persona/[a-f0-9]+_mi_foto.JPG$'));
          return {
            'uploadUrl': 'https://s3.example.test/upload?firma=123',
            'publicUrl': 'https://cdn.example.test/$path',
          };
        }),
        httpClient: MockClient((request) async {
          expect(request.method, 'PUT');
          expect(
            request.url.toString(),
            'https://s3.example.test/upload?firma=123',
          );
          expect(request.headers['content-type'], 'image/jpeg');
          expect(request.headers['authorization'], isNull);
          expect(request.contentLength, 4);
          expect(request.bodyBytes, [255, 216, 255, 217]);
          return http.Response('', 200);
        }),
      );
      final result = await media.uploadMedia(
        ownerId: 'persona',
        fileName: 'mi foto.JPG',
        mediaType: MediaType.image,
        bytes: [255, 216, 255, 217],
        onProgress: progress.add,
      );
      expect(result.url, 'https://cdn.example.test/$path');
      expect(result.storagePath, 'avatars/$path');
      expect(result.sizeBytes, 4);
      expect(await media.resolveDisplayUrl(result.url), result.url);
      expect(media.resolveLocalBytes(result.url), isNull);
      expect(progress.map((it) => it.stage), [
        AwsUploadStage.preparing,
        AwsUploadStage.uploading,
        AwsUploadStage.completed,
      ]);
    },
  );

  test(
    'galería resuelve el ID del coach y reintenta PUT con la misma ruta',
    () async {
      final paths = <String>[];
      final stages = <AwsUploadStage>[];
      var attempts = 0;
      final media = AwsMediaStorage(
        _MediaApi((route, args) {
          if (route == 'coach-profile/getCoachIdForProfile') {
            expect(args, {'profileId': 'persona'});
            return 'ficha';
          }
          expect(route, 'media/presign');
          expect(args['bucket'], 'coach-gallery');
          expect(args['contentType'], 'image/webp');
          paths.add(args['path'] as String);
          return {
            'uploadUrl': 'https://s3.example.test/upload?firma=${paths.length}',
            'publicUrl': 'https://cdn.example.test/${paths.last}',
          };
        }),
        httpClient: MockClient((request) async {
          attempts++;
          expect(request.url.queryParameters['firma'], '$attempts');
          return http.Response('', attempts == 1 ? 403 : 204);
        }),
      );
      final result = await media.uploadMedia(
        ownerId: 'persona',
        fileName: 'foto.webp',
        mediaType: MediaType.image,
        bytes: [1],
        folder: 'coach-gallery',
        onProgress: (progress) => stages.add(progress.stage),
      );
      expect(paths, hasLength(2));
      expect(paths.first, startsWith('gallery/ficha/'));
      expect(paths.toSet(), hasLength(1));
      expect(result.storagePath, 'coach-gallery/${paths.first}');
      expect(attempts, 2);
      expect(stages, contains(AwsUploadStage.retrying));
    },
  );

  test(
    'reconoce el MIME real de una foto cuyo selector omitió la extensión',
    () async {
      final media = AwsMediaStorage(
        _MediaApi((route, args) {
          expect(route, 'media/presign');
          expect(args['path'], endsWith('_foto.png'));
          expect(args['contentType'], 'image/png');
          return {
            'uploadUrl': 'https://s3.example.test/upload',
            'publicUrl': 'https://cdn.example.test/${args['path']}',
          };
        }),
        httpClient: MockClient((request) async {
          expect(request.headers['content-type'], 'image/png');
          return http.Response('', 200);
        }),
      );
      final result = await media.uploadMedia(
        ownerId: 'persona',
        fileName: 'foto',
        mediaType: MediaType.image,
        bytes: [0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a],
      );
      expect(result.url, endsWith('_foto.png'));
    },
  );

  test(
    'adjunto privado retorna referencia que luego se firma y se puede borrar',
    () async {
      String? path;
      final media = AwsMediaStorage(
        _MediaApi((route, args) {
          switch (route) {
            case 'media/presign':
              path = args['path'] as String;
              expect(path, startsWith('chat/persona/'));
              return {
                'uploadUrl': 'https://s3.example.test/chat',
                'publicUrl': 'storage://chat-media/$path',
              };
            case 'media/resolveDisplayUrl':
              expect(args, {'url': 'storage://chat-media/$path'});
              return 'https://cdn.example.test/chat?firma=1';
            case 'media/deleteMedia':
              expect(args, {'storagePath': 'chat-media/$path'});
              return null;
            default:
              fail('Ruta inesperada: $route');
          }
        }),
        httpClient: MockClient((_) async => http.Response('', 200)),
      );
      final upload = await media.uploadMedia(
        ownerId: 'persona',
        fileName: 'foto.png',
        mediaType: MediaType.image,
        bytes: [1],
        folder: 'chat-media',
      );
      expect(
        await media.resolveDisplayUrl(upload.url),
        'https://cdn.example.test/chat?firma=1',
      );
      await media.deleteMedia(upload.storagePath);
      await expectLater(
        media.resolveDisplayUrl(
          'storage://chat-media/incorrecto/persona/foto.jpg',
        ),
        throwsArgumentError,
      );
    },
  );

  test('rechaza MIME, tamaño e identidad antes de presign', () async {
    final media = AwsMediaStorage(
      _MediaApi((_, _) => fail('Solicitud inesperada')),
    );
    Future<MediaUploadResult> upload(
      String owner,
      String name,
      List<int> bytes,
    ) => media.uploadMedia(
      ownerId: owner,
      fileName: name,
      mediaType: MediaType.image,
      bytes: bytes,
    );
    await expectLater(upload('otra', 'foto.jpg', [1]), throwsStateError);
    await expectLater(upload('persona', 'foto.gif', [1]), throwsArgumentError);
    await expectLater(upload('persona', 'foto.jpg', []), throwsArgumentError);
    await expectLater(
      upload('persona', 'foto.jpg', List.filled(5 * 1024 * 1024 + 1, 0)),
      throwsA(
        isA<ArgumentError>().having(
          (error) => error.message,
          'mensaje',
          contains('5 MiB'),
        ),
      ),
    );
  });

  test('falla tras dos PUT y publica el error de subida', () async {
    var requests = 0;
    final stages = <AwsUploadStage>[];
    final media = AwsMediaStorage(
      _MediaApi(
        (_, _) => {
          'uploadUrl': 'https://s3.example.test/upload',
          'publicUrl': 'https://cdn.example.test/avatar',
        },
      ),
      httpClient: MockClient((_) async {
        requests++;
        throw http.ClientException('sin red');
      }),
    );
    await expectLater(
      media.uploadMedia(
        ownerId: 'persona',
        fileName: 'foto.png',
        mediaType: MediaType.image,
        bytes: [1],
        onProgress: (progress) => stages.add(progress.stage),
      ),
      throwsA(
        isA<AwsApiException>().having(
          (error) => error.message,
          'mensaje',
          contains('conexión'),
        ),
      ),
    );
    expect(requests, 2);
    expect(stages.last, AwsUploadStage.failed);
  });
}
