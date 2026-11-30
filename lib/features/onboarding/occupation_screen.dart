import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';

import '../../core/app_state.dart';
import '../../core/theme.dart';
import '../../core/widgets/glass.dart';

class OccupationScreen extends StatefulWidget {
  const OccupationScreen({super.key});

  @override
  State<OccupationScreen> createState() => _OccupationScreenState();
}

class _OccupationScreenState extends State<OccupationScreen> {
  String? _selected;
  final _customCtrl = TextEditingController();
  bool _saving = false;

  final _options = const [
    ('auto_taxi_driver', 'Auto / Taxi Driver'),
    ('street_vendor', 'Street Vendor'),
    ('construction_worker', 'Construction Worker'),
    ('freelancer', 'Freelancer'),
    ('contractor', 'Contractor'),
    ('general', 'General'),
  ];

  @override
  void dispose() {
    _customCtrl.dispose();
    super.dispose();
  }

  Future<void> _continue() async {
    final occupation = _customCtrl.text.trim().isNotEmpty
        ? _customCtrl.text.trim()
        : _selected;
    if (occupation == null || occupation.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Select or enter an occupation')),
      );
      return;
    }
    setState(() => _saving = true);
    try {
      await context.read<AppState>().setOccupation(occupation);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: const GlassAppBar(title: 'Your work'),
      body: VedaAtmosphere(
        child: ListView(
          padding: EdgeInsets.fromLTRB(
            20,
            MediaQuery.of(context).padding.top + 80,
            20,
            28,
          ),
          children: [
            Text(
              'What best describes your work?',
              style: GoogleFonts.poppins(
                fontSize: 28,
                fontWeight: FontWeight.w700,
                color: Colors.white,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'VEDA personalizes your dashboard. Change anytime without losing records.',
              style: GoogleFonts.poppins(color: Colors.white70),
            ),
            const SizedBox(height: 20),
            ..._options.map((o) {
              final selected = _selected == o.$1;
              return Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: GestureDetector(
                  onTap: () => setState(() {
                    _selected = o.$1;
                    _customCtrl.clear();
                  }),
                  child: GlassPanel(
                    opacity: selected ? 0.28 : 0.12,
                    borderOpacity: selected ? 0.7 : 0.28,
                    padding: const EdgeInsets.all(16),
                    child: Row(
                      children: [
                        Icon(
                          selected ? Icons.check_circle_rounded : Icons.circle_outlined,
                          color: selected ? VedaColors.glow : Colors.white70,
                        ),
                        const SizedBox(width: 12),
                        Text(
                          o.$2,
                          style: GoogleFonts.poppins(
                            color: Colors.white,
                            fontWeight: FontWeight.w600,
                            fontSize: 16,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            }),
            const SizedBox(height: 8),
            GlassPanel(
              child: TextField(
                controller: _customCtrl,
                style: const TextStyle(color: Colors.white),
                decoration: InputDecoration(
                  labelText: 'Or create a custom occupation',
                  labelStyle: GoogleFonts.poppins(color: Colors.white70),
                  border: InputBorder.none,
                ),
                onChanged: (_) => setState(() => _selected = null),
              ),
            ),
            const SizedBox(height: 24),
            FilledButton(
              onPressed: _saving ? null : _continue,
              style: FilledButton.styleFrom(
                backgroundColor: VedaColors.ember,
                padding: const EdgeInsets.symmetric(vertical: 16),
              ),
              child: _saving
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                    )
                  : const Text('Continue'),
            ),
          ],
        ),
      ),
    );
  }
}
