import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../ai_assistant_sheet.dart';
import '../app_colors.dart';
import '../supabase_config.dart';

/// MaterialApp.navigatorKey — FAB builder-এর বাইরে থেকে sheet খুলতে লাগে।
final GlobalKey<NavigatorState> appNavigatorKey = GlobalKey<NavigatorState>();

/// চ্যাট/অ্যাডভাইজর খোলা থাকলে FAB লুকানোর কাউন্টার।
class AiFabVisibility {
  AiFabVisibility._();
  static final ValueNotifier<int> hiddenCount = ValueNotifier<int>(0);

  static void hold() => hiddenCount.value++;
  static void release() {
    if (hiddenCount.value > 0) hiddenCount.value--;
  }
}

/// `MaterialApp.builder`-এ ব্যবহার করুন:
/// builder: (context, child) => GlobalAiFabHost(child: child!)
class GlobalAiFabHost extends StatelessWidget {
  const GlobalAiFabHost({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: Directionality.maybeOf(context) ?? TextDirection.ltr,
      child: Stack(
        textDirection: TextDirection.ltr,
        children: <Widget>[
          child,
          const _GlobalAiFab(),
        ],
      ),
    );
  }
}

class _GlobalAiFab extends StatelessWidget {
  const _GlobalAiFab();

  void _onPressed() {
    // FAB MaterialApp.builder-এর Stack-এ থাকে — এখানকার context-এ
    // Navigator নেই। Root navigatorKey দিয়ে sheet খুলতে হবে।
    final navContext = appNavigatorKey.currentContext;
    if (navContext == null) return;
    openAiAssistant(navContext);
  }

  @override
  Widget build(BuildContext context) {
    final client = SupabaseConfig.client;

    return StreamBuilder<AuthState>(
      stream: client.auth.onAuthStateChange,
      initialData: AuthState(
        AuthChangeEvent.initialSession,
        client.auth.currentSession,
      ),
      builder: (context, snapshot) {
        final session =
            snapshot.data?.session ?? client.auth.currentSession;
        if (session == null) return const SizedBox.shrink();

        return ValueListenableBuilder<int>(
          valueListenable: AiFabVisibility.hiddenCount,
          builder: (context, hidden, _) {
            final visible = hidden == 0;
            return Positioned(
              right: 16,
              bottom: 24 + MediaQuery.paddingOf(context).bottom,
              child: IgnorePointer(
                ignoring: !visible,
                child: AnimatedOpacity(
                  opacity: visible ? 1 : 0,
                  duration: const Duration(milliseconds: 180),
                  child: FloatingActionButton(
                    heroTag: 'global_ai_fab',
                    tooltip: 'AI Assistant',
                    backgroundColor: context.colors.accent,
                    foregroundColor: context.colors.onAccent,
                    onPressed: _onPressed,
                    child: const Icon(Icons.auto_awesome),
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }
}
