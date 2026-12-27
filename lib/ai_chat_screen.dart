import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:intl/intl.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:gpt_markdown/gpt_markdown.dart';

import 'app_colors.dart';
import 'supabase_config.dart';
import 'widgets/global_ai_fab.dart';

/// AI Chat Room: answers use only real recorded batch data (no forecasts).
/// Calls Supabase Edge Function `ai-advisor` (Gemini, SSE streaming).
class AiChatScreen extends StatefulWidget {
  final String batchId;
  final String batchName;
  const AiChatScreen({super.key, required this.batchId, required this.batchName});

  @override
  State<AiChatScreen> createState() => _AiChatScreenState();
}

class _AiChatScreenState extends State<AiChatScreen> {
  // Use SupabaseConfig dynamically instead of hardcoding URL
  static String get _endpoint =>
      '${SupabaseConfig.url}/functions/v1/ai-advisor';

  final _supabase = Supabase.instance.client;
  final _input = TextEditingController();
  final _scroll = ScrollController();
  final List<Map<String, dynamic>> _msgs = [];
  http.Client? _activeClient;
  bool _loading = true;
  bool _sending = false;

  static const _chips = [
    'Why is my mortality high?',
    'Is my weight OK?',
    'Am I above break-even?',
    'What should I check today?',
  ];

  @override
  void initState() {
    super.initState();
    AiFabVisibility.hold();
    _loadHistory();
  }

  @override
  void dispose() {
    // Cancel any active network client and dispose controllers to prevent memory leaks
    _activeClient?.close();
    _input.dispose();
    _scroll.dispose();
    AiFabVisibility.release();
    super.dispose();
  }

  Future<void> _loadHistory() async {
    try {
      final res = await _supabase
          .from('ai_chat_messages')
          .select('role, content, created_at')
          .eq('batch_id', widget.batchId)
          .order('created_at', ascending: true);

      if (!mounted) return;
      _msgs
        ..clear()
        ..addAll(List<Map<String, dynamic>>.from(res));
    } catch (e) {
      _snack('Could not load chat history: $e');
    }
    if (mounted) setState(() => _loading = false);
    _toBottom();
  }

  Future<void> _save(String role, String content) async {
    final user = _supabase.auth.currentUser;
    if (user == null) return;
    try {
      await _supabase.from('ai_chat_messages').insert({
        'user_id': user.id,
        'batch_id': widget.batchId,
        'role': role,
        'content': content,
      });
    } catch (e) {
      _snack('Chat not saved: $e');
    }
  }

  Future<void> _send(String text) async {
    final q = text.trim();
    if (q.isEmpty || _sending) return;

    final token = _supabase.auth.currentSession?.accessToken;
    if (token == null) {
      _snack('Please log in again.');
      return;
    }

    final history = _msgs
        .where((m) => m['role'] == 'user' || m['role'] == 'assistant')
        .toList()
        .reversed
        .take(10)
        .toList()
        .reversed
        .map((m) => {'role': m['role'], 'content': m['content']})
        .toList();

    _input.clear();
    setState(() {
      _sending = true;
      _msgs.add({'role': 'user', 'content': q, 'created_at': DateTime.now().toIso8601String()});
      _msgs.add({'role': 'assistant', 'content': '', 'created_at': DateTime.now().toIso8601String()});
    });
    _toBottom();
    _save('user', q);

    _activeClient?.close();
    final client = http.Client();
    _activeClient = client;

    final buf = StringBuffer();
    try {
      final request = http.Request('POST', Uri.parse(_endpoint))
        ..headers['content-type'] = 'application/json'
        ..headers['authorization'] = 'Bearer $token'
        ..body = jsonEncode({
          'batch_id': widget.batchId,
          'question': q,
          'history': history,
        });

      final streamedResponse = await client.send(request);

      if (streamedResponse.statusCode != 200) {
        final body = await streamedResponse.stream.bytesToString();
        String msg = 'AI error (${streamedResponse.statusCode})';
        try {
          msg = (jsonDecode(body)['error'] ?? msg).toString();
        } catch (_) {}
        buf.write('⚠️ $msg');
      } else {
        await for (final chunk in streamedResponse.stream.transform(utf8.decoder)) {
          if (!mounted) return;
          buf.write(chunk);
          setState(() => _msgs.last['content'] = buf.toString());
          _toBottom();
        }
        if (buf.isEmpty) buf.write('⚠️ AI is busy or out of credits. Please try again later.');
      }
    } catch (e) {
      buf.write('⚠️ No internet connection or server not reachable.');
    } finally {
      client.close();
      _activeClient = null;
    }

    if (!mounted) return;
    setState(() {
      _msgs.last['content'] = buf.toString();
      _sending = false;
    });

    if (!buf.toString().startsWith('⚠️')) {
      _save('assistant', buf.toString());
    }
    _toBottom();
  }

