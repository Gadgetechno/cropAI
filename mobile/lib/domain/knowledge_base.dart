import 'dart:convert';

import 'package:flutter/services.dart';

class SourceRef {
  const SourceRef({required this.title, required this.org, required this.url});
  factory SourceRef.fromJson(Map<String, dynamic> j) => SourceRef(
        title: j['title'] as String,
        org: j['org'] as String,
        url: j['url'] as String,
      );
  final String title;
  final String org;
  final String url;
}

class DiseaseInfo {
  const DiseaseInfo({
    required this.code,
    required this.name,
    required this.affectedCrops,
    required this.overview,
    required this.symptoms,
    required this.causalAgent,
    required this.causalType,
    required this.environmentalConditions,
    required this.spread,
    required this.cropManagement,
    required this.biologicalOrCultural,
    required this.precautions,
    required this.cropRotation,
    required this.sanitation,
    required this.irrigation,
    required this.resistantVarieties,
    required this.immediateAction,
    required this.longTermAction,
    required this.expertTrigger,
    required this.sources,
  });

  factory DiseaseInfo.fromJson(String code, Map<String, dynamic> j) {
    final c = j['causes'] as Map<String, dynamic>;
    final tr = j['treatment'] as Map<String, dynamic>;
    final p = j['prevention'] as Map<String, dynamic>;
    final r = j['recommendations'] as Map<String, dynamic>;
    return DiseaseInfo(
      code: code,
      name: j['disease_name'] as String,
      affectedCrops: (j['affected_crops'] as List).cast<String>(),
      overview: j['overview'] as String,
      symptoms: (j['symptoms'] as List).cast<String>(),
      causalAgent: c['agent'] as String,
      causalType: c['type'] as String,
      environmentalConditions: c['environmental_conditions'] as String,
      spread: c['spread'] as String,
      cropManagement: (tr['crop_management'] as List).cast<String>(),
      biologicalOrCultural: (tr['biological_or_cultural'] as List).cast<String>(),
      precautions: tr['precautions'] as String,
      cropRotation: p['crop_rotation'] as String,
      sanitation: p['sanitation'] as String,
      irrigation: p['irrigation'] as String,
      resistantVarieties: p['resistant_varieties'] as String,
      immediateAction: r['immediate'] as String,
      longTermAction: r['long_term'] as String,
      expertTrigger: r['expert_trigger'] as String,
      sources: [for (final s in (j['sources'] as List).cast<Map<String, dynamic>>()) SourceRef.fromJson(s)],
    );
  }

  final String code;
  final String name;
  final List<String> affectedCrops;
  final String overview;
  final List<String> symptoms;
  final String causalAgent;
  final String causalType;
  final String environmentalConditions;
  final String spread;
  final List<String> cropManagement;
  final List<String> biologicalOrCultural;
  final String precautions;
  final String cropRotation;
  final String sanitation;
  final String irrigation;
  final String resistantVarieties;
  final String immediateAction;
  final String longTermAction;
  final String expertTrigger;
  final List<SourceRef> sources;
}

class AssistantAnswer {
  const AssistantAnswer({
    required this.reply,
    required this.topic,
    required this.sources,
    required this.followUpQuestions,
    required this.disclaimer,
  });

  final String reply;
  final String topic;
  final List<SourceRef> sources;
  final List<String> followUpQuestions;
  final String disclaimer;
}

class KnowledgeBase {
  KnowledgeBase({required this.version, required this.disclaimer, required this.diseases, required this.generalTopics});

  factory KnowledgeBase.fromJson(Map<String, dynamic> j) {
    final rawDiseases = (j['diseases'] as Map<String, dynamic>?) ?? const {};
    final parsed = <String, DiseaseInfo>{
      for (final e in rawDiseases.entries) e.key: DiseaseInfo.fromJson(e.key, e.value as Map<String, dynamic>),
    };
    return KnowledgeBase(
      version: j['version'] as String,
      disclaimer: j['disclaimer'] as String,
      diseases: parsed,
      generalTopics: (j['general_topics'] as List).cast<Map<String, dynamic>>(),
    );
  }

  static Future<KnowledgeBase> loadFromAssets() async => KnowledgeBase.fromJson(
      jsonDecode(await rootBundle.loadString('assets/shared/knowledge_base.json')) as Map<String, dynamic>);

