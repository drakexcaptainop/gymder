import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/theme/app_theme.dart';
import '../../../domain/models/coach.dart';
import '../../../domain/models/plan.dart';
import '../../../ui/ui.dart';
import '../../messages/utils/adaptive_route.dart';
import '../widgets/coach_catalog_constants.dart';
import '../widgets/coach_toggle_row.dart';
import '../widgets/segmented_selector.dart';

/// Formulario completo de creación/edición de un plan del coach (§8.4).
class CoachPlanFormPage extends StatefulWidget {
  const CoachPlanFormPage({
    super.key,
    required this.coachId,
    required this.coachName,
    this.existingPlan,
    this.canActivateNewPlan = true,
    required this.onSave,
    this.onDelete,
  });

  final String coachId;
  final String coachName;
  final Plan? existingPlan;
  final bool canActivateNewPlan;
  final Future<String?> Function(Plan plan, {required bool isNew}) onSave;
  final Future<String?> Function(String planId)? onDelete;

  @override
  State<CoachPlanFormPage> createState() => _CoachPlanFormPageState();
}

class _CoachPlanFormPageState extends State<CoachPlanFormPage> {
  late final TextEditingController _titleCtrl;
  late final TextEditingController _descCtrl;
  late final TextEditingController _weeksCtrl;
  late final TextEditingController _priceCtrl;
  late final TextEditingController _sessionsCtrl;
  late final TextEditingController _targetCtrl;
  late final TextEditingController _requirementsCtrl;
  late final TextEditingController _cancelCtrl;
  late final List<TextEditingController> _includeCtrls;

  late PlanBillingPeriod _billingPeriod;
  late CoachModality _modality;
  late bool _isPopular;
  late bool _isActive;
  bool _isSubmitting = false;
  String? _titleError;
  String? _priceError;
  String? _includesError;
  String? _formError;

  bool get _isEditing => widget.existingPlan != null;
  int get _existingIncludesCount =>
      widget.existingPlan?.includes
          .map((e) => e.trim())
          .where((e) => e.isNotEmpty)
          .length ??
      0;
  int get _minRequiredIncludes =>
      !_isEditing ? 3 : (_existingIncludesCount < 3 ? _existingIncludesCount : 3);
  bool get _canToggleActive => _isActive || widget.canActivateNewPlan;

  @override
  void initState() {
    super.initState();
    final p = widget.existingPlan;
    _titleCtrl = TextEditingController(text: p?.title ?? '');
    _descCtrl = TextEditingController(text: p?.description ?? '');
    _weeksCtrl = TextEditingController(text: (p?.durationWeeks ?? 8).toString());
    _priceCtrl = TextEditingController(
      text: p != null ? p.price.toInt().toString() : '250',
    );
    _sessionsCtrl = TextEditingController(
      text: (p?.sessionsPerWeek ?? 3).toString(),
    );
    _targetCtrl = TextEditingController(text: p?.targetAudience ?? '');
    _requirementsCtrl = TextEditingController(text: p?.requirements ?? '');
    _cancelCtrl = TextEditingController(text: p?.cancellationPolicy ?? '');
    final includes = p?.includes ?? const [];
    _includeCtrls = includes.isEmpty
        ? [
            TextEditingController(),
            TextEditingController(),
            TextEditingController(),
          ]
        : [for (final item in includes) TextEditingController(text: item)];
    _billingPeriod = p?.billingPeriod ?? PlanBillingPeriod.monthly;
    _modality = p?.modality ?? CoachModality.inPerson;
    _isPopular = p?.isPopular ?? false;
    _isActive = p?.isActive ?? widget.canActivateNewPlan;
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    _descCtrl.dispose();
    _weeksCtrl.dispose();
    _priceCtrl.dispose();
    _sessionsCtrl.dispose();
    _targetCtrl.dispose();
    _requirementsCtrl.dispose();
    _cancelCtrl.dispose();
    for (final c in _includeCtrls) {
      c.dispose();
    }
    super.dispose();
  }

