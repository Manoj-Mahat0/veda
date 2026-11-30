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
import '../voice/waveform.dart';
import 'voiceprint.dart';

class EnrollLineResult {
  const EnrollLineResult({
    required this.meeting,
    required this.speaker,
    required this.phraseShown,
    required this.phraseHeard,
  });

  final Map<String, dynamic> meeting;
  final EnrolledSpeaker speaker;
  final String phraseShown;
  final String phraseHeard;
}

/// Popup: shows the line to speak, records it, returns enrolled speaker + updated meeting.
Future<EnrollLineResult?> showEnrollLinePopup({
  required BuildContext context,
  required String meetingId,
  required Map<String, dynamic> participant,
  bool rerecord = false,
}) {
  return showModalBottomSheet<EnrollLineResult>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    barrierColor: Colors.black.withValues(alpha: 0.55),
    isDismissible: true,
    useSafeArea: true,
    showDragHandle: false,
    builder: (_) => AnimatedPadding(
      duration: const Duration(milliseconds: 180),
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: _EnrollLineSheet(
        meetingId: meetingId,
        participant: participant,
        rerecord: rerecord,
      ),
    ),
  );
}

class _EnrollLineSheet extends StatefulWidget {
  const _EnrollLineSheet({
    required this.meetingId,
    required this.participant,
    this.rerecord = false,
  });

  final String meetingId;
  final Map<String, dynamic> participant;
  final bool rerecord;

  @override
  State<_EnrollLineSheet> createState() => _EnrollLineSheetState();
}

class _EnrollLineSheetState extends State<_EnrollLineSheet> {
  final _recorder = AudioRecorder();
  StreamSubscription<Amplitude>? _ampSub;

  bool _recording = false;
  bool _saving = false;
  bool _done = false;
  String? _error;
  String? _heard;
  final List<double> _levels = [];
  String? _audioPath;
  EnrollLineResult? _pendingResult;

  String get _name => widget.participant['name']?.toString() ?? 'Person';
  String get _participantId => widget.participant['id']?.toString() ?? '';

  /// Fixed line shown on screen — person must read this aloud.
  String get _lineToSay =>
      'Namaste, mera naam $_name hai. Main is meeting mein present hoon.';

  @override
  void dispose() {
    _ampSub?.cancel();
    _recorder.dispose();
    super.dispose();
  }

  Future<void> _start() async {
    if (_recording || _saving) return;
    final mic = await Permission.microphone.request();
    if (!mic.isGranted) {
      setState(() => _error = 'Microphone permission chahiye');
      return;
    }

    HapticFeedback.mediumImpact();
    final dir = await getTemporaryDirectory();
    final path = '${dir.path}/enroll_${DateTime.now().millisecondsSinceEpoch}.m4a';
    await _recorder.start(const RecordConfig(encoder: AudioEncoder.aacLc), path: path);
    _levels
      ..clear()
      ..addAll(List.filled(18, 0.1));
    await _ampSub?.cancel();
    _ampSub = _recorder.onAmplitudeChanged(const Duration(milliseconds: 60)).listen((amp) {
      if (!_recording || !mounted) return;
      setState(() {
        _levels.add(normalizeDb(amp.current));
        if (_levels.length > 64) _levels.removeRange(0, _levels.length - 64);
      });
    });
    setState(() {
      _recording = true;
      _done = false;
      _pendingResult = null;
      _audioPath = path;
      _error = null;
      _heard = null;
    });
  }

  Future<void> _rerecord() async {
    setState(() {
      _done = false;
      _pendingResult = null;
      _heard = null;
      _error = null;
      _levels
        ..clear()
        ..addAll(List.filled(18, 0.1));
    });
    await _start();
  }

  Future<void> _stopAndSave() async {
    if (!_recording) return;
    final path = await _recorder.stop();
    await _ampSub?.cancel();
    _ampSub = null;
    setState(() {
      _recording = false;
      _saving = true;
      _audioPath = path ?? _audioPath;
    });

    final levels = List<double>.from(_levels);
    try {
      final data = await ApiClient.instance.uploadMultipart(
        path: '/api/meetings/${widget.meetingId}/enroll',
        filePath: _audioPath,
        fields: {
          'participant_id': _participantId,
          'levels': jsonEncode(levels),
          'phrase': _lineToSay,
        },
      );
      final meeting = Map<String, dynamic>.from(data['meeting'] as Map);
      final enrolled = Map<String, dynamic>.from(data['enrolled'] as Map? ?? {});
      final heard = (enrolled['phrase'] ?? _lineToSay).toString();
      final speaker = EnrolledSpeaker(
        id: _participantId,
        name: _name,
        voiceprint: Voiceprint.fromLevels(levels),
      );
      if (!mounted) return;
      setState(() {
        _heard = heard;
        _saving = false;
        _done = true;
        _pendingResult = EnrollLineResult(
          meeting: meeting,
          speaker: speaker,
          phraseShown: _lineToSay,
          phraseHeard: heard,
        );
      });
    } catch (e) {
      setState(() {
        _saving = false;
        _error = e.toString();
      });
    }
  }

