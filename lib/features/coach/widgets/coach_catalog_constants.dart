import '../../../domain/models/coach.dart';
import '../../../domain/models/student_profile.dart';

/// Catálogos oficiales de Its Gymtastic según `design/PROMPT.md` §6.1 y §6.2.
abstract final class CoachCatalog {
  static const specialties = <String>[
    'Fuerza',
    'Hipertrofia',
    'Pérdida de grasa',
    'Funcional',
    'Crossfit',
    'Running',
    'Yoga',
    'Pilates',
    'Calistenia',
    'Rehabilitación',
    'Deportes específicos',
    'Adulto mayor',
    'Embarazo',
  ];

  static const languages = <String>[
    'Español',
    'Inglés',
    'Quechua',
    'Portugués',
  ];

  static const studentGoals = <String>[
    'Bajar de peso',
    'Ganar músculo',
    'Fuerza',
    'Resistencia',
    'Movilidad',
    'Rehabilitación',
    'Preparación para competencia',
    'Salud general',
  ];

  static String modalityLabel(CoachModality modality) => switch (modality) {
    CoachModality.inPerson => 'Presencial',
    CoachModality.online => 'Online',
    CoachModality.hybrid => 'Ambas',
  };

  static String modalityFullLabel(CoachModality modality) => switch (modality) {
    CoachModality.inPerson => 'Presencial',
    CoachModality.online => 'Online',
    CoachModality.hybrid => 'Presencial y online',
  };

  static String studentLevelLabel(StudentLevel level) => switch (level) {
    StudentLevel.beginner => 'Principiante',
    StudentLevel.intermediate => 'Intermedio',
    StudentLevel.advanced => 'Avanzado',
  };

  static String verificationLabel(VerificationStatus status) => switch (status) {
    VerificationStatus.notSubmitted => 'Sin enviar',
    VerificationStatus.inReview => 'En revisión',
    VerificationStatus.verified => 'Verificado',
    VerificationStatus.rejected => 'Rechazado',
  };

  static String formatPrice(double amount, String? currencyCode) {
    final rounded = amount == amount.roundToDouble()
        ? amount.toInt().toString()
        : amount.toStringAsFixed(0);
    final code = currencyCode?.toUpperCase();
    if (code == 'USD') return '\$$rounded';
    if (code == null || code.isEmpty || code == 'BOB') return 'Bs $rounded';
    return '$code $rounded';
  }
}
