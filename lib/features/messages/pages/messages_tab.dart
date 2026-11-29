import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/dependencies.dart';
import '../../../core/preferences/app_preferences.dart';
import '../../../core/theme/app_theme.dart';
import '../../../domain/auth/app_user.dart';
import '../../../domain/models/conversation.dart';
import '../../../ui/ui.dart';
import '../controllers/messages_list_controller.dart';
import '../utils/adaptive_route.dart';
import '../utils/media_picker_helper.dart';
import 'chat_page.dart';

/// Pestaña de Mensajes compartida por estudiante y coach (§7.6 y §8.3).
class MessagesTab extends StatefulWidget {
  const MessagesTab({
    super.key,
    required this.role,
    this.profileId,
    this.coachId,
    this.preferences,
    this.pickImage,
    this.onOpenChat,
  });

  final UserRole role;

  /// Identificador de perfil (`profiles.id`) de la sesión actual.
  /// Solo recurre a `AppDependencies` en demos/tests cuando no se pasa ninguno.
  final String? profileId;

  /// Identificador de ficha profesional (`coaches.id`) cuando `role == UserRole.coach`.
  final String? coachId;

  /// Preferencias opcionales (útil en tests).
  final AppPreferences? preferences;

  /// Selector de imagen opcional para pasar a [ChatPage].
  final PickImageCallback? pickImage;

  /// Callback opcional al abrir una conversación; si se omite navega con `Navigator.push`.
  final void Function(ConversationSummary summary)? onOpenChat;

  @override
  State<MessagesTab> createState() => _MessagesTabState();
}

class _MessagesTabState extends State<MessagesTab> {
  late MessagesListController _controller;

  @override
  void initState() {
    super.initState();
    _initController();
  }

  void _initController() {
    final deps = context.read<AppDependencies>();
    final effectiveProfileId =
        widget.profileId ??
        (widget.role == UserRole.coach
            ? deps.currentCoachProfileId
            : deps.currentStudentId);
    _controller = MessagesListController(
      getSummaries: deps.getConversationSummaries,
      getBlockedUsers: deps.getBlockedUsers,
      getMutuallyBlockedUsers: deps.getMutuallyBlockedUsers,
      onBlocksChanged: deps.moderationService.onBlocksChanged,
      onConversationsChanged: deps.chatRepository.onConversationsChanged,
      profileId: effectiveProfileId,
    );
    _controller.load();
  }

