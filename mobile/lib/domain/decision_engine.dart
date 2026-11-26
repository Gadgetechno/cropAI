import 'dart:convert';

import 'package:flutter/services.dart';

import 'label_map.dart';

class DecisionRule {
  const DecisionRule({
    required this.diagnosis,
    required this.risk,
    required this.advisoryKey,
    required this.priority,
    required this.showsDiagnosis,
    required this.actions,
  });

  factory DecisionRule.fromJson(Map<String, dynamic> j) => DecisionRule(
        diagnosis: j['diagnosis'] as String,
        risk: j['risk'] as String,
        advisoryKey: j['advisory_key'] as String,
        priority: j['priority'] as int,
        showsDiagnosis: j['shows_diagnosis'] as bool,
        actions: (j['actions'] as List).cast<String>(),
      );

  final String diagnosis;
  final String risk;
  final String advisoryKey;
  final int priority;
  final bool showsDiagnosis;
  final List<String> actions;
}

/// Same transparent table as the backend (shared/decision_rules.json): diagnosis state x risk state.
/// The two signals are never merged into one number.
class DecisionEngine {
  DecisionEngine(this.version, this.diagnosisStates, this.riskStates, this.rules);

  factory DecisionEngine.fromJson(Map<String, dynamic> j) {
    final engine = DecisionEngine(
      j['version'] as String,
      (j['diagnosis_states'] as List).cast<String>(),
      (j['risk_states'] as List).cast<String>(),
      [for (final r in (j['rules'] as List).cast<Map<String, dynamic>>()) DecisionRule.fromJson(r)],
    );
    // Fail at load time (not mid-scan) if the table is incomplete.
    for (final d in engine.diagnosisStates) {
      for (final r in engine.riskStates) {
        if (!engine.rules.any((x) => x.diagnosis == d && x.risk == r)) {
          throw FormatException('decision_rules.json has no rule for $d / $r');
        }
      }
    }
    return engine;
  }

  static Future<DecisionEngine> loadFromAssets() async => DecisionEngine.fromJson(
      jsonDecode(await rootBundle.loadString('assets/shared/decision_rules.json')) as Map<String, dynamic>);

  final String version;
  final List<String> diagnosisStates;
  final List<String> riskStates;
  final List<DecisionRule> rules;

  DecisionRule decide(String diagnosisState, String riskState) {
    for (final r in rules) {
      if (r.diagnosis == diagnosisState && r.risk == riskState) return r;
    }
    throw StateError('No decision rule for $diagnosisState / $riskState');
  }

  /// none | healthy | disease | uncertain. Unknown classes are always "uncertain".
  static String diagnosisState({required bool hasScan, required bool abstained, String? predictedClass, required LabelMap labels}) {
    if (!hasScan) return 'none';
    if (abstained || predictedClass == null) return 'uncertain';
    final c = labels.byCode(predictedClass);
    if (c == null) return 'uncertain';
    return c.isHealthy ? 'healthy' : 'disease';
  }
}
