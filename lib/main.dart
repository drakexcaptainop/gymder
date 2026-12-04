import 'package:flutter/material.dart';

import 'app/its_gymtastic_app.dart';
import 'core/dependencies.dart';
import 'infrastructure/aws/aws_config.dart';

// Filled in at build time with --dart-define-from-file=env.json.
const _awsConfig = AwsConfig.fromEnvironment();

void main() {
  WidgetsFlutterBinding.ensureInitialized();

  // Without configuration the app still runs on its mock data and mock login.
  final dependencies = _awsConfig.isConfigured
      ? AppDependencies.aws(_awsConfig)
      : null;

  runApp(
    ItsGymtasticApp(
      authRepository: dependencies?.awsAuthRepository,
      dependencies: dependencies,
    ),
  );
}