  Plan _buildDraftPlan() {
    final existing = widget.existingPlan;
    final weeks = int.tryParse(_weeksCtrl.text.trim());
    final price = double.tryParse(_priceCtrl.text.trim()) ?? 0;
    final sessions = int.tryParse(_sessionsCtrl.text.trim());
    final includes = _includeCtrls
        .map((c) => c.text.trim())
        .where((s) => s.isNotEmpty)
        .toList();

    return Plan(
      id: existing?.id ?? '',
      coachId: widget.coachId,
      tier: existing?.tier ?? PlanTier.plus,
      title: _titleCtrl.text.trim().isEmpty
          ? 'Plan sin nombre'
          : _titleCtrl.text.trim(),
      description: _descCtrl.text.trim().isEmpty ? null : _descCtrl.text.trim(),
      durationWeeks: weeks != null && weeks > 0 ? weeks : null,
      price: price < 0 ? 0 : price,
      currencyCode: existing?.currencyCode ?? 'BOB',
      billingPeriod: _billingPeriod,
      modality: _modality,
      sessionsPerWeek: sessions != null && sessions >= 0 ? sessions : null,
      includes: includes,
      targetAudience: _targetCtrl.text.trim().isEmpty
          ? null
          : _targetCtrl.text.trim(),
      requirements: _requirementsCtrl.text.trim().isEmpty
          ? null
          : _requirementsCtrl.text.trim(),
      cancellationPolicy: _cancelCtrl.text.trim().isEmpty
          ? null
          : _cancelCtrl.text.trim(),
      isPopular: _isPopular,
      sortOrder: existing?.sortOrder ?? 0,
      isActive: _isActive,
    );
  }

  void _openPreview() {
    Navigator.of(context).push(
      adaptivePageRoute<void>(
        context,
        (_) => CoachPlanPreviewPage(
          plan: _buildDraftPlan(),
          coachName: widget.coachName,
        ),
      ),
    );
  }

  Future<void> _save() async {
    final title = _titleCtrl.text.trim();
    final price = double.tryParse(_priceCtrl.text.trim());
    final nonEmptyIncludes = _includeCtrls
        .map((c) => c.text.trim())
        .where((s) => s.isNotEmpty)
        .toList();
    String? includesError;
    if (nonEmptyIncludes.length < _minRequiredIncludes) {
      includesError = _minRequiredIncludes == 3
          ? 'Agrega al menos 3 ítems en "Qué incluye".'
          : 'Conserva al menos $_minRequiredIncludes ítems o agrega hasta 6.';
    } else if (nonEmptyIncludes.length > 6) {
      includesError = 'Puedes incluir un máximo de 6 ítems.';
    }
    setState(() {
      _titleError = title.isEmpty ? 'El plan necesita un nombre' : null;
      _priceError = (price == null || price < 0)
          ? 'Ingresa un precio válido'
          : null;
      _includesError = includesError;
      _formError = null;
    });
    if (_titleError != null || _priceError != null || _includesError != null) {
      return;
    }

    setState(() => _isSubmitting = true);
    final err = await widget.onSave(_buildDraftPlan(), isNew: !_isEditing);
    if (!mounted) return;
    setState(() => _isSubmitting = false);
    if (err != null) {
      setState(() => _formError = err);
      return;
    }
    Navigator.of(context).pop(true);
  }

