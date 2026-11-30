import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../core/api_client.dart';
import '../../core/theme.dart';
import '../../core/widgets/glass.dart';
import '../../core/widgets/shimmer_box.dart';
import 'meeting_document_screen.dart';
import 'meeting_setup_screen.dart';
import 'meeting_transitions.dart';

class MeetingHubScreen extends StatefulWidget {
  const MeetingHubScreen({super.key});

  @override
  State<MeetingHubScreen> createState() => _MeetingHubScreenState();
}

class _MeetingHubScreenState extends State<MeetingHubScreen> {
  bool _loading = true;
  String? _error;
  List<Map<String, dynamic>> _meetings = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final data = await ApiClient.instance.getJson('/api/meetings');
      final list = (data['meetings'] as List? ?? [])
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList();
      setState(() => _meetings = list);
    } catch (e) {
      setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: const GlassAppBar(title: 'MEETINGS'),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: VedaColors.ember,
        foregroundColor: Colors.white,
        onPressed: () async {
          await Navigator.of(context).push(vedaSmoothRoute(const MeetingSetupScreen()));
          await _load();
        },
        icon: const Icon(Icons.group_add_rounded),
        label: Text('New meeting', style: GoogleFonts.poppins(fontWeight: FontWeight.w700)),
      ),
      body: VedaAtmosphere(
        child: RefreshIndicator(
          color: VedaColors.glow,
          backgroundColor: VedaColors.deep,
          onRefresh: _load,
          child: ListView(
            padding: EdgeInsets.fromLTRB(
              20,
              MediaQuery.of(context).padding.top + 80,
              20,
              100,
            ),
            children: [
              Text(
                'Voice-proof meetings',
                style: GoogleFonts.poppins(
                  color: Colors.white,
                  fontSize: 28,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'Enroll 2–3 voices, start the meeting, VEDA matches who spoke and saves a text proof document.',
                style: GoogleFonts.poppins(color: Colors.white70, height: 1.4),
              ),
              const SizedBox(height: 22),
              if (_loading)
                const ListShimmer(count: 4)
              else if (_error != null)
                Text(_error!, style: const TextStyle(color: Colors.white70))
              else if (_meetings.isEmpty)
                Text(
                  'No meetings yet. Tap New meeting to enroll speakers.',
                  style: GoogleFonts.poppins(color: Colors.white60),
                )
              else
                ..._meetings.map((m) {
                  final status = (m['status'] ?? '').toString();
                  final names = ((m['participants'] as List?) ?? [])
                      .map((p) => (p as Map)['name']?.toString() ?? '')
                      .where((n) => n.isNotEmpty)
                      .join(', ');
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(18),
                      onTap: () async {
                        final id = m['id']?.toString();
                        if (id == null) return;
                        if (status == 'done') {
                          await Navigator.of(context).push(
                            vedaSmoothRoute(MeetingDocumentScreen(meetingId: id)),
                          );
                        } else {
                          await Navigator.of(context).push(
                            vedaSmoothRoute(MeetingSetupScreen(existingId: id)),
                          );
                          await _load();
                        }
                      },
                      child: GlassPanel(
                        padding: const EdgeInsets.all(16),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    (m['title'] ?? 'Meeting').toString(),
                                    style: GoogleFonts.poppins(
                                      color: Colors.white,
                                      fontWeight: FontWeight.w700,
                                      fontSize: 17,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    names,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: GoogleFonts.poppins(color: Colors.white60, fontSize: 13),
                                  ),
                                ],
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                              decoration: BoxDecoration(
                                color: status == 'done'
                                    ? VedaColors.mist.withValues(alpha: 0.25)
                                    : VedaColors.ember.withValues(alpha: 0.25),
                                borderRadius: BorderRadius.circular(99),
                              ),
                              child: Text(
                                status.toUpperCase(),
                                style: GoogleFonts.poppins(
                                  color: Colors.white,
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                }),
            ],
          ),
        ),
      ),
    );
  }
}