  @override
  void didUpdateWidget(covariant MessagesTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.profileId != widget.profileId ||
        oldWidget.role != widget.role) {
      _controller.dispose();
      _initController();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _openConversation(ConversationSummary summary) async {
    if (widget.onOpenChat != null) {
      widget.onOpenChat!(summary);
      return;
    }
    await Navigator.of(context).push(
      adaptivePageRoute<void>(
        context,
        (_) => ChatPage(
          conversationId: summary.conversationId,
          role: widget.role,
          inquiredPlanTitle: summary.inquiredPlanTitle,
          otherDisplayName: summary.otherDisplayName,
          otherAvatarPath: summary.otherAvatarPath,
          otherProfileId: summary.otherProfileId,
          profileId: _controller.profileId,
          coachId: widget.role == UserRole.coach ? widget.coachId : null,
          preferences: widget.preferences,
          pickImage: widget.pickImage,
        ),
      ),
    );
    if (mounted) {
      await _controller.load();
    }
  }

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider<MessagesListController>.value(
      value: _controller,
      child: Scaffold(
        body: SafeArea(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Padding(
                padding: EdgeInsets.fromLTRB(
                  AppSpacing.page,
                  AppSpacing.lg,
                  AppSpacing.page,
                  AppSpacing.sm,
                ),
                child: Text('Mensajes', style: AppTypography.title),
              ),
              Expanded(
                child: Consumer<MessagesListController>(
                  builder: (context, controller, _) {
                    if (controller.isLoading && controller.summaries.isEmpty) {
                      return const _MessagesLoadingSkeleton();
                    }
                    if (controller.errorMessage != null) {
                      return Center(
                        child: ErrorState(
                          title: 'Sin conexión',
                          message: controller.errorMessage!,
                          onRetry: controller.load,
                        ),
                      );
                    }
                    if (controller.summaries.isEmpty) {
                      return RefreshIndicator(
                        color: AppColors.navy,
                        onRefresh: controller.load,
                        child: LayoutBuilder(
                          builder: (context, constraints) =>
                              SingleChildScrollView(
                                physics: const AlwaysScrollableScrollPhysics(),
                                child: ConstrainedBox(
                                  constraints: BoxConstraints(
                                    minHeight: constraints.maxHeight,
                                  ),
                                  child: Center(
                                    child: EmptyState(
                                      icon: LucideIcons.messageCircle,
                                      title: 'Sin conversaciones',
                                      message:
                                          'Cuando haya match podrás escribir aquí',
                                      actionLabel: 'Actualizar',
                                      onAction: controller.load,
                                    ),
                                  ),
                                ),
                              ),
                        ),
                      );
                    }
                    return RefreshIndicator(
                      color: AppColors.navy,
                      onRefresh: controller.load,
                      child: ListView.separated(
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppSpacing.page,
                          vertical: AppSpacing.xs,
                        ),
                        itemCount: controller.summaries.length,
                        separatorBuilder: (_, _) =>
                            const Divider(height: 1, color: AppColors.lightGray),
                        itemBuilder: (context, index) {
                          final item = controller.summaries[index];
                          return _ConversationRow(
                            summary: item,
                            currentProfileId: controller.profileId,
                            showPlanTag: widget.role == UserRole.coach,
                            onTap: () => _openConversation(item),
                          );
                        },
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MessagesLoadingSkeleton extends StatelessWidget {
  const _MessagesLoadingSkeleton();

  @override
  Widget build(BuildContext context) {
    return ListView.separated(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.page,
        vertical: AppSpacing.md,
      ),
      itemCount: 4,
      separatorBuilder: (_, _) => const SizedBox(height: AppSpacing.lg),
      itemBuilder: (_, _) => const Row(
        children: [
          SkeletonBox(width: 52, height: 52, radius: 26),
          SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SkeletonBox(width: 150, height: 16, radius: 6),
                SizedBox(height: AppSpacing.sm),
                SkeletonBox(height: 14, radius: 6),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ConversationRow extends StatelessWidget {
  const _ConversationRow({
    required this.summary,
    required this.currentProfileId,
    required this.showPlanTag,
    required this.onTap,
  });

  final ConversationSummary summary;
  final String currentProfileId;
  final bool showPlanTag;
  final VoidCallback onTap;

  String _formatTime(DateTime dateTime) {
    final local = dateTime.toLocal();
    final hh = local.hour.toString().padLeft(2, '0');
    final mm = local.minute.toString().padLeft(2, '0');
    return '$hh:$mm';
  }

  String _previewText() {
    final last = summary.lastMessage;
    if (last == null) return 'Conversación abierta';
    final prefix = last.senderId == currentProfileId ? 'Tú: ' : '';
    if (last.hasImage && last.text.isEmpty) {
      return '${prefix}Imagen';
    }
    return '$prefix${last.text}';
  }

  @override
  Widget build(BuildContext context) {
    final hasUnread = summary.unreadCount > 0;
    return Semantics(
      button: true,
      label:
          'Conversación con ${summary.otherDisplayName}${hasUnread ? ', ${summary.unreadCount} sin leer' : ''}',
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppRadii.control),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 72),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: AppSpacing.md),
            child: Row(
              children: [
                AppAvatar(
                  name: summary.otherDisplayName,
                  imageUrl: summary.otherAvatarPath,
                  size: 52,
                ),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              summary.otherDisplayName,
                              style: AppTypography.body.copyWith(
                                fontWeight: FontWeight.w600,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          const SizedBox(width: AppSpacing.sm),
                          Text(
                            _formatTime(summary.updatedAt),
                            style: AppTypography.secondary.copyWith(
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: AppSpacing.xs),
                      Text(
                        _previewText(),
                        style: AppTypography.secondary.copyWith(
                          color: hasUnread
                              ? AppColors.navy
                              : AppColors.blueGray,
                          fontWeight: hasUnread
                              ? FontWeight.w500
                              : FontWeight.w400,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      if (showPlanTag &&
                          summary.inquiredPlanTitle != null &&
                          summary.inquiredPlanTitle!.isNotEmpty) ...[
                        const SizedBox(height: AppSpacing.xs),
                        AppBadge(
                          label: 'Plan: ${summary.inquiredPlanTitle}',
                          background: AppColors.lightGray,
                          foreground: AppColors.navy,
                        ),
                      ],
                    ],
                  ),
                ),
                if (hasUnread) ...[
                  const SizedBox(width: AppSpacing.sm),
                  Semantics(
                    label: 'No leído',
                    child: Container(
                      width: 10,
                      height: 10,
                      decoration: const BoxDecoration(
                        color: AppColors.lime,
                        shape: BoxShape.circle,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
