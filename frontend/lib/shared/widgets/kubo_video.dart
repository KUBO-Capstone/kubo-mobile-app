import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

import '../../core/constants/app_colors.dart';
import '../../l10n/l10n.dart';
import 'kubo_pressable.dart';

export '../../core/utils/media_files.dart';

/// [source] is a URL or a local file path.
VideoPlayerController _controllerFor(String source, {VideoPlayerOptions? options}) {
  return source.startsWith('http://') || source.startsWith('https://')
      ? VideoPlayerController.networkUrl(Uri.parse(source), videoPlayerOptions: options)
      : VideoPlayerController.file(File(source), videoPlayerOptions: options);
}

/// "1:05", or "1:02:05" past an hour.
String _clock(Duration duration) {
  String two(int n) => n.toString().padLeft(2, '0');
  final hours = duration.inHours;
  final minutes = duration.inMinutes.remainder(60);
  final seconds = duration.inSeconds.remainder(60);
  return hours > 0 ? '$hours:${two(minutes)}:${two(seconds)}' : '$minutes:${two(seconds)}';
}

/// A video's first frame with a play button over it (and its length, on
/// tiles big enough); a tap opens [KuboVideoPlayerPage]. Until the frame has
/// loaded, or when it cannot be, the tile is a dark box with the play button.
/// [source] is a URL or a local file path.
class KuboVideoTile extends StatefulWidget {
  const KuboVideoTile({super.key, required this.source, required this.width, required this.height, this.onTap});

  final String source;
  final double width;
  final double height;

  /// Defaults to opening the player.
  final VoidCallback? onTap;

  @override
  State<KuboVideoTile> createState() => _KuboVideoTileState();
}

class _KuboVideoTileState extends State<KuboVideoTile> {
  /// Opened only to show the first frame; it never plays. Lists build tiles
  /// only near the screen, so only those load a frame.
  VideoPlayerController? _frame;
  bool _ready = false;

  @override
  void initState() {
    super.initState();
    _loadFrame();
  }

