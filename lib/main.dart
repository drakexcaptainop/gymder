import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'app/app_routes.dart';
import 'app/its_gymtastic_app.dart';
import 'core/dependencies.dart';
import 'domain/auth/auth_repository.dart';
import 'infrastructure/auth/supabase_auth_repository.dart';
import 'infrastructure/aws/aws_config.dart';

// Filled in at build time with --dart-define-from-file=env.json.
const _supabaseUrl = String.fromEnvironment('SUPABASE_URL');
const _supabaseKey = String.fromEnvironment('SUPABASE_PUBLISHABLE_KEY');
const _awsConfig = AwsConfig.fromEnvironment();

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Without configuration the app still runs on its mock data and mock login.
  AuthRepository? auth;
  AppDependencies? dependencies;
  if (_awsConfig.isConfigured) {
    dependencies = AppDependencies.aws(_awsConfig);
    auth = dependencies.awsAuthRepository;
  } else if (_supabaseUrl.isNotEmpty && _supabaseKey.isNotEmpty) {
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
