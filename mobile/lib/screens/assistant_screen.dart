import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../app/providers.dart';
import '../app/services.dart';
import '../app/session.dart';
import '../core/strings.dart';
import '../core/theme.dart';
import '../data/local_db.dart';
import '../domain/knowledge_base.dart';
import '../ml/abstention.dart';
import '../ml/ai_vision.dart';

class _ChatMsg {
  const _ChatMsg({
    required this.isUser,
    required this.text,
    this.topic,
    this.sources = const [],
    this.followUps = const [],
    this.disclaimer,
    this.offline = false,
  });

  final bool isUser;
  final String text;
  final String? topic;
  final List<SourceRef> sources;
  final List<String> followUps;
  final String? disclaimer;
  final bool offline;
}

class AssistantScreen extends ConsumerStatefulWidget {
  const AssistantScreen({super.key, this.scanId});
  final String? scanId;

  @override
  ConsumerState<AssistantScreen> createState() => _AssistantScreenState();
}

class _AssistantScreenState extends ConsumerState<AssistantScreen> {
  final _ctrl = TextEditingController();
  final _scrollCtrl = ScrollController();
  final List<_ChatMsg> _messages = [];
  bool _sending = false;
  bool _seededGreeting = false;

  static const _quickPrompts = [
    'Treat late blight',
    'Early blight symptoms',
    'Why retake a photo?',
    'How does IPM work?',
    'Irrigation & blight spread',
  ];

  @override
  void dispose() {
    _ctrl.dispose();
    _scrollCtrl.dispose();
    super.dispose();
  }

  void _ensureGreeting(ScanRecord? scan, AppServices services) {
    if (_seededGreeting) return;
    _seededGreeting = true;
    final aiOp = AiOpinion.tryDecode(scan?.aiOpinionJson);
    final hasAi = aiOp?.isOk == true && !aiOp!.isUnsure;
    final aiTitle = hasAi ? '${aiOp.crop ?? 'Plant Leaf'} — ${aiOp.condition ?? 'Analyzed'}' : null;
    final intro = scan != null
        ? (hasAi
            ? 'Loaded AI analysis for $aiTitle. Ask about visible symptoms, likely causes, safe care, or prevention.'
            : (scan.abstained
                ? 'Your recent scan was uncertain (${(scan.confidence * 100).toStringAsFixed(0)}%). '
                    'Ask how to capture a clearer leaf or describe visible symptoms below.'
                : 'Loaded context for ${services.labels.displayNameOf(scan.predictedClass)} '
                    '(${(scan.confidence * 100).toStringAsFixed(1)}%). Ask about causes, treatment, or prevention.'))
        : 'Ask evidence-based questions about plant diseases, soil health, irrigation, or Integrated Pest Management.';
    _messages.add(_ChatMsg(
      isUser: false,
      text: intro,
      followUps: hasAi
          ? [
              'How can I manage ${aiOp.condition ?? 'this leaf issue'} safely?',
              'What causes ${aiOp.condition ?? 'this condition'}?',
              'How do I prevent spread to nearby plants?',
            ]
          : (scan != null && !scan.abstained
              ? [
                  'How do I treat ${services.labels.displayNameOf(scan.predictedClass)}?',
                  'What causes this disease?',
                  'How can I prevent it in the future?',
                ]
              : const [
                  'What are common leaf diseases?',
                  'How can I prevent fungal blight?',
                ]),
      disclaimer: S.disclaimer,
      offline: true,
    ));
  }

