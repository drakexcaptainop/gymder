import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../features/student/discovery/discovery_page.dart';
import '../features/student/profile/student_consent.dart';
import '../features/student/student_match_page.dart';
import '../ui/ui.dart';
import '../domain/auth/app_user.dart';
import 'role_switch_button.dart';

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
  Widget build(BuildContext context) => StudentConsentGate(
    child: StudentMatchWatcher(
      child: Scaffold(
        body: Provider.value(
          value: DiscoveryTabVisibility(
            navigationShell.currentIndex == 0 &&
                (ModalRoute.isCurrentOf(context) ?? true),
          ),
          child: Column(
            children: [
              const RoleSwitchButton(target: UserRole.coach),
              Expanded(child: navigationShell),
            ],
          ),
        ),
        bottomNavigationBar: AppBottomNav(
          destinations: destinations,
          currentIndex: navigationShell.currentIndex,
          onSelected: (index) => navigationShell.goBranch(index),
        ),
      ),
    ),
  );
}
