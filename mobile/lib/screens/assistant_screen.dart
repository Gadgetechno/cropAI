import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../app/providers.dart';
import '../app/services.dart';
import '../app/session.dart';
import '../core/theme.dart';
import '../data/api_client.dart';
import '../domain/knowledge_base.dart';

class _ChatMessage {
  const _ChatMessage({
    required this.role,
    required this.text,
    this.sources = const [],
    this.followUps = const [],
    this.isOffline = false,
    this.failedQuery,
  });

  final String role; // 'user' | 'assistant'
  final String text;
  final List<SourceRef> sources;
  final List<String> followUps;
  final bool isOffline;
  final String? failedQuery;
}

class AssistantScreen extends ConsumerStatefulWidget {
  const AssistantScreen({super.key, this.scanId});
  final String? scanId;

  @override
  ConsumerState<AssistantScreen> createState() => _AssistantScreenState();
}

class _AssistantScreenState extends ConsumerState<AssistantScreen> {
  final _inputC = TextEditingController();
  final _scrollC = ScrollController();
  final List<_ChatMessage> _messages = [];
  bool _typing = false;
  bool _initialized = false;

  String? _activePredictedClass;
  double? _activeConfidence;
  bool? _activeAbstained;
  String? _activeCropCode = 'tomato';

  @override
  void dispose() {
    _inputC.dispose();
    _scrollC.dispose();
    super.dispose();
  }

  Future<void> _initContext() async {
    if (_initialized) return;
    _initialized = true;
    final services = ref.read(servicesProvider);
    final scan = widget.scanId != null
        ? await services.db.scan(widget.scanId!)
        : (await services.db.scans(limit: 1)).firstOrNull;

    if (scan != null) {
      _activePredictedClass = scan.predictedClass;
      _activeConfidence = scan.confidence;
      _activeAbstained = scan.abstained;
      _activeCropCode = scan.cropCode;
    }

    final label = (_activeAbstained == true || _activePredictedClass == null)
        ? null
        : services.labels.displayNameOf(_activePredictedClass);

    final welcome = label != null
        ? 'Hello! I am your CropCare AI Agricultural Assistant.\n\n'
            'I see your latest scan detected **$label** (${((_activeConfidence ?? 0) * 100).toStringAsFixed(1)}% confidence). '
            'Ask me about symptoms, causes, treatment, or prevention — every answer is grounded in ICAR, FAO, CABI, and university extension guides.'
        : 'Hello! I am your CropCare AI Agricultural Assistant.\n\n'
            'Ask me about tomato diseases, soil nutrition, irrigation, or Integrated Pest Management (IPM). '
            'Every answer is grounded in verified agricultural extension references.';

    final followUps = label != null
        ? ['How can I treat $label?', 'What causes $label?', 'How can I prevent it in the future?']
        : ['How do I prevent tomato late blight?', 'How does soil pH affect tomatoes?', 'How does IPM work?'];

    if (mounted) {
      setState(() {
        _messages.add(_ChatMessage(role: 'assistant', text: welcome, followUps: followUps));
      });
    }
  }

