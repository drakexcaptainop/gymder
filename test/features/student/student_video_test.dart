import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gymder/features/student/student_video.dart';
import 'package:video_player/video_player.dart';

void main() {
  testWidgets(
    'el video se activa tras cargar en segundo plano y respeta el cambio de URI',
    (tester) async {
      final players = <_Player>[];
      final first = Uri.parse('https://example.org/first.mp4');
      final second = Uri.parse('https://example.org/second.mp4');

      Future<void> render(
        Uri uri, {
        required bool active,
        bool reduce = false,
      }) => tester.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: MediaQueryData(disableAnimations: reduce),
            child: StudentVideo(
              uri: uri,
              active: active,
              autoplay: true,
              maxSeconds: 15,
              cover: true,
              createPlayer: (uri) {
                final player = _Player(uri);
                players.add(player);
                return player;
              },
            ),
          ),
        ),
      );

      await render(first, active: false);
      await tester.pump();
      expect(players.single.plays, 0);
      await render(first, active: true);
      await tester.pump();
      expect(players.single.plays, 1);
      expect(tester.getSize(find.byType(VideoPlayer)).isEmpty, isFalse);
      await render(second, active: true, reduce: true);
      await tester.pump();
      expect(players.map((player) => player.dataSource), [
        first.toString(),
        second.toString(),
      ]);
      expect(players.first.released, isTrue);
      expect(players.last.plays, 0);
      await render(second, active: true);
      await tester.pump();
      expect(players.last.plays, 1);
    },
  );
}

class _Player extends VideoPlayerController {
  _Player(super.url) : super.networkUrl();

  int plays = 0;
  bool released = false;

  @override
  Future<void> initialize() async {
    value = const VideoPlayerValue(
      duration: Duration(seconds: 20),
      isInitialized: true,
    );
  }

  @override
  Future<void> setVolume(double volume) async {}

  @override
  Future<void> play() async {
    plays++;
    value = value.copyWith(isPlaying: true);
  }

  @override
  Future<void> dispose() async {
    released = true;
    await super.dispose();
  }
}
