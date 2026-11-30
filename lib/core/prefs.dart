import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// Central SharedPreferences keys + helpers for VEDA.
class VedaPrefs {
  VedaPrefs._();
  static final VedaPrefs instance = VedaPrefs._();

  static const tokenKey = 'veda_token';
  static const userJsonKey = 'veda_user_json';
  static const emailKey = 'veda_last_email';
  static const periodKey = 'veda_finance_period';
  static const splashSeenKey = 'veda_splash_seen';

  SharedPreferences? _prefs;

  Future<SharedPreferences> get _p async {
    return _prefs ??= await SharedPreferences.getInstance();
  }

  Future<void> setToken(String? token) async {
    final p = await _p;
    if (token == null || token.isEmpty) {
      await p.remove(tokenKey);
    } else {
      await p.setString(tokenKey, token);
    }
  }

  Future<String?> getToken() async {
    final p = await _p;
    return p.getString(tokenKey);
  }

  Future<void> setUser(Map<String, dynamic>? user) async {
    final p = await _p;
    if (user == null) {
      await p.remove(userJsonKey);
    } else {
      await p.setString(userJsonKey, jsonEncode(user));
    }
  }

  Future<Map<String, dynamic>?> getUser() async {
    final p = await _p;
    final raw = p.getString(userJsonKey);
    if (raw == null || raw.isEmpty) return null;
    try {
      return Map<String, dynamic>.from(jsonDecode(raw) as Map);
    } catch (_) {
      return null;
    }
  }

  Future<void> setLastEmail(String? email) async {
    final p = await _p;
    if (email == null || email.isEmpty) {
      await p.remove(emailKey);
    } else {
      await p.setString(emailKey, email);
    }
  }

  Future<String?> getLastEmail() async {
    final p = await _p;
    return p.getString(emailKey);
  }

  Future<void> setPeriod(String period) async {
    final p = await _p;
    await p.setString(periodKey, period);
  }

  Future<String> getPeriod() async {
    final p = await _p;
    return p.getString(periodKey) ?? 'day';
  }

  Future<void> setSplashSeen(bool seen) async {
    final p = await _p;
    await p.setBool(splashSeenKey, seen);
  }

  Future<bool> getSplashSeen() async {
    final p = await _p;
    return p.getBool(splashSeenKey) ?? false;
  }

  Future<void> clearSession() async {
    final p = await _p;
    await p.remove(tokenKey);
    await p.remove(userJsonKey);
  }
}