  final String version;
  final String disclaimer;
  final Map<String, DiseaseInfo> diseases;
  final List<Map<String, dynamic>> generalTopics;

  DiseaseInfo? byCode(String? code) => code == null ? null : diseases[code];

  /// Offline RAG retrieval matching the backend's `rag_assistant.py` logic.
  AssistantAnswer answerOffline({
    required String message,
    String cropCode = 'tomato',
    String? predictedClass,
    double? confidence,
    bool? abstained,
    String? riskLevel,
    List<Map<String, String>> history = const [],
  }) {
    final msgL = message.toLowerCase();
    final tokens = RegExp(r'[a-z0-9]+').allMatches(msgL).map((m) => m.group(0)!).toSet();

    String? diseaseCode;
    for (final e in diseases.entries) {
      final short = e.key.replaceFirst('tomato_', '').replaceAll('_', ' ');
      if (msgL.contains(short) || msgL.contains(e.value.name.toLowerCase())) {
        diseaseCode = e.key;
        break;
      }
    }
    if (diseaseCode == null && predictedClass != null && abstained != true && diseases.containsKey(predictedClass)) {
      diseaseCode = predictedClass;
    }
    if (diseaseCode == null) {
      for (final turn in history.reversed) {
        final txt = (turn['content'] ?? '').toLowerCase();
        for (final e in diseases.entries) {
          final short = e.key.replaceFirst('tomato_', '').replaceAll('_', ' ');
          if (txt.contains(short) || txt.contains(e.value.name.toLowerCase())) {
            diseaseCode = e.key;
            break;
          }
        }
        if (diseaseCode != null) break;
      }
    }

    Map<String, dynamic>? general;
    var bestScore = 0;
    for (final t in generalTopics) {
      final kw = <String>{
        for (final k in (t['keywords'] as List).cast<String>()) k.toLowerCase(),
      };
      final score = tokens.intersection(kw).length;
      if (score > bestScore) {
        bestScore = score;
        general = t;
      }
    }

    if (abstained == true && diseaseCode == null && general == null) {
      return AssistantAnswer(
        reply: 'The scanned leaf image had low confidence or image-quality issues, so I cannot reliably '
            'identify a disease from it.\n\n'
            'Recommended Next Steps:\n'
            '• Retake a clear, well-lit photo of a single leaf filling most of the frame.\n'
            '• Avoid glare, shadows, and blur.\n'
            '• Or describe the symptoms directly (e.g., concentric brown spots, white mold underneath, yellow curling).',
        topic: 'uncertain_diagnosis',
        sources: const [
          SourceRef(title: 'National Centre for Integrated Pest Management', org: 'ICAR-NCIPM', url: 'https://ncipm.icar.gov.in/')
        ],
        followUpQuestions: const [
          'What are common tomato diseases?',
          'How does irrigation affect leaf diseases?',
          'How does Integrated Pest Management (IPM) work?',
        ],
        disclaimer: disclaimer,
      );
    }

    if (diseaseCode != null && diseases.containsKey(diseaseCode)) {
      final d = diseases[diseaseCode]!;
      final intent = _intent(tokens);
      final buf = StringBuffer();
      if (confidence != null && diseaseCode == predictedClass) {
        if (confidence >= 0.75) {
          buf.writeln('${d.name} (Model confidence: ${(confidence * 100).toStringAsFixed(1)}% — High).');
        } else if (confidence >= 0.50) {
          buf.writeln('Probable ${d.name} (Model confidence: ${(confidence * 100).toStringAsFixed(1)}% — Moderate). '
              'Please verify symptoms closely or consult a local agronomist.');
        }
      }
      if (riskLevel != null && riskLevel != 'unavailable') {
        buf.writeln('Current Weather Risk: ${riskLevel[0].toUpperCase()}${riskLevel.substring(1)}.');
      }
      if (intent == 'full' || intent == 'symptoms') {
        buf.writeln('\nA. Disease Overview\n${d.overview}');
        buf.writeln('Common Symptoms:');
        for (final s in d.symptoms) {
          buf.writeln('• $s');
        }
      }
      if (intent == 'full' || intent == 'causes') {
        buf.writeln('\nB. Causes & Spread');
        buf.writeln('• Causal Agent: ${d.causalAgent} (${d.causalType})');
        buf.writeln('• Conditions: ${d.environmentalConditions}');
        buf.writeln('• Spread: ${d.spread}');
      }
      if (intent == 'full' || intent == 'treatment') {
        buf.writeln('\nC. Evidence-Based Treatment & Management');
        for (final x in [...d.cropManagement, ...d.biologicalOrCultural]) {
          buf.writeln('• $x');
        }
        buf.writeln('• Precautions: ${d.precautions}');
      }
      if (intent == 'full' || intent == 'prevention') {
        buf.writeln('\nD. Prevention');
        buf.writeln('• Crop Rotation: ${d.cropRotation}');
        buf.writeln('• Sanitation: ${d.sanitation}');
        buf.writeln('• Irrigation: ${d.irrigation}');
        buf.writeln('• Resistant Varieties: ${d.resistantVarieties}');
      }
      if (intent == 'full' || intent == 'recommendations') {
        buf.writeln('\nE. Recommended Next Steps');
        buf.writeln('• Immediate: ${d.immediateAction}');
        buf.writeln('• Long-term: ${d.longTermAction}');
        buf.writeln('• When to Contact an Expert: ${d.expertTrigger}');
      }
      return AssistantAnswer(
        reply: buf.toString().trim(),
        topic: d.code,
        sources: d.sources,
        followUpQuestions: [
          'How do I treat ${d.name}?',
          'How can I prevent ${d.name} in the future?',
          'What causes ${d.name}?',
        ],
        disclaimer: disclaimer,
      );
    }

    if (general != null) {
      final pts = (general['points'] as List).cast<String>();
      final reply = '${general['title']}\n\n${general['summary']}\n\n${pts.map((p) => '• $p').join('\n')}';
      return AssistantAnswer(
        reply: reply,
        topic: general['id'] as String,
        sources: [for (final s in (general['sources'] as List).cast<Map<String, dynamic>>()) SourceRef.fromJson(s)],
        followUpQuestions: const [
          'How do I prevent tomato late blight?',
          'What are the signs of yellow leaf curl virus?',
          'How does irrigation affect leaf diseases?',
        ],
        disclaimer: disclaimer,
      );
    }

    return AssistantAnswer(
      reply: 'I could not find verified extension guidance in my current knowledge base (focused on $cropCode '
          'diseases and general IPM/soil/irrigation practices) for that question.\n\n'
          'To avoid guessing, try asking about a specific tomato disease (early blight, late blight, bacterial spot, '
          'leaf mold, septoria, spider mites, TYLCV, mosaic virus) or consult your local Krishi Vigyan Kendra (KVK).',
      topic: 'out_of_scope',
      sources: const [
        SourceRef(title: 'ICAR Krishi Vigyan Kendra (KVK) Portal', org: 'ICAR', url: 'https://kvk.icar.gov.in/'),
      ],
      followUpQuestions: const [
        'How do I prevent tomato late blight?',
        'How does Integrated Pest Management (IPM) work?',
        'What soil pH and nutrients does tomato need?',
      ],
      disclaimer: disclaimer,
    );
  }

  static String _intent(Set<String> t) {
    if (t.intersection({'treat', 'treatment', 'cure', 'spray', 'control', 'manage', 'management', 'medicine', 'fungicide', 'remedy'}).isNotEmpty) {
      return 'treatment';
    }
    if (t.intersection({'prevent', 'prevention', 'avoid', 'future', 'protect', 'rotation', 'resistant'}).isNotEmpty) {
      return 'prevention';
    }
    if (t.intersection({'cause', 'causes', 'why', 'reason', 'spread', 'transmit', 'vector', 'fungus', 'bacteria', 'virus'}).isNotEmpty) {
      return 'causes';
    }
    if (t.intersection({'symptom', 'symptoms', 'sign', 'signs', 'look', 'looks', 'spot', 'spots', 'identify'}).isNotEmpty) {
      return 'symptoms';
    }
    if (t.intersection({'recommend', 'recommendation', 'recommendations', 'next', 'action', 'actions', 'now', 'immediately', 'do'}).isNotEmpty) {
      return 'recommendations';
    }
    return 'full';
  }
}
