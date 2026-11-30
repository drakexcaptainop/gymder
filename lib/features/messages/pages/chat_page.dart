import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/dependencies.dart';
import '../../../core/preferences/app_preferences.dart';
import '../../../core/theme/app_theme.dart';
import '../../../domain/auth/app_user.dart';
import '../../../domain/models/chat_message.dart';
import '../../../ui/busy_indicator.dart';
import '../../../ui/ui.dart';
import '../../coach/widgets/coach_photo_box.dart';
import '../controllers/chat_controller.dart';
import '../utils/media_picker_helper.dart';
import '../widgets/moderation_sheet.dart';
import '../widgets/quick_replies_sheet.dart';

/// Pantalla de chat en tiempo real compartida por estudiante y coach (§7.6 y §8.3).
class ChatPage extends StatefulWidget {
  const ChatPage({
    super.key,
    required this.conversationId,
    required this.role,
    this.inquiredPlanId,
    this.inquiredPlanTitle,
    this.initialDraft,
    this.otherDisplayName,
    this.otherAvatarPath,
    this.otherProfileId,
    this.profileId,
    this.coachId,
    this.preferences,
    this.pickImage,
  });

  final String conversationId;
  final UserRole role;
  final String? inquiredPlanId;
  final String? inquiredPlanTitle;
  final String? initialDraft;
  final String? otherDisplayName;
  final String? otherAvatarPath;
  final String? otherProfileId;
  final String? profileId;
  final String? coachId;
  final AppPreferences? preferences;
  final PickImageCallback? pickImage;

  @override
  State<ChatPage> createState() => _ChatPageState();
}

class _ChatPageState extends State<ChatPage> with WidgetsBindingObserver {
  late ChatController _controller;
  late final TextEditingController _inputController;
  final _scrollController = ScrollController();