  void _confirm() {
    final result = _pendingResult;
    if (result == null) return;
    Navigator.of(context).pop(result);
  }

  Future<void> _cancel() async {
    try {
      if (_recording) await _recorder.stop();
    } catch (_) {}
    await _ampSub?.cancel();
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.of(context).viewInsets.bottom;
    return Padding(
      padding: EdgeInsets.only(bottom: bottom),
      child: ClipRRect(
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 22, sigmaY: 22),
          child: Container(
            width: double.infinity,
            padding: EdgeInsets.fromLTRB(
              22,
              14,
              22,
              18 + MediaQuery.of(context).padding.bottom,
            ),
            decoration: BoxDecoration(
              color: const Color(0xE6082A22),
              border: Border.all(color: Colors.white.withValues(alpha: 0.14)),
              borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    width: 42,
                    height: 4,
                    decoration: BoxDecoration(
                      color: Colors.white24,
                      borderRadius: BorderRadius.circular(99),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  widget.rerecord ? 'Re-record — $_name' : 'Record line — $_name',
                  style: GoogleFonts.poppins(
                    color: Colors.white,
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  widget.rerecord
                      ? 'Purani voice hata kar nayi line record karo.'
                      : 'Neeche wali line zor se padho. System frequency yaad rakhega.',
                  style: GoogleFonts.poppins(color: Colors.white60, height: 1.35),
                ),
                const SizedBox(height: 16),
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: VedaColors.mist.withValues(alpha: 0.35)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'BOLNE WALI LINE',
                        style: GoogleFonts.poppins(
                          color: VedaColors.mist,
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 1.1,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        _lineToSay,
                        style: GoogleFonts.poppins(
                          color: Colors.white,
                          fontSize: 18,
                          fontWeight: FontWeight.w700,
                          height: 1.35,
                        ),
                      ),
                    ],
                  ),
                ),
                if (_recording || _levels.length > 18) ...[
                  const SizedBox(height: 14),
                  VoiceWaveform(
                    levels: _levels,
                    color: const Color(0xFF25D366),
                    height: 40,
                    animated: _recording,
                  ),
                ],
                if (_heard != null) ...[
                  const SizedBox(height: 12),
                  Text(
                    'System ne suna:',
                    style: GoogleFonts.poppins(color: Colors.white54, fontSize: 12),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '"$_heard"',
                    style: GoogleFonts.poppins(color: VedaColors.glow, height: 1.35),
                  ),
                ],
                if (_error != null) ...[
                  const SizedBox(height: 10),
                  Text(_error!, style: GoogleFonts.poppins(color: Colors.redAccent.shade100)),
                ],
                const SizedBox(height: 18),
                if (_done) ...[
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: _saving ? null : _rerecord,
                          style: OutlinedButton.styleFrom(
                            foregroundColor: Colors.white,
                            side: BorderSide(color: Colors.white.withValues(alpha: 0.35)),
                            padding: const EdgeInsets.symmetric(vertical: 14),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                          ),
                          icon: const Icon(Icons.refresh_rounded),
                          label: Text('Re-record', style: GoogleFonts.poppins(fontWeight: FontWeight.w700)),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: FilledButton.icon(
                          onPressed: _confirm,
                          style: FilledButton.styleFrom(
                            backgroundColor: const Color(0xFF25D366),
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(vertical: 14),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                          ),
                          icon: const Icon(Icons.check_rounded),
                          label: Text('Use this', style: GoogleFonts.poppins(fontWeight: FontWeight.w700)),
                        ),
                      ),
                    ],
                  ),
                ] else
                  Row(
                    children: [
                      TextButton(
                        onPressed: _saving ? null : _cancel,
                        child: Text('Cancel', style: GoogleFonts.poppins(color: Colors.white54)),
                      ),
                      const Spacer(),
                      if (!_recording)
                        FilledButton.icon(
                          onPressed: _saving ? null : _start,
                          style: FilledButton.styleFrom(
                            backgroundColor: VedaColors.ember,
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                          ),
                          icon: const Icon(Icons.mic_rounded),
                          label: Text(
                            widget.rerecord ? 'Re-record now' : 'Start recording',
                            style: GoogleFonts.poppins(fontWeight: FontWeight.w700),
                          ),
                        )
                      else
                        FilledButton.icon(
                          onPressed: _saving ? null : _stopAndSave,
                          style: FilledButton.styleFrom(
                            backgroundColor: const Color(0xFF25D366),
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                          ),
                          icon: _saving
                              ? const SizedBox(
                                  width: 16,
                                  height: 16,
                                  child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                                )
                              : const Icon(Icons.stop_rounded),
                          label: Text(
                            _saving ? 'Saving…' : 'Stop & save',
                            style: GoogleFonts.poppins(fontWeight: FontWeight.w700),
                          ),
                        ),
                    ],
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
