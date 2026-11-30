import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';

import '../../core/app_state.dart';
import '../../core/theme.dart';
import '../../core/widgets/glass.dart';
import '../../core/widgets/shimmer_box.dart';
import 'create_user_sheet.dart';

class AdminScreen extends StatefulWidget {
  const AdminScreen({super.key});

  @override
  State<AdminScreen> createState() => _AdminScreenState();
}

class _AdminScreenState extends State<AdminScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<AppState>().loadAdminUsers();
    });
  }

  Future<void> _createUser() async {
    final result = await showCreateUserSheet(context);
    if (result == null || !mounted) return;

    try {
      await context.read<AppState>().adminCreateUser({
        'name': result.name,
        'email': result.email,
        'password': result.password,
        'occupation': result.occupation,
        'role': result.role,
      });
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Created ${result.name.isEmpty ? result.email : result.name}'),
          action: SnackBarAction(
            label: 'OK',
            textColor: VedaColors.glow,
            onPressed: () {},
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: GlassAppBar(
        title: 'Master Admin',
        actions: [
          IconButton(
            tooltip: 'Logout',
            onPressed: () => context.read<AppState>().logout(),
            icon: const Icon(Icons.logout_rounded, color: Colors.white),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: VedaColors.ember,
        foregroundColor: Colors.white,
        onPressed: _createUser,
        icon: const Icon(Icons.person_add_alt_1_rounded),
        label: Text('Create user', style: GoogleFonts.poppins(fontWeight: FontWeight.w600)),
      ),
      body: VedaAtmosphere(
        child: RefreshIndicator(
          color: VedaColors.glow,
          backgroundColor: VedaColors.deep,
          onRefresh: () => context.read<AppState>().loadAdminUsers(),
          child: ListView(
            padding: EdgeInsets.fromLTRB(
              20,
              MediaQuery.of(context).padding.top + 80,
              20,
              100,
            ),
            children: [
              GlassPanel(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Welcome, ${app.user?['name'] ?? 'Admin'}',
                      style: GoogleFonts.poppins(
                        color: Colors.white,
                        fontSize: 22,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Create and manage VEDA user accounts. Users cannot self-register.',
                      style: GoogleFonts.poppins(color: Colors.white70),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 18),
              Text(
                'Users (${app.adminUsers.length})',
                style: GoogleFonts.poppins(
                  color: Colors.white,
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 10),
              if (app.loading && app.adminUsers.isEmpty)
                const ListShimmer(count: 5)
              else if (app.adminUsers.isEmpty)
                GlassPanel(
                  child: Text(
                    'No users yet. Tap Create user.',
                    style: GoogleFonts.poppins(color: Colors.white70),
                  ),
                )
              else
                ...app.adminUsers.map((u) {
                  final isAdmin = u['role'] == 'admin';
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: GlassPanel(
                      opacity: 0.12,
                      radius: 18,
                      padding: const EdgeInsets.all(14),
                      child: Row(
                        children: [
                          CircleAvatar(
                            backgroundColor: (isAdmin ? VedaColors.glow : VedaColors.mist)
                                .withValues(alpha: 0.85),
                            child: Icon(
                              isAdmin ? Icons.shield_rounded : Icons.person_rounded,
                              color: Colors.white,
                              size: 18,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  u['name']?.toString().isNotEmpty == true
                                      ? u['name'].toString()
                                      : 'Unnamed',
                                  style: GoogleFonts.poppins(
                                    color: Colors.white,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                Text(
                                  '${u['email']} · ${u['role']}${u['occupation'] != null ? ' · ${u['occupation']}' : ''}',
                                  style: GoogleFonts.poppins(
                                    color: Colors.white70,
                                    fontSize: 13,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          if (u['id'] != app.user?['id'])
                            IconButton(
                              tooltip: 'Delete',
                              onPressed: () async {
                                try {
                                  await context.read<AppState>().adminDeleteUser(u['id'] as String);
                                } catch (e) {
                                  if (!context.mounted) return;
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(content: Text('$e')),
                                  );
                                }
                              },
                              icon: const Icon(Icons.delete_outline, color: Colors.white70),
                            ),
                        ],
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
