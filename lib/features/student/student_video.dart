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
    this.createPlayer,
  });

  final Uri uri;
  final int maxSeconds;
  final bool autoplay;
  final bool active;
  final bool cover;
  final VideoPlayerController Function(Uri)? createPlayer;

  @override
  State<StudentVideo> createState() => _StudentVideoState();
}

class _StudentVideoState extends State<StudentVideo> {
  VideoPlayerController? _player;
  bool _failed = false;
  bool _ready = false;
  bool _started = false;
  bool _pausedByUser = false;
  bool _reduceMotion = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final wasReduced = _reduceMotion;
    _reduceMotion = MediaQuery.disableAnimationsOf(context);
    if (_player == null) {
      unawaited(_prepare());
    } else if (wasReduced != _reduceMotion && !_started) {
      _resumeVideo();
    }
  }

  Future<void> _prepare() async {
    final player =
        widget.createPlayer?.call(widget.uri) ??
        VideoPlayerController.networkUrl(widget.uri);
    _player = player;
    player.addListener(_checkLength);
    try {
      await player.initialize();
      if (!mounted || player != _player) return;
      await player.setVolume(0);
      if (!mounted || player != _player) return;
      setState(() => _ready = true);
      _resumeVideo();
    } catch (_) {
      if (mounted && player == _player) setState(() => _failed = true);
    }
  }

  @override
  void didUpdateWidget(StudentVideo oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.uri != oldWidget.uri) {
      _releasePlayer();
      _ready = false;
      _failed = false;
      _started = false;
      _pausedByUser = false;
      unawaited(_prepare());
      return;
    }
    final player = _player;
    if (player == null || !_ready) return;
    if (!widget.active && oldWidget.active) {
      unawaited(player.pause());
    } else if (widget.active &&
        (!oldWidget.active || widget.autoplay != oldWidget.autoplay)) {
      _resumeVideo();
    }
  }

  void _resumeVideo() {
    final player = _player;
    if (player == null ||
        !_ready ||
        !widget.active ||
        _pausedByUser ||
        (!_started && (!widget.autoplay || _reduceMotion)) ||
        player.value.position >= Duration(seconds: widget.maxSeconds) ||
        player.value.position >= player.value.duration) {
      return;
    }
    _started = true;
    unawaited(_play(player));
  }

  Future<void> _play(VideoPlayerController player) async {
    try {
      await player.play();
    } catch (_) {
      if (mounted && player == _player) setState(() => _failed = true);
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
      _pausedByUser = true;
      await player.pause();
    } else {
      _started = true;
      _pausedByUser = false;
      if (player.value.position >= Duration(seconds: widget.maxSeconds) ||
          player.value.position >= player.value.duration) {
        await player.seekTo(Duration.zero);
      }
      await _play(player);
    }
  }

  @override
  void dispose() {
    _releasePlayer();
    super.dispose();
  }

  void _releasePlayer() {
    final player = _player;
    _player = null;
    player?.removeListener(_checkLength);
    unawaited(player?.dispose());
  }

  @override
  Widget build(BuildContext context) {
    if (_failed) {
      return Center(
        child: Text(
          'Video no disponible',
          style: AppTypography.secondary.copyWith(color: AppColors.white),
        ),
      );
    }
    if (!_ready) return const SkeletonBox(height: double.infinity);
    final player = _player!;
    final video = VideoPlayer(player);
    final size = player.value.size;
    return Stack(
      fit: StackFit.expand,
      children: [
        if (widget.cover)
          ClipRect(
            child: FittedBox(
              fit: BoxFit.cover,
              child: SizedBox(
                width: size.isEmpty ? player.value.aspectRatio : size.width,
                height: size.isEmpty ? 1 : size.height,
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