  Future<void> _confirmDelete() async {
    if (!_isEditing || widget.onDelete == null) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Eliminar plan'),
        content: const Text(
          '¿Seguro que deseas eliminar este plan? Esta acción no se puede deshacer.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancelar'),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            style: TextButton.styleFrom(foregroundColor: AppColors.errorText),
            child: const Text('Eliminar'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() => _isSubmitting = true);
    final err = await widget.onDelete!(widget.existingPlan!.id);
    if (!mounted) return;
    setState(() => _isSubmitting = false);
    if (err != null) {
      setState(() => _formError = err);
      return;
    }
    Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          tooltip: 'Volver',
          onPressed: () => Navigator.of(context).maybePop(),
          icon: const Icon(LucideIcons.chevronLeft, size: 24),
        ),
        title: Text(_isEditing ? 'Editar plan' : 'Nuevo plan'),
        actions: [
          TextButton(
            onPressed: _openPreview,
            style: TextButton.styleFrom(foregroundColor: AppColors.navy),
            child: const Text('Vista previa'),
          ),
        ],
        bottom: const PreferredSize(
          preferredSize: Size.fromHeight(1),
          child: Divider(height: 1, color: AppColors.lightGray),
        ),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(AppSpacing.page),
          children: [
            AppTextField(
              label: 'Nombre del plan',
              hint: 'Ej. Plan Fuerza 12 semanas',
              controller: _titleCtrl,
              errorText: _titleError,
              enabled: !_isSubmitting,
            ),
            const SizedBox(height: AppSpacing.md),
            AppTextField(
              label: 'Descripción',
              hint: 'Cómo trabajas y qué resultados busca el plan',
              controller: _descCtrl,
              maxLines: 3,
              enabled: !_isSubmitting,
            ),
            const SizedBox(height: AppSpacing.md),
            Row(
              children: [
                Expanded(
                  child: AppTextField(
                    label: 'Duración (semanas)',
                    controller: _weeksCtrl,
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    enabled: !_isSubmitting,
                  ),
                ),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: AppTextField(
                    label: 'Precio (Bs)',
                    controller: _priceCtrl,
                    errorText: _priceError,
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    enabled: !_isSubmitting,
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.md),
            const Text('Periodicidad', style: AppTypography.label),
            const SizedBox(height: AppSpacing.xs),
            CoachSegmentedSelector<PlanBillingPeriod>(
              options: const [
                (value: PlanBillingPeriod.monthly, label: 'Por mes'),
                (value: PlanBillingPeriod.total, label: 'Pago total'),
              ],
              selected: _billingPeriod,
              enabled: !_isSubmitting,
              onSelected: (v) => setState(() => _billingPeriod = v),
            ),
            const SizedBox(height: AppSpacing.md),
            const Text('Modalidad', style: AppTypography.label),
            const SizedBox(height: AppSpacing.xs),
            CoachSegmentedSelector<CoachModality>(
              options: const [
                (value: CoachModality.inPerson, label: 'Presencial'),
                (value: CoachModality.online, label: 'Online'),
                (value: CoachModality.hybrid, label: 'Ambas'),
              ],
              selected: _modality,
              enabled: !_isSubmitting,
              onSelected: (v) => setState(() => _modality = v),
            ),
            const SizedBox(height: AppSpacing.md),
            AppTextField(
              label: 'Sesiones por semana',
              controller: _sessionsCtrl,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              enabled: !_isSubmitting,
            ),
            const SizedBox(height: AppSpacing.lg),
            const Text('Qué incluye (3–6 ítems)', style: AppTypography.label),
            const SizedBox(height: AppSpacing.sm),
            for (var i = 0; i < _includeCtrls.length; i++) ...[
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _includeCtrls[i],
                      enabled: !_isSubmitting,
                      onChanged: (_) {
                        if (_includesError != null) {
                          setState(() => _includesError = null);
                        }
                      },
                      decoration: const InputDecoration(
                        hintText: 'Ej. Seguimiento por chat',
                      ),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.xs),
                  IconButton(
                    tooltip: 'Quitar ítem',
                    onPressed: _includeCtrls.length > 1 && !_isSubmitting
                        ? () {
                            setState(() {
                              _includeCtrls.removeAt(i).dispose();
                            });
                          }
                        : null,
                    icon: const Icon(LucideIcons.trash2, size: 18),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.sm),
            ],
            SecondaryButton(
              label: 'Agregar ítem',
              icon: LucideIcons.plus,
              enabled: _includeCtrls.length < 6 && !_isSubmitting,
              onPressed: () {
                setState(() => _includeCtrls.add(TextEditingController()));
              },
            ),
            if (_includesError != null) ...[
              const SizedBox(height: AppSpacing.xs),
              Text(
                _includesError!,
                style: AppTypography.secondary.copyWith(
                  color: AppColors.errorText,
                ),
              ),
            ] else if (_isEditing && _existingIncludesCount < 3) ...[
              const SizedBox(height: AppSpacing.xs),
              const Text(
                'Plan anterior al mínimo actual: puedes guardarlo así o completar entre 3 y 6 ítems.',
                style: AppTypography.secondary,
              ),
            ],
            const SizedBox(height: AppSpacing.lg),
            AppTextField(
              label: 'A quién va dirigido',
              hint: 'Ej. Principiantes e intermedios',
              controller: _targetCtrl,
              enabled: !_isSubmitting,
            ),
            const SizedBox(height: AppSpacing.md),
            AppTextField(
              label: 'Requisitos',
              hint: 'Ej. Acceso a gimnasio o equipamiento básico',
              controller: _requirementsCtrl,
              enabled: !_isSubmitting,
            ),
            const SizedBox(height: AppSpacing.md),
            AppTextField(
              label: 'Política de cancelación',
              hint: 'Ej. Aviso con 7 días de anticipación',
              controller: _cancelCtrl,
              enabled: !_isSubmitting,
            ),
            const SizedBox(height: AppSpacing.md),
            AppCard(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.lg,
                vertical: AppSpacing.sm,
              ),
              child: Column(
                children: [
                  CoachToggleRow(
                    title: 'Marcar como "Más popular"',
                    subtitle: 'Solo un plan puede tener esta etiqueta',
                    value: _isPopular,
                    enabled: !_isSubmitting,
                    onChanged: (v) => setState(() => _isPopular = v),
                  ),
                  const Divider(height: 12, color: AppColors.lightGray),
                  CoachToggleRow(
                    title: 'Plan activo',
                    subtitle: _canToggleActive
                        ? 'Máximo 5 planes activos al mismo tiempo'
                        : 'Llegaste al máximo de 5 planes activos. Desactiva otro para activar este.',
                    value: _isActive,
                    enabled: !_isSubmitting && _canToggleActive,
                    onChanged: (v) => setState(() => _isActive = v),
                  ),
                ],
              ),
            ),
            if (_formError != null) ...[
              const SizedBox(height: AppSpacing.md),
              AppCard(errorText: _formError),
            ],
            const SizedBox(height: AppSpacing.xl),
            Row(
              children: [
                if (_isEditing && widget.onDelete != null) ...[
                  Expanded(
                    child: SecondaryButton(
                      label: 'Eliminar',
                      icon: LucideIcons.trash2,
                      enabled: !_isSubmitting,
                      onPressed: _confirmDelete,
                    ),
                  ),
                  const SizedBox(width: AppSpacing.md),
                ],
                Expanded(
                  flex: 2,
                  child: PrimaryButton(
                    label: 'Guardar plan',
                    isLoading: _isSubmitting,
                    onPressed: _save,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Vista previa de cómo ve el estudiante el detalle del plan (§7.4 y §8.4).
class CoachPlanPreviewPage extends StatelessWidget {
  const CoachPlanPreviewPage({
    super.key,
    required this.plan,
    required this.coachName,
  });

  final Plan plan;
  final String coachName;

  @override
  Widget build(BuildContext context) {
    final period = plan.billingPeriod == PlanBillingPeriod.monthly
        ? '/ mes'
        : 'pago total';
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          tooltip: 'Volver',
          onPressed: () => Navigator.of(context).maybePop(),
          icon: const Icon(LucideIcons.chevronLeft, size: 24),
        ),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(plan.title, style: AppTypography.body.copyWith(fontWeight: FontWeight.w600)),
            Text('con $coachName', style: AppTypography.secondary),
          ],
        ),
        bottom: const PreferredSize(
          preferredSize: Size.fromHeight(1),
          child: Divider(height: 1, color: AppColors.lightGray),
        ),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(AppSpacing.page),
          children: [
            Container(
              padding: const EdgeInsets.all(AppSpacing.lg),
              decoration: BoxDecoration(
                color: AppColors.navy,
                borderRadius: BorderRadius.circular(AppRadii.card),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      if (plan.isPopular)
                        const AppBadge(label: 'Más popular')
                      else
                        const SizedBox.shrink(),
                      Text(
                        '${plan.durationWeeks ?? 4} semanas · '
                        '${plan.sessionsPerWeek != null && plan.sessionsPerWeek! > 0 ? '${plan.sessionsPerWeek} sesiones/sem' : 'a tu ritmo'}',
                        style: AppTypography.secondary.copyWith(
                          color: AppColors.white.withValues(alpha: 0.8),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.md),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.baseline,
                    textBaseline: TextBaseline.alphabetic,
                    children: [
                      Text(
                        CoachCatalog.formatPrice(plan.price, plan.currencyCode),
                        style: AppTypography.title.copyWith(
                          fontSize: 30,
                          color: AppColors.white,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        period,
                        style: AppTypography.body.copyWith(
                          color: AppColors.white.withValues(alpha: 0.8),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            if (plan.includes.isNotEmpty) ...[
              const SizedBox(height: AppSpacing.lg),
              const SectionHeader(title: 'Qué incluye'),
              const SizedBox(height: AppSpacing.sm),
              for (final item in plan.includes) ...[
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(LucideIcons.check, size: 18, color: AppColors.navy),
                    const SizedBox(width: AppSpacing.sm),
                    Expanded(child: Text(item, style: AppTypography.body)),
                  ],
                ),
                const SizedBox(height: AppSpacing.sm),
              ],
            ],
            if (plan.description != null && plan.description!.isNotEmpty) ...[
              const SizedBox(height: AppSpacing.md),
              const SectionHeader(title: 'Descripción'),
              const SizedBox(height: AppSpacing.xs),
              Text(
                plan.description!,
                style: AppTypography.body.copyWith(height: 1.5),
              ),
            ],
            if (plan.targetAudience != null &&
                plan.targetAudience!.isNotEmpty) ...[
              const SizedBox(height: AppSpacing.md),
              const SectionHeader(title: 'A quién va dirigido'),
              const SizedBox(height: AppSpacing.xs),
              Text(plan.targetAudience!, style: AppTypography.body),
            ],
            if (plan.requirements != null && plan.requirements!.isNotEmpty) ...[
              const SizedBox(height: AppSpacing.md),
              const SectionHeader(title: 'Requisitos'),
              const SizedBox(height: AppSpacing.xs),
              Text(plan.requirements!, style: AppTypography.body),
            ],
            if (plan.cancellationPolicy != null &&
                plan.cancellationPolicy!.isNotEmpty) ...[
              const SizedBox(height: AppSpacing.md),
              const SectionHeader(title: 'Política de cancelación'),
              const SizedBox(height: AppSpacing.xs),
              Text(plan.cancellationPolicy!, style: AppTypography.body),
            ],
            const SizedBox(height: AppSpacing.lg),
            Container(
              padding: const EdgeInsets.all(AppSpacing.md),
              decoration: BoxDecoration(
                color: AppColors.lightGray,
                borderRadius: BorderRadius.circular(AppRadii.card),
              ),
              child: const Text(
                'El pago se acuerda directamente con el coach. Its Gymtastic no cobra ni procesa pagos.',
                style: AppTypography.secondary,
              ),
            ),
            const SizedBox(height: AppSpacing.lg),
            const PrimaryButton(
              label: 'Consultar este plan (vista previa)',
              onPressed: null,
              enabled: false,
            ),
          ],
        ),
      ),
    );
  }
}
