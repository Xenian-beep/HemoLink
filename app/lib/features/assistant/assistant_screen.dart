import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../providers.dart';
import '../../theme/app_theme.dart';

/// RAG-powered blood-donation assistant (FR-7, docs 09-RAG-SYSTEM.md).
/// Answers eligibility / pre-post donation care / compatibility / how-to
/// questions in Bangla or English. Retrieval + LLM run server-side
/// (askAssistant Cloud Function) against the Firestore vector index —
/// the client only sends the question text.
class AssistantScreen extends ConsumerStatefulWidget {
  const AssistantScreen({super.key});

  @override
  ConsumerState<AssistantScreen> createState() => _AssistantScreenState();
}

class _Msg {
  final String text;
  final bool fromUser;
  final List<String> sources;
  const _Msg(this.text, {required this.fromUser, this.sources = const []});
}

class _AssistantScreenState extends ConsumerState<AssistantScreen> {
  final _controller = TextEditingController();
  final _scroll = ScrollController();
  final List<_Msg> _messages = [
    const _Msg(
      'আসসালামু আলাইকুম! I can answer questions about blood donation — '
      'eligibility, preparation, aftercare, blood group compatibility, or '
      'how to use this app. Ask in Bangla or English.',
      fromUser: false,
    ),
  ];
  bool _busy = false;

  static const _suggestions = [
    'Am I eligible to donate?',
    'রক্ত দেওয়ার আগে কী খাব?',
    'Who can receive O− blood?',
    'How often can I donate?',
  ];

  @override
  void dispose() {
    _controller.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _send([String? preset]) async {
    final text = (preset ?? _controller.text).trim();
    if (text.isEmpty || _busy) return;
    _controller.clear();
    setState(() {
      _messages.add(_Msg(text, fromUser: true));
      _busy = true;
    });
    _scrollDown();

    try {
      final res =
          await ref.read(functionsServiceProvider).askAssistant(text);
      setState(() =>
          _messages.add(_Msg(res.answer, fromUser: false, sources: res.sources)));
    } catch (e) {
      setState(() => _messages.add(_Msg(
          'Sorry, the assistant is unavailable right now. Please try again '
          'later. ($e)',
          fromUser: false)));
    } finally {
      setState(() => _busy = false);
      _scrollDown();
    }
  }

  void _scrollDown() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) {
        _scroll.animateTo(_scroll.position.maxScrollExtent,
            duration: const Duration(milliseconds: 250),
            curve: Curves.easeOut);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Blood donation assistant')),
      body: Column(
        children: [
          // Medical disclaimer — always visible (FR-7 requirement).
          Container(
            width: double.infinity,
            color: DbColors.amber.withValues(alpha: 0.15),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: const Text(
              'General guidance only — not medical advice. For medical '
              'decisions, consult the hospital or blood bank staff.',
              style: TextStyle(fontSize: 13, color: DbColors.ink),
            ),
          ),
          Expanded(
            child: ListView.builder(
              controller: _scroll,
              padding: const EdgeInsets.all(12),
              itemCount: _messages.length + (_busy ? 1 : 0),
              itemBuilder: (context, i) {
                if (i == _messages.length) {
                  return const Padding(
                    padding: EdgeInsets.all(12),
                    child: Row(children: [
                      SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2)),
                      SizedBox(width: 10),
                      Text('Thinking…'),
                    ]),
                  );
                }
                final m = _messages[i];
                return Align(
                  alignment: m.fromUser
                      ? Alignment.centerRight
                      : Alignment.centerLeft,
                  child: Container(
                    margin: const EdgeInsets.symmetric(vertical: 4),
                    padding: const EdgeInsets.all(12),
                    constraints: BoxConstraints(
                        maxWidth:
                            MediaQuery.of(context).size.width * 0.82),
                    decoration: BoxDecoration(
                      color: m.fromUser ? DbColors.crimson : DbColors.card,
                      borderRadius: BorderRadius.circular(14),
                      border: m.fromUser
                          ? null
                          : Border.all(color: DbColors.line),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(m.text,
                            style: TextStyle(
                                fontSize: 16,
                                color: m.fromUser
                                    ? Colors.white
                                    : DbColors.ink)),
                        if (m.sources.isNotEmpty) ...[
                          const SizedBox(height: 6),
                          Text('Sources: ${m.sources.join(' • ')}',
                              style: const TextStyle(
                                  fontSize: 12, color: DbColors.slate)),
                        ],
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
          // Quick-start suggestions.
          if (_messages.length <= 1)
            SizedBox(
              height: 44,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                children: [
                  for (final s in _suggestions)
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ActionChip(
                          label: Text(s), onPressed: () => _send(s)),
                    ),
                ],
              ),
            ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _controller,
                      textInputAction: TextInputAction.send,
                      onSubmitted: (_) => _send(),
                      decoration: const InputDecoration(
                        hintText: 'Ask about blood donation…',
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton.filled(
                    onPressed: _busy ? null : _send,
                    icon: const Icon(Icons.send),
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