  Future<void> _send(String rawText) async {
    final text = rawText.trim();
    if (text.isEmpty || _typing) return;
    _inputC.clear();
    setState(() {
      _messages.add(_ChatMessage(role: 'user', text: text));
      _typing = true;
    });
    _scrollToBottom();

    final services = ref.read(servicesProvider);
    final signedIn = ref.read(sessionProvider).signedIn;
    final riskState = ref.read(currentRiskStateProvider);
    final history = [
      for (final m in _messages.where((m) => m.failedQuery == null).take(12))
        {'role': m.role, 'content': m.text},
    ];

    try {
      if (signedIn) {
        final res = await services.api.assistantChat(
          message: text,
          cropCode: _activeCropCode ?? 'tomato',
          predictedClass: _activePredictedClass,
          confidence: _activeConfidence,
          abstained: _activeAbstained,
          riskLevel: riskState,
          history: history,
        );
        final sources = [
          for (final s in (res['sources'] as List).cast<Map<String, dynamic>>()) SourceRef.fromJson(s),
        ];
        final followUps = (res['follow_up_questions'] as List).cast<String>();
        setState(() {
          _messages.add(_ChatMessage(
            role: 'assistant',
            text: res['reply'] as String,
            sources: sources,
            followUps: followUps,
          ));
        });
      } else {
        final ans = services.knowledgeBase.answerOffline(
          message: text,
          cropCode: _activeCropCode ?? 'tomato',
          predictedClass: _activePredictedClass,
          confidence: _activeConfidence,
          abstained: _activeAbstained,
          riskLevel: riskState,
          history: history,
        );
        setState(() {
          _messages.add(_ChatMessage(
            role: 'assistant',
            text: ans.reply,
            sources: ans.sources,
            followUps: ans.followUpQuestions,
            isOffline: true,
          ));
        });
      }
    } on ApiException catch (e) {
      // Fall back to offline evidence-grounded RAG if network/server is unreachable, while offering retry.
      if (e.offline || (e.statusCode != null && e.statusCode! >= 500)) {
        final ans = services.knowledgeBase.answerOffline(
          message: text,
          cropCode: _activeCropCode ?? 'tomato',
          predictedClass: _activePredictedClass,
          confidence: _activeConfidence,
          abstained: _activeAbstained,
          riskLevel: riskState,
          history: history,
        );
        setState(() {
          _messages.add(_ChatMessage(
            role: 'assistant',
            text: ans.reply,
            sources: ans.sources,
            followUps: ans.followUpQuestions,
            isOffline: true,
            failedQuery: text,
          ));
        });
      } else {
        setState(() {
          _messages.add(_ChatMessage(
            role: 'assistant',
            text: 'Request failed: ${e.message}',
            failedQuery: text,
          ));
        });
      }
    } finally {
      if (mounted) {
        setState(() => _typing = false);
        _scrollToBottom();
      }
    }
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollC.hasClients) {
        _scrollC.animateTo(
          _scrollC.position.maxScrollExtent + 120,
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOut,
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    _initContext();
    final services = ref.watch(servicesProvider);
    final activeName = (_activeAbstained == true || _activePredictedClass == null)
        ? null
        : services.labels.displayNameOf(_activePredictedClass);

    return Scaffold(
      appBar: AppBar(
        title: const Row(
          children: [
            Icon(Icons.auto_awesome, color: AppColors.green, size: 22),
            SizedBox(width: 8),
            Text('AI Agronomist'),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Clear chat',
            icon: const Icon(Icons.refresh),
            onPressed: () {
              setState(() {
                _messages.clear();
                _initialized = false;
              });
              _initContext();
            },
          ),
        ],
      ),
      body: Column(
        children: [
          if (activeName != null)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              decoration: const BoxDecoration(
                gradient: AppGradients.heroNavy,
              ),
              child: Row(
                children: [
                  Container(
                    width: 8,
                    height: 8,
                    decoration: const BoxDecoration(color: AppColors.neonLime, shape: BoxShape.circle),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Active Context: $activeName (${((_activeConfidence ?? 0) * 100).toStringAsFixed(0)}%)',
                      style: const TextStyle(color: AppColors.white, fontSize: 13, fontWeight: FontWeight.w500),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            ),
          Expanded(
            child: ListView.builder(
              controller: _scrollC,
              padding: const EdgeInsets.all(16),
              itemCount: _messages.length + (_typing ? 1 : 0),
              itemBuilder: (_, i) {
                if (_typing && i == _messages.length) {
                  return const _TypingBubble();
                }
                final m = _messages[i];
                return _MessageBubble(
                  msg: m,
                  onFollowUp: _send,
                  onRetry: m.failedQuery != null ? () => _send(m.failedQuery!) : null,
                );
              },
            ),
          ),
          SafeArea(
            top: false,
            child: Container(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
              decoration: const BoxDecoration(
                color: AppColors.white,
                border: Border(top: BorderSide(color: AppColors.border)),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _inputC,
                      textInputAction: TextInputAction.send,
                      onSubmitted: _send,
                      decoration: InputDecoration(
                        hintText: 'Ask about treatment, prevention, soil...',
                        filled: true,
                        fillColor: AppColors.surface,
                        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(24),
                          borderSide: BorderSide.none,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  CircleAvatar(
                    radius: 24,
                    backgroundColor: AppColors.green,
                    child: IconButton(
                      icon: const Icon(Icons.send, color: AppColors.white, size: 20),
                      onPressed: _typing ? null : () => _send(_inputC.text),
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

class _TypingBubble extends StatelessWidget {
  const _TypingBubble();

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        decoration: BoxDecoration(
          color: AppColors.white,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: AppColors.border),
        ),
        child: const Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2, color: AppColors.green)),
            SizedBox(width: 10),
            Text('Retrieving extension guidance...', style: TextStyle(color: AppColors.neutral, fontSize: 13)),
          ],
        ),
      ),
    );
  }
}

class _MessageBubble extends StatelessWidget {
  const _MessageBubble({required this.msg, required this.onFollowUp, this.onRetry});
  final _ChatMessage msg;
  final void Function(String) onFollowUp;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final isUser = msg.role == 'user';
    return Align(
      alignment: isUser ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.84),
        margin: const EdgeInsets.only(bottom: 14),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          gradient: isUser ? AppGradients.greenAccent : null,
          color: isUser ? null : AppColors.white,
          borderRadius: BorderRadius.only(
            topLeft: const Radius.circular(18),
            topRight: const Radius.circular(18),
            bottomLeft: Radius.circular(isUser ? 18 : 4),
            bottomRight: Radius.circular(isUser ? 4 : 18),
          ),
          border: isUser ? null : Border.all(color: AppColors.border),
          boxShadow: [
            BoxShadow(color: AppColors.navy.withAlpha(10), blurRadius: 8, offset: const Offset(0, 2)),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (msg.isOffline) ...[
              Container(
                margin: const EdgeInsets.only(bottom: 6),
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: AppColors.cyan.withAlpha(30),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Text('Offline KB', style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w600, color: AppColors.navy)),
              ),
            ],
            SelectableText(
              msg.text.replaceAll('**', ''),
              style: TextStyle(
                color: isUser ? AppColors.white : AppColors.ink,
                fontSize: 14.5,
                height: 1.4,
              ),
            ),
            if (msg.sources.isNotEmpty) ...[
              const SizedBox(height: 10),
              const Text('Sources:', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: AppColors.neutral)),
              const SizedBox(height: 4),
              Wrap(
                spacing: 6,
                runSpacing: 4,
                children: [
                  for (final s in msg.sources)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(
                        color: AppColors.greenSoft,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text('${s.org} • ${s.title}',
                          style: const TextStyle(fontSize: 11, color: AppColors.forest, fontWeight: FontWeight.w500)),
                    ),
                ],
              ),
            ],
            if (onRetry != null) ...[
              const SizedBox(height: 8),
              TextButton.icon(
                onPressed: onRetry,
                icon: const Icon(Icons.refresh, size: 16),
                label: const Text('Retry via server'),
                style: TextButton.styleFrom(padding: EdgeInsets.zero, visualDensity: VisualDensity.compact),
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
                      backgroundColor: AppColors.surface,
                      side: const BorderSide(color: AppColors.border),
                      onPressed: () => onFollowUp(q),
                    ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}