  Future<void> _clear() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Clear chat?'),
        content: const Text('All messages for this batch will be deleted.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('Clear')),
        ],
      ),
    );
    if (ok != true) return;

    try {
      await _supabase.from('ai_chat_messages').delete().eq('batch_id', widget.batchId);
      if (mounted) setState(() => _msgs.clear());
    } catch (e) {
      _snack('Failed to clear chat: $e');
    }
  }

  void _toBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) {
        _scroll.animateTo(
          _scroll.position.maxScrollExtent,
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOut,
        );
      }
    });
  }

  void _snack(String m) {
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));
  }

  Widget _bubble(Map<String, dynamic> m) {
    final colors = context.colors;
    final me = m['role'] == 'user';
    final t = DateTime.tryParse(m['created_at']?.toString() ?? '')?.toLocal();
    final txt = (m['content'] ?? '').toString();

    // Streaming চলছে কিনা চেক (শেষ মেসেজ + এখনো পাঠানো হচ্ছে)
    final isStreaming = !me && _sending && identical(m, _msgs.last);

    return Align(
      alignment: me ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 4),
        padding: const EdgeInsets.all(12),
        constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.82),
        decoration: BoxDecoration(
          color: me ? colors.accent : colors.surfaceAlt,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            txt.isEmpty
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : me
                    // User message → সাধারণ টেক্সট
                    ? SelectableText(
                        txt,
                        style: TextStyle(
                          color: colors.card,
                          fontSize: 14,
                        ),
                      )
                    // AI message → GptMarkdown
                    : GptMarkdown(
                        txt,
                        style: TextStyle(
                          color: colors.ink,
                          fontSize: 14,
                          height: 1.45,
                        ),
                        isStreaming: isStreaming,
                        onLinkTap: (url, title) {
                          // চাইলে url_launcher দিয়ে লিংক ওপেন করতে পারো
                        },
                      ),
            if (t != null)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  DateFormat('dd MMM, hh:mm a').format(t),
                  style: TextStyle(
                    fontSize: 10,
                    color: me ? colors.onAccentMuted : colors.muted,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('AI Chat', style: TextStyle(fontSize: 18)),
            Text('${widget.batchName} • live data', style: const TextStyle(fontSize: 12)),
          ],
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.delete_sweep_outlined),
            tooltip: 'Clear chat',
            onPressed: _clear,
          ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : _msgs.isEmpty
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: Text(
                            'Ask anything about this batch.\nAnswers use your recorded data only.',
                            textAlign: TextAlign.center,
                            style: TextStyle(color: colors.muted),
                          ),
                        ),
                      )
                    : ListView.builder(
                        controller: _scroll,
                        padding: const EdgeInsets.all(12),
                        itemCount: _msgs.length,
                        itemBuilder: (_, i) => _bubble(_msgs[i]),
                      ),
          ),
          SizedBox(
            height: 44,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 8),
              children: _chips
                  .map((c) => Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                        child: ActionChip(
                          label: Text(c, style: const TextStyle(fontSize: 12)),
                          onPressed: _sending ? null : () => _send(c),
                        ),
                      ))
                  .toList(),
            ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(8, 4, 8, 8),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _input,
                      minLines: 1,
                      maxLines: 4,
                      textInputAction: TextInputAction.send,
                      onSubmitted: _send,
                      decoration: InputDecoration(
                        hintText: 'Type your question...',
                        isDense: true,
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(24)),
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  IconButton(
                    style: IconButton.styleFrom(
                      backgroundColor: colors.accent,
                      foregroundColor: colors.card,
                    ),
                    onPressed: _sending ? null : () => _send(_input.text),
                    icon: _sending
                        ? SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: colors.card,
                            ),
                          )
                        : const Icon(Icons.send),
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
