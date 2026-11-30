import 'dart:async';
import 'dart:ui';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:provider/provider.dart';
import 'package:record/record.dart';

import '../../core/api_client.dart';
import '../../core/app_state.dart';
import '../../core/theme.dart';
import '../../core/widgets/glass.dart';
import 'waveform.dart';

const _waTeal = Color(0xFF0B6B5A);
const _waGreen = Color(0xFF25D366);
const _waBubble = Color(0xFF005C4B);
const _inBubble = Color(0xFF1A2A32);

class VoiceScreen extends StatefulWidget {
  const VoiceScreen({super.key});

  @override
  State<VoiceScreen> createState() => _VoiceScreenState();
}

class _VoiceScreenState extends State<VoiceScreen> {
  final _recorder = AudioRecorder();
  final _player = AudioPlayer();
  final _transcriptCtrl = TextEditingController();
  final _scrollCtrl = ScrollController();

  StreamSubscription<Amplitude>? _ampSub;
  Timer? _durationTimer;

  bool _recording = false;
  bool _processing = false;
  bool _saving = false;
  bool _speaking = false;
  bool _playingLocal = false;

  String? _audioPath;
  String? _status;
  String? _spokenText;
  Duration _recordDuration = Duration.zero;
  final List<double> _liveLevels = [];
  List<double> _frozenLevels = [];
  List<_EditableEntry> _entries = [];

  @override
  void dispose() {
    _ampSub?.cancel();
    _durationTimer?.cancel();
    _transcriptCtrl.dispose();
    _scrollCtrl.dispose();
    _recorder.dispose();
    _player.dispose();
    super.dispose();
  }

