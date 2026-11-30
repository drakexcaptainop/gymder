import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../ui/ui.dart';
import '../domain/auth/app_user.dart';
import 'role_switch_button.dart';

/// Cáscara del coach con una pila preservada por destino.
class CoachShell extends StatelessWidget {
  const CoachShell({super.key, required this.navigationShell});

  final StatefulNavigationShell navigationShell;

  static const destinations = [
    AppNavDestination(label: 'Panel', icon: LucideIcons.house),
    AppNavDestination(label: 'Interesados', icon: LucideIcons.users),
    AppNavDestination(label: 'Mensajes', icon: LucideIcons.messageCircle),
    AppNavDestination(label: 'Mi perfil', icon: LucideIcons.user),
  ];

  @override
  Widget build(BuildContext context) => Scaffold(
    body: Column(
      children: [
        const RoleSwitchButton(target: UserRole.student),
        Expanded(child: navigationShell),
      ],
    ),
    bottomNavigationBar: AppBottomNav(
      destinations: destinations,
      currentIndex: navigationShell.currentIndex,
      onSelected: (index) => navigationShell.goBranch(index),
    ),
  );
}
