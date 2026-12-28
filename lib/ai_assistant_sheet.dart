import 'package:flutter/material.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';

import 'app_colors.dart';
import 'services/ai_advisor_service.dart';
import 'user_manual/manual_sections.dart';
import 'widgets/global_ai_fab.dart';

/// গ্লোবাল FAB এবং প্রতিটি স্ক্রিনের "AI Analysis" বাটন — দুটোই এখান দিয়ে ঢোকে।
Future<void> openAiAssistant(
  BuildContext context, {
  AiScreenContext? screenContext,
}) async {
  AiFabVisibility.hold();
  try {
    // স্ক্রিন-নির্দিষ্ট context না থাকলে registry/general fallback,
    // এবং প্রতিটি কলে প্রাসঙ্গিক user-manual সেকশন fact হিসেবে যুক্ত হয়।
    final effectiveContext =
        (screenContext ?? AiScreenContextRegistry.currentOrGeneral)
            .withManualFacts();
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (_) => AiAssistantSheet(screenContext: effectiveContext),
    );
  } finally {
    AiFabVisibility.release();
  }
}

class AiAssistantSheet extends StatefulWidget {
  const AiAssistantSheet({super.key, required this.screenContext});
  final AiScreenContext screenContext;

  @override
  State<AiAssistantSheet> createState() => _AiAssistantSheetState();
}

class _AiAssistantSheetState extends State<AiAssistantSheet> {
  final _messages = <AiMessage>[];
  final _input = TextEditingController();
  final _scroll = ScrollController();
  final _service = AiAdvisorService.instance;

  bool _sending = false;
  String _streaming = '';

  @override
  void dispose() {
    _input.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _toBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scroll.hasClients) return;
      _scroll.animateTo(
        _scroll.position.maxScrollExtent,
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeOut,
      );
    });
  }

  Future<void> _send(String text) async {
    final q = text.trim();
    if (q.isEmpty || _sending) return;

    _input.clear();
    setState(() {
      _messages.add(AiMessage(role: 'user', content: q));
      _sending = true;
      _streaming = '';
    });
    _toBottom();

    final history = List<AiMessage>.from(_messages)..removeLast();
    final buffer = StringBuffer();

    try {
      await for (final chunk in _service.stream(
        context: widget.screenContext,
        question: q,
        history: history,
      )) {
        if (!mounted) return;
        buffer.write(chunk);
        setState(() => _streaming = buffer.toString());
        _toBottom();
      }
    } catch (e) {
      debugPrint('AI error: $e');
      buffer.write('\n\n⚠️ উত্তর আনা যায়নি। ইন্টারনেট দেখে আবার চেষ্টা করুন।');
    } finally {
      if (mounted) {
        setState(() {
          final answer = buffer.toString().trim();
          if (answer.isNotEmpty) {
            _messages.add(AiMessage(role: 'assistant', content: answer));
          }
          _streaming = '';
          _sending = false;
        });
        _toBottom();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final height = MediaQuery.sizeOf(context).height * 0.92;

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: Container(
        height: height,
        decoration: BoxDecoration(
          color: colors.soft,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
        ),
        child: Column(
          children: [
            _header(colors),
            Expanded(child: _body(colors)),
            _composer(colors),
          ],
        ),
      ),
    );
  }

  Widget _header(AppColors colors) => Container(
        padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
        decoration: BoxDecoration(
          gradient: LinearGradient(colors: [colors.brand, colors.accent]),
          borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
        ),
        child: Row(
          children: [
            const Icon(Icons.auto_awesome, color: Colors.white, size: 20),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('AI Assistant',
                      style: TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                          fontSize: 15)),
                  Text(widget.screenContext.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: Colors.white70, fontSize: 11)),
                ],
              ),
            ),
            IconButton(
              tooltip: 'বন্ধ',
              icon: const Icon(Icons.close, color: Colors.white),
              onPressed: () => Navigator.pop(context),
            ),
          ],
        ),
      );

  Widget _body(AppColors colors) {
    if (_messages.isEmpty && _streaming.isEmpty && !_sending) {
      return ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(
            'এই স্ক্রিনের আসল ডেটা দেখে উত্তর দেবো — কোনো অনুমান নয়।',
            style: TextStyle(color: colors.inkAlt, fontSize: 13),
          ),
          const SizedBox(height: 16),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: widget.screenContext.quickPrompts
                .map((p) => ActionChip(
                      label: Text(p, style: const TextStyle(fontSize: 12)),
                      onPressed: () => _send(p),
                    ))
                .toList(),
          ),
        ],
      );
    }

    return ListView.builder(
      controller: _scroll,
      padding: const EdgeInsets.all(14),
      // উত্তর আসার আগেও লোডিং বাবল দেখানোর জন্য _sending ব্যবহার
      itemCount: _messages.length + (_sending ? 1 : 0),
      itemBuilder: (context, i) {
        final isStreamingBubble = i >= _messages.length;
        final role = isStreamingBubble ? 'assistant' : _messages[i].role;
        final text = isStreamingBubble ? _streaming : _messages[i].content;
        final mine = role == 'user';

        return Align(
          alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
          child: Container(
            margin: const EdgeInsets.only(bottom: 10),
            padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 10),
            constraints: BoxConstraints(
                maxWidth: MediaQuery.sizeOf(context).width * 0.82),
            decoration: BoxDecoration(
              color: mine ? colors.brand : colors.card,
              borderRadius: BorderRadius.circular(14),
              border: mine ? null : Border.all(color: colors.line),
            ),
            child: mine
                ? SelectableText(
                    text,
                    style: TextStyle(
                      fontSize: 13.5,
                      height: 1.45,
                      color: colors.onBrand,
                    ),
                  )
                : text.isEmpty
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : _markdownBubble(text, colors),
          ),
        );
      },
    );
  }

  /// AI bubble — লেখা লাইন ভাঙবে, শুধু বড় টেবিল পাশে স্ক্রল হবে।
  Widget _markdownBubble(String text, AppColors colors) {
    return MarkdownBody(
      data: text,
      selectable: true,
      styleSheet: MarkdownStyleSheet.fromTheme(Theme.of(context)).copyWith(
        p: TextStyle(color: colors.ink, fontSize: 13.5, height: 1.45),
        tableHead: TextStyle(
            color: colors.ink, fontWeight: FontWeight.bold, fontSize: 13),
        tableBody: TextStyle(color: colors.ink, fontSize: 12.5),
        tableBorder: TableBorder.all(color: colors.line, width: 1),
        tableColumnWidth: const IntrinsicColumnWidth(),
      ),
    );
  }

  Widget _composer(AppColors colors) => Container(
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
        decoration: BoxDecoration(
          color: colors.card,
          border: Border(top: BorderSide(color: colors.line)),
        ),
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
                  hintText: 'প্রশ্ন লিখুন…',
                  isDense: true,
                  filled: true,
                  fillColor: colors.soft,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide(color: colors.line),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            IconButton.filled(
              onPressed: _sending ? null : () => _send(_input.text),
              icon: _sending
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.send, size: 18),
            ),
          ],
        ),
      );
}
