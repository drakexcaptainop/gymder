import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/dependencies.dart';
import '../domain/auth/app_user.dart';
import 'session_controller.dart';

class RoleSwitchButton extends StatefulWidget {
  const RoleSwitchButton({super.key, required this.target});
  final UserRole target;

  @override
  State<RoleSwitchButton> createState() => _RoleSwitchButtonState();
}

class _RoleSwitchButtonState extends State<RoleSwitchButton> {
  bool _busy = false;

  Future<void> _switch() async {
    setState(() => _busy = true);
    try {
      await context.read<AppDependencies>().switchRole(widget.target);
      if (!mounted) return;
      await context.read<SessionController>().refreshCurrentUser();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('No se pudo cambiar de rol. Intenta de nuevo.'),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!context.read<AppDependencies>().supportsRoleSwitch) {
      return const SizedBox.shrink();
    }
    return SafeArea(
      bottom: false,
      child: Align(
        alignment: Alignment.centerRight,
        child: TextButton(
          onPressed: _busy ? null : _switch,
          child: Text(
            widget.target == UserRole.coach
                ? 'Cambiar a coach'
                : 'Cambiar a estudiante',
          ),
        ),
      ),
    );
  }
}