  /// Último reintento por mensaje: las URLs firmadas caducan a los 60 s, y un
  /// objeto borrado no debe provocar un bucle de recargas.
  final _imageRetries = <String, DateTime>{};

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _inputController = TextEditingController(text: widget.initialDraft ?? '');
    _initController();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(_controller.refreshMedia());
    }
  }

  void _initController() {
    final deps = context.read<AppDependencies>();
    final effectiveProfileId =
        widget.profileId ??
        (widget.role == UserRole.coach
            ? deps.currentCoachProfileId
            : deps.currentStudentId);
    // Solo usa el coachId del seed en demos/tests cuando no se pasó identidad de sesión.
    final effectiveCoachId =
        widget.coachId ??
        (widget.role == UserRole.coach && widget.profileId == null
            ? deps.currentCoachId
            : null);

    _controller = ChatController(
      conversationId: widget.conversationId,
      role: widget.role,
      currentProfileId: effectiveProfileId,
      coachId: effectiveCoachId,
      getCoachIdForProfile: widget.role == UserRole.coach
          ? deps.getCoachIdForProfile
          : null,
      inquiredPlanId: widget.inquiredPlanId,
      inquiredPlanTitle: widget.inquiredPlanTitle,
      initialOtherDisplayName: widget.otherDisplayName,
      initialOtherAvatarPath: widget.otherAvatarPath,
      initialOtherProfileId: widget.otherProfileId,
      getConversation: deps.getConversation,
      openDirectConversation: deps.openDirectConversation,
      getSummaries: deps.getConversationSummaries,
      getCoachDetail: deps.getCoachDetail,
      watchMessages: deps.watchChatMessages,
      getMessages: deps.getChatMessages,
      sendChatMessage: deps.sendChatMessage,
      sendChatImageMessage: deps.sendChatImageMessage,
      markMessagesRead: deps.markChatMessagesRead,
      getQuickReplies: widget.role == UserRole.coach
          ? deps.getQuickReplyTemplates
          : null,
      createQuickReply: widget.role == UserRole.coach
          ? deps.createQuickReplyTemplate
          : null,
      updateQuickReply: widget.role == UserRole.coach
          ? deps.updateQuickReplyTemplate
          : null,
      deleteQuickReply: widget.role == UserRole.coach
          ? deps.deleteQuickReplyTemplate
          : null,
      reportContent: deps.reportContent,
      blockUser: deps.blockUser,
      getBlockedUsers: deps.getBlockedUsers,
      isBlockedBetween: deps.isBlockedBetween,
      onBlocksChanged: deps.moderationService.onBlocksChanged,
      preferences: widget.preferences ?? deps.preferences,
    );
    _controller.addListener(_onControllerUpdate);
    _controller.init();
  }

  @override
  void didUpdateWidget(covariant ChatPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.conversationId != widget.conversationId ||
        oldWidget.profileId != widget.profileId ||
        oldWidget.coachId != widget.coachId ||
        oldWidget.role != widget.role) {
      _controller.removeListener(_onControllerUpdate);
      _controller.dispose();
      _initController();
    }
  }

  void _onControllerUpdate() {
    if (!mounted) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        _scrollController.jumpTo(_scrollController.position.maxScrollExtent);
      }
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _controller.removeListener(_onControllerUpdate);
    _controller.dispose();
    _inputController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _sendText() async {
    final text = _inputController.text;
    if (text.trim().isEmpty) return;
    final ok = await _controller.sendText(text);
    if (ok && mounted) {
      _inputController.clear();
    }
  }

  Future<void> _pickAndSendImage() async {
    final result = await runMediaPicker(
      widget.pickImage,
      fallback: defaultPickImageResult,
    );
    if (!mounted) return;
    if (result.isError) {
      AppSnack.show(
        context,
        result.errorMessage ?? 'No pudimos seleccionar la imagen.',
        isError: true,
        actionLabel: 'Reintentar',
        onAction: _pickAndSendImage,
      );
      return;
    }
    if (!result.isPicked) return;
    await _controller.sendImage(result.file!);
  }

  Future<void> _openReport() async {
    final reported = await showReportSheet(
      context,
      targetName: _controller.otherDisplayName,
      onSubmit: (reason, details) =>
          _controller.reportConversation(reason: reason, details: details),
    );
    if (reported == true && mounted) {
      AppSnack.show(context, 'Reporte enviado. Gracias por avisarnos.');
    }
  }

  Future<void> _openReportMessage(ChatMessage message) async {
    final reported = await showReportSheet(
      context,
      targetName: 'mensaje de ${_controller.otherDisplayName}',
      onSubmit: (reason, details) => _controller.reportMessage(
        messageId: message.id,
        reason: reason,
        details: details,
      ),
    );
    if (reported == true && mounted) {
      AppSnack.show(context, 'Mensaje reportado. Gracias por avisarnos.');
    }
  }

  Future<void> _confirmBlock() async {
    if (!_controller.canBlock) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text('Bloquear a ${_controller.otherDisplayName}'),
        content: const Text(
          'No podrán escribirse ni aparecerán en tus listados.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancelar'),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            style: TextButton.styleFrom(foregroundColor: AppColors.errorText),
            child: const Text('Bloquear'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      final blocked = await _controller.blockOtherUser();
      if (!mounted) return;
      if (blocked) {
        AppSnack.show(context, 'Usuario bloqueado.');
      } else {
        AppSnack.show(
          context,
          'No pudimos bloquear a este usuario en este momento.',
          isError: true,
        );
      }
    } catch (_) {
      if (mounted) {
        AppSnack.show(
          context,
          'No pudimos bloquear a este usuario. Intenta de nuevo.',
          isError: true,
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider<ChatController>.value(
      value: _controller,
      child: Consumer<ChatController>(
        builder: (context, controller, _) {
          final planTag = widget.role == UserRole.coach
              ? controller.inquiredPlanTitle
              : null;
          return Scaffold(
            appBar: AppBar(
              leading: IconButton(
                tooltip: 'Volver',
                onPressed: () => Navigator.of(context).maybePop(),
                icon: const Icon(LucideIcons.chevronLeft, size: 24),
              ),
              titleSpacing: 0,
              title: Row(
                children: [
                  AppAvatar(
                    name: controller.otherDisplayName,
                    imageUrl: controller.otherAvatarPath,
                    size: 40,
                  ),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          controller.otherDisplayName,
                          style: AppTypography.body.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        if (planTag != null) ...[
                          const SizedBox(height: 2),
                          Text(
                            'Consultó: $planTag',
                            style: AppTypography.secondary.copyWith(
                              fontSize: 12,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
              actions: [
                PopupMenuButton<String>(
                  tooltip: 'Más opciones',
                  icon: const Icon(LucideIcons.ellipsis, size: 20),
                  onSelected: (value) {
                    if (value == 'report') _openReport();
                    if (value == 'block') _confirmBlock();
                  },
                  itemBuilder: (_) => [
                    const PopupMenuItem(
                      value: 'report',
                      child: Row(
                        children: [
                          Icon(LucideIcons.flag, size: 18),
                          SizedBox(width: AppSpacing.sm),
                          Text('Reportar'),
                        ],
                      ),
                    ),
                    PopupMenuItem(
                      value: 'block',
                      enabled: controller.canBlock,
                      child: Row(
                        children: [
                          Icon(
                            LucideIcons.ban,
                            size: 18,
                            color: controller.canBlock
                                ? AppColors.errorText
                                : AppColors.blueGray,
                          ),
                          const SizedBox(width: AppSpacing.sm),
                          Text(
                            'Bloquear usuario',
                            style: TextStyle(
                              color: controller.canBlock
                                  ? AppColors.errorText
                                  : AppColors.blueGray,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ],
              bottom: const PreferredSize(
                preferredSize: Size.fromHeight(1),
                child: Divider(height: 1, color: AppColors.lightGray),
              ),
            ),
            body: SafeArea(
              top: false,
              child: Column(
                children: [
                  if (controller.showSafetyNotice)
                    _SafetyNoticeBanner(
                      onDismiss: controller.dismissSafetyNotice,
                    ),
                  Expanded(child: _buildBody(controller)),
                  if (controller.sendError != null)
                    _SendErrorBanner(
                      message: controller.sendError!,
                      canRetry: controller.hasRetryableSendError,
                      onRetry: controller.retryLastSend,
                      onDismiss: controller.clearSendError,
                    ),
                  if (!controller.canSend && controller.disabledReason != null)
                    Container(
                      width: double.infinity,
                      color: AppColors.lightGray,
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.lg,
                        vertical: AppSpacing.md,
                      ),
                      child: Text(
                        controller.disabledReason!,
                        style: AppTypography.secondary.copyWith(
                          color: AppColors.navy,
                        ),
                        textAlign: TextAlign.center,
                      ),
                    ),
                  if (widget.role == UserRole.coach && controller.canSend)
                    _QuickRepliesBar(
                      templates: controller.quickReplies,
                      onSelect: (body) {
                        _inputController.text = body;
                        _inputController.selection = TextSelection.collapsed(
                          offset: body.length,
                        );
                      },
                      onManage: () => showQuickRepliesManagerSheet(
                        context,
                        controller: controller,
                      ),
                    ),
                  _ComposerBar(
                    controller: _inputController,
                    enabled: controller.canSend && !controller.isSending,
                    isSending: controller.isSending,
                    onPickImage: _pickAndSendImage,
                    onSend: _sendText,
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildBody(ChatController controller) {
    if (controller.isLoading) {
      return const _ChatLoadingSkeleton();
    }
    if (controller.errorMessage != null) {
      return Center(
        child: ErrorState(
          message: controller.errorMessage!,
          onRetry: controller.init,
        ),
      );
    }
    if (controller.messages.isEmpty) {
      return const Center(
        child: EmptyState(
          icon: LucideIcons.messageCircle,
          title: 'Sin mensajes todavía',
          message: 'Escribe el primer mensaje para coordinar tu entrenamiento.',
        ),
      );
    }
    return ListView.separated(
      controller: _scrollController,
      padding: const EdgeInsets.all(AppSpacing.lg),
      itemCount: controller.messages.length,
      separatorBuilder: (_, _) => const SizedBox(height: AppSpacing.sm),
      itemBuilder: (context, index) {
        final msg = controller.messages[index];
        final isMine = msg.senderId == controller.currentProfileId;
        return _MessageBubble(
          message: msg,
          isMine: isMine,
          onImageError: () {
            final last = _imageRetries[msg.id];
            final now = DateTime.now();
            if (!mounted ||
                (last != null &&
                    now.difference(last) < const Duration(seconds: 60))) {
              return;
            }
            _imageRetries[msg.id] = now;
            unawaited(controller.refreshMedia());
          },
          onReport: isMine ? null : () => _openReportMessage(msg),
        );
      },
    );
  }
}

class _SafetyNoticeBanner extends StatelessWidget {
  const _SafetyNoticeBanner({required this.onDismiss});

  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.fromLTRB(
        AppSpacing.lg,
        AppSpacing.md,
        AppSpacing.lg,
        0,
      ),
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: AppColors.cyan.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(AppRadii.control),
        border: Border.all(color: AppColors.cyan.withValues(alpha: 0.45)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(
            padding: EdgeInsets.only(top: 2),
            child: Icon(
              LucideIcons.shieldCheck,
              size: 20,
              color: AppColors.navy,
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'No compartas datos bancarios ni pagues fuera de canales seguros. Acuerda el pago directamente y de forma segura.',
                  style: AppTypography.secondary.copyWith(
                    color: AppColors.navy,
                  ),
                ),
                const SizedBox(height: AppSpacing.xs),
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton(
                    onPressed: onDismiss,
                    style: TextButton.styleFrom(
                      minimumSize: const Size(44, 44),
                      foregroundColor: AppColors.navy,
                    ),
                    child: const Text('Entendido'),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SendErrorBanner extends StatelessWidget {
  const _SendErrorBanner({
    required this.message,
    required this.canRetry,
    required this.onRetry,
    required this.onDismiss,
  });

  final String message;
  final bool canRetry;
  final VoidCallback onRetry;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      color: AppColors.error.withValues(alpha: 0.12),
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.lg,
        vertical: AppSpacing.sm,
      ),
      child: Row(
        children: [
          const Icon(
            LucideIcons.circleAlert,
            size: 18,
            color: AppColors.errorText,
          ),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Text(
              message,
              style: AppTypography.secondary.copyWith(
                color: AppColors.errorText,
              ),
            ),
          ),
          if (canRetry)
            TextButton(
              onPressed: onRetry,
              style: TextButton.styleFrom(
                minimumSize: const Size(44, 44),
                foregroundColor: AppColors.navy,
              ),
              child: const Text('Reintentar'),
            ),
          IconButton(
            tooltip: 'Cerrar aviso',
            onPressed: onDismiss,
            icon: const Icon(LucideIcons.x, size: 16),
          ),
        ],
      ),
    );
  }
}

class _QuickRepliesBar extends StatelessWidget {
  const _QuickRepliesBar({
    required this.templates,
    required this.onSelect,
    required this.onManage,
  });

  final List<dynamic> templates;
  final ValueChanged<String> onSelect;
  final VoidCallback onManage;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 52,
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
        children: [
          for (final template in templates) ...[
            AppChip(
              label: template.title as String,
              selected: false,
              onSelected: (_) => onSelect(template.body as String),
            ),
            const SizedBox(width: AppSpacing.sm),
          ],
          AppChip(
            label: 'Plantillas',
            icon: LucideIcons.slidersHorizontal,
            selected: false,
            onSelected: (_) => onManage(),
          ),
        ],
      ),
    );
  }
}

class _ComposerBar extends StatefulWidget {
  const _ComposerBar({
    required this.controller,
    required this.enabled,
    required this.isSending,
    required this.onPickImage,
    required this.onSend,
  });

  final TextEditingController controller;
  final bool enabled;
  final bool isSending;
  final VoidCallback onPickImage;
  final VoidCallback onSend;

  @override
  State<_ComposerBar> createState() => _ComposerBarState();
}

class _ComposerBarState extends State<_ComposerBar> {
  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_onChanged);
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onChanged);
    super.dispose();
  }

  void _onChanged() => setState(() {});

  @override
  Widget build(BuildContext context) {
    final canPressSend =
        widget.enabled && widget.controller.text.trim().isNotEmpty;
    return Container(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.md,
        AppSpacing.sm,
        AppSpacing.md,
        AppSpacing.md,
      ),
      decoration: const BoxDecoration(
        color: AppColors.white,
        border: Border(top: BorderSide(color: AppColors.lightGray)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          SizedBox(
            width: 44,
            height: 44,
            child: IconButton(
              tooltip: 'Enviar imagen',
              onPressed: widget.enabled ? widget.onPickImage : null,
              style: IconButton.styleFrom(
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(AppRadii.control),
                  side: const BorderSide(color: AppColors.lightGray),
                ),
                foregroundColor: AppColors.navy,
                disabledForegroundColor: AppColors.blueGray,
              ),
              icon: const Icon(LucideIcons.image, size: 20),
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Semantics(
              label: 'Escribir mensaje',
              child: TextField(
                controller: widget.controller,
                enabled: widget.enabled,
                minLines: 1,
                maxLines: 4,
                textInputAction: TextInputAction.send,
                onSubmitted: (_) {
                  if (canPressSend) widget.onSend();
                },
                decoration: const InputDecoration(
                  hintText: 'Escribe un mensaje',
                  isDense: true,
                  contentPadding: EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 12,
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          SizedBox(
            width: 44,
            height: 44,
            child: IconButton(
              tooltip: 'Enviar mensaje',
              onPressed: canPressSend ? widget.onSend : null,
              style: IconButton.styleFrom(
                backgroundColor: canPressSend
                    ? AppColors.lime
                    : AppColors.lightGray,
                disabledBackgroundColor: AppColors.lightGray,
                foregroundColor: AppColors.navy,
                disabledForegroundColor: AppColors.blueGray,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(AppRadii.control),
                ),
              ),
              icon: widget.isSending
                  ? const BusyIndicator(size: 18, color: AppColors.navy)
                  : const Icon(LucideIcons.send, size: 18),
            ),
          ),
        ],
      ),
    );
  }
}

class _MessageBubble extends StatelessWidget {
  const _MessageBubble({
    required this.message,
    required this.isMine,
    this.onReport,
    this.onImageError,
  });

  final ChatMessage message;
  final bool isMine;
  final VoidCallback? onReport;
  final VoidCallback? onImageError;

  String _formatTime(DateTime dateTime) {
    final local = dateTime.toLocal();
    final hh = local.hour.toString().padLeft(2, '0');
    final mm = local.minute.toString().padLeft(2, '0');
    return '$hh:$mm';
  }

  @override
  Widget build(BuildContext context) {
    final maxWidth = MediaQuery.sizeOf(context).width * 0.78;
    final foreground = isMine ? AppColors.white : AppColors.navy;
    final bubble = Align(
      alignment: isMine ? Alignment.centerRight : Alignment.centerLeft,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: isMine ? AppColors.navy : AppColors.lightGray,
            borderRadius: BorderRadius.only(
              topLeft: const Radius.circular(AppRadii.card),
              topRight: const Radius.circular(AppRadii.card),
              bottomLeft: Radius.circular(isMine ? AppRadii.card : 4),
              bottomRight: Radius.circular(isMine ? 4 : AppRadii.card),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            mainAxisSize: MainAxisSize.min,
            children: [
              if (message.hasImage) ...[
                _ChatImagePreview(
                  url: message.imageUrl!,
                  isMine: isMine,
                  onError: onImageError,
                ),
                if (message.text.isNotEmpty)
                  const SizedBox(height: AppSpacing.sm),
              ],
              if (message.text.isNotEmpty)
                Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    message.text,
                    style: AppTypography.body.copyWith(
                      color: foreground,
                      height: 1.35,
                    ),
                  ),
                ),
              const SizedBox(height: 4),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    _formatTime(message.sentAt),
                    style: AppTypography.secondary.copyWith(
                      fontSize: 11,
                      color: foreground.withValues(alpha: 0.7),
                    ),
                  ),
                  if (isMine) ...[
                    const SizedBox(width: 4),
                    Semantics(
                      container: true,
                      label: message.isRead ? 'Leído' : 'Enviado',
                      child: ExcludeSemantics(
                        child: Icon(
                          message.isRead
                              ? LucideIcons.checkCheck
                              : LucideIcons.check,
                          size: 13,
                          color: message.isRead
                              ? AppColors.lime
                              : foreground.withValues(alpha: 0.7),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ],
          ),
        ),
      ),
    );
    if (onReport == null) return bubble;
    return Semantics(
      onLongPressHint: 'Reportar mensaje',
      child: GestureDetector(onLongPress: onReport, child: bubble),
    );
  }
}

class _ChatImagePreview extends StatelessWidget {
  const _ChatImagePreview({
    required this.url,
    required this.isMine,
    this.onError,
  });

  final String url;
  final bool isMine;
  final VoidCallback? onError;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 200,
      height: 132,
      child: CoachPhotoBox(
        url: url,
        fallbackLabel: 'Imagen adjunta',
        onNetworkError: onError,
        borderRadius: AppRadii.control,
        placeholderColor: isMine
            ? AppColors.white.withValues(alpha: 0.14)
            : AppColors.navy,
      ),
    );
  }
}

class _ChatLoadingSkeleton extends StatelessWidget {
  const _ChatLoadingSkeleton();

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(AppSpacing.lg),
      children: const [
        Align(
          alignment: Alignment.centerLeft,
          child: SkeletonBox(width: 210, height: 52, radius: 16),
        ),
        SizedBox(height: AppSpacing.md),
        Align(
          alignment: Alignment.centerRight,
          child: SkeletonBox(width: 190, height: 48, radius: 16),
        ),
        SizedBox(height: AppSpacing.md),
        Align(
          alignment: Alignment.centerLeft,
          child: SkeletonBox(width: 240, height: 64, radius: 16),
        ),
      ],
    );
  }
}