  String _fmt(Duration d) {
    final m = d.inMinutes.remainder(60).toString().padLeft(2, '0');
    final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  Future<void> _speakConfirmation(String text) async {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return;
    setState(() {
      _speaking = true;
      _spokenText = trimmed;
    });
    try {
      final bytes = await ApiClient.instance.postSpeak(trimmed);
      await _player.stop();
      await _player.play(BytesSource(Uint8List.fromList(bytes), mimeType: 'audio/mpeg'));
    } catch (_) {
      // TTS optional
    } finally {
      if (mounted) setState(() => _speaking = false);
    }
  }

  Future<bool> _ensureMic() async {
    if (kIsWeb) return true;
    final status = await Permission.microphone.request();
    return status.isGranted;
  }

  Future<void> _startRecording() async {
    if (_recording || _processing) return;

    if (kIsWeb) {
      setState(() {
        _status = 'Web pe type karke Proceed karein.';
        if (_transcriptCtrl.text.trim().isEmpty) {
          _transcriptCtrl.text = 'Aaj 1800 rupaye kamaye, petrol pe 450 kharch kiye';
        }
      });
      return;
    }

    final ok = await _ensureMic();
    if (!ok) {
      setState(() => _status = 'Microphone permission denied');
      return;
    }

    try {
      HapticFeedback.mediumImpact();
      final dir = await getTemporaryDirectory();
      final path = '${dir.path}/veda_${DateTime.now().millisecondsSinceEpoch}.m4a';
      await _recorder.start(
        const RecordConfig(encoder: AudioEncoder.aacLc),
        path: path,
      );

      await _ampSub?.cancel();
      _liveLevels
        ..clear()
        ..addAll(List.filled(24, 0.12));
      _ampSub = _recorder.onAmplitudeChanged(const Duration(milliseconds: 70)).listen((amp) {
        if (!mounted) return;
        final level = normalizeDb(amp.current);
        setState(() {
          _liveLevels.add(level);
          if (_liveLevels.length > 48) {
            _liveLevels.removeRange(0, _liveLevels.length - 48);
          }
        });
      });

      _durationTimer?.cancel();
      _recordDuration = Duration.zero;
      _durationTimer = Timer.periodic(const Duration(seconds: 1), (_) {
        if (!mounted) return;
        setState(() => _recordDuration += const Duration(seconds: 1));
      });

      setState(() {
        _recording = true;
        _audioPath = path;
        _frozenLevels = [];
        _entries = [];
        _spokenText = null;
        _transcriptCtrl.clear();
        _status = 'Sun raha hoon… bolo';
      });
      _scrollToEnd();
    } catch (e) {
      setState(() => _status = 'Could not start recording: $e');
    }
  }

  Future<void> _stopRecording() async {
    if (!_recording) return;
    try {
      final path = await _recorder.stop();
      await _ampSub?.cancel();
      _ampSub = null;
      _durationTimer?.cancel();
      HapticFeedback.lightImpact();
      setState(() {
        _recording = false;
        _audioPath = path ?? _audioPath;
        _frozenLevels = List<double>.from(_liveLevels);
        _status = 'Sun lo, phir Proceed dabao';
      });
      _scrollToEnd();
    } catch (e) {
      setState(() {
        _recording = false;
        _status = 'Stop failed: $e';
      });
    }
  }

  Future<void> _cancelRecording() async {
    try {
      if (_recording) await _recorder.stop();
    } catch (_) {}
    await _ampSub?.cancel();
    _ampSub = null;
    _durationTimer?.cancel();
    setState(() {
      _recording = false;
      _audioPath = null;
      _liveLevels.clear();
      _frozenLevels = [];
      _recordDuration = Duration.zero;
      _status = 'Cancelled';
    });
  }

  Future<void> _playLocal() async {
    if (_audioPath == null || kIsWeb) return;
    try {
      setState(() => _playingLocal = true);
      await _player.stop();
      await _player.play(DeviceFileSource(_audioPath!));
      _player.onPlayerComplete.first.then((_) {
        if (mounted) setState(() => _playingLocal = false);
      });
    } catch (e) {
      setState(() {
        _playingLocal = false;
        _status = 'Playback failed: $e';
      });
    }
  }

  Future<void> _proceed() async {
    setState(() {
      _processing = true;
      _status = 'Samajh raha hoon… (transcription thoda time le sakti hai)';
    });
    try {
      Map<String, dynamic> data;
      final typed = _transcriptCtrl.text.trim();

      if (!kIsWeb && _audioPath != null) {
        data = await ApiClient.instance.uploadAudio(
          path: '/api/voice/process',
          filePath: _audioPath!,
        );
      } else if (typed.isNotEmpty) {
        data = await ApiClient.instance.postJson('/api/voice/extract', {
          'transcript': typed,
        });
      } else {
        throw ApiException(400, 'Pehle record ya transcript likho');
      }

      final transcript = (data['transcript'] ?? typed).toString();
      final extraction = Map<String, dynamic>.from(data['extraction'] as Map);
      final entries = (extraction['entries'] as List? ?? [])
          .map((e) => _EditableEntry.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList();

      final reply = extraction['needs_clarification'] == true
          ? (extraction['clarification_question']?.toString() ?? 'Clarify amount')
          : (extraction['summary']?.toString() ?? 'Review and confirm');

      setState(() {
        _transcriptCtrl.text = transcript;
        _entries = entries;
        _status = reply;
      });
      _scrollToEnd();
      await _speakConfirmation(reply);
    } catch (e) {
      setState(() => _status = e.toString());
    } finally {
      setState(() => _processing = false);
    }
  }

  Future<void> _confirm() async {
    if (_entries.isEmpty) return;
    setState(() => _saving = true);
    try {
      await context.read<AppState>().confirmEntries(
            _entries.map((e) => e.toJson()).toList(),
          );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Ledger me add ho gaya')),
      );
      Navigator.of(context).pop();
    } catch (e) {
      setState(() => _status = e.toString());
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  void _scrollToEnd() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scrollCtrl.hasClients) return;
      _scrollCtrl.animateTo(
        _scrollCtrl.position.maxScrollExtent + 80,
        duration: const Duration(milliseconds: 280),
        curve: Curves.easeOut,
      );
    });
  }

  void _discardNote() {
    setState(() {
      _audioPath = null;
      _frozenLevels = [];
      _liveLevels.clear();
      _recordDuration = Duration.zero;
      _status = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final hasVoiceNote = !_recording && _audioPath != null && _frozenLevels.isNotEmpty;
    final canProceed = !_recording &&
        !_processing &&
        ((_audioPath != null && !kIsWeb) || _transcriptCtrl.text.trim().isNotEmpty);

    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: const GlassAppBar(title: 'VEDA'),
      body: VedaAtmosphere(
        child: Column(
          children: [
            SizedBox(height: MediaQuery.of(context).padding.top + 72),
            Expanded(
              child: ListView(
                controller: _scrollCtrl,
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                children: [
                  _HintBubble(
                    text: kIsWeb
                        ? 'Type transcript, then tap Proceed.'
                        : 'Mic → speak (live wave) → stop → listen → Proceed → Add',
                  ),
                  if (_recording) ...[
                    const SizedBox(height: 14),
                    _OutgoingVoiceBubble(
                      levels: _liveLevels,
                      duration: _fmt(_recordDuration),
                      live: true,
                      onPlay: null,
                      playing: false,
                    ),
                  ],
                  if (hasVoiceNote) ...[
                    const SizedBox(height: 14),
                    _OutgoingVoiceBubble(
                      levels: _frozenLevels,
                      duration: _fmt(_recordDuration),
                      live: false,
                      playing: _playingLocal,
                      onPlay: _playLocal,
                    ),
                  ],
                  if (_transcriptCtrl.text.trim().isNotEmpty &&
                      (_entries.isNotEmpty || _processing)) ...[
                    const SizedBox(height: 14),
                    _IncomingTextBubble(
                      title: 'You said',
                      text: _transcriptCtrl.text.trim(),
                    ),
                  ],
                  if (_status != null && (_entries.isNotEmpty || _processing)) ...[
                    const SizedBox(height: 10),
                    _IncomingTextBubble(
                      title: 'VEDA',
                      text: _status!,
                      accent: true,
                      trailing: _speaking
                          ? const SizedBox(
                              width: 14,
                              height: 14,
                              child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                            )
                          : IconButton(
                              visualDensity: VisualDensity.compact,
                              onPressed: _spokenText == null
                                  ? null
                                  : () => _speakConfirmation(_spokenText!),
                              icon: const Icon(Icons.volume_up_rounded, color: Colors.white70, size: 18),
                            ),
                    ),
                  ],
                  if (_entries.isNotEmpty) ...[
                    const SizedBox(height: 16),
                    Text(
                      'Review & edit',
                      style: GoogleFonts.poppins(
                        color: Colors.white,
                        fontWeight: FontWeight.w700,
                        fontSize: 17,
                      ),
                    ),
                    const SizedBox(height: 10),
                    ..._entries.asMap().entries.map((item) {
                      final i = item.key;
                      final e = item.value;
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: GlassPanel(
                          opacity: 0.12,
                          radius: 20,
                          padding: const EdgeInsets.fromLTRB(14, 8, 8, 12),
                          child: Column(
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: DropdownButtonFormField<String>(
                                      initialValue: e.type,
                                      dropdownColor: VedaColors.deep,
                                      style: GoogleFonts.poppins(color: Colors.white),
                                      items: const [
                                        DropdownMenuItem(value: 'income', child: Text('Income')),
                                        DropdownMenuItem(value: 'expense', child: Text('Expense')),
                                      ],
                                      onChanged: (v) => setState(() => e.type = v ?? e.type),
                                      decoration: InputDecoration(
                                        labelText: 'Type',
                                        labelStyle: GoogleFonts.poppins(color: Colors.white70),
                                        border: InputBorder.none,
                                      ),
                                    ),
                                  ),
                                  IconButton(
                                    onPressed: () => setState(() => _entries.removeAt(i)),
                                    icon: const Icon(Icons.close_rounded, color: Colors.white54),
                                  ),
                                ],
                              ),
                              TextFormField(
                                initialValue: e.amount.toString(),
                                keyboardType: TextInputType.number,
                                style: GoogleFonts.poppins(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w700,
                                  fontSize: 22,
                                ),
                                decoration: InputDecoration(
                                  prefixText: '₹ ',
                                  prefixStyle: GoogleFonts.poppins(color: VedaColors.mist, fontSize: 22),
                                  labelText: 'Amount',
                                  labelStyle: GoogleFonts.poppins(color: Colors.white70),
                                  border: InputBorder.none,
                                ),
                                onChanged: (v) => e.amount = double.tryParse(v) ?? e.amount,
                              ),
                              TextFormField(
                                initialValue: e.category ?? '',
                                style: GoogleFonts.poppins(color: Colors.white),
                                decoration: InputDecoration(
                                  labelText: 'Category',
                                  labelStyle: GoogleFonts.poppins(color: Colors.white70),
                                  border: InputBorder.none,
                                ),
                                onChanged: (v) => e.category = v,
                              ),
                            ],
                          ),
                        ),
                      );
                    }),
                    const SizedBox(height: 4),
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton(
                        onPressed: _saving ? null : _confirm,
                        style: FilledButton.styleFrom(
                          backgroundColor: _waGreen,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 16),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
                        ),
                        child: _saving
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                              )
                            : Text(
                                'Add to ledger',
                                style: GoogleFonts.poppins(fontWeight: FontWeight.w700, fontSize: 16),
                              ),
                      ),
                    ),
                  ],
                  if (_status != null && _entries.isEmpty && !_recording && !_processing) ...[
                    const SizedBox(height: 16),
                    Text(
                      _status!,
                      textAlign: TextAlign.center,
                      style: GoogleFonts.poppins(color: Colors.white60, fontSize: 13.5, height: 1.35),
                    ),
                  ],
                ],
              ),
            ),
            _ComposerBar(
              recording: _recording,
              hasVoiceNote: hasVoiceNote,
              canProceed: canProceed,
              processing: _processing,
              durationLabel: _fmt(_recordDuration),
              levels: _liveLevels,
              transcriptCtrl: _transcriptCtrl,
              onCancel: _cancelRecording,
              onStop: _stopRecording,
              onDiscard: _discardNote,
              onProceed: _proceed,
              onMic: _startRecording,
            ),
          ],
        ),
      ),
    );
  }
}

