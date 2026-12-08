import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import 'medication.dart';

/// test.html의 localStorage 대신 휴대폰 안에 저장한다.
/// 앱을 껐다 켜도 남는다 (앱을 지우면 함께 지워진다).
class MedStorage {
  static const _medsKey = 'meds';
  static const _takenKey = 'taken';

  Future<List<Medication>> load() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_medsKey);
    if (raw == null || raw.isEmpty) return [];
    try {
      final list = jsonDecode(raw) as List;
      return list
          .map((e) => Medication.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList();
    } catch (_) {
      // 저장된 값이 깨졌으면 빈 목록으로 시작한다.
      return [];
    }
  }

  Future<void> save(List<Medication> meds) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
        _medsKey, jsonEncode(meds.map((m) => m.toJson()).toList()));
  }

  Future<TakenLog> loadTaken() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_takenKey);
    if (raw == null || raw.isEmpty) return {};
    try {
      final map = jsonDecode(raw) as Map;
      return {
        for (final e in map.entries)
          e.key as String: Map<String, String>.from(
              (e.value as Map).map((k, v) => MapEntry(k.toString(), v.toString()))),
      };
    } catch (_) {
      return {};
    }
  }

  Future<void> saveTaken(TakenLog log) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_takenKey, jsonEncode(log));
  }
}
