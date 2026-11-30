import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../core/api_client.dart';
import '../../core/theme.dart';
import '../../core/widgets/glass.dart';
import 'enroll_line_sheet.dart';
import 'meeting_document_screen.dart';
import 'meeting_live_screen.dart';
import 'meeting_transitions.dart';
import 'voiceprint.dart';

class MeetingSetupScreen extends StatefulWidget {
  const MeetingSetupScreen({super.key, this.existingId});
  final String? existingId;

  @override
  State<MeetingSetupScreen> createState() => _MeetingSetupScreenState();
}

class _MeetingSetupScreenState extends State<MeetingSetupScreen> {
  final _titleCtrl = TextEditingController(text: 'Team meet');
  final _nameCtrls = <TextEditingController>[
    TextEditingController(),
    TextEditingController(),
  ];

  Map<String, dynamic>? _meeting;
  bool _busy = false;
  String? _status;
  List<EnrolledSpeaker> _localPrints = [];

  @override
  void initState() {
    super.initState();
    if (widget.existingId != null) _loadExisting(widget.existingId!);
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    for (final c in _nameCtrls) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _loadExisting(String id) async {
    setState(() => _busy = true);
    try {
      final data = await ApiClient.instance.getJson('/api/meetings/$id');
      final meeting = Map<String, dynamic>.from(data['meeting'] as Map);
      setState(() {
        _meeting = meeting;
        _titleCtrl.text = meeting['title']?.toString() ?? 'Meeting';
        _syncLocalPrints(meeting);
      });
    } catch (e) {
      setState(() => _status = e.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _syncLocalPrints(Map<String, dynamic> meeting) {
    // Local prints filled during this session enroll; server doesn't return vectors.
    _localPrints = _localPrints
        .where(
          (s) => ((meeting['participants'] as List?) ?? [])
              .any((p) => (p as Map)['id']?.toString() == s.id),
        )
        .toList();
  }

  Future<void> _create() async {
    final names = _nameCtrls.map((c) => c.text.trim()).where((n) => n.isNotEmpty).toList();
    if (names.length < 2) {
      setState(() => _status = 'Kam se kam 2 names add karo');
      return;
    }
    setState(() {
      _busy = true;
      _status = null;
    });
    try {
      final data = await ApiClient.instance.postJson('/api/meetings', {
        'title': _titleCtrl.text.trim(),
        'participants': names,
      });
      setState(() {
        _meeting = Map<String, dynamic>.from(data['meeting'] as Map);
        _localPrints = [];
      });
    } catch (e) {
      setState(() => _status = e.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _openEnrollPopup(
    Map<String, dynamic> participant, {
    bool rerecord = false,
  }) async {
    final meetingId = _meeting?['id']?.toString();
    if (meetingId == null || _busy) return;
    final result = await showEnrollLinePopup(
      context: context,
      meetingId: meetingId,
      participant: participant,
      rerecord: rerecord,
    );
    if (result == null || !mounted) return;
    _localPrints.removeWhere((s) => s.id == result.speaker.id);
    _localPrints.add(result.speaker);
    setState(() {
      _meeting = result.meeting;
      _status = rerecord
          ? '${result.speaker.name} re-recorded ✓\nSuna: "${result.phraseHeard}"'
          : '${result.speaker.name} enrolled ✓\nSuna: "${result.phraseHeard}"';
    });
  }

  List<EnrolledSpeaker> _speakersForLive(Map<String, dynamic> meeting) {
    if (_localPrints.isNotEmpty) return List<EnrolledSpeaker>.from(_localPrints);
    final out = <EnrolledSpeaker>[];
    for (final raw in (meeting['participants'] as List? ?? [])) {
      final p = Map<String, dynamic>.from(raw as Map);
      final vec = (p['voiceprint_vector'] as List? ?? [])
          .map((e) => (e as num).toDouble())
          .toList();
      if (vec.isEmpty) continue;
      out.add(
        EnrolledSpeaker(
          id: p['id'].toString(),
          name: p['name'].toString(),
          voiceprint: Voiceprint(vec),
        ),
      );
    }
    return out;
  }

  Future<void> _goLive() async {
    final id = _meeting?['id']?.toString();
    if (id == null) return;
    setState(() => _busy = true);
    try {
      final data = await ApiClient.instance.postJson('/api/meetings/$id/start', {});
      final meeting = Map<String, dynamic>.from(data['meeting'] as Map);
      final speakers = _speakersForLive(meeting);
      if (speakers.length < 2) {
        setState(() => _status = 'Voiceprints missing — har person ko dubara enroll karo');
        return;
      }
      if (!mounted) return;
      await Navigator.of(context).pushReplacement(
        vedaSmoothRoute(
          MeetingLiveScreen(
            meeting: meeting,
            speakers: speakers,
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
    final participants = ((_meeting?['participants'] as List?) ?? [])
        .map((e) => Map<String, dynamic>.from(e as Map))
        .toList();
    final hasPrints = participants.every(
          (p) => p['enrolled'] == true && ((p['voiceprint_vector'] as List?) ?? []).isNotEmpty,
        ) ||
        (_localPrints.length == participants.length && participants.every((p) => p['enrolled'] == true));
    final ready = _meeting != null && participants.length >= 2 && hasPrints;

    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: const GlassAppBar(title: 'SETUP'),
      body: VedaAtmosphere(
        child: ListView(
          padding: EdgeInsets.fromLTRB(
            20,
            MediaQuery.of(context).padding.top + 80,
            20,
            40,
          ),
          children: [
            Text(
              _meeting == null ? 'Kitne log hain?' : 'Voice enroll',
              style: GoogleFonts.poppins(
                color: Colors.white,
                fontSize: 28,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              _meeting == null
                  ? 'Names add karo, phir har person ki line record hogi.'
                  : 'Har person apni line bole — frequency match ke liye.',
              style: GoogleFonts.poppins(color: Colors.white70, height: 1.35),
            ),
            const SizedBox(height: 14),
            _SetupSteps(
              step: _meeting == null
                  ? 0
                  : (ready ? 2 : 1),
            ),
            const SizedBox(height: 18),
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 320),
              switchInCurve: Curves.easeOutCubic,
              switchOutCurve: Curves.easeInCubic,
              child: _meeting == null
                  ? Column(
                      key: const ValueKey('create'),
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
              TextField(
                controller: _titleCtrl,
                style: GoogleFonts.poppins(color: Colors.white),
                decoration: _dec('Meeting title'),
              ),
              const SizedBox(height: 12),
              ..._nameCtrls.asMap().entries.map((e) {
                return Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: TextField(
                    controller: e.value,
                    style: GoogleFonts.poppins(color: Colors.white),
                    decoration: _dec('Person ${e.key + 1} name'),
                  ),
                );
              }),
              Row(
                children: [
                  if (_nameCtrls.length < 6)
                    TextButton(
                      onPressed: () => setState(() => _nameCtrls.add(TextEditingController())),
                      child: Text('+ Add person', style: GoogleFonts.poppins(color: VedaColors.mist)),
                    ),
                  if (_nameCtrls.length > 2)
                    TextButton(
                      onPressed: () => setState(() {
                        _nameCtrls.removeLast().dispose();
                      }),
                      child: Text('Remove', style: GoogleFonts.poppins(color: Colors.white54)),
                    ),
                ],
              ),
              const SizedBox(height: 10),
              FilledButton(
                onPressed: _busy ? null : _create,
                style: FilledButton.styleFrom(
                  backgroundColor: VedaColors.ember,
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                ),
                child: _busy
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                      )
                    : Text('Continue to voice enroll', style: GoogleFonts.poppins(fontWeight: FontWeight.w700)),
              ),
                      ],
                    )
                  : Column(
                      key: const ValueKey('enroll'),
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
              Text(
                (_meeting!['title'] ?? 'Meeting').toString(),
                style: GoogleFonts.poppins(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 14),
              ...participants.map((p) {
                final enrolled = p['enrolled'] == true;
                final phrase = (p['enroll_phrase'] ?? '').toString();
                return Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: GlassPanel(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(
                              enrolled ? Icons.verified_rounded : Icons.mic_none_rounded,
                              color: enrolled ? VedaColors.mist : Colors.white54,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                p['name']?.toString() ?? '',
                                style: GoogleFonts.poppins(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w700,
                                  fontSize: 16,
                                ),
                              ),
                            ),
                            if (!enrolled)
                              TextButton(
                                onPressed: _busy ? null : () => _openEnrollPopup(p),
                                child: Text(
                                  'Record line',
                                  style: GoogleFonts.poppins(color: VedaColors.glow),
                                ),
                              ),
                          ],
                        ),
                        if (enrolled) ...[
                          if (phrase.isNotEmpty) ...[
                            const SizedBox(height: 6),
                            Text(
                              'Recorded: "$phrase"',
                              style: GoogleFonts.poppins(color: Colors.white54, fontSize: 12.5),
                            ),
                          ],
                          const SizedBox(height: 8),
                          Align(
                            alignment: Alignment.centerLeft,
                            child: OutlinedButton.icon(
                              onPressed: _busy
                                  ? null
                                  : () => _openEnrollPopup(p, rerecord: true),
                              style: OutlinedButton.styleFrom(
                                foregroundColor: VedaColors.glow,
                                side: BorderSide(color: VedaColors.glow.withValues(alpha: 0.5)),
                                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                              ),
                              icon: const Icon(Icons.refresh_rounded, size: 18),
                              label: Text(
                                'Re-record',
                                style: GoogleFonts.poppins(fontWeight: FontWeight.w600),
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                );
              }),
              if (ready) ...[
                const SizedBox(height: 8),
                FilledButton(
                  onPressed: _busy ? null : _goLive,
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFF25D366),
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                  ),
                  child: Text('Start meeting', style: GoogleFonts.poppins(fontWeight: FontWeight.w700, fontSize: 16)),
                ),
              ],
              if ((_meeting?['status'] ?? '') == 'done')
                TextButton(
                  onPressed: () {
                    Navigator.of(context).push(
                      vedaSmoothRoute(
                        MeetingDocumentScreen(meetingId: _meeting!['id'].toString()),
                      ),
                    );
                  },
                  child: Text('Open proof document', style: GoogleFonts.poppins(color: VedaColors.mist)),
                ),
                      ],
                    ),
            ),
            if (_status != null) ...[
              const SizedBox(height: 14),
              Text(_status!, style: GoogleFonts.poppins(color: Colors.white60, height: 1.35)),
            ],
            if (_busy)
              const Padding(
                padding: EdgeInsets.only(top: 16),
                child: Center(child: CircularProgressIndicator(color: Colors.white)),
              ),
          ],
        ),
      ),
    );
  }

  InputDecoration _dec(String label) {
    return InputDecoration(
      labelText: label,
      labelStyle: GoogleFonts.poppins(color: Colors.white70),
      filled: true,
      fillColor: Colors.white.withValues(alpha: 0.08),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide(color: Colors.white.withValues(alpha: 0.2)),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide(color: Colors.white.withValues(alpha: 0.2)),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: const BorderSide(color: VedaColors.glow),
      ),
    );
  }
}

class _SetupSteps extends StatelessWidget {
  const _SetupSteps({required this.step});
  final int step; // 0 names, 1 enroll, 2 ready

  @override
  Widget build(BuildContext context) {
    const labels = ['Names', 'Enroll', 'Live'];
    return Row(
      children: List.generate(labels.length * 2 - 1, (i) {
        if (i.isOdd) {
          final done = step > i ~/ 2;
          return Expanded(
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 280),
              height: 2,
              margin: const EdgeInsets.symmetric(horizontal: 4),
              color: done ? VedaColors.mist : Colors.white24,
            ),
          );
        }
        final idx = i ~/ 2;
        final active = step >= idx;
        return Column(
          children: [
            AnimatedContainer(
              duration: const Duration(milliseconds: 280),
              width: 28,
              height: 28,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: active ? VedaColors.ember : Colors.white12,
                border: Border.all(color: active ? VedaColors.glow : Colors.white24),
              ),
              child: Text(
                '${idx + 1}',
                style: GoogleFonts.poppins(
                  color: Colors.white,
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            const SizedBox(height: 4),
            Text(
              labels[idx],
              style: GoogleFonts.poppins(
                color: active ? Colors.white : Colors.white54,
                fontSize: 11,
                fontWeight: active ? FontWeight.w600 : FontWeight.w400,
              ),
            ),
          ],
        );
      }),
    );
  }
}
