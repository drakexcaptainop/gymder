import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../ui/ui.dart';

/// Cáscara del estudiante con una pila preservada por destino.
class StudentShell extends StatelessWidget {
  const StudentShell({super.key, required this.navigationShell});

  final StatefulNavigationShell navigationShell;

  static const destinations = [
    AppNavDestination(label: 'Descubrir', icon: LucideIcons.rectangleVertical),
    AppNavDestination(label: 'Favoritos', icon: LucideIcons.heart),
    AppNavDestination(label: 'Mensajes', icon: LucideIcons.messageCircle),
    AppNavDestination(label: 'Perfil', icon: LucideIcons.user),
  ];

  @override
  Widget build(BuildContext context) => Scaffold(
    body: navigationShell,
    bottomNavigationBar: AppBottomNav(
      destinations: destinations,
      currentIndex: navigationShell.currentIndex,
      onSelected: (index) => navigationShell.goBranch(index),
    ),
  );
}