  Future<void> _send(String raw, ScanRecord? scan, String riskState) async {
    final text = raw.trim();
    if (text.isEmpty || _sending) return;
    _ctrl.clear();

    final history = [
      for (final m in _messages.where((m) => m.topic != null || m.isUser))
        {'role': m.isUser ? 'user' : 'assistant', 'content': m.text},
    ];

    setState(() {
      _messages.add(_ChatMsg(isUser: true, text: text));
      _sending = true;
    });
    _scrollToBottom();

    final services = ref.read(servicesProvider);
    final signedIn = ref.read(sessionProvider).signedIn;
    final aiOp = AiOpinion.tryDecode(scan?.aiOpinionJson);
    final notConfirmed = scan != null &&
        !evaluateConfirmation(
          scan: scan,
          mlTier: confidenceTierOf(
            confidence: scan.confidence,
            abstained: scan.abstained,
            probabilities: scan.probabilities,
          ),
          ai: aiOp,
        ).confirmed;
    final effectiveAbstained = scan == null
        ? null
        : (aiOp?.isOk == true ? aiOp!.isUnsure : (scan.abstained || notConfirmed));
    final predClass = (scan == null || effectiveAbstained == true)
        ? null
        : (aiOp?.isOk == true ? aiOp!.matchedClassCode : scan.predictedClass);

    _ChatMsg reply;
    if (signedIn) {
      try {
        final rawResp = await services.api.assistantChat(
          message: text,
          cropCode: services.labels.cropCode,
          predictedClass: predClass,
          confidence: scan?.confidence,
          abstained: effectiveAbstained,
          riskLevel: riskState == 'unavailable' ? null : riskState,
          history: history,
        );
        final srcs = [
          for (final s in (rawResp['sources'] as List? ?? const []))
            SourceRef.fromJson((s as Map).cast<String, dynamic>()),
        ];
        reply = _ChatMsg(
          isUser: false,
          text: rawResp['reply'] as String,
          topic: rawResp['topic'] as String?,
          sources: srcs,
          followUps: (rawResp['follow_up_questions'] as List? ?? const []).cast<String>(),
          disclaimer: rawResp['disclaimer'] as String? ?? S.disclaimer,
          offline: false,
        );
      } catch (_) {
        final ans = services.knowledgeBase.answerOffline(
          message: text,
          cropCode: services.labels.cropCode,
          predictedClass: predClass,
          confidence: scan?.confidence,
          abstained: effectiveAbstained,
          riskLevel: riskState,
          history: history,
        );
        reply = _ChatMsg(
          isUser: false,
          text: ans.reply,
          topic: ans.topic,
          sources: ans.sources,
          followUps: ans.followUpQuestions,
          disclaimer: ans.disclaimer,
          offline: true,
        );
      }
    } else {
      final ans = services.knowledgeBase.answerOffline(
        message: text,
        cropCode: services.labels.cropCode,
        predictedClass: predClass,
        confidence: scan?.confidence,
        abstained: effectiveAbstained,
        riskLevel: riskState,
        history: history,
      );
      reply = _ChatMsg(
        isUser: false,
        text: ans.reply,
        topic: ans.topic,
        sources: ans.sources,
        followUps: ans.followUpQuestions,
        disclaimer: ans.disclaimer,
        offline: true,
      );
    }

    if (mounted) {
      setState(() {
        _messages.add(reply);
        _sending = false;
      });
      _scrollToBottom();
    }
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollCtrl.hasClients) {
        _scrollCtrl.animateTo(
          _scrollCtrl.position.maxScrollExtent,
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOut,
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final services = ref.watch(servicesProvider);
    final riskState = ref.watch(currentRiskStateProvider);
    final ScanRecord? scan = widget.scanId != null
        ? ref.watch(scanProvider(widget.scanId!)).valueOrNull
        : ref.watch(scansProvider).valueOrNull?.firstOrNull;
    _ensureGreeting(scan, services);

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final muted = isDark ? const Color(0xFF94A3B8) : AppColors.neutral;

    return Scaffold(
      appBar: AppBar(
        title: const Text('AI Agronomist'),
        actions: [
          if (scan != null)
            TextButton.icon(
              onPressed: () => context.push('/result/${scan.clientId}'),
              icon: const Icon(Icons.visibility_outlined, size: 17),
              label: const Text('View Scan'),
            ),
        ],
      ),
      body: Column(
        children: [
          // Context-aware banner
          if (scan != null || riskState != 'unavailable')
            Container(
              width: double.infinity,
              margin: const EdgeInsets.fromLTRB(16, 4, 16, 6),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                gradient: AppGradients.heroNavy,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Row(
                children: [
                  const Icon(Icons.auto_awesome, color: AppColors.neonLime, size: 18),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      [
                        if (scan != null)
                          scan.abstained
                              ? 'Scan: Uncertain (${(scan.confidence * 100).toStringAsFixed(0)}%)'
                              : 'Scan: ${services.labels.displayNameOf(scan.predictedClass)} (${(scan.confidence * 100).toStringAsFixed(0)}%)',
                        if (riskState != 'unavailable') 'Field: ${S.riskLevel(riskState)}',
                      ].join('  •  '),
                      style: const TextStyle(color: AppColors.white, fontSize: 12.5, fontWeight: FontWeight.w600),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            ),

          // Chat stream
          Expanded(
            child: ListView.builder(
              controller: _scrollCtrl,
              padding: const EdgeInsets.fromLTRB(16, 6, 16, 12),
              itemCount: _messages.length + (_sending ? 1 : 0),
              itemBuilder: (_, i) {
                if (_sending && i == _messages.length) {
                  return const Align(
                    alignment: Alignment.centerLeft,
                    child: Padding(
                      padding: EdgeInsets.symmetric(vertical: 8),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)),
                          SizedBox(width: 10),
                          Text('Searching verified guidance...'),
                        ],
                      ),
                    ),
                  );
                }
                final m = _messages[i];
                if (m.isUser) {
                  return Align(
                    alignment: Alignment.centerRight,
                    child: Container(
                      margin: const EdgeInsets.symmetric(vertical: 5),
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                      constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.78),
                      decoration: const BoxDecoration(
                        gradient: AppGradients.greenAccent,
                        borderRadius: BorderRadius.only(
                          topLeft: Radius.circular(18),
                          topRight: Radius.circular(18),
                          bottomLeft: Radius.circular(18),
                          bottomRight: Radius.circular(4),
                        ),
                      ),
                      child: Text(m.text, style: const TextStyle(color: AppColors.white, fontSize: 14.5)),
                    ),
                  );
                }

                return _AssistantCard(
                  msg: m,
                  muted: muted,
                  isDark: isDark,
                  onFollowUp: (q) => _send(q, scan, riskState),
                );
              },
            ),
          ),

          // Horizontal Quick-Prompt Carousel
          SizedBox(
            height: 38,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              itemCount: _quickPrompts.length,
              separatorBuilder: (_, __) => const SizedBox(width: 8),
              itemBuilder: (_, i) => ActionChip(
                label: Text(_quickPrompts[i], style: const TextStyle(fontSize: 12)),
                onPressed: () => _send(_quickPrompts[i], scan, riskState),
              ),
            ),
          ),
          const SizedBox(height: 6),

          // Composer Bar
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 2, 12, 10),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _ctrl,
                      textInputAction: TextInputAction.send,
                      onSubmitted: (v) => _send(v, scan, riskState),
                      decoration: InputDecoration(
                        hintText: 'Ask about symptoms, IPM, irrigation...',
                        filled: true,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(24),
                          borderSide: BorderSide.none,
                        ),
                        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  CircleAvatar(
                    radius: 24,
                    backgroundColor: AppColors.green,
                    child: IconButton(
                      icon: const Icon(Icons.send, color: AppColors.white, size: 20),
                      onPressed: () => _send(_ctrl.text, scan, riskState),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _AssistantCard extends StatelessWidget {
  const _AssistantCard({
    required this.msg,
    required this.muted,
    required this.isDark,
    required this.onFollowUp,
  });

  final _ChatMsg msg;
  final Color muted;
  final bool isDark;
  final ValueChanged<String> onFollowUp;

  @override
  Widget build(BuildContext context) {
    final lines = msg.text.split('\n');
    return Card(
      margin: const EdgeInsets.symmetric(vertical: 6),
      child: Padding(
        padding: const EdgeInsets.all(15),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  msg.offline ? Icons.verified_outlined : Icons.cloud_done_outlined,
                  size: 16,
                  color: AppColors.green,
                ),
                const SizedBox(width: 6),
                Text(
                  msg.offline ? 'Offline Extension KB' : 'CropCare Server RAG',
                  style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: AppColors.green),
                ),
                if (msg.topic != null) ...[
                  const Spacer(),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                    decoration: BoxDecoration(
                      color: isDark ? Colors.white12 : AppColors.greenSoft,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      msg.topic!.replaceAll('_', ' '),
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w600,
                        color: isDark ? AppColors.neonLime : AppColors.forest,
                      ),
                    ),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 10),
            for (final line in lines)
              if (line.trim().isEmpty)
                const SizedBox(height: 6)
              else if (RegExp(r'^[A-E]\.\s').hasMatch(line.trim()))
                Padding(
                  padding: const EdgeInsets.only(top: 6, bottom: 2),
                  child: Text(
                    line.trim(),
                    style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: AppColors.green),
                  ),
                )
              else
                Padding(
                  padding: const EdgeInsets.only(bottom: 3),
                  child: Text(line, style: const TextStyle(fontSize: 14, height: 1.4)),
                ),
            if (msg.sources.isNotEmpty) ...[
              const Divider(height: 18),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final s in msg.sources)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                      decoration: BoxDecoration(
                        border: Border.all(color: isDark ? const Color(0xFF233554) : AppColors.border),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        '${s.org}: ${s.title}',
                        style: TextStyle(fontSize: 11, color: muted),
                      ),
                    ),
                ],
              ),
            ],
            if (msg.followUps.isNotEmpty) ...[
              const SizedBox(height: 10),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final q in msg.followUps)
                    ActionChip(
                      label: Text(q, style: const TextStyle(fontSize: 11.5)),
                      onPressed: () => onFollowUp(q),
                    ),
                ],
              ),
            ],
            if (msg.disclaimer != null) ...[
              const SizedBox(height: 8),
              Text(msg.disclaimer!, style: TextStyle(fontSize: 11, color: muted)),
            ],
          ],
        ),
      ),
    );
  }
}
