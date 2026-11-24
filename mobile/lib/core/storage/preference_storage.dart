import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../config/api_config.dart';

export '../config/api_config.dart' show ConnectionMode;

/// Persistent preferences storage across app restarts.
class PreferenceStorage {
  static const String _keyThemeMode = 'vdocs_theme_mode';
  static const String _keyLanguageCode = 'vdocs_language_code';
  static const String _keyBaseUrl = 'vdocs_base_url';
  static const String _keyConnectionMode = 'vdocs_connection_mode';
  static const String _keyHostWifiIp = 'vdocs_host_wifi_ip';
  static const String _keyUserCache = 'vdocs_user_cache';
  static const String _keyLocalDrafts = 'vdocs_local_drafts';
  static const String _keyLocalUploads = 'vdocs_local_uploads';

  /// Gets stored theme mode (system, light, dark).
  static Future<ThemeMode> getThemeMode() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final modeStr = prefs.getString(_keyThemeMode);
      if (modeStr == 'light') return ThemeMode.light;
      if (modeStr == 'dark') return ThemeMode.dark;
    } catch (_) {}
    return ThemeMode.system;
  }

  /// Sets stored theme mode.
  static Future<void> setThemeMode(ThemeMode mode) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final modeStr = mode == ThemeMode.light
          ? 'light'
          : (mode == ThemeMode.dark ? 'dark' : 'system');
      await prefs.setString(_keyThemeMode, modeStr);
    } catch (_) {}
  }

  /// Gets stored language code ('en', 'ta', 'hi').
  static Future<String> getLanguageCode() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final code = prefs.getString(_keyLanguageCode);
      if (code != null && code.isNotEmpty) return code;
    } catch (_) {}
    return 'en';
  }

  /// Sets stored language code.
  static Future<void> setLanguageCode(String code) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_keyLanguageCode, code);
    } catch (_) {}
  }

  /// Gets configured API base URL.
  static Future<String> getBaseUrl() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final url = prefs.getString(_keyBaseUrl);
      if (url != null && url.isNotEmpty) {
        return ApiConfig.normalizeUrl(url);
      }
    } catch (_) {}
    return ApiConfig.baseUrl;
  }

  /// Sets configured API base URL.
  static Future<void> setBaseUrl(String url) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_keyBaseUrl, ApiConfig.normalizeUrl(url));
    } catch (_) {}
  }

  /// Gets connection mode.
  static Future<ConnectionMode> getConnectionMode() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final modeStr = prefs.getString(_keyConnectionMode);
      if (modeStr != null) {
        for (final mode in ConnectionMode.values) {
          if (mode.name == modeStr) return mode;
        }
      }
      final activeUrl = await getBaseUrl();
      return ApiConfig.detectMode(activeUrl);
    } catch (_) {}
    return ConnectionMode.usb;
  }

  /// Saves both connection URL and ConnectionMode.
  static Future<void> setConnectionConfig({
    required String url,
    required ConnectionMode mode,
  }) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_keyBaseUrl, ApiConfig.normalizeUrl(url));
      await prefs.setString(_keyConnectionMode, mode.name);
    } catch (_) {}
  }

  /// Gets saved host Wi-Fi IP address.
  static Future<String> getHostWifiIp() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final ip = prefs.getString(_keyHostWifiIp);
      if (ip != null && ip.isNotEmpty) return ip;
    } catch (_) {}
    return ApiConfig.wifiDefaultHostIp;
  }

  /// Saves host Wi-Fi IP address.
  static Future<void> setHostWifiIp(String ip) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_keyHostWifiIp, ip);
    } catch (_) {}
  }

  /// Gets cached user session JSON.
  static Future<Map<String, dynamic>?> getUserCache() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_keyUserCache);
      if (raw != null && raw.isNotEmpty) {
        return jsonDecode(raw) as Map<String, dynamic>;
      }
    } catch (_) {}
    return null;
  }

  /// Saves user session JSON to local cache.
  static Future<void> saveUserCache(Map<String, dynamic> userJson) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_keyUserCache, jsonEncode(userJson));
    } catch (_) {}
  }

  /// Clears cached user session.
  static Future<void> clearUserCache() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_keyUserCache);
    } catch (_) {}
  }

  /// Gets saved local draft documents JSON.
  static Future<List<Map<String, dynamic>>> getLocalDrafts() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_keyLocalDrafts);
      if (raw != null && raw.isNotEmpty) {
        final decoded = jsonDecode(raw) as List;
        return decoded.map((e) => Map<String, dynamic>.from(e as Map)).toList();
      }
    } catch (_) {}
    return [];
  }

  /// Saves local draft documents.
  static Future<void> saveLocalDrafts(List<Map<String, dynamic>> drafts) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_keyLocalDrafts, jsonEncode(drafts));
    } catch (_) {}
  }

  /// Gets saved local uploaded documents JSON.
  static Future<List<Map<String, dynamic>>> getLocalUploadedDocs() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_keyLocalUploads);
      if (raw != null && raw.isNotEmpty) {
        final decoded = jsonDecode(raw) as List;
        return decoded.map((e) => Map<String, dynamic>.from(e as Map)).toList();
      }
    } catch (_) {}
    return [];
  }

  /// Saves local uploaded documents.
  static Future<void> saveLocalUploadedDocs(List<Map<String, dynamic>> docs) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_keyLocalUploads, jsonEncode(docs));
    } catch (_) {}
  }
}

