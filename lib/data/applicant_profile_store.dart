import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

enum ApplicantStatus {
  kurumPersoneli('Kurum Personeli'),
  kamuPersoneli('Kamu Personeli'),
  sivil('Sivil / Misafir');

  const ApplicantStatus(this.label);
  final String label;

  static ApplicantStatus fromName(String? raw) {
    for (final v in values) {
      if (v.name == raw) return v;
    }
    return ApplicantStatus.kamuPersoneli;
  }
}

class ApplicantProfile {
  const ApplicantProfile({
    this.adSoyad = '',
    this.statu = ApplicantStatus.kamuPersoneli,
    this.kurumAdi = '',
    this.telefon = '',
  });

  final String adSoyad;
  final ApplicantStatus statu;
  final String kurumAdi;
  final String telefon;

  bool get isComplete => adSoyad.trim().isNotEmpty && telefon.trim().isNotEmpty;

  ApplicantProfile copyWith({
    String? adSoyad,
    ApplicantStatus? statu,
    String? kurumAdi,
    String? telefon,
  }) => ApplicantProfile(
    adSoyad: adSoyad ?? this.adSoyad,
    statu: statu ?? this.statu,
    kurumAdi: kurumAdi ?? this.kurumAdi,
    telefon: telefon ?? this.telefon,
  );

  Map<String, dynamic> toJson() => {
    'adSoyad': adSoyad.trim(),
    'statu': statu.name,
    'kurumAdi': kurumAdi.trim(),
    'telefon': telefon.trim(),
  };

  factory ApplicantProfile.fromJson(Map<String, dynamic> json) =>
      ApplicantProfile(
        adSoyad: (json['adSoyad'] ?? '').toString().trim(),
        statu: ApplicantStatus.fromName(json['statu']?.toString()),
        kurumAdi: (json['kurumAdi'] ?? '').toString().trim(),
        telefon: (json['telefon'] ?? '').toString().trim(),
      );
}

/// Kullanıcının bir kez kaydettiği başvuru profili (yerel cihazda saklanır).
abstract final class ApplicantProfileStore {
  static const _prefKey = 'rotalink_applicant_profile_v1';

  static Future<ApplicantProfile> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_prefKey);
      if (raw == null || raw.trim().isEmpty) return const ApplicantProfile();
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) {
        return ApplicantProfile.fromJson(decoded);
      }
    } catch (_) {}
    return const ApplicantProfile();
  }

  static Future<void> save(ApplicantProfile profile) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_prefKey, jsonEncode(profile.toJson()));
  }
}
