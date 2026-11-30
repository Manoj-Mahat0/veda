import 'dart:async';
import 'dart:convert';
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:record/record.dart';

import '../../core/api_client.dart';
import '../../core/theme.dart';
import '../../core/widgets/glass.dart';
import '../voice/waveform.dart';
import 'meeting_document_screen.dart';
import 'meeting_transitions.dart';
import 'voiceprint.dart';

class MeetingLiveScreen extends StatefulWidget {
  const MeetingLiveScreen({
    super.key,
    required this.meeting,
    required this.speakers,
  });

  final Map<String, dynamic> meeting;
  final List<EnrolledSpeaker> speakers;

  @override
  State<MeetingLiveScreen> createState() => _MeetingLiveScreenState();
}

class _MeetingLiveScreenState extends State<MeetingLiveScreen>
    with TickerProviderStateMixin {
  final _recorder = AudioRecorder();
  final _scroll = ScrollController();

  final _levels = ValueNotifier<List<double>>(List.filled(24, 0.12));
  final _speaker = ValueNotifier<String>('Ready');
  final _score = ValueNotifier<double>(0);
  final _activeId = ValueNotifier<String?>(null);
  final _capturing = ValueNotifier<bool>(false);
  final _elapsed = ValueNotifier<Duration>(Duration.zero);

  StreamSubscription<Amplitude>? _ampSub;
  Timer? _clock;
  Timer? _matchThrottle;

  late Map<String, dynamic> _meeting;
  final List<Map<String, dynamic>> _turns = [];
  final List<double> _turnLevels = [];
  final List<double> _ampBuf = [];

  bool _busy = false;
  String? _status;
  String? _pendingPath;
  Duration _turnStarted = Duration.zero;

  late final AnimationController _pulse;
  late final AnimationController _micScale;

  String get _meetingId => _meeting['id'].toString();

  @override
  void initState() {
    super.initState();
    _meeting = Map<String, dynamic>.from(widget.meeting);
    _pulse = AnimationController(vsync: this, duration: const Duration(milliseconds: 1400))
      ..repeat(reverse: true);
    _micScale = AnimationController(vsync: this, duration: const Duration(milliseconds: 160), value: 0);
    _clock = Timer.periodic(const Duration(seconds: 1), (_) {
      _elapsed.value += const Duration(seconds: 1);
    });
    _bootListen();
  }

  @override
  void dispose() {
    _ampSub?.cancel();
    _clock?.cancel();
    _matchThrottle?.cancel();
    _pulse.dispose();
    _micScale.dispose();
    _levels.dispose();
    _speaker.dispose();
    _score.dispose();
    _activeId.dispose();
    _capturing.dispose();
    _elapsed.dispose();
    _recorder.dispose();
    _scroll.dispose();
    super.dispose();
  }

  String _fmt(Duration d) {
    final m = d.inMinutes.remainder(60).toString().padLeft(2, '0');
    final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  Future<void> _bootListen() async {
    final ok = await Permission.microphone.request();
    if (!ok.isGranted) {
      setState(() => _status = 'Microphone permission denied');
      return;
    }
    // Warm listen stream so waveform + match feel instant
    try {
      final dir = await getTemporaryDirectory();
      final path = '${dir.path}/listen_${DateTime.now().millisecondsSinceEpoch}.m4a';
      await _recorder.start(const RecordConfig(encoder: AudioEncoder.aacLc), path: path);
      _pendingPath = path;
      await _ampSub?.cancel();
      _ampSub = _recorder.onAmplitudeChanged(const Duration(milliseconds: 80)).listen(_onAmp);
      _speaker.value = 'Listening…';
    } catch (e) {
      setState(() => _status = 'Mic start failed: $e');
    }
  }

  void _onAmp(Amplitude amp) {
    final level = normalizeDb(amp.current);
    _ampBuf.add(level);
    if (_ampBuf.length > 48) _ampBuf.removeRange(0, _ampBuf.length - 48);
    _levels.value = List<double>.from(_ampBuf);

    if (_capturing.value) {
      _turnLevels.add(level);
      if (_turnLevels.length > 140) _turnLevels.removeRange(0, _turnLevels.length - 140);
    }

    // Throttle expensive match to ~8fps for smooth UI
    _matchThrottle ??= Timer(const Duration(milliseconds: 120), () {
      _matchThrottle = null;
      final window = _ampBuf.length > 20 ? _ampBuf.sublist(_ampBuf.length - 20) : _ampBuf;
      final match = matchSpeaker(window, widget.speakers, threshold: 0.32);
      if (match.matched) {
        if (_speaker.value != match.speaker) {
          HapticFeedback.selectionClick();
        }
        _speaker.value = match.speaker;
        _score.value = match.score;
        _activeId.value = match.participantId;
      } else if (!_capturing.value) {
        _speaker.value = 'Listening…';
        _score.value = match.score;
        _activeId.value = null;
      }
    });
  }

  Future<void> _beginTurn() async {
    if (_capturing.value || _busy) return;
    HapticFeedback.mediumImpact();
    _micScale.forward();

    // Restart clean file for this utterance
    try {
      await _recorder.stop();
    } catch (_) {}
    await _ampSub?.cancel();

    final dir = await getTemporaryDirectory();
    final path = '${dir.path}/turn_${DateTime.now().millisecondsSinceEpoch}.m4a';
    await _recorder.start(const RecordConfig(encoder: AudioEncoder.aacLc), path: path);
    _pendingPath = path;
    _turnLevels
      ..clear()
      ..addAll(List.filled(10, 0.12));
    _ampSub = _recorder.onAmplitudeChanged(const Duration(milliseconds: 70)).listen(_onAmp);

    _turnStarted = _elapsed.value;
    _capturing.value = true;
    setState(() => _status = 'Bolte raho… release jab khatam');
  }

  Future<void> _endTurn() async {
    if (!_capturing.value) return;
    _micScale.reverse();
    HapticFeedback.lightImpact();
    _capturing.value = false;

    final path = await _recorder.stop();
    await _ampSub?.cancel();
    final audioPath = path ?? _pendingPath;
    final levels = List<double>.from(_turnLevels);
    final match = matchSpeaker(levels, widget.speakers, threshold: 0.28);
    final startSec = _turnStarted.inSeconds.toDouble();
    final endSec = _elapsed.value.inSeconds.toDouble();

    setState(() {
      _busy = true;
      _status = 'Saving turn…';
    });

    // Optimistic bubble
    final optimisticId = 'tmp_${DateTime.now().millisecondsSinceEpoch}';
    final optimistic = {
      'id': optimisticId,
      'speaker': match.matched ? match.speaker : 'Unknown',
      'text': '…',
      'start_sec': startSec,
      'pending': true,
    };
    setState(() => _turns.add(optimistic));
    _scrollToEnd();

    try {
      final data = await ApiClient.instance.uploadMultipart(
        path: '/api/meetings/$_meetingId/turns',
        filePath: audioPath,
        fields: {
          'levels': jsonEncode(levels),
          'start_sec': startSec.toString(),
          'end_sec': endSec.toString(),
          if (match.matched) 'participant_id': match.participantId ?? '',
          if (match.matched) 'speaker': match.speaker,
        },
      );
      final turn = Map<String, dynamic>.from(data['turn'] as Map);
      final meeting = Map<String, dynamic>.from(data['meeting'] as Map);
      setState(() {
        final i = _turns.indexWhere((t) => t['id'] == optimisticId);
        if (i >= 0) {
          _turns[i] = turn;
        } else {
          _turns.add(turn);
        }
        _meeting = meeting;
        _status = '${turn['speaker']} · saved';
      });
      _scrollToEnd();
    } catch (e) {
      setState(() {
        _turns.removeWhere((t) => t['id'] == optimisticId);
        _status = e.toString();
      });
    } finally {
      if (mounted) {
        setState(() => _busy = false);
        // Resume ambient listen
        _bootListen();
      }
    }
  }

  void _scrollToEnd() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scroll.hasClients) return;
      _scroll.animateTo(
        _scroll.position.maxScrollExtent + 80,
        duration: const Duration(milliseconds: 320),
        curve: Curves.easeOutCubic,
      );
    });
  }

  Future<void> _finish() async {
    if (_capturing.value) await _endTurn();
    setState(() {
      _busy = true;
      _status = 'Proof document ban raha hai…';
    });
    try {
      try {
        await _recorder.stop();
      } catch (_) {}
      final data = await ApiClient.instance.postJson('/api/meetings/$_meetingId/finish', {});
      final meeting = Map<String, dynamic>.from(data['meeting'] as Map);
      if (!mounted) return;
      await Navigator.of(context).pushReplacement(
        vedaSmoothRoute(
          MeetingDocumentScreen(
            meetingId: meeting['id'].toString(),
            initialText: data['document_text']?.toString(),
          ),
        ),
      );
    } catch (e) {
      setState(() => _status = e.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: GlassAppBar(
        title: 'LIVE',
        actions: [
          TextButton(
            onPressed: _busy ? null : _finish,
            child: Text(
              'Finish',
              style: GoogleFonts.poppins(color: VedaColors.glow, fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
      body: VedaAtmosphere(
        child: Column(
          children: [
            SizedBox(height: MediaQuery.of(context).padding.top + 72),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 18),
              child: _LiveHeroCard(
                pulse: _pulse,
                elapsed: _elapsed,
                speaker: _speaker,
                score: _score,
                levels: _levels,
                capturing: _capturing,
                fmt: _fmt,
              ),
            ),
            const SizedBox(height: 12),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 18),
              child: ValueListenableBuilder<String?>(
                valueListenable: _activeId,
                builder: (_, active, _) {
                  return Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: widget.speakers.map((s) {
                      final on = s.id == active;
                      return AnimatedContainer(
                        duration: const Duration(milliseconds: 220),
                        curve: Curves.easeOutCubic,
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                        decoration: BoxDecoration(
                          color: on
                              ? VedaColors.ember.withValues(alpha: 0.35)
                              : Colors.white.withValues(alpha: 0.07),
                          borderRadius: BorderRadius.circular(99),
                          border: Border.all(
                            color: on ? VedaColors.ember : Colors.white24,
                            width: on ? 1.4 : 1,
                          ),
                          boxShadow: on
                              ? [
                                  BoxShadow(
                                    color: VedaColors.ember.withValues(alpha: 0.35),
                                    blurRadius: 16,
                                  ),
                                ]
                              : null,
                        ),
                        child: Text(
                          s.name,
                          style: GoogleFonts.poppins(
                            color: Colors.white,
                            fontWeight: on ? FontWeight.w700 : FontWeight.w500,
                          ),
                        ),
                      );
                    }).toList(),
                  );
                },
              ),
            ),
            const SizedBox(height: 12),
            Expanded(
              child: ListView.builder(
                controller: _scroll,
                padding: const EdgeInsets.fromLTRB(18, 0, 18, 12),
                itemCount: _turns.length,
                itemBuilder: (_, i) {
                  final t = _turns[i];
                  return _TurnTile(
                    key: ValueKey(t['id']),
                    turn: t,
                    fmt: _fmt,
                  );
                },
              ),
            ),
            if (_status != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 220),
                  child: Text(
                    _status!,
                    key: ValueKey(_status),
                    style: GoogleFonts.poppins(color: Colors.white54, fontSize: 12.5),
                  ),
                ),
              ),
            _HoldMicBar(
              busy: _busy,
              capturing: _capturing,
              micScale: _micScale,
              onStart: _beginTurn,
              onEnd: _endTurn,
            ),
          ],
        ),
      ),
    );
  }
}

