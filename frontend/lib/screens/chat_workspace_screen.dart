import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/theme/app_colors.dart';
import '../core/theme/app_theme.dart';
import '../core/theme/apple_motion.dart';
import '../features/chat/chat_message_widgets.dart';
import '../features/chat/chat_state.dart';

class ChatWorkspaceScreen extends ConsumerStatefulWidget {
  const ChatWorkspaceScreen({required this.wideLayout, super.key});

  final bool wideLayout;

  @override
  ConsumerState<ChatWorkspaceScreen> createState() =>
      _ChatWorkspaceScreenState();
}

class _ChatWorkspaceScreenState extends ConsumerState<ChatWorkspaceScreen> {
  final _draftController = TextEditingController();
  final _scrollController = ScrollController();
  final _narrowScaffoldKey = GlobalKey<ScaffoldState>();

  bool _syncingDraft = false;
  bool _pickingFile = false;
  String? _fileError;

  @override
  void initState() {
    super.initState();
    final selected = ref.read(chatWorkspaceProvider).selectedConversation;
    _draftController.text = selected.draft;
    _draftController.addListener(_updateDraft);
    _restoreScroll(selected.id);
  }

  @override
  void dispose() {
    _saveScrollOffset();
    _draftController
      ..removeListener(_updateDraft)
      ..dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _updateDraft() {
    if (!_syncingDraft) {
      ref.read(chatWorkspaceProvider.notifier).updateDraft(
            _draftController.text,
          );
    }
  }

  void _saveScrollOffset() {
    if (_scrollController.hasClients) {
      ref.read(chatWorkspaceProvider.notifier).updateScrollOffset(
            ref.read(chatWorkspaceProvider).selectedConversationId,
            _scrollController.offset,
          );
    }
  }

  void _restoreScroll(String conversationId) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scrollController.hasClients) {
        return;
      }
      final conversation =
          ref.read(chatWorkspaceProvider).conversations.firstWhere(
                (conversation) => conversation.id == conversationId,
              );
      final offset = conversation.scrollOffset.clamp(
        0.0,
        _scrollController.position.maxScrollExtent,
      );
      _scrollController.jumpTo(offset);
    });
  }

  void _syncConversation(String conversationId) {
    final conversation =
        ref.read(chatWorkspaceProvider).conversations.firstWhere(
              (conversation) => conversation.id == conversationId,
            );
    _syncingDraft = true;
    _draftController.value = TextEditingValue(
      text: conversation.draft,
      selection: TextSelection.collapsed(offset: conversation.draft.length),
    );
    _syncingDraft = false;
    _restoreScroll(conversationId);
  }

  void _selectConversation(String id) {
    _saveScrollOffset();
    ref.read(chatWorkspaceProvider.notifier).selectConversation(id);
    if (!widget.wideLayout) {
      _narrowScaffoldKey.currentState?.closeDrawer();
    }
  }

  void _createConversation() {
    _saveScrollOffset();
    ref.read(chatWorkspaceProvider.notifier).createConversation();
    if (!widget.wideLayout) {
      _narrowScaffoldKey.currentState?.closeDrawer();
    }
  }

  void _sendMessage() {
    ref.read(chatWorkspaceProvider.notifier).sendCurrent();
    _draftController.clear();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _scrollController.hasClients) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOut,
        );
      }
    });
  }

  Future<void> _pickFile(_FileTarget target) async {
    if (_pickingFile) {
      return;
    }
    setState(() {
      _pickingFile = true;
      _fileError = null;
    });
    try {
      final group = switch (target) {
        _FileTarget.draftImage => const XTypeGroup(
            label: '通知图片',
            extensions: ['png', 'jpg', 'jpeg', 'gif', 'webp', 'bmp'],
            mimeTypes: [
              'image/png',
              'image/jpeg',
              'image/gif',
              'image/webp',
              'image/bmp',
            ],
            uniformTypeIdentifiers: ['public.image'],
          ),
        _ => const XTypeGroup(
            label: 'PDF 或 Markdown 文档',
            extensions: ['pdf', 'md', 'markdown'],
            mimeTypes: ['application/pdf', 'text/markdown', 'text/plain'],
            uniformTypeIdentifiers: [
              'com.adobe.pdf',
              'net.daringfireball.markdown',
            ],
          ),
      };
      final file = await openFile(acceptedTypeGroups: [group]);
      if (file == null || !mounted) {
        return;
      }
      final parts = file.name.split('.');
      final extension = parts.length > 1 ? parts.last.toLowerCase() : '';
      final allowedExtensions = target == _FileTarget.draftImage
          ? const {'png', 'jpg', 'jpeg', 'gif', 'webp', 'bmp'}
          : const {'pdf', 'md', 'markdown'};
      if (!allowedExtensions.contains(extension)) {
        setState(() {
          _fileError = target == _FileTarget.draftImage
              ? '请选择 PNG、JPG、GIF、WebP 或 BMP 图片。'
              : '仅支持 PDF 或 MD 文档。';
        });
        return;
      }
      final bytes = await file.readAsBytes();
      if (!mounted) {
        return;
      }
      final notifier = ref.read(chatWorkspaceProvider.notifier);
      switch (target) {
        case _FileTarget.draftImage:
          notifier.addDraftAttachment(
            name: file.name,
            bytes: bytes,
            kind: ChatAttachmentKind.image,
          );
        case _FileTarget.draftDocument:
          notifier.addDraftAttachment(
            name: file.name,
            bytes: bytes,
            kind: ChatAttachmentKind.document,
          );
        case _FileTarget.knowledgeDocument:
          notifier.addKnowledgeDocument(name: file.name, bytes: bytes);
      }
    } catch (_) {
      if (mounted) {
        setState(() => _fileError = '无法读取所选文件，请重试。');
      }
    } finally {
      if (mounted) {
        setState(() => _pickingFile = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<String>(
      chatWorkspaceProvider.select((state) => state.selectedConversationId),
      (previous, next) => _syncConversation(next),
    );
    final state = ref.watch(chatWorkspaceProvider);
    final conversation = state.selectedConversation;
    if (widget.wideLayout) {
      return Scaffold(
        key: const Key('chat-workspace'),
        backgroundColor: AppColors.canvas,
        body: Row(
          children: [
            SizedBox(
              key: const Key('chat-session-sidebar'),
              width: 240,
              child: _ConversationSidebar(
                onSelectConversation: _selectConversation,
                onCreateConversation: _createConversation,
                onUploadDocument: () {
                  _pickFile(_FileTarget.knowledgeDocument);
                },
                pickingFile: _pickingFile,
              ),
            ),
            Expanded(child: _buildConversation(conversation)),
          ],
        ),
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final drawerAvailableWidth = constraints.maxWidth > 48
            ? constraints.maxWidth - 48
            : constraints.maxWidth;
        final drawerWidth =
            drawerAvailableWidth < 312 ? drawerAvailableWidth : 312.0;
        return Scaffold(
          key: _narrowScaffoldKey,
          backgroundColor: AppColors.canvas,
          drawer: SizedBox(
            width: drawerWidth,
            child: Drawer(
              backgroundColor: AppColors.sidebar,
              surfaceTintColor: AppColors.sidebar,
              elevation: 0,
              child: SafeArea(
                child: _ConversationSidebar(
                  onSelectConversation: _selectConversation,
                  onCreateConversation: _createConversation,
                  onUploadDocument: () {
                    _pickFile(_FileTarget.knowledgeDocument);
                  },
                  pickingFile: _pickingFile,
                ),
              ),
            ),
          ),
          body: KeyedSubtree(
            key: const Key('chat-workspace'),
            child: _buildConversation(conversation),
          ),
        );
      },
    );
  }

  Widget _buildConversation(ChatConversation conversation) {
    final horizontalPadding = widget.wideLayout ? AppSpacing.lg : AppSpacing.md;
    return ColoredBox(
      color: AppColors.canvas,
      child: Column(
        children: [
          _ConversationHeader(
            title: conversation.title,
            narrow: !widget.wideLayout,
            onOpenDrawer: () => _narrowScaffoldKey.currentState?.openDrawer(),
          ),
          Expanded(
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: horizontalPadding),
              child: Align(
                alignment: Alignment.topCenter,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 760),
                  child: NotificationListener<ScrollNotification>(
                    onNotification: (notification) {
                      if (notification is ScrollEndNotification) {
                        _saveScrollOffset();
                      }
                      return false;
                    },
                    child: ListView.separated(
                      key: ValueKey('messages-${conversation.id}'),
                      controller: _scrollController,
                      padding: const EdgeInsets.symmetric(
                        vertical: AppSpacing.lg,
                      ),
                      itemCount: conversation.messages.isEmpty
                          ? 1
                          : conversation.messages.length,
                      separatorBuilder: (context, index) =>
                          const SizedBox(height: AppSpacing.md),
                      itemBuilder: (context, index) {
                        if (conversation.messages.isEmpty) {
                          return const Padding(
                            padding: EdgeInsets.only(top: AppSpacing.xl),
                            child: Text(
                              '新对话已准备好，输入内容即可开始。',
                              textAlign: TextAlign.center,
                              style: AppTextStyles.body,
                            ),
                          );
                        }
                        return ChatMessageView(
                          key: ValueKey(conversation.messages[index].id),
                          message: conversation.messages[index],
                        );
                      },
                    ),
                  ),
                ),
              ),
            ),
          ),
          Padding(
            padding: EdgeInsets.fromLTRB(
              horizontalPadding,
              AppSpacing.sm,
              horizontalPadding,
              AppSpacing.md,
            ),
            child: Align(
              alignment: Alignment.bottomCenter,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 760),
                child: _ChatInputDock(
                  controller: _draftController,
                  attachments: conversation.pendingAttachments,
                  canSend: conversation.draft.trim().isNotEmpty ||
                      conversation.pendingAttachments.isNotEmpty,
                  pickingFile: _pickingFile,
                  fileError: _fileError,
                  onSend: _sendMessage,
                  onPickImage: () => _pickFile(_FileTarget.draftImage),
                  onPickDocument: () => _pickFile(_FileTarget.draftDocument),
                  onRemoveAttachment: (id) {
                    ref
                        .read(chatWorkspaceProvider.notifier)
                        .removeDraftAttachment(id);
                  },
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

enum _FileTarget { draftImage, draftDocument, knowledgeDocument }

class _ConversationHeader extends StatelessWidget {
  const _ConversationHeader({
    required this.title,
    required this.narrow,
    required this.onOpenDrawer,
  });

  final String title;
  final bool narrow;
  final VoidCallback onOpenDrawer;

  @override
  Widget build(BuildContext context) {
    return AppleGlassSurface(
      border: const Border(bottom: BorderSide(color: AppColors.border)),
      child: SizedBox(
        height: 60,
        child: Row(
          children: [
            if (narrow)
              IconButton(
                key: const Key('chat-drawer-button'),
                onPressed: onOpenDrawer,
                tooltip: '打开会话列表',
                icon: const Icon(AppIcons.menu, size: 20),
              )
            else
              const SizedBox(width: AppSpacing.lg),
            Expanded(
              child: Text(
                title,
                overflow: TextOverflow.ellipsis,
                style: AppTextStyles.title,
              ),
            ),
            if (!narrow)
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.sm,
                  vertical: 5,
                ),
                decoration: BoxDecoration(
                  color: AppColors.brandSubtle,
                  borderRadius: AppRadius.pillBorder,
                ),
                child: Text(
                  '本地演示',
                  style: AppTextStyles.caption.copyWith(
                    color: AppColors.brand,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            const SizedBox(width: AppSpacing.md),
          ],
        ),
      ),
    );
  }
}

class _ConversationSidebar extends ConsumerWidget {
  const _ConversationSidebar({
    required this.onSelectConversation,
    required this.onCreateConversation,
    required this.onUploadDocument,
    required this.pickingFile,
  });

  final ValueChanged<String> onSelectConversation;
  final VoidCallback onCreateConversation;
  final VoidCallback onUploadDocument;
  final bool pickingFile;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(chatWorkspaceProvider);
    return Container(
      decoration: const BoxDecoration(
        color: AppColors.sidebar,
        border: Border(right: BorderSide(color: AppColors.border)),
      ),
      child: ListView(
        padding: const EdgeInsets.all(AppSpacing.md),
        children: [
          AppleSpringPress(
            child: SizedBox(
              height: 44,
              child: OutlinedButton.icon(
                key: const Key('new-conversation-button'),
                onPressed: onCreateConversation,
                icon: const Icon(AppIcons.plus, size: 20),
                label: const Text('新建对话'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.brand,
                  backgroundColor: AppColors.surface,
                  side: const BorderSide(color: AppColors.brandBorder),
                  shape: RoundedRectangleBorder(
                    borderRadius: AppRadius.controlBorder,
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.lg),
          const Text('历史对话', style: AppTextStyles.caption),
          const SizedBox(height: AppSpacing.xs),
          for (final conversation in state.conversations)
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.xs),
              child: AppleSpringPress(
                child: AnimatedContainer(
                  duration: AppMotion.fast,
                  curve: AppMotion.fluidCurve,
                  decoration: BoxDecoration(
                    color: conversation.id == state.selectedConversationId
                        ? AppColors.surface
                        : Colors.transparent,
                    border: conversation.id == state.selectedConversationId
                        ? Border.all(color: AppColors.brandBorder)
                        : null,
                    borderRadius: AppRadius.controlBorder,
                    boxShadow: conversation.id == state.selectedConversationId
                        ? AppShadows.card
                        : null,
                  ),
                  child: Material(
                    type: MaterialType.transparency,
                    borderRadius: AppRadius.controlBorder,
                    child: Semantics(
                      button: true,
                      selected: conversation.id == state.selectedConversationId,
                      child: InkWell(
                        key: Key('conversation-${conversation.id}'),
                        onTap: () => onSelectConversation(conversation.id),
                        borderRadius: AppRadius.controlBorder,
                        child: Container(
                          constraints: const BoxConstraints(minHeight: 48),
                          padding: const EdgeInsets.all(AppSpacing.sm),
                          alignment: Alignment.centerLeft,
                          child: Text(
                            conversation.title,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: AppTextStyles.body.copyWith(
                              fontWeight:
                                  conversation.id == state.selectedConversationId
                                      ? FontWeight.w600
                                      : FontWeight.w400,
                              color:
                                  conversation.id == state.selectedConversationId
                                      ? AppColors.brand
                                      : AppColors.textPrimary,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          const SizedBox(height: AppSpacing.lg),
          const Divider(height: 1),
          const SizedBox(height: AppSpacing.md),
          const Text('私有知识库', style: AppTextStyles.label),
          const SizedBox(height: AppSpacing.md),
          for (final document in state.documents)
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.md),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(document.name, style: AppTextStyles.body),
                  const SizedBox(height: AppSpacing.xxs),
                  Text(
                    document.statusLabel,
                    style: AppTextStyles.caption.copyWith(
                      color: AppColors.textMuted,
                    ),
                  ),
                ],
              ),
            ),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton(
              key: const Key('upload-document-button'),
              onPressed: pickingFile ? null : onUploadDocument,
              style: OutlinedButton.styleFrom(
                minimumSize: const Size(48, 40),
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.sm,
                  vertical: AppSpacing.xs,
                ),
                foregroundColor: AppColors.brand,
                side: const BorderSide(color: AppColors.brandBorder),
              ),
              child: const Text(
                '上传 PDF / MD 文档',
                textAlign: TextAlign.center,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ChatInputDock extends StatelessWidget {
  const _ChatInputDock({
    required this.controller,
    required this.attachments,
    required this.canSend,
    required this.pickingFile,
    required this.fileError,
    required this.onSend,
    required this.onPickImage,
    required this.onPickDocument,
    required this.onRemoveAttachment,
  });

  final TextEditingController controller;
  final List<ChatAttachment> attachments;
  final bool canSend;
  final bool pickingFile;
  final String? fileError;
  final VoidCallback onSend;
  final VoidCallback onPickImage;
  final VoidCallback onPickDocument;
  final ValueChanged<String> onRemoveAttachment;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          key: const Key('chat-input-dock'),
          constraints: const BoxConstraints(minHeight: 68),
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.sm,
            vertical: AppSpacing.xs,
          ),
          decoration: BoxDecoration(
            color: AppColors.surface,
            border: Border.all(color: AppColors.border),
            borderRadius: BorderRadius.circular(22),
            boxShadow: AppShadows.card,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (attachments.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(bottom: AppSpacing.xs),
                  child: Wrap(
                    spacing: AppSpacing.xs,
                    runSpacing: AppSpacing.xs,
                    children: [
                      for (final attachment in attachments)
                        Container(
                          constraints: const BoxConstraints(maxWidth: 240),
                          padding: const EdgeInsets.only(left: AppSpacing.sm),
                          decoration: BoxDecoration(
                            color: AppColors.subtle,
                            borderRadius: AppRadius.controlBorder,
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Flexible(
                                child: Text(
                                  attachment.name,
                                  overflow: TextOverflow.ellipsis,
                                  style: AppTextStyles.caption,
                                ),
                              ),
                              IconButton(
                                onPressed: () {
                                  onRemoveAttachment(attachment.id);
                                },
                                tooltip: '移除 ${attachment.name}',
                                icon: const Icon(AppIcons.x, size: 16),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
              LayoutBuilder(
                builder: (context, constraints) {
                  final field = ConstrainedBox(
                    constraints: const BoxConstraints(
                      minHeight: 48,
                      maxHeight: 120,
                    ),
                    child: SizedBox(
                      width:
                          constraints.maxWidth < 360 ? double.infinity : null,
                      child: TextField(
                        key: const Key('chat-draft-field'),
                        controller: controller,
                        minLines: 1,
                        maxLines: 5,
                        style: AppTextStyles.body,
                        textInputAction: TextInputAction.send,
                        onSubmitted: (_) {
                          if (canSend) {
                            onSend();
                          }
                        },
                        decoration: InputDecoration.collapsed(
                          hintText: '输入问题，或添加通知图与文档',
                          hintStyle: AppTextStyles.body.copyWith(
                            color: AppColors.textMuted,
                          ),
                        ),
                      ),
                    ),
                  );
                  final imageButton = _DockIconButton(
                    key: const Key('pick-image-button'),
                    icon: AppIcons.image,
                    tooltip: '上传通知图片',
                    onPressed: pickingFile ? null : onPickImage,
                  );
                  final documentButton = _DockIconButton(
                    key: const Key('pick-document-button'),
                    icon: AppIcons.paperclip,
                    tooltip: '添加 PDF 或 MD 文档',
                    onPressed: pickingFile ? null : onPickDocument,
                  );
                  final sendButton = AppleSpringPress(
                    child: IconButton(
                      key: const Key('send-message-button'),
                      onPressed: canSend ? onSend : null,
                      tooltip: '发送',
                      style: IconButton.styleFrom(
                        foregroundColor: AppColors.surface,
                        backgroundColor: AppColors.brand,
                        disabledForegroundColor: AppColors.textMuted,
                        disabledBackgroundColor: AppColors.subtle,
                        shape: const CircleBorder(),
                      ),
                      icon: const Icon(AppIcons.send, size: 20),
                    ),
                  );
                  if (constraints.maxWidth < 360) {
                    return Column(
                      children: [
                        Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: AppSpacing.xs,
                            vertical: AppSpacing.sm,
                          ),
                          child: field,
                        ),
                        const SizedBox(height: AppSpacing.xs),
                        Row(
                          children: [
                            imageButton,
                            documentButton,
                            const Spacer(),
                            sendButton,
                          ],
                        ),
                      ],
                    );
                  }
                  return Row(
                    children: [
                      Expanded(child: field),
                      const SizedBox(width: AppSpacing.xs),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [imageButton, documentButton, sendButton],
                      ),
                    ],
                  );
                },
              ),
            ],
          ),
        ),
        if (fileError != null)
          Padding(
            padding: const EdgeInsets.only(top: AppSpacing.xxs),
            child: Text(
              fileError!,
              style: AppTextStyles.caption.copyWith(
                color: AppColors.textSecondary,
              ),
            ),
          ),
      ],
    );
  }
}

class _DockIconButton extends StatelessWidget {
  const _DockIconButton({
    required this.icon,
    required this.tooltip,
    required this.onPressed,
    super.key,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      onPressed: onPressed,
      tooltip: tooltip,
      icon: Icon(icon, size: 20),
    );
  }
}
