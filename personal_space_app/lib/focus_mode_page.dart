import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'app_widgets.dart';
import 'backend_client.dart';

class FocusModePage extends StatefulWidget {
  const FocusModePage({
    required this.client,
    required this.subject,
    required this.countdown,
    required this.minutes,
    this.goalId,
    this.roadmapItemId,
    this.taskId,
    super.key,
  });

  final BackendClient client;
  final String subject;
  final bool countdown;
  final int minutes;
  final String? goalId;
  final String? roadmapItemId;
  final String? taskId;

  @override
  State<FocusModePage> createState() => _FocusModePageState();
}

class _FocusModePageState extends State<FocusModePage>
    with TickerProviderStateMixin {
  Timer? _ticker;
  late final AnimationController _effectsController;
  late final AnimationController _sandController;
  DateTime? _startedAt;
  Duration _elapsedBeforePause = Duration.zero;
  DateTime? _resumedAt;
  bool _saving = false;
  bool _completionNotified = false;

  bool get _running => _resumedAt != null;

  Duration get _elapsed =>
      _elapsedBeforePause +
      (_resumedAt == null
          ? Duration.zero
          : DateTime.now().difference(_resumedAt!));

  Duration get _remaining => Duration(minutes: widget.minutes) - _elapsed;

  @override
  void initState() {
    super.initState();
    _effectsController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1500),
    )..repeat(reverse: true);
    _sandController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2400),
    )..repeat();
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      if (widget.countdown &&
          _running &&
          _remaining <= Duration.zero &&
          !_completionNotified) {
        _completionNotified = true;
        _pause();
        SystemSound.play(SystemSoundType.alert);
        _showCompletionPrompt();
      } else {
        setState(() {});
      }
    });
    _start();
  }

  Future<void> _showCompletionPrompt() async {
    final save = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Focus session complete'),
        content: Text(
          'You finished your ${widget.minutes}-minute session for ${widget.subject}.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Keep reviewing'),
          ),
          FilledButton.icon(
            onPressed: () => Navigator.pop(dialogContext, true),
            icon: const Icon(Icons.save_outlined),
            label: const Text('Save session'),
          ),
        ],
      ),
    );
    if (save == true) await _saveAndClose();
  }

  @override
  void dispose() {
    _ticker?.cancel();
    _effectsController.dispose();
    _sandController.dispose();
    super.dispose();
  }

  void _start() {
    if (widget.countdown && _remaining <= Duration.zero) return;
    if (!_effectsController.isAnimating) {
      _effectsController.repeat(reverse: true);
    }
    if (!_sandController.isAnimating) _sandController.repeat();
    final now = DateTime.now();
    _startedAt ??= now;
    _resumedAt = now;
    setState(() {});
  }

  void _pause() {
    if (!_running) return;
    _effectsController.stop();
    _sandController.stop();
    _elapsedBeforePause += DateTime.now().difference(_resumedAt!);
    _resumedAt = null;
    setState(() {});
  }

  Future<void> _saveAndClose() async {
    if (_saving || _elapsed <= Duration.zero) return;
    final startedAt = _startedAt;
    if (startedAt == null) return;
    _pause();
    setState(() => _saving = true);
    try {
      final duration = _elapsed.inSeconds;
      await widget.client.createFocusSession(
        subject: widget.subject,
        startedAt: startedAt,
        endedAt: DateTime.now(),
        durationMinutes: (duration / 60).ceil(),
        goalId: widget.goalId,
        roadmapItemId: widget.roadmapItemId,
        taskId: widget.taskId,
      );
      if (mounted) Navigator.pop(context, true);
    } on Exception catch (error) {
      if (mounted) showAppMessage(context, error.toString(), isError: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  String _clock(Duration duration) {
    final seconds = duration.inSeconds < 0 ? 0 : duration.inSeconds;
    final hours = seconds ~/ 3600;
    final minutes = (seconds % 3600) ~/ 60;
    final remainder = seconds % 60;
    if (hours > 0) {
      return '${hours.toString().padLeft(2, '0')}:'
          '${minutes.toString().padLeft(2, '0')}:'
          '${remainder.toString().padLeft(2, '0')}';
    }
    return '${minutes.toString().padLeft(2, '0')}:'
        '${remainder.toString().padLeft(2, '0')}';
  }

  String _currentTime() {
    final now = DateTime.now();
    final hour = now.hour % 12 == 0 ? 12 : now.hour % 12;
    final period = now.hour < 12 ? 'AM' : 'PM';
    return '$hour:${now.minute.toString().padLeft(2, '0')} $period';
  }

  @override
  Widget build(BuildContext context) {
    final display = widget.countdown ? _remaining : _elapsed;
    final progress = widget.countdown
        ? (_elapsed.inSeconds / (widget.minutes * 60)).clamp(0.0, 1.0)
        : (_elapsed.inSeconds % 1500) / 1500;
    final screenWidth = MediaQuery.sizeOf(context).width;
    final panelWidth = (screenWidth - 64).clamp(900.0, 1400.0);
    final timerSize = (screenWidth * 0.32).clamp(360.0, 500.0);
    final hourglassSize = (timerSize * 0.27).clamp(100.0, 138.0);
    final timerLabel = _clock(display);
    final currentTimeLabel = _currentTime();
    return Scaffold(
      appBar: AppBar(
        title: const Text('Focus mode'),
        leading: IconButton(
          tooltip: 'Exit focus mode',
          onPressed: () => Navigator.pop(context, false),
          icon: const Icon(Icons.close_rounded),
        ),
      ),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: SizedBox(
            width: panelWidth,
            child: Panel(
              padding: 32,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.center_focus_strong_rounded,
                    color: appPurple,
                    size: 42,
                  ),
                  const SizedBox(height: 22),
                  Text(
                    widget.subject,
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.headlineMedium,
                  ),
                  const SizedBox(height: 36),
                  LayoutBuilder(
                    builder: (context, constraints) {
                      final timer = SizedBox(
                        width: timerSize,
                        height: timerSize,
                        child: Stack(
                          alignment: Alignment.center,
                          children: [
                            TweenAnimationBuilder<double>(
                              tween: Tween<double>(begin: 0, end: progress),
                              duration: const Duration(milliseconds: 850),
                              curve: Curves.easeInOutCubic,
                              builder: (context, animatedProgress, _) =>
                                  SizedBox.expand(
                                    child: CircularProgressIndicator(
                                      value: animatedProgress,
                                      strokeWidth: 16,
                                      backgroundColor: appBorder,
                                      color: appGreen,
                                      strokeCap: StrokeCap.round,
                                    ),
                                  ),
                            ),
                            Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                SizedBox(
                                  height: 100,
                                  child: AnimatedSwitcher(
                                    duration: const Duration(milliseconds: 300),
                                    switchInCurve: Curves.easeOutCubic,
                                    switchOutCurve: Curves.easeInCubic,
                                    transitionBuilder: (child, animation) =>
                                        FadeTransition(
                                          opacity: animation,
                                          child: child,
                                        ),
                                    child: Center(
                                      key: ValueKey(timerLabel),
                                      child: AnimatedBuilder(
                                        animation: _effectsController,
                                        builder: (context, _) {
                                          final pulse = _running
                                              ? _effectsController.value
                                              : 0.0;
                                          return Text(
                                            timerLabel,
                                            style: Theme.of(context)
                                                .textTheme
                                                .displayLarge
                                                ?.copyWith(
                                                  color: appGreen,
                                                  fontSize: timerSize * 0.16,
                                                  fontWeight: FontWeight.w600,
                                                  letterSpacing: -2,
                                                  shadows: [
                                                    Shadow(
                                                      color: appGreen
                                                          .withValues(
                                                            alpha:
                                                                0.2 +
                                                                pulse * 0.65,
                                                          ),
                                                      blurRadius:
                                                          7 + pulse * 22,
                                                    ),
                                                  ],
                                                ),
                                          );
                                        },
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 8),
                                Text(
                                  _running ? 'FOCUSED' : 'PAUSED',
                                  style: const TextStyle(
                                    color: appMuted,
                                    letterSpacing: 2.2,
                                    fontSize: 15,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                const SizedBox(height: 12),
                                AnimatedBuilder(
                                  animation: _effectsController,
                                  builder: (context, _) => CustomPaint(
                                    size: Size(
                                      hourglassSize * 0.78,
                                      hourglassSize,
                                    ),
                                    painter: _HourglassPainter(
                                      remaining: 1 - progress,
                                      flow: _sandController.value,
                                      active: _running,
                                      color: appAmber,
                                      outline: appAmber.withValues(alpha: 0.85),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      );
                      final currentTime = Container(
                        width: 310,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 26,
                          vertical: 30,
                        ),
                        decoration: BoxDecoration(
                          color: appPanelLight,
                          borderRadius: BorderRadius.circular(appRadiusLg),
                          border: Border.all(
                            color: appAmber.withValues(alpha: 0.35),
                          ),
                        ),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              Icons.schedule_rounded,
                              color: appAmber,
                              size: 30,
                            ),
                            const SizedBox(height: 16),
                            const Text(
                              'CURRENT TIME',
                              style: TextStyle(
                                color: appMuted,
                                fontSize: 13,
                                letterSpacing: 2,
                              ),
                            ),
                            const SizedBox(height: 12),
                            SizedBox(
                              height: 58,
                              child: AnimatedSwitcher(
                                duration: const Duration(milliseconds: 450),
                                switchInCurve: Curves.easeOutCubic,
                                switchOutCurve: Curves.easeInCubic,
                                transitionBuilder: (child, animation) =>
                                    FadeTransition(
                                      opacity: animation,
                                      child: child,
                                    ),
                                child: Center(
                                  key: ValueKey(currentTimeLabel),
                                  child: Text(
                                    currentTimeLabel,
                                    style: Theme.of(context)
                                        .textTheme
                                        .headlineMedium
                                        ?.copyWith(
                                          fontSize: 42,
                                          fontWeight: FontWeight.w600,
                                        ),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      );
                      return Wrap(
                        alignment: WrapAlignment.center,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: 48,
                        runSpacing: 24,
                        children: [timer, currentTime],
                      );
                    },
                  ),
                  const SizedBox(height: 36),
                  Wrap(
                    spacing: 12,
                    runSpacing: 12,
                    alignment: WrapAlignment.center,
                    children: [
                      FilledButton.icon(
                        onPressed: _running ? _pause : _start,
                        icon: Icon(
                          _running
                              ? Icons.pause_rounded
                              : Icons.play_arrow_rounded,
                        ),
                        label: Text(_running ? 'Pause' : 'Resume'),
                      ),
                      OutlinedButton.icon(
                        onPressed: _elapsed <= Duration.zero || _saving
                            ? null
                            : _saveAndClose,
                        icon: _saving
                            ? const SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : const Icon(Icons.save_outlined),
                        label: const Text('Save session'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _HourglassPainter extends CustomPainter {
  const _HourglassPainter({
    required this.remaining,
    required this.flow,
    required this.active,
    required this.color,
    required this.outline,
  });

  final double remaining;
  final double flow;
  final bool active;
  final Color color;
  final Color outline;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final mid = h / 2;
    final glass = Path()
      ..moveTo(w * 0.16, h * 0.08)
      ..lineTo(w * 0.84, h * 0.08)
      ..cubicTo(w * 0.84, h * 0.28, w * 0.59, h * 0.37, w * 0.52, mid)
      ..cubicTo(w * 0.59, h * 0.63, w * 0.84, h * 0.72, w * 0.84, h * 0.92)
      ..lineTo(w * 0.16, h * 0.92)
      ..cubicTo(w * 0.16, h * 0.72, w * 0.41, h * 0.63, w * 0.48, mid)
      ..cubicTo(w * 0.41, h * 0.37, w * 0.16, h * 0.28, w * 0.16, h * 0.08)
      ..close();

    final sandPaint = Paint()..color = color.withValues(alpha: 0.88);
    canvas.save();
    canvas.clipPath(glass);

    final fill = remaining.clamp(0.0, 1.0);
    final upperFillY = mid - (mid - h * 0.12) * fill;
    if (fill > 0.01) {
      canvas.drawRect(Rect.fromLTRB(0, upperFillY, w, mid + 1), sandPaint);
    }

    final elapsed = 1 - fill;
    final bottomDepth = h * 0.34 * elapsed.clamp(0.0, 1.0);
    if (bottomDepth > 0.5) {
      final pileTop = h * 0.9 - bottomDepth;
      canvas.drawRect(Rect.fromLTRB(0, pileTop, w, h * 0.92), sandPaint);
      final ridge = Path()
        ..moveTo(w * 0.23, pileTop + h * 0.08)
        ..quadraticBezierTo(
          w * 0.5,
          pileTop - h * 0.06,
          w * 0.77,
          pileTop + h * 0.08,
        );
      canvas.drawPath(
        ridge,
        Paint()
          ..color = color.withValues(alpha: 0.75)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.4,
      );
    }

    if (active && fill > 0.01) {
      final streamLength = h * 0.25;
      final particlePaint = Paint()..color = color;
      for (var index = 0; index < 8; index++) {
        final phase = (flow + index / 8) % 1;
        final y = mid + phase * streamLength;
        if (y >= h * 0.88) continue;
        final drift = math.sin((phase * 3 + index) * math.pi) * w * 0.025;
        final radius = index.isEven ? 1.8 : 1.3;
        canvas.drawCircle(Offset(w * 0.5 + drift, y), radius, particlePaint);
      }
    }
    canvas.restore();

    canvas.drawPath(
      glass,
      Paint()
        ..color = outline
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.2
        ..strokeJoin = StrokeJoin.round,
    );
    canvas.drawLine(
      Offset(w * 0.12, h * 0.06),
      Offset(w * 0.88, h * 0.06),
      Paint()
        ..color = outline
        ..strokeWidth = 2.5
        ..strokeCap = StrokeCap.round,
    );
    canvas.drawLine(
      Offset(w * 0.12, h * 0.94),
      Offset(w * 0.88, h * 0.94),
      Paint()
        ..color = outline
        ..strokeWidth = 2.5
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(covariant _HourglassPainter oldDelegate) =>
      remaining != oldDelegate.remaining ||
      flow != oldDelegate.flow ||
      active != oldDelegate.active ||
      color != oldDelegate.color ||
      outline != oldDelegate.outline;
}
