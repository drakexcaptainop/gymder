import 'package:flutter_test/flutter_test.dart';
import 'package:gymder/application/chat/chat_use_cases.dart';
import 'package:gymder/application/quick_replies/quick_reply_use_cases.dart';
import 'package:gymder/application/reviews/review_use_cases.dart';
import 'package:gymder/domain/models/contact_request.dart';

import '../../support/fixtures.dart';

void main() {
  late Fixture f;
  setUp(() => f = Fixture());

  group('ReplyToReview', () {
    test('el coach puede responder una reseña de su perfil', () async {
      f.chat.openConversation(laura, anaCoach);
      final created = await CreateReview(f.reviews)(
        studentId: laura,
        coachId: anaCoach,
        rating: 5,
        comment: 'Excelente guía de movilidad',
      );
      expect(created.coachReply, isNull);

      final replied = await ReplyToReview(f.reviews)(
        reviewId: created.id,
        coachId: anaCoach,
        reply: '  Muchas gracias Laura, nos vemos el lunes.  ',
      );

      expect(replied.coachReply, 'Muchas gracias Laura, nos vemos el lunes.');
      expect(replied.repliedAt, f.now);
      final stored = await GetCoachReviews(f.reviews)(anaCoach);
      expect(stored.single.coachReply, replied.coachReply);
    });

    test('rechaza respuesta vacía o de más de 1000 caracteres', () async {
      final reviews = await GetCoachReviews(f.reviews)(carlosCoach);
      final id = reviews.first.id;
      final useCase = ReplyToReview(f.reviews);

      expect(
        useCase(reviewId: id, coachId: carlosCoach, reply: '   '),
        throwsA(isA<ArgumentError>()),
      );
      expect(
        useCase(reviewId: id, coachId: carlosCoach, reply: 'a' * 1001),
        throwsA(isA<ArgumentError>()),
      );
    });

    test('rechaza responder reseñas inexistentes o de otro coach', () async {
      final reviews = await GetCoachReviews(f.reviews)(carlosCoach);
      final id = reviews.first.id;
      final useCase = ReplyToReview(f.reviews);

      expect(
        useCase(reviewId: 'no-existe', coachId: carlosCoach, reply: 'Gracias'),
        throwsA(isA<StateError>()),
      );
      expect(
        useCase(reviewId: id, coachId: anaCoach, reply: 'Gracias'),
        throwsA(isA<StateError>()),
      );
    });
  });

  group('Chat con imagen y plan consultado', () {
    test('SendChatImageMessage sube vía MediaStorage y publica el mensaje', () async {
      final sent = await SendChatImageMessage(f.chat, f.mediaStorage)(
        conversationId: convJorgeCarlos,
        senderId: jorge,
        fileName: 'progreso.jpg',
        bytes: const [1, 2, 3, 4],
        caption: 'Mi rutina de hoy',
      );

      expect(sent.hasImage, isTrue);
      expect(sent.imageUrl, startsWith('local://media/chat-media/'));
      expect(sent.text, 'Mi rutina de hoy');
      expect(f.mediaStorage.containsPath('chat-media/$jorge/progreso.jpg'), isTrue);
    });

    test('permite enviar imagen sin texto', () async {
      final sent = await SendChatImageMessage(f.chat, f.mediaStorage)(
        conversationId: convJorgeCarlos,
        senderId: carlosProfile,
        fileName: 'horarios.png',
        bytes: const [10, 20],
      );

      expect(sent.hasImage, isTrue);
      expect(sent.text, isEmpty);
    });

    test('aceptar solicitud propaga el plan consultado a la conversación', () async {
      await f.contacts.resolveRequest(
        requestId: '50000000-0000-4000-8000-000000000011',
        coachId: carlosCoach,
        status: ContactRequestStatus.accepted,
      );

      final conv = await FindConversationBetween(f.chat)(
        studentId: '10000000-0000-4000-8000-000000000011',
        coachId: carlosCoach,
      );
      expect(conv, isNotNull);
      expect(conv!.inquiredPlanTitle, 'Plus');

      final summaries = await GetConversationSummaries(f.chat)(carlosProfile);
      final match = summaries.firstWhere((s) => s.conversationId == conv.id);
      expect(match.inquiredPlanTitle, 'Plus');
    });
  });

  group('QuickReplyTemplates CRUD', () {
    test('lista plantillas iniciales y permite crear, editar y borrar', () async {
      final getAll = GetQuickReplyTemplates(f.quickReplies);
      final create = CreateQuickReplyTemplate(f.quickReplies);
      final update = UpdateQuickReplyTemplate(f.quickReplies);
      final delete = DeleteQuickReplyTemplate(f.quickReplies);

      final initial = await getAll(carlosCoach);
      expect(initial.length, 3);

      final created = await create(
        coachId: carlosCoach,
        title: '  Clase de prueba  ',
        body: '  Podemos agendar una sesión de diagnóstico esta semana.  ',
      );
      expect(created.title, 'Clase de prueba');
      expect(
        created.body,
        'Podemos agendar una sesión de diagnóstico esta semana.',
      );
      expect((await getAll(carlosCoach)).length, 4);

      final edited = await update(
        coachId: carlosCoach,
        templateId: created.id,
        title: 'Sesión inicial',
        body: 'Te ofrezco una sesión inicial para evaluar tu nivel.',
      );
      expect(edited.title, 'Sesión inicial');
      expect(
        edited.body,
        'Te ofrezco una sesión inicial para evaluar tu nivel.',
      );

      await delete(coachId: carlosCoach, templateId: created.id);
      expect((await getAll(carlosCoach)).length, 3);
    });

    test('valida límites y pertenencia al coach', () async {
      final create = CreateQuickReplyTemplate(f.quickReplies);
      final update = UpdateQuickReplyTemplate(f.quickReplies);
      final delete = DeleteQuickReplyTemplate(f.quickReplies);

      expect(
        create(coachId: carlosCoach, title: '  ', body: 'Hola'),
        throwsA(isA<ArgumentError>()),
      );
      expect(
        create(coachId: carlosCoach, title: 'Saludo', body: '  '),
        throwsA(isA<ArgumentError>()),
      );
      expect(
        update(
          coachId: anaCoach,
          templateId: 'qr_1',
          title: 'X',
          body: 'Y',
        ),
        throwsA(isA<StateError>()),
      );
      expect(
        delete(coachId: anaCoach, templateId: 'qr_1'),
        throwsA(isA<StateError>()),
      );
    });
  });
}