class _LiveHeroCard extends StatelessWidget {
  const _LiveHeroCard({
    required this.pulse,
    required this.elapsed,
    required this.speaker,
    required this.score,
    required this.levels,
    required this.capturing,
    required this.fmt,
  });

  final AnimationController pulse;
  final ValueNotifier<Duration> elapsed;
  final ValueNotifier<String> speaker;
  final ValueNotifier<double> score;
  final ValueNotifier<List<double>> levels;
  final ValueNotifier<bool> capturing;
  final String Function(Duration) fmt;

  @override
  Widget build(BuildContext context) {
    return GlassPanel(
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
      child: Column(
        children: [
          ValueListenableBuilder<Duration>(
            valueListenable: elapsed,
            builder: (_, d, _) => Text(
              fmt(d),
              style: GoogleFonts.poppins(
                color: Colors.white54,
                fontSize: 13,
                fontWeight: FontWeight.w600,
                letterSpacing: 1.6,
              ),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Now speaking',
            style: GoogleFonts.poppins(color: Colors.white54, fontSize: 12.5),
          ),
          const SizedBox(height: 4),
          ValueListenableBuilder<String>(
            valueListenable: speaker,
            builder: (_, name, _) {
              return AnimatedSwitcher(
                duration: const Duration(milliseconds: 260),
                transitionBuilder: (child, anim) => FadeTransition(
                  opacity: anim,
                  child: ScaleTransition(
                    scale: Tween(begin: 0.94, end: 1.0).animate(anim),
                    child: child,
                  ),
                ),
                child: Text(
                  name,
                  key: ValueKey(name),
                  textAlign: TextAlign.center,
                  style: GoogleFonts.poppins(
                    color: Colors.white,
                    fontSize: 30,
                    fontWeight: FontWeight.w800,
                    height: 1.1,
                  ),
                ),
              );
            },
          ),
          const SizedBox(height: 6),
          ValueListenableBuilder<double>(
            valueListenable: score,
            builder: (_, s, _) => Text(
              s > 0 ? 'match ${(100 * s).round()}%' : 'hold mic to capture a line',
              style: GoogleFonts.poppins(color: VedaColors.mist, fontSize: 12),
            ),
          ),
          const SizedBox(height: 12),
          ValueListenableBuilder<List<double>>(
            valueListenable: levels,
            builder: (_, lv, _) {
              return ValueListenableBuilder<bool>(
                valueListenable: capturing,
                builder: (_, cap, _) => VoiceWaveform(
                  levels: lv,
                  color: cap ? const Color(0xFF25D366) : VedaColors.mist,
                  height: 42,
                  animated: true,
                ),
              );
            },
          ),
          ValueListenableBuilder<bool>(
            valueListenable: capturing,
            builder: (_, cap, _) {
              if (!cap) return const SizedBox.shrink();
              return Padding(
                padding: const EdgeInsets.only(top: 10),
                child: FadeTransition(
                  opacity: pulse,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Container(
                        width: 8,
                        height: 8,
                        decoration: const BoxDecoration(
                          color: Color(0xFFFF4D4D),
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        'Recording line',
                        style: GoogleFonts.poppins(
                          color: Colors.white70,
                          fontWeight: FontWeight.w600,
                          fontSize: 12.5,
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}

class _TurnTile extends StatelessWidget {
  const _TurnTile({super.key, required this.turn, required this.fmt});

  final Map<String, dynamic> turn;
  final String Function(Duration) fmt;

  @override
  Widget build(BuildContext context) {
    final pending = turn['pending'] == true;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 320),
      curve: Curves.easeOutCubic,
      builder: (_, t, child) => Opacity(
        opacity: t,
        child: Transform.translate(offset: Offset(0, 12 * (1 - t)), child: child),
      ),
      child: Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: const Color(0xFF1A2A32),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: Colors.white12),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '[${fmt(Duration(seconds: ((turn['start_sec'] as num?) ?? 0).round()))}] ${turn['speaker']}',
                style: GoogleFonts.poppins(
                  color: const Color(0xFF25D366),
                  fontWeight: FontWeight.w700,
                  fontSize: 12.5,
                ),
              ),
              const SizedBox(height: 5),
              if (pending)
                Text(
                  'Transcribing…',
                  style: GoogleFonts.poppins(color: Colors.white54, fontStyle: FontStyle.italic),
                )
              else
                Text(
                  (turn['text'] ?? '').toString(),
                  style: GoogleFonts.poppins(color: Colors.white, height: 1.4),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _HoldMicBar extends StatelessWidget {
  const _HoldMicBar({
    required this.busy,
    required this.capturing,
    required this.micScale,
    required this.onStart,
    required this.onEnd,
  });

  final bool busy;
  final ValueNotifier<bool> capturing;
  final AnimationController micScale;
  final Future<void> Function() onStart;
  final Future<void> Function() onEnd;

  @override
  Widget build(BuildContext context) {
    return ClipRect(
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
        child: Container(
          padding: EdgeInsets.fromLTRB(
            18,
            12,
            18,
            14 + MediaQuery.of(context).padding.bottom,
          ),
          decoration: BoxDecoration(
            color: Colors.black.withValues(alpha: 0.4),
            border: Border(top: BorderSide(color: Colors.white.withValues(alpha: 0.1))),
          ),
          child: Row(
            children: [
              Expanded(
                child: ValueListenableBuilder<bool>(
                  valueListenable: capturing,
                  builder: (_, cap, _) => Text(
                    busy
                        ? 'Working…'
                        : cap
                            ? 'Release to save this line'
                            : 'Hold mic — bolo — release',
                    style: GoogleFonts.poppins(color: Colors.white70, fontSize: 13.5),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              ScaleTransition(
                scale: Tween(begin: 1.0, end: 1.12).animate(
                  CurvedAnimation(parent: micScale, curve: Curves.easeOut),
                ),
                child: Listener(
                  onPointerDown: busy
                      ? null
                      : (_) {
                          onStart();
                        },
                  onPointerUp: busy
                      ? null
                      : (_) {
                          onEnd();
                        },
                  onPointerCancel: busy
                      ? null
                      : (_) {
                          onEnd();
                        },
                  child: ValueListenableBuilder<bool>(
                    valueListenable: capturing,
                    builder: (_, cap, _) {
                      return AnimatedContainer(
                        duration: const Duration(milliseconds: 180),
                        width: 64,
                        height: 64,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: cap ? const Color(0xFF25D366) : VedaColors.ember,
                          boxShadow: [
                            BoxShadow(
                              color: (cap ? const Color(0xFF25D366) : VedaColors.ember)
                                  .withValues(alpha: 0.45),
                              blurRadius: 18,
                              spreadRadius: 1,
                            ),
                          ],
                        ),
                        child: Icon(
                          cap ? Icons.graphic_eq_rounded : Icons.mic_rounded,
                          color: Colors.white,
                          size: 28,
                        ),
                      );
                    },
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