class _ComposerBar extends StatelessWidget {
  const _ComposerBar({
    required this.recording,
    required this.hasVoiceNote,
    required this.canProceed,
    required this.processing,
    required this.durationLabel,
    required this.levels,
    required this.transcriptCtrl,
    required this.onCancel,
    required this.onStop,
    required this.onDiscard,
    required this.onProceed,
    required this.onMic,
  });

  final bool recording;
  final bool hasVoiceNote;
  final bool canProceed;
  final bool processing;
  final String durationLabel;
  final List<double> levels;
  final TextEditingController transcriptCtrl;
  final VoidCallback onCancel;
  final VoidCallback onStop;
  final VoidCallback onDiscard;
  final VoidCallback onProceed;
  final VoidCallback onMic;

  @override
  Widget build(BuildContext context) {
    return ClipRect(
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 22, sigmaY: 22),
        child: Container(
          padding: EdgeInsets.fromLTRB(
            12,
            12,
            12,
            12 + MediaQuery.of(context).padding.bottom,
          ),
          decoration: BoxDecoration(
            color: Colors.black.withValues(alpha: 0.42),
            border: Border(
              top: BorderSide(color: Colors.white.withValues(alpha: 0.1)),
            ),
          ),
          child: recording
              ? Row(
                  children: [
                    IconButton(
                      onPressed: onCancel,
                      icon: const Icon(Icons.delete_outline_rounded, color: Colors.white60),
                    ),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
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
                                durationLabel,
                                style: GoogleFonts.poppins(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              const SizedBox(width: 8),
                              Text(
                                'Listening…',
                                style: GoogleFonts.poppins(color: Colors.white54, fontSize: 12.5),
                              ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          VoiceWaveform(
                            levels: levels,
                            color: _waGreen,
                            height: 30,
                            animated: true,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    PulseAction(
                      color: _waGreen,
                      icon: Icons.stop_rounded,
                      onTap: onStop,
                      pulse: true,
                    ),
                  ],
                )
              : Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    if (hasVoiceNote)
                      IconButton(
                        onPressed: processing ? null : onDiscard,
                        icon: const Icon(Icons.delete_outline_rounded, color: Colors.white60),
                      ),
                    Expanded(
                      child: hasVoiceNote
                          ? Padding(
                              padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 4),
                              child: Text(
                                'Ready — tap send to Proceed',
                                style: GoogleFonts.poppins(
                                  color: Colors.white70,
                                  fontSize: 14,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            )
                          : Container(
                              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: 0.1),
                                borderRadius: BorderRadius.circular(26),
                                border: Border.all(color: Colors.white.withValues(alpha: 0.16)),
                              ),
                              child: TextField(
                                controller: transcriptCtrl,
                                minLines: 1,
                                maxLines: 3,
                                style: GoogleFonts.poppins(color: Colors.white),
                                decoration: InputDecoration(
                                  hintText: 'Message VEDA…',
                                  hintStyle: GoogleFonts.poppins(color: Colors.white38),
                                  border: InputBorder.none,
                                ),
                              ),
                            ),
                    ),
                    const SizedBox(width: 10),
                    if (canProceed)
                      PulseAction(
                        color: _waGreen,
                        icon: processing ? Icons.hourglass_top_rounded : Icons.send_rounded,
                        onTap: processing ? null : onProceed,
                        pulse: !processing,
                      )
                    else
                      PulseAction(
                        color: VedaColors.ember,
                        icon: Icons.mic_rounded,
                        onTap: processing ? null : onMic,
                        pulse: true,
                      ),
                  ],
                ),
        ),
      ),
    );
  }
}

