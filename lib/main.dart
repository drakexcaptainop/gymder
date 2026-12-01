import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'app/app_routes.dart';
import 'app/its_gymtastic_app.dart';
import 'core/dependencies.dart';
import 'infrastructure/auth/supabase_auth_repository.dart';

// Filled in at build time with --dart-define-from-file=env.json.
const _supabaseUrl = String.fromEnvironment('SUPABASE_URL');
const _supabaseKey = String.fromEnvironment('SUPABASE_PUBLISHABLE_KEY');

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Without configuration the app still runs on its mock data and mock login.
  SupabaseAuthRepository? auth;
  AppDependencies? dependencies;
  if (_supabaseUrl.isNotEmpty && _supabaseKey.isNotEmpty) {
    await Supabase.initialize(
      url: _supabaseUrl,
      publishableKey: _supabaseKey,
      // The app's own /auth/callback screen handles email links.
      authOptions: const FlutterAuthClientOptions(detectSessionInUri: false),
    );
    dependencies = AppDependencies.supabase(Supabase.instance.client);
    auth = SupabaseAuthRepository(
      Supabase.instance.client,
      redirectUri: kIsWeb ? null : AppRoutes.oauthCallbackUri,
    );
  }

  runApp(ItsGymtasticApp(authRepository: auth, dependencies: dependencies));
}
