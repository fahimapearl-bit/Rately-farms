import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'app_theme.dart';
import 'auth_page.dart';
import 'home_dashboard.dart';
import 'reset_password_page.dart';
import 'supabase_config.dart';
import 'widgets/global_ai_fab.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await Supabase.initialize(
    url: SupabaseConfig.url,
    anonKey: SupabaseConfig.anonKey,
  );

  listenForPasswordRecovery();

  runApp(const RatelyFarmsApp());
}

class RatelyFarmsApp extends StatelessWidget {
  const RatelyFarmsApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Rately Farms',
      debugShowCheckedModeBanner: false,
      // FAB MaterialApp.builder-এর বাইরে — sheet খুলতে root key লাগে
      navigatorKey: appNavigatorKey,
      // Both themes now come from AppTheme, which reads AppColors and
      // registers the palette as a ThemeExtension.
      theme: AppTheme.light,
      darkTheme: AppTheme.dark,
      themeMode: ThemeMode.system,
      // সব স্ক্রিনের উপরে গ্লোবাল AI FAB
      builder: (context, child) =>
          GlobalAiFabHost(child: child ?? const SizedBox.shrink()),
      home: const AuthGate(child: HomeDashboardPage()),
    );
  }
}
