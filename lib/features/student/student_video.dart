import 'dart:async';

import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

import '../../core/theme/app_theme.dart';
import '../../ui/ui.dart';

class StudentVideo extends StatefulWidget {
  const StudentVideo({
    super.key,
    required this.uri,
    required this.maxSeconds,
    this.autoplay = false,
    this.active = true,
    this.cover = false,
  });

  final Uri uri;
  final int maxSeconds;
  final bool autoplay;
  final bool active;
  final bool cover;

  @override
  State<StudentVideo> createState() => _StudentVideoState();
}

class _StudentVideoState extends State<StudentVideo> {
  VideoPlayerController? _player;
  bool _failed = false;
  bool _ready = false;
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_player == null) unawaited(_prepare());
  }

  Future<void> _prepare() async {
    final player = VideoPlayerController.networkUrl(widget.uri);
    final reduce = MediaQuery.disableAnimationsOf(context);
    _player = player;
    player.addListener(_checkLength);
    try {
      await player.initialize();
      if (!mounted || player != _player) return;
      await player.setVolume(0);
      if (!mounted || player != _player) return;
      setState(() => _ready = true);
      if (widget.autoplay && widget.active && !reduce) {
        _started = true;
        await player.play();
      }
    } catch (_) {
      if (mounted && player == _player) setState(() => _failed = true);
    }
  }

  @override
  void didUpdateWidget(StudentVideo oldWidget) {
    super.didUpdateWidget(oldWidget);
    final player = _player;
    if (player == null || !_ready) return;
    if (!widget.active && oldWidget.active) unawaited(player.pause());
    if (widget.active &&
        !oldWidget.active &&
        _started &&
        player.value.position < Duration(seconds: widget.maxSeconds) &&
        player.value.position < player.value.duration) {
      unawaited(player.play());
    }
  }

  void _checkLength() {
    final player = _player;
    if (player != null &&
        player.value.isPlaying &&
        player.value.position >= Duration(seconds: widget.maxSeconds)) {
      unawaited(player.pause());
    }
  }

  Future<void> _toggle() async {
    final player = _player!;
    if (player.value.isPlaying) {
      _started = false;
      await player.pause();
    } else {
      _started = true;
      if (player.value.position >= Duration(seconds: widget.maxSeconds) ||
          player.value.position >= player.value.duration) {
        await player.seekTo(Duration.zero);
      }
      await player.play();
    }
  }

  @override
  void dispose() {
    _player?.removeListener(_checkLength);
    unawaited(_player?.dispose());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_failed) {
      return const Center(
        child: Text(
          'Video no disponible',
          style: TextStyle(color: AppColors.white),
        ),
      );
    }
    if (!_ready) return const SkeletonBox(height: double.infinity);
    final player = _player!;
    final video = VideoPlayer(player);
    return Stack(
      fit: StackFit.expand,
      children: [
        if (widget.cover)
          ClipRect(
            child: FittedBox(
              fit: BoxFit.cover,
              child: SizedBox(
                width: player.value.size.width,
                height: player.value.size.height,
                child: video,
              ),
            ),
          )
        else
          Center(
            child: AspectRatio(
              aspectRatio: player.value.aspectRatio,
              child: video,
            ),
          ),
        Align(
          alignment: const Alignment(0, -.2),
          child: ValueListenableBuilder(
            valueListenable: player,
            builder: (context, value, _) => IconButton.filled(
              tooltip: value.isPlaying
                  ? 'Pausar video'
                  : 'Reproducir video sin sonido',
              onPressed: _toggle,
              style: IconButton.styleFrom(
                backgroundColor: AppColors.navy.withValues(alpha: .72),
                foregroundColor: AppColors.white,
              ),
              icon: Icon(
                value.isPlaying ? LucideIcons.pause : LucideIcons.play,
              ),
            ),
          ),
        ),
      ],
    );
  }
}
