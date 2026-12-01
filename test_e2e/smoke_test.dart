import 'dart:io';
import 'dart:async';
import 'dart:math';
import 'package:gymder/domain/auth/auth_repository.dart';
import 'package:gymder/domain/services/media_storage.dart';
import 'package:gymder/domain/models/swipe.dart';
import 'package:gymder/infrastructure/repositories/supabase_favorite_repository.dart';
import 'package:gymder/infrastructure/repositories/supabase_chat_repository.dart';
import 'package:gymder/infrastructure/repositories/supabase_swipe_repository.dart';
import 'package:gymder/infrastructure/services/supabase_media_storage.dart';
import 'package:gymder/infrastructure/auth/supabase_auth_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:gymder/infrastructure/repositories/supabase_coach_repository.dart';

void main() {
  test('anonymous client can query the local catalog', () async {
    final client = SupabaseClient(
      Platform.environment['GYMDER_E2E_URL']!,
      Platform.environment['GYMDER_E2E_ANON_KEY']!,
      authOptions: const AuthClientOptions(authFlowType: AuthFlowType.implicit),
    );
    addTearDown(client.dispose);
    final repo = SupabaseCoachRepository(client);
    expect(await repo.getDiscoveryCoaches(), isNotEmpty);
  });
  test('local auth registers a student and maintains a session', () async {
    final client = SupabaseClient(
      Platform.environment['GYMDER_E2E_URL']!,
      Platform.environment['GYMDER_E2E_ANON_KEY']!,
      authOptions: const AuthClientOptions(authFlowType: AuthFlowType.implicit),
    );
    final repo = SupabaseAuthRepository(client);
    addTearDown(() async {
      await repo.dispose();
      await client.dispose();
    });
    final suffix = Random.secure().nextInt(1 << 32);
    final email = 'local-$suffix@example.invalid';
    final password = 'local-${Random.secure().nextInt(1 << 32)}-Aa!';
    expect(await repo.currentUser, isNull);
    await repo.signUp(
      role: UserRole.student,
      name: 'Local Student',
      email: email,
      password: password,
    );
    expect((await repo.currentUser)?.role, UserRole.student);
    await repo.markOnboardingCompleted();
    expect((await repo.refreshCurrentUser())?.onboardingCompleted, isTrue);
    await repo.signOut();
    expect(await repo.currentUser, isNull);
    await repo.signInWithEmail(email: email, password: password);
    expect((await repo.currentUser)?.name, 'Local Student');
    final coaches = SupabaseCoachRepository(client);
    final available = await coaches.getDiscoveryCoaches();
    expect(available, isNotEmpty);
    final coachId = available.first.id;
    expect((await coaches.getCoachById(coachId))?.id, coachId);
    expect(await coaches.getCoachesBySpecialty(''), isNotEmpty);
    final userId = (await repo.currentUser)!.id;
    final favorites = SupabaseFavoriteRepository(client, coaches);
    expect(
      await favorites.isFavorite(studentId: userId, coachId: coachId),
      isFalse,
    );
    await favorites.addFavorite(studentId: userId, coachId: coachId);
    expect(
      await favorites.isFavorite(studentId: userId, coachId: coachId),
      isTrue,
    );
    expect(
      (await favorites.getFavoriteCoaches(userId)).map((c) => c.id),
      contains(coachId),
    );
    await favorites.removeFavorite(studentId: userId, coachId: coachId);
    expect(
      await favorites.isFavorite(studentId: userId, coachId: coachId),
      isFalse,
    );
    await expectLater(
      favorites.getFavoriteCoaches('another-user'),
      throwsStateError,
    );
    final swipes = SupabaseSwipeRepository(client, coaches: coaches);
    const session = 'local-session';
    expect(
      (await swipes.getSwipeLimits(
        studentId: userId,
        sessionId: session,
      )).hasUndoableSwipe,
      isFalse,
    );
    await swipes.recordSwipe(
      studentId: userId,
      coachId: coachId,
      type: SwipeType.pass,
      sessionId: session,
    );
    expect(
      (await swipes.getSessionSwipes(studentId: userId, sessionId: session)),
      hasLength(1),
    );
    expect(
      await swipes.getSeenCoachIds(studentId: userId, sessionId: session),
      contains(coachId),
    );
    expect(
      (await swipes.getPassedCoaches(userId)).map((c) => c.id),
      contains(coachId),
    );
    expect(
      await swipes.undoLastSwipe(studentId: userId, sessionId: session),
      isNotNull,
    );
    await swipes.resetPassedCoaches(studentId: userId, sessionId: session);
    final storage = SupabaseMediaStorage(client);
    final chat = SupabaseChatRepository(client, storage);
    final conversation = await chat.openDirectConversation(
      studentId: userId,
      coachId: coachId,
    );
    expect(
      (await chat.getConversations(userId)).map((c) => c.id),
      contains(conversation.id),
    );
    expect((await chat.getConversation(conversation.id))?.id, conversation.id);
    expect(
      (await chat.findConversationBetween(
        studentId: userId,
        coachId: coachId,
      ))?.id,
      conversation.id,
    );
    expect(await chat.getMessages(conversation.id), isEmpty);
    final subscribed = Completer<void>();
    final delivered = Completer<void>();
    var refreshes = 0;
    final stream = chat.watchMessages(conversation.id).listen((messages) {
      if (++refreshes >= 2 && !subscribed.isCompleted) subscribed.complete();
      if (messages.any((message) => message.text == 'Local message') &&
          !delivered.isCompleted)
        delivered.complete();
    });
    addTearDown(stream.cancel);
    await subscribed.future.timeout(
      const Duration(seconds: 20),
      onTimeout: () => throw StateError(
        'message subscription refresh timed out: $refreshes',
      ),
    );
    // Realtime starts its database replication worker asynchronously on a cold stack.
    await Future<void>.delayed(const Duration(seconds: 5));
    await chat.sendMessage(
      conversationId: conversation.id,
      senderId: userId,
      text: 'Local message',
    );
    await delivered.future.timeout(
      const Duration(seconds: 20),
      onTimeout: () =>
          throw StateError('message event delivery timed out: $refreshes'),
    );
    expect(
      (await chat.getMessages(conversation.id)).single.text,
      'Local message',
    );
    expect(
      await chat.markMessagesAsRead(
        conversationId: conversation.id,
        readerId: userId,
      ),
      0,
    );
    expect(
      (await chat.getConversationSummaries(
        userId,
      )).map((c) => c.conversationId),
      contains(conversation.id),
    );
    await expectLater(
      chat.sendMessage(conversationId: conversation.id, senderId: userId),
      throwsArgumentError,
    );
    final avatar = await storage.uploadMedia(
      ownerId: userId,
      fileName: 'avatar.png',
      mediaType: MediaType.image,
      bytes: [137, 80, 78, 71],
    );
    expect(avatar.url, contains('/storage/v1/object/public/avatars/'));
    expect(await storage.resolveDisplayUrl(avatar.url), avatar.url);
    final privateImage = await storage.uploadMedia(
      ownerId: userId,
      fileName: 'image.png',
      mediaType: MediaType.image,
      bytes: [137, 80, 78, 71],
      folder: 'chat-media',
    );
    expect(
      await storage.resolveDisplayUrl(privateImage.url),
      contains('/storage/v1/object/sign/chat-media/'),
    );
    await storage.deleteMedia(avatar.storagePath);
    await storage.deleteMedia(privateImage.storagePath);
  });
  test('local realtime accepts a postgres subscription', () async {
    final client = SupabaseClient(
      Platform.environment['GYMDER_E2E_URL']!,
      Platform.environment['GYMDER_E2E_ANON_KEY']!,
      authOptions: const AuthClientOptions(authFlowType: AuthFlowType.implicit),
    );
    addTearDown(client.dispose);
    final joined = Completer<void>();
    client
        .channel('smoke')
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'coaches',
          callback: (_) {},
        )
        .subscribe((status, error) {
          if (status == RealtimeSubscribeStatus.subscribed &&
              !joined.isCompleted)
            joined.complete();
          if (status == RealtimeSubscribeStatus.channelError &&
              !joined.isCompleted)
            joined.completeError(StateError('Realtime join failed'));
        });
    await joined.future.timeout(const Duration(seconds: 30));
  });
}
