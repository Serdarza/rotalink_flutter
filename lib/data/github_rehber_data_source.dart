import 'package:flutter/foundation.dart' show debugPrint, kDebugMode;
import 'package:http/http.dart' as http;

import '../constants/github_rehber_config.dart';
import '../utils/text_encoding.dart';

/// GitHub Raw üzerinden `rehberler.json` indirme ve sürüm kontrolü.
abstract final class GithubRehberDataSource {
  static const _userAgent = 'RotalinkFlutter/1.0 (https://rotalink.tr)';
  static const _downloadTimeout = Duration(seconds: 30);
  static const _headTimeout = Duration(seconds: 15);

  static Uri get _uri => GithubRehberConfig.uri;

  static Future<String?> fetchRemoteVersion() async {
    try {
      final res = await http
          .head(_uri, headers: const {'User-Agent': _userAgent})
          .timeout(_headTimeout);
      if (res.statusCode != 200) {
        _log('GitHub rehber sürüm kontrolü başarısız: HTTP ${res.statusCode}');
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
      _log('GitHub rehber sürüm kontrolü hatası: $e', st);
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
          'GitHub rehber indirilemedi: HTTP ${res.statusCode} '
          '(${GithubRehberConfig.rawUrl})',
        );
        return null;
      }

      final body = responseText(res).trim();
      if (body.isEmpty) {
        _log('GitHub rehber yanıtı boş.');
        return null;
      }
      return body;
    } catch (e, st) {
      _log('GitHub rehber indirme hatası: $e', st);
      return null;
    }
  }

  static void _log(String message, [StackTrace? st]) {
    debugPrint('[GithubRehberDataSource] $message');
    if (kDebugMode && st != null) debugPrint(st.toString());
  }
}
