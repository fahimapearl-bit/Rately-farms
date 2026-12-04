import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../supabase_config.dart';

/// কোন স্ক্রিন থেকে AI ডাকা হচ্ছে।
enum AiScreen { general, batchList, batchDetail, expense, dailyLog, marketPrice, sales }

/// এক স্ক্রিনের "সত্য" — যেটুকু ডেটা AI দেখবে, ঠিক সেটুকুই।
@immutable
class AiScreenContext {
  const AiScreenContext({
    required this.screen,
    required this.title,
    this.batchId,
    this.batchName,
    this.facts = const <String, dynamic>{},
    this.quickPrompts = const <String>[],
  });

  final AiScreen screen;
  final String title;
  final String? batchId;
  final String? batchName;
  final Map<String, dynamic> facts;
  final List<String> quickPrompts;

  AiScreenContext copyWith({Map<String, dynamic>? facts, List<String>? quickPrompts}) =>
      AiScreenContext(
        screen: screen,
        title: title,
        batchId: batchId,
        batchName: batchName,
        facts: facts ?? this.facts,
        quickPrompts: quickPrompts ?? this.quickPrompts,
      );

  Map<String, dynamic> toJson() => <String, dynamic>{
        'screen': screen.name,
        'title': title,
        if (batchId != null) 'batch_id': batchId,
        if (batchName != null) 'batch_name': batchName,
        'facts': facts,
        'quick_prompts': quickPrompts,
      };

  // ---------- রেডিমেড কনটেক্সট ----------

  factory AiScreenContext.general() => const AiScreenContext(
        screen: AiScreen.general,
        title: 'Rately Farms',
        quickPrompts: <String>[
          'আজকের কাজের অগ্রাধিকার কী?',
          'খরচ কমানোর ৩টি বাস্তব উপায় বলো',
          'FCR কীভাবে কমাবো?',
        ],
      );

  /// ব্যাচ লিস্ট স্ক্রিনের জন্য — স্ক্রিনে যা আছে তাই (নাম, টাইপ, বয়স, সংখ্যা)।
  factory AiScreenContext.batchList({
    required List<Map<String, dynamic>> batches,
    String filter = 'All',
  }) {
    final rows = <Map<String, dynamic>>[];
    for (final b in batches) {
      final start = DateTime.tryParse('${b['start_date'] ?? ''}');
      rows.add(<String, dynamic>{
        'name': '${b['name'] ?? 'Unnamed'}',
        'type': '${b['production_type'] ?? b['type'] ?? ''}',
        'breed': '${b['breed'] ?? ''}',
        'status': '${b['status'] ?? ''}',
        'age_days': start == null ? null : _daysSince(start),
        'birds_in': _asInt(b['initial_birds']) + _asInt(b['additional_birds']),
      });
    }
    return AiScreenContext(
      screen: AiScreen.batchList,
      title: 'Batch List — $filter',
      facts: <String, dynamic>{
        'filter': filter,
        'batch_count': rows.length,
        'batches': rows,
      },
      quickPrompts: const <String>[
        'কোন ব্যাচে সবচেয়ে বেশি ঝুঁকি?',
        'কোন ব্যাচ এখনই বিক্রি করা উচিত?',
        'সব ব্যাচ মিলিয়ে এক নজরে সারসংক্ষেপ দাও',
      ],
    );
  }
}

/// স্ক্রিনগুলো এখানে নিজের কনটেক্সট রেজিস্টার করলে গ্লোবাল FAB-ও
/// "এই স্ক্রিন" বুঝে উত্তর দিতে পারে।
class AiScreenContextRegistry {
  AiScreenContextRegistry._();
  static final ValueNotifier<AiScreenContext?> current =
      ValueNotifier<AiScreenContext?>(null);

  static void register(AiScreenContext ctx) => current.value = ctx;
  static void unregister(AiScreenContext? ctx) {
    if (current.value == ctx) current.value = null;
  }
  static AiScreenContext get currentOrGeneral =>
      current.value ?? AiScreenContext.general();
}

@immutable
class AiMessage {
  const AiMessage({required this.role, required this.content});
  final String role; // 'user' | 'assistant'
  final String content;
  Map<String, dynamic> toJson() => {'role': role, 'content': content};
}

/// অ্যাপের একমাত্র AI এন্ট্রি পয়েন্ট। যেকোনো পেজ থেকে সরাসরি কল করা যায়।
class AiAdvisorService {
  AiAdvisorService({http.Client? client}) : _client = client ?? http.Client();

  /// অ্যাপজুড়ে একটাই ইনস্ট্যান্স।
  static final AiAdvisorService instance = AiAdvisorService();

  final http.Client _client;

  static String get endpoint => '${SupabaseConfig.url}/functions/v1/ai-advisor';

  /// টোকেন ধরে ধরে আসা টেক্সট স্ট্রিম।
  Stream<String> stream({
    required AiScreenContext context,
    required String question,
    List<AiMessage> history = const <AiMessage>[],
  }) async* {
    final q = question.trim();
    if (q.isEmpty) {
      yield '⚠️ প্রশ্ন লিখুন।';
      return;
    }

    final token = SupabaseConfig.client.auth.currentSession?.accessToken;
    if (token == null) {
      yield '⚠️ লগইন সেশন পাওয়া যায়নি। আবার লগইন করুন।';
      return;
    }

    final tail = history.length > 10 ? history.sublist(history.length - 10) : history;

    final request = http.Request('POST', Uri.parse(endpoint))
      ..headers['content-type'] = 'application/json'
      ..headers['authorization'] = 'Bearer $token'
      ..body = jsonEncode(<String, dynamic>{
        'screen_context': context.toJson(),
        if (context.batchId != null) 'batch_id': context.batchId,
        'question': q,
        'history': tail.map((m) => m.toJson()).toList(growable: false),
      });

    try {
      final response = await _client.send(request);
      if (response.statusCode != 200) {
        final raw = await response.stream.bytesToString();
        yield _errorText(response.statusCode, raw);
        return;
      }
      yield* response.stream.transform(utf8.decoder);
    } catch (_) {
      yield '⚠️ সার্ভারে পৌঁছানো যায়নি। ইন্টারনেট চেক করে আবার চেষ্টা করুন।';
    }
  }

  /// একবারে পুরো উত্তর (বাটন চাপার পর টোস্ট/ডায়ালগে দেখানোর জন্য)।
  Future<String> ask({
    required AiScreenContext context,
    required String question,
    List<AiMessage> history = const <AiMessage>[],
  }) async {
    final buffer = StringBuffer();
    await for (final chunk in stream(context: context, question: question, history: history)) {
      buffer.write(chunk);
    }
    return buffer.toString();
  }

  static String _errorText(int status, String raw) {
    var message = 'AI error ($status)';
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map && decoded['error'] != null) {
        message = decoded['error'].toString();
      }
    } catch (_) {/* ফাঁকা বডি */}
    return '⚠️ $message';
  }

  void dispose() => _client.close();
}

// ---------- ছোট হেল্পার ----------

int _asInt(dynamic v) {
  if (v is int) return v;
  if (v is num) return v.toInt();
  return int.tryParse('${v ?? ''}') ?? 0;
}

int _daysSince(DateTime start) {
  final a = DateTime(start.year, start.month, start.day);
  final n = DateTime.now();
  return math.max(0, DateTime(n.year, n.month, n.day).difference(a).inDays + 1);
}
