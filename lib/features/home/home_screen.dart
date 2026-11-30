import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../core/app_state.dart';
import '../../core/theme.dart';
import '../../core/widgets/glass.dart';
import '../../core/widgets/shimmer_box.dart';
import '../ledger/ledger_screen.dart';
import '../meeting/meeting_hub_screen.dart';
import '../meeting/meeting_transitions.dart';
import '../voice/voice_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final app = context.read<AppState>();
      app.loadDashboard(period: app.financePeriod);
    });
  }

  Future<void> _reload() async {
    await context.read<AppState>().loadDashboard();
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final period = app.financePeriod;
    final summary = app.financeSummary;
    final currency = NumberFormat.currency(locale: 'en_IN', symbol: '₹');
    final occupation =
        (app.user?['occupation'] ?? 'general').toString().replaceAll('_', ' ');
    final name = (app.user?['name'] ?? '').toString().trim();

    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: GlassAppBar(
        title: 'VEDA',
        actions: [
          IconButton(
            tooltip: 'Meetings',
            onPressed: () {
              Navigator.of(context).push(vedaSmoothRoute(const MeetingHubScreen()));
            },
            icon: const Icon(Icons.groups_rounded, color: Colors.white),
          ),
          IconButton(
            tooltip: 'Ledger',
            onPressed: () async {
              await Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const LedgerScreen()),
              );
              await _reload();
            },
            icon: const Icon(Icons.receipt_long_rounded, color: Colors.white),
          ),
          IconButton(
            tooltip: 'Logout',
            onPressed: () => context.read<AppState>().logout(),
            icon: const Icon(Icons.logout_rounded, color: Colors.white),
          ),
        ],
      ),
      floatingActionButtonLocation: FloatingActionButtonLocation.centerFloat,
      floatingActionButton: _SpeakFab(
        onPressed: () async {
          await Navigator.of(context).push(
            MaterialPageRoute(builder: (_) => const VoiceScreen()),
          );
          await _reload();
        },
      ),
      body: VedaAtmosphere(
        child: RefreshIndicator(
          color: VedaColors.glow,
          backgroundColor: VedaColors.deep,
          onRefresh: _reload,
          child: ListView(
            padding: EdgeInsets.fromLTRB(
              22,
              MediaQuery.of(context).padding.top + 78,
              22,
              120,
            ),
            children: [
              Text(
                name.isEmpty ? 'Welcome' : 'Hello, $name',
                style: GoogleFonts.poppins(
                  fontSize: 32,
                  fontWeight: FontWeight.w800,
                  color: Colors.white,
                  height: 1.05,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'Your $occupation companion for today',
                style: GoogleFonts.poppins(
                  color: Colors.white.withValues(alpha: 0.7),
                  fontSize: 15,
                ),
              ),
              const SizedBox(height: 16),
              InkWell(
                onTap: () {
                  Navigator.of(context).push(vedaSmoothRoute(const MeetingHubScreen()));
                },
                borderRadius: BorderRadius.circular(16),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: Colors.white.withValues(alpha: 0.18)),
                    color: Colors.white.withValues(alpha: 0.08),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.groups_rounded, color: VedaColors.mist),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'Voice meetings — who said what, when',
                          style: GoogleFonts.poppins(color: Colors.white, fontWeight: FontWeight.w600),
                        ),
                      ),
                      const Icon(Icons.chevron_right_rounded, color: Colors.white54),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 22),
              _PeriodTabs(
                period: period,
                onChanged: (p) => context.read<AppState>().setFinancePeriod(p),
              ),
              const SizedBox(height: 22),
              if (app.loading && summary == null)
                const HomeShimmer()
              else if (app.error != null && summary == null)
                GlassPanel(
                  child: Text(app.error!, style: const TextStyle(color: Colors.white)),
                )
              else ...[
                // Hero remaining — not a card wall
                Text(
                  'Remaining',
                  style: GoogleFonts.poppins(
                    color: VedaColors.mist,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 0.6,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  currency.format((summary?['remaining'] ?? 0) as num),
                  style: GoogleFonts.poppins(
                    fontSize: 48,
                    fontWeight: FontWeight.w800,
                    color: Colors.white,
                    height: 1.05,
                    letterSpacing: -0.5,
                  ),
                ),
                const SizedBox(height: 18),
                Row(
                  children: [
                    Expanded(
                      child: _PlainStat(
                        label: 'Income',
                        value: currency.format((summary?['income'] ?? 0) as num),
                        color: VedaColors.mist,
                      ),
                    ),
                    Container(
                      width: 1,
                      height: 44,
                      color: Colors.white.withValues(alpha: 0.16),
                    ),
                    Expanded(
                      child: _PlainStat(
                        label: 'Expenses',
                        value: currency.format((summary?['expense'] ?? 0) as num),
                        color: VedaColors.ember,
                        alignEnd: true,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 28),
                Text(
                  'Recent',
                  style: GoogleFonts.poppins(
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                    color: Colors.white,
                  ),
                ),
                const SizedBox(height: 12),
                if (app.transactions.isEmpty)
                  Text(
                    'Nothing saved yet. Speak to VEDA to add your first entry.',
                    style: GoogleFonts.poppins(
                      color: Colors.white.withValues(alpha: 0.65),
                      height: 1.4,
                    ),
                  )
                else
                  ...app.transactions.take(8).map((tx) {
                    final isIncome = tx['type'] == 'income';
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 14),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            width: 10,
                            height: 10,
                            margin: const EdgeInsets.only(top: 6),
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: isIncome ? VedaColors.mist : VedaColors.ember,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  '${isIncome ? 'Income' : 'Expense'}  ·  ${currency.format(tx['amount'] as num)}',
                                  style: GoogleFonts.poppins(
                                    color: Colors.white,
                                    fontWeight: FontWeight.w600,
                                    fontSize: 15,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  '${tx['category'] ?? 'general'}${(tx['description'] ?? '').toString().isEmpty ? '' : ' · ${tx['description']}'}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: GoogleFonts.poppins(
                                    color: Colors.white.withValues(alpha: 0.55),
                                    fontSize: 13,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    );
                  }),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _PlainStat extends StatelessWidget {
  const _PlainStat({
    required this.label,
    required this.value,
    required this.color,
    this.alignEnd = false,
  });

  final String label;
  final String value;
  final Color color;
  final bool alignEnd;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(left: alignEnd ? 16 : 0, right: alignEnd ? 0 : 16),
      child: Column(
        crossAxisAlignment: alignEnd ? CrossAxisAlignment.end : CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: GoogleFonts.poppins(color: color, fontWeight: FontWeight.w600, fontSize: 13),
          ),
          const SizedBox(height: 4),
          Text(
            value,
            style: GoogleFonts.poppins(
              color: Colors.white,
              fontWeight: FontWeight.w700,
              fontSize: 20,
            ),
          ),
        ],
      ),
    );
  }
}

class _PeriodTabs extends StatelessWidget {
  const _PeriodTabs({required this.period, required this.onChanged});
  final String period;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: ['day', 'week', 'month'].map((p) {
        final selected = period == p;
        return Padding(
          padding: const EdgeInsets.only(right: 18),
          child: InkWell(
            onTap: () => onChanged(p),
            borderRadius: BorderRadius.circular(8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  p[0].toUpperCase() + p.substring(1),
                  style: GoogleFonts.poppins(
                    color: selected ? Colors.white : Colors.white54,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                    fontSize: 15,
                  ),
                ),
                const SizedBox(height: 6),
                AnimatedContainer(
                  duration: const Duration(milliseconds: 220),
                  height: 2.5,
                  width: selected ? 28 : 0,
                  decoration: BoxDecoration(
                    color: VedaColors.glow,
                    borderRadius: BorderRadius.circular(99),
                  ),
                ),
              ],
            ),
          ),
        );
      }).toList(),
    );
  }
}

class _SpeakFab extends StatefulWidget {
  const _SpeakFab({required this.onPressed});
  final VoidCallback onPressed;

  @override
  State<_SpeakFab> createState() => _SpeakFabState();
}

class _SpeakFabState extends State<_SpeakFab> with SingleTickerProviderStateMixin {
  late final AnimationController _pulse;

  @override
  void initState() {
    super.initState();
    _pulse = AnimationController(vsync: this, duration: const Duration(milliseconds: 1600))
      ..repeat(reverse: true);
  }

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ScaleTransition(
      scale: Tween(begin: 1.0, end: 1.05).animate(
        CurvedAnimation(parent: _pulse, curve: Curves.easeInOut),
      ),
      child: FloatingActionButton.extended(
        backgroundColor: VedaColors.ember,
        foregroundColor: Colors.white,
        elevation: 12,
        extendedPadding: const EdgeInsets.symmetric(horizontal: 22),
        onPressed: widget.onPressed,
        icon: const Icon(Icons.mic_rounded),
        label: Text(
          'Speak to VEDA',
          style: GoogleFonts.poppins(fontWeight: FontWeight.w700, letterSpacing: 0.2),
        ),
      ),
    );
  }
}
