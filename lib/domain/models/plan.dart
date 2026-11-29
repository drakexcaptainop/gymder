import 'coach.dart';

/// Nivel del plan (plans.tier).
enum PlanTier { start, plus, pro }

/// Periodicidad del precio del plan (§7.4).
enum PlanBillingPeriod { monthly, total }

/// Plan de entrenamiento de un coach (tabla plans).
/// Nota de producto (§7.4): no hay pago in-app; el pago se acuerda directamente
/// con el coach.
class Plan {
  final String id;
  final String coachId;
  final PlanTier tier;
  final String title;
  final String? description;
  final int? durationWeeks;
  final double price;
  final String currencyCode; // 'BOB', 'USD'...
  final PlanBillingPeriod billingPeriod;
  final CoachModality? modality;
  final int? sessionsPerWeek;
  final List<String> includes;
  final String? targetAudience; // a quién va dirigido
  final String? requirements; // requisitos
  final String? cancellationPolicy; // política de cancelación
  final bool isPopular; // solo uno por coach
  final int sortOrder;
  final bool isActive; // plans.status == 'active'

  const Plan({
    required this.id,
    required this.coachId,
    this.tier = PlanTier.start,
    required this.title,
    this.description,
    this.durationWeeks,
    required this.price,
    required this.currencyCode,
    this.billingPeriod = PlanBillingPeriod.monthly,
    this.modality,
    this.sessionsPerWeek,
    this.includes = const [],
    this.targetAudience,
    this.requirements,
    this.cancellationPolicy,
    this.isPopular = false,
    this.sortOrder = 0,
    this.isActive = true,
  });

  Plan copyWith({
    PlanTier? tier,
    String? title,
    String? description,
    int? durationWeeks,
    double? price,
    String? currencyCode,
    PlanBillingPeriod? billingPeriod,
    CoachModality? modality,
    int? sessionsPerWeek,
    List<String>? includes,
    String? targetAudience,
    String? requirements,
    String? cancellationPolicy,
    bool? isPopular,
    int? sortOrder,
    bool? isActive,
  }) {
    return Plan(
      id: id,
      coachId: coachId,
      tier: tier ?? this.tier,
      title: title ?? this.title,
      description: description ?? this.description,
      durationWeeks: durationWeeks ?? this.durationWeeks,
      price: price ?? this.price,
      currencyCode: currencyCode ?? this.currencyCode,
      billingPeriod: billingPeriod ?? this.billingPeriod,
      modality: modality ?? this.modality,
      sessionsPerWeek: sessionsPerWeek ?? this.sessionsPerWeek,
      includes: includes ?? this.includes,
      targetAudience: targetAudience ?? this.targetAudience,
      requirements: requirements ?? this.requirements,
      cancellationPolicy: cancellationPolicy ?? this.cancellationPolicy,
      isPopular: isPopular ?? this.isPopular,
      sortOrder: sortOrder ?? this.sortOrder,
      isActive: isActive ?? this.isActive,
    );
  }
}
