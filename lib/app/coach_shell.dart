import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../ui/ui.dart';

/// Cáscara del coach con una pila preservada por destino.
class CoachShell extends StatelessWidget {
  const CoachShell({super.key, required this.navigationShell});

  final StatefulNavigationShell navigationShell;

  static const destinations = [
    AppNavDestination(label: 'Panel', icon: LucideIcons.house),
    AppNavDestination(label: 'Favoritos recibidos', icon: LucideIcons.users),
    AppNavDestination(label: 'Mensajes', icon: LucideIcons.messageCircle),
    AppNavDestination(label: 'Mi perfil', icon: LucideIcons.user),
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
