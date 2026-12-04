import 'package:flutter/foundation.dart' show debugPrint, kDebugMode;
import 'package:http/http.dart' as http;

import '../constants/github_rezervasyon_config.dart';
import '../utils/text_encoding.dart';

abstract final class GithubRezervasyonDataSource {
  static const _userAgent = 'RotalinkFlutter/1.0 (https://rotalink.tr)';
  static const _downloadTimeout = Duration(seconds: 45);
  static const _headTimeout = Duration(seconds: 20);

  static Uri get _uri => GithubRezervasyonConfig.uri;

  static Future<String?> fetchRemoteVersion() async {
    try {
      final res = await http
          .head(_uri, headers: const {'User-Agent': _userAgent})
          .timeout(_headTimeout);
      if (res.statusCode != 200) {
        _log('Rezervasyon sürüm kontrolü başarısız: HTTP ${res.statusCode}');
        return null;
      }
      final etag = res.headers['etag']?.trim();
      if (etag != null && etag.isNotEmpty) return etag;
      final lastMod = res.headers['last-modified']?.trim();
      final length = res.headers['content-length']?.trim();
      if (lastMod != null && lastMod.isNotEmpty) {
        return length != null ? '$lastMod|$length' : lastMod;
      }
      return length;
    } catch (e, st) {
      _log('Rezervasyon sürüm kontrolü hatası: $e', st);
      return null;
    }
  }

  static Future<String?> fetchFromGitHub() async {
    try {
      final res = await http
          .get(_uri, headers: const {'User-Agent': _userAgent})
          .timeout(_downloadTimeout);
      if (res.statusCode != 200) {
        _log(
          'Rezervasyon verisi indirilemedi: HTTP ${res.statusCode} '
          '(${GithubRezervasyonConfig.rawUrl})',
        );
        return null;
      }
      final body = responseText(res).trim();
      if (body.isEmpty) {
        _log('Rezervasyon yanıtı boş.');
        return null;
      }
      return body;
    } catch (e, st) {
      _log('Rezervasyon indirme hatası: $e', st);
      return null;
    }
  }

  static void _log(String message, [StackTrace? st]) {
    debugPrint('[GithubRezervasyonDataSource] $message');
    if (kDebugMode && st != null) debugPrint(st.toString());
  }
}
