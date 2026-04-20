import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:supabase_flutter/supabase_flutter.dart'; // L'import pour la base de données
import 'core/theme/app_theme.dart';
import 'core/layout/main_layout.dart';
import 'features/auth/login_screen.dart';

Future<void> main() async {
  // 1. Indispensable pour l'initialisation asynchrone avant le runApp
  WidgetsFlutterBinding.ensureInitialized();

  // 2. Initialisation de Supabase
  // Colle ici ton URL et ta clé 'anon'
  await Supabase.initialize(
    url: 'https://nidobfmoriswzsmicrfh.supabase.co',
    anonKey: 'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6Im5pZG9iZm1vcmlzd3pzbWljcmZoIiwicm9sZSI6ImFub24iLCJpYXQiOjE3NzY1NDMwODYsImV4cCI6MjA5MjExOTA4Nn0.aMdjDb-dmOYoYMIPFEzwMIhmMG8aoVo3Y-6bFNdX3Qw', 
  ); // <-- C'est ici qu'il manquait la fermeture de la fonction !

  // 3. Lancement de ton application
  runApp(const MainApp());
}

class MainApp extends StatelessWidget {
  const MainApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Logiciel de Gestion Multi-Boutiques',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.lightTheme,
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      supportedLocales: const [
        Locale('fr'),
        Locale('en'),
        Locale('ar'),
        Locale('es'),
        Locale('pt'),
        Locale('de'),
        Locale('zh'),
      ],
      home: Supabase.instance.client.auth.currentUser != null
          ? const MainLayout()
          : const LoginScreen(),
    );
  }
}