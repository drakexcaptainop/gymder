import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../core/dependencies.dart';
import '../domain/models/coach.dart';
import '../features/student/student_support.dart';
import 'app_routes.dart';

/// Catálogo público, sin operaciones vinculadas a una identidad.
class PublicCoachesPage extends StatefulWidget {
  const PublicCoachesPage({super.key});

  @override
  State<PublicCoachesPage> createState() => _PublicCoachesPageState();
}

class _PublicCoachesPageState extends State<PublicCoachesPage> {
  late Future<List<Coach>> _coaches;

  @override
  void initState() {
    super.initState();
    _load();
  }

  void _load() {
    _coaches = context.read<AppDependencies>().getDiscoveryCoaches();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Explorar coaches')),
    body: FutureBuilder<List<Coach>>(
      future: _coaches,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasError) {
          return Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text('No pudimos cargar los coaches.'),
                TextButton(
                  onPressed: () => setState(_load),
                  child: const Text('Reintentar'),
                ),
              ],
            ),
          );
        }
        final coaches = snapshot.requireData;
        if (coaches.isEmpty)
          return const Center(child: Text('No hay coaches disponibles.'));
        return ListView.builder(
          itemCount: coaches.length,
          itemBuilder: (context, index) {
            final coach = coaches[index];
            return ExpansionTile(
              leading: CircleAvatar(
                foregroundImage: coachImage(coach.coverPhoto, 160),
              ),
              title: Text(coach.name),
              subtitle: Text(coachLocation(coach)),
              childrenPadding: const EdgeInsets.all(16),
              children: [
                if (coach.bio case final bio?) Text(bio),
                Text(coachPrice(coach)),
                TextButton(
                  onPressed: () => context.pushNamed(AppRoutes.login),
                  child: const Text('Inicia sesión para contactar'),
                ),
              ],
            );
          },
        );
      },
    ),
  );
}
