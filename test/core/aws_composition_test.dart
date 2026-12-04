import 'package:flutter_test/flutter_test.dart';
import 'package:gymder/core/dependencies.dart';
import 'package:gymder/infrastructure/aws/aws_config.dart';

void main() {
  test('la composición remota no contiene puertos mock', () {
    final deps = AppDependencies.aws(
      const AwsConfig(
        apiUrl: 'https://api.example.test',
        region: 'us-east-1',
        userPoolId: 'us-east-1_Test',
        userPoolClientId: 'publicClient',
        cognitoDomain: 'https://login.example.test',
      ),
    );
    addTearDown(deps.awsAuthRepository!.dispose);
    final ports = [
      deps.coachRepository,
      deps.favoriteRepository,
      deps.chatRepository,
      deps.contactRequestRepository,
      deps.planRepository,
      deps.quickReplyRepository,
      deps.reviewRepository,
      deps.notificationRepository,
      deps.adRepository,
      deps.swipeRepository,
      deps.studentProfileRepository,
      deps.coachProfileRepository,
      deps.coachAnalyticsRepository,
      deps.analyticsService,
      deps.mediaStorage,
      deps.moderationService,
      deps.pushNotificationService,
      deps.consentService,
    ];
    for (final port in ports) {
      expect(port.runtimeType.toString(), startsWith('Aws'));
    }
    expect(deps.supportsRoleSwitch, isTrue);
    expect(() => deps.currentStudentId, throwsStateError);
    expect(() => deps.currentCoachId, throwsStateError);
    expect(() => deps.currentCoachProfileId, throwsStateError);
  });
}
