/// Plantilla de respuesta rápida guardada por un coach para el chat (§8.3).
class QuickReplyTemplate {
  static const int maxTitleLength = 60;
  static const int maxBodyLength = 500;

  final String id;
  final String coachId;
  final String title;
  final String body;
  final int sortOrder;
  final DateTime createdAt;
  final DateTime updatedAt;

  const QuickReplyTemplate({
    required this.id,
    required this.coachId,
    required this.title,
    required this.body,
    this.sortOrder = 0,
    required this.createdAt,
    required this.updatedAt,
  });

  QuickReplyTemplate copyWith({
    String? title,
    String? body,
    int? sortOrder,
    DateTime? updatedAt,
  }) {
    return QuickReplyTemplate(
      id: id,
      coachId: coachId,
      title: title ?? this.title,
      body: body ?? this.body,
      sortOrder: sortOrder ?? this.sortOrder,
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }
}
