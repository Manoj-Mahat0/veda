import 'package:flutter/foundation.dart';

import 'api_client.dart';
import 'prefs.dart';

class AppState extends ChangeNotifier {
  Map<String, dynamic>? user;
  Map<String, dynamic>? financeSummary;
  List<Map<String, dynamic>> transactions = [];
  List<Map<String, dynamic>> adminUsers = [];
  bool loading = false;
  bool splashDone = false;
  String? error;
  String financePeriod = 'day';
  String? rememberedEmail;

  bool get isAdmin => user?['role']?.toString() == 'admin';

  bool get needsOnboarding =>
      user != null &&
      !isAdmin &&
      (user!['occupation'] == null || user!['occupation'].toString().isEmpty);

  void completeSplash() {
    splashDone = true;
    VedaPrefs.instance.setSplashSeen(true);
    notifyListeners();
  }

  Future<void> bootstrap() async {
    rememberedEmail = await VedaPrefs.instance.getLastEmail();
    financePeriod = await VedaPrefs.instance.getPeriod();
    final splashSeen = await VedaPrefs.instance.getSplashSeen();
    if (splashSeen) splashDone = true;

    await ApiClient.instance.loadToken();
    // Instant UI from cache while /me refreshes
    user = await VedaPrefs.instance.getUser();
    if (user != null) notifyListeners();

    if (!ApiClient.instance.isLoggedIn) {
      user = null;
      await VedaPrefs.instance.setUser(null);
      return;
    }
    try {
      await refreshMe();
    } catch (_) {
      await ApiClient.instance.setToken(null);
      await VedaPrefs.instance.clearSession();
      user = null;
      notifyListeners();
    }
  }

  Future<void> refreshMe() async {
    final data = await ApiClient.instance.getJson('/api/auth/me');
    user = Map<String, dynamic>.from(data['user'] as Map);
    await VedaPrefs.instance.setUser(user);
    notifyListeners();
  }

  Future<void> login(String email, String password) async {
    loading = true;
    error = null;
    notifyListeners();
    try {
      final data = await ApiClient.instance.postJson('/api/auth/login', {
        'email': email,
        'password': password,
      });
      await ApiClient.instance.setToken(data['token'] as String);
      user = Map<String, dynamic>.from(data['user'] as Map);
      await VedaPrefs.instance.setUser(user);
      await VedaPrefs.instance.setLastEmail(email.trim());
      rememberedEmail = email.trim();
    } catch (e) {
      error = e.toString();
      rethrow;
    } finally {
      loading = false;
      notifyListeners();
    }
  }

  Future<void> setOccupation(String occupation) async {
    final data = await ApiClient.instance.patchJson('/api/profile', {
      'occupation': occupation,
    });
    user = Map<String, dynamic>.from(data['user'] as Map);
    await VedaPrefs.instance.setUser(user);
    notifyListeners();
  }

  Future<void> logout() async {
    await ApiClient.instance.setToken(null);
    await VedaPrefs.instance.clearSession();
    user = null;
    financeSummary = null;
    transactions = [];
    adminUsers = [];
    notifyListeners();
  }

  Future<void> setFinancePeriod(String period) async {
    financePeriod = period;
    await VedaPrefs.instance.setPeriod(period);
    notifyListeners();
    await loadDashboard(period: period);
  }

  Future<void> loadDashboard({String? period}) async {
    final p = period ?? financePeriod;
    financePeriod = p;
    loading = true;
    error = null;
    notifyListeners();
    try {
      final summary = await ApiClient.instance.getJson('/api/finance/summary', {
        'period': p,
      });
      financeSummary = summary;
      final list = await ApiClient.instance.getJson('/api/transactions');
      transactions = (list['transactions'] as List)
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList();
      await VedaPrefs.instance.setPeriod(p);
    } catch (e) {
      error = e.toString();
    } finally {
      loading = false;
      notifyListeners();
    }
  }

  Future<void> confirmEntries(List<Map<String, dynamic>> entries) async {
    await ApiClient.instance.postJson('/api/transactions/confirm', {
      'entries': entries,
    });
    await loadDashboard();
  }

  Future<void> createTransaction(Map<String, dynamic> body) async {
    await ApiClient.instance.postJson('/api/transactions', body);
    await loadDashboard();
  }

  Future<void> deleteTransaction(String id) async {
    await ApiClient.instance.deleteJson('/api/transactions/$id');
    await loadDashboard();
  }

  Future<void> loadAdminUsers() async {
    loading = true;
    error = null;
    notifyListeners();
    try {
      final data = await ApiClient.instance.getJson('/api/admin/users');
      adminUsers = (data['users'] as List)
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList();
    } catch (e) {
      error = e.toString();
    } finally {
      loading = false;
      notifyListeners();
    }
  }

  Future<void> adminCreateUser(Map<String, dynamic> body) async {
    await ApiClient.instance.postJson('/api/admin/users', body);
    await loadAdminUsers();
  }

  Future<void> adminDeleteUser(String id) async {
    await ApiClient.instance.deleteJson('/api/admin/users/$id');
    await loadAdminUsers();
  }
}