class _HintBubble extends StatelessWidget {
  const _HintBubble({required this.text});
  final String text;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Container(
        margin: const EdgeInsets.only(top: 4, bottom: 4),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
        ),
        child: Text(
          text,
          textAlign: TextAlign.center,
          style: GoogleFonts.poppins(color: Colors.white60, fontSize: 12.5, height: 1.3),
        ),
      ),
    );
  }
}

class _OutgoingVoiceBubble extends StatelessWidget {
  const _OutgoingVoiceBubble({
    required this.levels,
    required this.duration,
    required this.live,
    required this.playing,
    required this.onPlay,
  });

  final List<double> levels;
  final String duration;
  final bool live;
  final bool playing;
  final VoidCallback? onPlay;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.centerRight,
      child: Container(
        constraints: const BoxConstraints(maxWidth: 320),
        padding: const EdgeInsets.fromLTRB(10, 10, 14, 10),
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [_waBubble, _waTeal],
          ),
          borderRadius: const BorderRadius.only(
            topLeft: Radius.circular(20),
            topRight: Radius.circular(20),
            bottomLeft: Radius.circular(20),
            bottomRight: Radius.circular(6),
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.28),
              blurRadius: 16,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        child: Row(
          children: [
            Material(
              color: Colors.white.withValues(alpha: 0.16),
              shape: const CircleBorder(),
              child: InkWell(
                customBorder: const CircleBorder(),
                onTap: live ? null : onPlay,
                child: SizedBox(
                  width: 44,
                  height: 44,
                  child: Icon(
                    live
                        ? Icons.graphic_eq_rounded
                        : (playing ? Icons.pause_rounded : Icons.play_arrow_rounded),
                    color: Colors.white,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  VoiceWaveform(
                    levels: levels.isEmpty ? List.filled(20, 0.15) : levels,
                    color: _waGreen,
                    height: 32,
                    animated: live,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    live ? 'Recording  $duration' : duration,
                    style: GoogleFonts.poppins(color: Colors.white70, fontSize: 12),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _IncomingTextBubble extends StatelessWidget {
  const _IncomingTextBubble({
    required this.title,
    required this.text,
    this.accent = false,
    this.trailing,
  });

  final String title;
  final String text;
  final bool accent;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.centerLeft,
      child: Container(
        constraints: const BoxConstraints(maxWidth: 340),
        padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
        decoration: BoxDecoration(
          color: accent ? Colors.white.withValues(alpha: 0.12) : _inBubble,
          borderRadius: const BorderRadius.only(
            topLeft: Radius.circular(20),
            topRight: Radius.circular(20),
            bottomLeft: Radius.circular(6),
            bottomRight: Radius.circular(20),
          ),
          border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    title,
                    style: GoogleFonts.poppins(
                      color: _waGreen,
                      fontWeight: FontWeight.w700,
                      fontSize: 13,
                      letterSpacing: 0.3,
                    ),
                  ),
                ),
                ?trailing,
              ],
            ),
            const SizedBox(height: 6),
            Text(
              text,
              style: GoogleFonts.poppins(color: Colors.white, height: 1.4, fontSize: 15),
            ),
          ],
        ),
      ),
    );
  }
}

class _EditableEntry {
  _EditableEntry({
    required this.type,
    required this.amount,
    this.currency = 'INR',
    this.category,
    this.source,
    this.description,
    this.occurredAt,
  });

  String type;
  double amount;
  String currency;
  String? category;
  String? source;
  String? description;
  String? occurredAt;

  factory _EditableEntry.fromJson(Map<String, dynamic> json) {
    return _EditableEntry(
      type: json['type']?.toString() ?? 'expense',
      amount: (json['amount'] as num?)?.toDouble() ?? 0,
      currency: json['currency']?.toString() ?? 'INR',
      category: json['category']?.toString(),
      source: json['source']?.toString(),
      description: json['description']?.toString(),
      occurredAt: json['occurred_at']?.toString(),
    );
  }

  Map<String, dynamic> toJson() => {
        'type': type,
        'amount': amount,
        'currency': currency,
        'category': category,
        'source': source,
        'description': description,
        'occurred_at': occurredAt,
      };
}
