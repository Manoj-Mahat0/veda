import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../core/api_client.dart';
import '../../core/widgets/glass.dart';

class MeetingDocumentScreen extends StatefulWidget {
  const MeetingDocumentScreen({
    super.key,
    required this.meetingId,
    this.initialText,
  });

  final String meetingId;
  final String? initialText;

  @override
  State<MeetingDocumentScreen> createState() => _MeetingDocumentScreenState();
}

class _MeetingDocumentScreenState extends State<MeetingDocumentScreen> {
  String? _text;
  String? _title;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _text = widget.initialText;
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = _text == null;
      _error = null;
    });
    try {
      final data = await ApiClient.instance.getJson('/api/meetings/${widget.meetingId}/document');
      setState(() {
        _text = data['document_text']?.toString() ?? _text ?? '';
        _title = data['title']?.toString();
      });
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
      appBar: GlassAppBar(
        title: 'PROOF',
        actions: [
          IconButton(
            tooltip: 'Copy',
            onPressed: _text == null || _text!.isEmpty
                ? null
                : () async {
                    await Clipboard.setData(ClipboardData(text: _text!));
                    if (!context.mounted) return;
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Document copied')),
                    );
                  },
            icon: const Icon(Icons.copy_rounded, color: Colors.white),
          ),
        ],
      ),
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
              _title ?? 'Meeting proof document',
              style: GoogleFonts.poppins(
                color: Colors.white,
                fontSize: 26,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'Text record of who said what, and when.',
              style: GoogleFonts.poppins(color: Colors.white60),
            ),
            const SizedBox(height: 18),
            if (_loading)
              const Center(child: CircularProgressIndicator(color: Colors.white))
            else if (_error != null && (_text == null || _text!.isEmpty))
              Text(_error!, style: const TextStyle(color: Colors.white70))
            else
              GlassPanel(
                padding: const EdgeInsets.all(16),
                child: SelectableText(
                  _text ?? '',
                  style: GoogleFonts.poppins(
                    color: Colors.white.withValues(alpha: 0.92),
                    fontSize: 13.5,
                    height: 1.45,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
