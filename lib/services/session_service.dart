import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:webview_flutter/webview_flutter.dart';

/// Persists non-HttpOnly cookies and login state in encrypted device storage
/// so sessions survive app restarts and OS memory pressure.
/// HttpOnly cookies (such as PHP session / remember-me tokens) are also
/// persisted by the platform cookie store and flushed to disk on Android.
class SessionService {
  SessionService._();

  static const String _cookieStorageKey = 'sim_saved_cookies_v1';
  static const String _baseDomain = 'solarindiamart.com';

  static const FlutterSecureStorage _storage = FlutterSecureStorage(
    aOptions: AndroidOptions(),
    iOptions: IOSOptions(
      accessibility: KeychainAccessibility.first_unlock,
    ),
  );

  /// Saves a raw `document.cookie` string (`k1=v1; k2=v2`) into secure storage.
  static Future<void> saveDocumentCookies(String rawCookieString) async {
    final cleaned = rawCookieString
        .replaceAll('"', '')
        .trim();
    if (cleaned.isEmpty) return;

    // Merge with any previously saved cookies so partial updates don't wipe keys.
    final merged = <String, String>{};
    final existing = await _storage.read(key: _cookieStorageKey);
    if (existing != null && existing.isNotEmpty) {
      _parseCookiePairs(existing, merged);
    }
    _parseCookiePairs(cleaned, merged);

    if (merged.isEmpty) return;
    final serialized = merged.entries.map((e) => '${e.key}=${e.value}').join('; ');
    await _storage.write(key: _cookieStorageKey, value: serialized);
  }

  /// Restores saved cookies into the WebView CookieManager before initial load.
  static Future<void> restoreCookies(WebViewCookieManager cookieManager) async {
    final saved = await _storage.read(key: _cookieStorageKey);
    if (saved == null || saved.isEmpty) return;

    final map = <String, String>{};
    _parseCookiePairs(saved, map);

    for (final entry in map.entries) {
      await cookieManager.setCookie(
        WebViewCookie(
          name: entry.key,
          value: entry.value,
          domain: _baseDomain,
          path: '/',
        ),
      );
    }
  }

  /// Clears stored cookies when the user explicitly logs out.
  static Future<void> clearSession(WebViewCookieManager cookieManager) async {
    await _storage.delete(key: _cookieStorageKey);
    await cookieManager.clearCookies();
  }

  static void _parseCookiePairs(String raw, Map<String, String> out) {
    for (final part in raw.split(';')) {
      final trimmed = part.trim();
      if (trimmed.isEmpty) continue;
      final eqIndex = trimmed.indexOf('=');
      if (eqIndex <= 0) continue;
      final key = trimmed.substring(0, eqIndex).trim();
      final value = trimmed.substring(eqIndex + 1).trim();
      if (key.isNotEmpty) {
        out[key] = value;
      }
    }
  }
}