  @override
  void didUpdateWidget(KuboVideoTile oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.source != widget.source) {
      _frame?.dispose();
      _ready = false;
      _loadFrame();
    }
  }

  @override
  void dispose() {
    _frame?.dispose();
    super.dispose();
  }

  void _loadFrame() {
    // Mixes with other audio so a thumbnail never pauses music or a call.
    final controller = _controllerFor(widget.source, options: VideoPlayerOptions(mixWithOthers: true));
    _frame = controller;
    controller.initialize().then((_) async {
      if (!mounted || _frame != controller) return;
      await controller.setVolume(0);
      await controller.seekTo(Duration.zero);
      if (mounted && _frame == controller) setState(() => _ready = true);
    }).catchError((Object _) {
      // No frame (offline, unsupported file): the dark box stays.
    });
  }

  @override
  Widget build(BuildContext context) {
    final frame = _frame;
    final showFrame = _ready && frame != null && frame.value.isInitialized && !frame.value.size.isEmpty;
    final small = widget.width < 100;
    return Semantics(
      button: true,
      label: tr('Video'),
      onTapHint: tr('play'),
      excludeSemantics: true,
      child: KuboPressable(
        onTap: widget.onTap ?? () => KuboVideoPlayerPage.open(context, widget.source),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: SizedBox(
            width: widget.width,
            height: widget.height,
            child: Stack(
              fit: StackFit.expand,
              children: [
                const ColoredBox(color: Color(0xFF1E2220)),
                if (showFrame)
                  FittedBox(
                    fit: BoxFit.cover,
                    clipBehavior: Clip.hardEdge,
                    child: SizedBox(
                      width: frame.value.size.width,
                      height: frame.value.size.height,
                      child: VideoPlayer(frame),
                    ),
                  ),
                Center(
                  child: Container(
                    padding: EdgeInsets.all(small ? 4 : 8),
                    decoration: BoxDecoration(color: Colors.black.withValues(alpha: 0.45), shape: BoxShape.circle),
                    child: Icon(Icons.play_arrow_rounded, color: Colors.white, size: small ? 22 : 34),
                  ),
                ),
                if (showFrame && !small)
                  Positioned(
                    right: 6,
                    bottom: 6,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.6),
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Text(
                        _clock(frame.value.duration),
                        style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w600),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Full-screen player with the usual controls: back 10 s, play / pause,
/// forward 10 s, a scrubber between the time played and the length, and
/// mute. A tap on the video shows or hides them; while it plays they hide
/// on their own after a few seconds. Close is at the top left.
class KuboVideoPlayerPage extends StatefulWidget {
  const KuboVideoPlayerPage({super.key, required this.source});

  final String source;

  /// How far the back and forward buttons jump.
  static const Duration skip = Duration(seconds: 10);

  static Future<void> open(BuildContext context, String source) {
    return Navigator.of(context, rootNavigator: true).push(
      MaterialPageRoute<void>(fullscreenDialog: true, builder: (_) => KuboVideoPlayerPage(source: source)),
    );
  }

  @override
  State<KuboVideoPlayerPage> createState() => _KuboVideoPlayerPageState();
}

class _KuboVideoPlayerPageState extends State<KuboVideoPlayerPage> {
  late final VideoPlayerController _controller;
  bool _failed = false;
  bool _controlsVisible = true;
  Timer? _hideTimer;

  @override
  void initState() {
    super.initState();
    _controller = _controllerFor(widget.source);
    _controller.addListener(_onTick);
    _controller.initialize().then((_) {
      if (!mounted) return;
      setState(() {});
      _controller.play();
      _scheduleHide();
    }).catchError((Object _) {
      if (mounted) setState(() => _failed = true);
    });
  }

  bool _wasPlaying = false;

  void _onTick() {
    if (!mounted) return;
    // Playing again after a pause the buttons did not make (scrubbing
    // pauses the video until the finger lifts): hide the controls after the
    // usual few seconds, since a timer that ran out meanwhile did not.
    final playing = _controller.value.isPlaying;
    if (playing && !_wasPlaying && _controlsVisible) _scheduleHide();
    _wasPlaying = playing;
    setState(() {});
  }

  @override
  void dispose() {
    _hideTimer?.cancel();
    _controller.removeListener(_onTick);
    _controller.dispose();
    super.dispose();
  }

  bool get _ended {
    final value = _controller.value;
    return value.isInitialized && !value.isPlaying && value.duration > Duration.zero && value.position >= value.duration;
  }

  /// Hides the controls a moment after the last touch, but only while the
  /// video plays: paused, they stay so the user can find play again.
  void _scheduleHide() {
    _hideTimer?.cancel();
    if (!_controller.value.isPlaying) return;
    _hideTimer = Timer(const Duration(seconds: 3), () {
      if (mounted && _controller.value.isPlaying) setState(() => _controlsVisible = false);
    });
  }

  void _toggleControls() {
    setState(() => _controlsVisible = !_controlsVisible);
    if (_controlsVisible) _scheduleHide();
  }

  Future<void> _togglePlay() async {
    if (!_controller.value.isInitialized) return;
    if (_controller.value.isPlaying) {
      await _controller.pause();
    } else {
      if (_ended) await _controller.seekTo(Duration.zero);
      await _controller.play();
    }
    _scheduleHide();
  }

  Future<void> _skip(Duration by) async {
    final value = _controller.value;
    if (!value.isInitialized) return;
    var target = value.position + by;
    if (target < Duration.zero) target = Duration.zero;
    if (target > value.duration) target = value.duration;
    await _controller.seekTo(target);
    _scheduleHide();
  }

  Future<void> _toggleMute() async {
    await _controller.setVolume(_controller.value.volume > 0 ? 0 : 1);
    _scheduleHide();
  }

  @override
  Widget build(BuildContext context) {
    final value = _controller.value;
    final showControls = _controlsVisible || !value.isPlaying;
    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: Stack(
          children: [
            Positioned.fill(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: _toggleControls,
                child: Center(
                  child: _failed
                      ? Text(tr('This video could not be played.'), style: TextStyle(color: Colors.white70))
                      : !value.isInitialized
                          ? const CircularProgressIndicator(color: Colors.white)
                          : AspectRatio(aspectRatio: value.aspectRatio, child: VideoPlayer(_controller)),
                ),
              ),
            ),
            if (value.isInitialized)
              Positioned.fill(
                child: IgnorePointer(
                  ignoring: !showControls,
                  child: AnimatedOpacity(
                    opacity: showControls ? 1 : 0,
                    duration: const Duration(milliseconds: 200),
                    child: _controls(value),
                  ),
                ),
              ),
            // Close stays on screen even with the controls hidden.
            Positioned(
              top: 4,
              left: 4,
              child: IconButton(
                tooltip: tr('Close'),
                icon: const Icon(Icons.close, color: Colors.white),
                onPressed: () => Navigator.of(context).pop(),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _controls(VideoPlayerValue value) {
    final position = value.position > value.duration ? value.duration : value.position;
    const timeStyle = TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w600);
    return Stack(
      children: [
        // Taps on the dimmed area hide the controls, like on the video.
        Positioned.fill(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: _toggleControls,
            child: const ColoredBox(color: Color(0x55000000)),
          ),
        ),
        Center(
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              IconButton(
                tooltip: tr('Back 10 seconds'),
                iconSize: 40,
                icon: const Icon(Icons.replay_10_rounded, color: Colors.white),
                onPressed: () => _skip(-KuboVideoPlayerPage.skip),
              ),
              const SizedBox(width: 24),
              IconButton(
                tooltip: _ended ? tr('Replay') : value.isPlaying ? tr('Pause') : tr('Play'),
                iconSize: 64,
                icon: Icon(
                  _ended
                      ? Icons.replay_circle_filled_rounded
                      : value.isPlaying
                          ? Icons.pause_circle_filled_rounded
                          : Icons.play_circle_fill_rounded,
                  color: Colors.white,
                ),
                onPressed: _togglePlay,
              ),
              const SizedBox(width: 24),
              IconButton(
                tooltip: tr('Forward 10 seconds'),
                iconSize: 40,
                icon: const Icon(Icons.forward_10_rounded, color: Colors.white),
                onPressed: () => _skip(KuboVideoPlayerPage.skip),
              ),
            ],
          ),
        ),
        Positioned(
          left: 16,
          right: 4,
          bottom: 8,
          child: Row(
            children: [
              Text(_clock(position), style: timeStyle),
              const SizedBox(width: 10),
              Expanded(
                child: VideoProgressIndicator(
                  _controller,
                  allowScrubbing: true,
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  colors: const VideoProgressColors(playedColor: AppColors.green, bufferedColor: Colors.white38),
                ),
              ),
              const SizedBox(width: 10),
              Text(_clock(value.duration), style: timeStyle),
              IconButton(
                tooltip: value.volume > 0 ? tr('Mute') : tr('Unmute'),
                icon: Icon(
                  value.volume > 0 ? Icons.volume_up_rounded : Icons.volume_off_rounded,
                  color: Colors.white,
                ),
                onPressed: _toggleMute,
              ),
            ],
          ),
        ),
      ],
    );
  }
}
