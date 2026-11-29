import 'package:flutter_test/flutter_test.dart';
import 'package:gymder/core/dependencies.dart';
import 'package:gymder/infrastructure/datasources/mock/mock_coaches_data.dart';
import 'package:gymder/infrastructure/services/mock_moderation_service.dart';

void main() {
  group('I17: seam de composición y derivación viva de resúmenes de chat', () {
    test(
      'cambiar el nombre público del coach se refleja en los resúmenes de chat',
      () async {
        final deps = AppDependencies.forTesting();
        final profile = await deps.getCoachProfile(kMockCoachId);
        expect(profile, isNotNull);

        await deps.updateCoachProfile(
          profile!.copyWith(publicName: 'Carlos Renovado'),
        );

        final summaries = await deps.getConversationSummaries(kMockStudentId);
        expect(
          summaries.any((s) => s.otherDisplayName == 'Carlos Renovado'),
          isTrue,
        );
      },
    );

    test(
      'AppDependencies.withPorts propaga moderationService y distanceLookup por pareja',
      () async {
        final customModeration = MockModerationService();
        final deps = AppDependencies.withPorts(
          moderationService: customModeration,
          distanceLookup: (studentId, coachId) => 12.5,
        );

        expect(deps.moderationService, same(customModeration));
        final interested = await deps.getInterestedStudents(
          coachId: kMockCoachId,
        );
        expect(interested, isNotEmpty);
        expect(interested.first.distanceKm, 12.5);

        await customModeration.blockUser(
          blockerId: kMockCoachProfileId,
          blockedUserId: kMockStudentId,
        );
        await expectLater(
          () => deps.sendChatMessage(
            conversationId: 'conv_jorge_carlos',
            senderId: kMockStudentId,
            text: 'Bloqueado por puerto inyectado',
          ),
          throwsStateError,
        );
      },
    );
  });
}
