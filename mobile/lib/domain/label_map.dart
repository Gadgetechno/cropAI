import 'dart:convert';

import 'package:flutter/services.dart';

class LabelClass {
  const LabelClass(this.index, this.code, this.displayName, this.isHealthy);
  final int index;
  final String code;
  final String displayName;
  final bool isHealthy;
}

class LabelMap {
  LabelMap({required this.cropCode, required this.displayName, required this.version, required this.classes});

  factory LabelMap.fromJson(Map<String, dynamic> j) => LabelMap(
        cropCode: j['crop_code'] as String,
        displayName: j['display_name'] as String,
        version: j['class_map_version'] as String,
        classes: [
          for (final c in (j['classes'] as List).cast<Map<String, dynamic>>())
            LabelClass(c['index'] as int, c['code'] as String, c['display_name'] as String, c['is_healthy'] as bool),
        ]..sort((a, b) => a.index.compareTo(b.index)),
      );

  static Future<LabelMap> loadFromAssets(String cropCode) async => LabelMap.fromJson(
      jsonDecode(await rootBundle.loadString('assets/shared/label_map_$cropCode.json')) as Map<String, dynamic>);

  final String cropCode;
  final String displayName;
  final String version;
  final List<LabelClass> classes;

  List<String> get codes => [for (final c in classes) c.code];

  LabelClass? byCode(String? code) {
    for (final c in classes) {
      if (c.code == code) return c;
    }
    return null;
  }

  String displayNameOf(String? code) => byCode(code)?.displayName ?? code ?? '-';
}
