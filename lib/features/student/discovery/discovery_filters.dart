import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/theme/app_theme.dart';
import '../../../domain/models/coach.dart';
import '../../../domain/models/swipe.dart';
import '../../../ui/ui.dart';
import '../student_support.dart';
import 'discovery_controller.dart';

Future<DiscoveryFilter?> showDiscoveryFilters(
  BuildContext context,
  DiscoveryController discovery,
) => showAppBottomSheet<DiscoveryFilter>(
  context,
  builder: (_) => ChangeNotifierProvider(
    create: (_) => _FilterEditor(discovery)..count(),
    child: const _FilterSheet(),
  ),
);

class _FilterEditor extends ChangeNotifier {
  _FilterEditor(this.discovery) : filter = discovery.filter;
  final DiscoveryController discovery;
  DiscoveryFilter filter;
  int? results;
  Object? error;
  Timer? _timer;
  int _revision = 0;

  static const maxPrice = 2000.0;
  RangeValues get prices =>
      RangeValues(filter.minPrice ?? 0, filter.maxPrice ?? maxPrice);

  void edit({
    CoachModality? modality,
    double? distance,
    List<String>? specialties,
    RangeValues? range,
    double? rating,
    String? gender,
    String? language,
    bool clear = false,
  }) {
    filter = clear
        ? const DiscoveryFilter()
        : DiscoveryFilter(
            modality: modality == CoachModality.hybrid
                ? null
                : modality ?? filter.modality,
            maxDistanceKm: distance ?? filter.maxDistanceKm,
            specialties: specialties ?? filter.specialties,
            minPrice: range == null
                ? filter.minPrice
                : (range.start == 0 ? null : range.start),
            maxPrice: range == null
                ? filter.maxPrice
                : (range.end == maxPrice ? null : range.end),
            minRating: rating == 0 ? null : rating ?? filter.minRating,
            gender: gender == '' ? null : gender ?? filter.gender,
            language: language == '' ? null : language ?? filter.language,
          );
    count(debounce: true);
  }

  void count({bool debounce = false}) {
    _timer?.cancel();
    final revision = ++_revision;
    final draft = filter;
    results = null;
    error = null;
    notifyListeners();
    Future<void> query() async {
      try {
        final count = await discovery.count(draft);
        if (revision != _revision) return;
        results = count;
      } catch (failure) {
        if (revision != _revision) return;
        error = failure;
      }
      notifyListeners();
    }

    if (debounce) {
      _timer = Timer(const Duration(milliseconds: 180), query);
    } else {
      unawaited(query());
    }
  }

  @override
  void dispose() {
    _revision++;
    _timer?.cancel();
    super.dispose();
  }
}

class _FilterSheet extends StatelessWidget {
  const _FilterSheet();

  static const specialties = [
    'Fuerza',
    'Hipertrofia',
    'Pérdida de grasa',
    'Funcional',
    'CrossFit',
    'Running',
    'Yoga',
    'Pilates',
    'Calistenia',
    'Rehabilitación',
    'Deportes específicos',
    'Adulto mayor',
    'Embarazo',
  ];

  @override
  Widget build(BuildContext context) {
    final editor = context.watch<_FilterEditor>();
    final filter = editor.filter;
    final prices = editor.prices;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 12, 4),
          child: Row(
            children: [
              const Expanded(
                child: Text('Filtros', style: AppTypography.title),
              ),
              IconButton(
                tooltip: 'Cerrar',
                onPressed: () => Navigator.of(context).pop(),
                icon: const Icon(LucideIcons.x),
              ),
            ],
          ),
        ),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
            children: [
              _group('Modalidad', [
                for (final mode in [
                  CoachModality.hybrid,
                  CoachModality.inPerson,
                  CoachModality.online,
                ])
                  AppChip(
                    label: mode == CoachModality.hybrid
                        ? 'Ambas'
                        : modalityLabel(mode),
                    selected: (filter.modality ?? CoachModality.hybrid) == mode,
                    onSelected: (_) => editor.edit(modality: mode),
                  ),
              ]),
              Text(
                'Distancia máxima · ${(filter.maxDistanceKm ?? editor.discovery.preferredRadiusKm ?? 100).round()} km',
                style: AppTypography.label,
              ),
              Slider(
                value:
                    filter.maxDistanceKm ??
                    editor.discovery.preferredRadiusKm ??
                    100,
                min: 1,
                max: 100,
                divisions: 99,
                onChanged: (value) => editor.edit(distance: value),
                semanticFormatterCallback: (value) =>
                    '${value.round()} kilómetros',
              ),
              _group('Especialidad', [
                for (final specialty in specialties)
                  AppChip(
                    label: specialty,
                    selected: filter.specialties.contains(specialty),
                    onSelected: (selected) {
                      final items = filter.specialties.toSet();
                      selected ? items.add(specialty) : items.remove(specialty);
                      editor.edit(specialties: items.toList());
                    },
                  ),
              ]),
              Text(
                'Precio mensual · ${amount(prices.start)} a ${amount(prices.end)}',
                style: AppTypography.label,
              ),
              RangeSlider(
                values: prices,
                max: _FilterEditor.maxPrice,
                divisions: 100,
                onChanged: (value) => editor.edit(range: value),
              ),
              _group('Calificación mínima', [
                for (final rating in [0.0, 3.0, 4.0, 4.5])
                  AppChip(
                    label: rating == 0 ? 'Todas' : '${amount(rating)}+',
                    selected: (filter.minRating ?? 0) == rating,
                    onSelected: (_) => editor.edit(rating: rating),
                  ),
              ]),
              _group('Género del coach', [
                for (final option in const {
                  '': 'Indistinto',
                  'f': 'Mujer',
                  'm': 'Hombre',
                }.entries)
                  AppChip(
                    label: option.value,
                    selected: (filter.gender ?? '') == option.key,
                    onSelected: (_) => editor.edit(gender: option.key),
                  ),
              ]),
              _group('Idioma', [
                for (final language in [
                  '',
                  'Español',
                  'Inglés',
                  'Quechua',
                  'Aimara',
                  'Portugués',
                ])
                  AppChip(
                    label: language.isEmpty ? 'Cualquiera' : language,
                    selected: (filter.language ?? '') == language,
                    onSelected: (_) => editor.edit(language: language),
                  ),
              ]),
            ],
          ),
        ),
        if (editor.error case final failure?)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Text(
              isOffline(failure)
                  ? 'Sin conexión'
                  : 'No se pudieron contar los resultados.',
              style: AppTypography.secondary.copyWith(
                color: AppColors.errorText,
              ),
            ),
          ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
          child: Row(
            children: [
              Expanded(
                child: SecondaryButton(
                  label: 'Limpiar',
                  onPressed: () => editor.edit(clear: true),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                flex: 2,
                child: PrimaryButton(
                  label: editor.error != null
                      ? 'Reintentar'
                      : 'Aplicar (${editor.results ?? 0} resultados)',
                  enabled: editor.error != null || editor.results != null,
                  isLoading: editor.error == null && editor.results == null,
                  onPressed: editor.error != null
                      ? editor.count
                      : () => Navigator.of(context).pop(filter),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _group(String title, List<Widget> chips) => Padding(
    padding: const EdgeInsets.only(bottom: 16),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: AppTypography.label),
        const SizedBox(height: 8),
        Wrap(spacing: 8, runSpacing: 6, children: chips),
      ],
    ),
  );
}
