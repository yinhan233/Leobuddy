import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons/lucide_icons.dart';

import '../core/api_client.dart';
import '../core/auth_state.dart';
import '../core/theme/app_colors.dart';
import '../core/theme/app_theme.dart';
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
    _syncDraft(conversation.draft);
    _restoreScroll(conversationId);
  }

  void _syncDraft(String draft) {
    if (_draftController.text == draft) return;
    _syncingDraft = true;
    _draftController.value = TextEditingValue(
      text: draft,
      selection: TextSelection.collapsed(offset: draft.length),
    );
    _syncingDraft = false;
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
    if (ref.read(accountApiProvider) == null) _draftController.clear();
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
    final online = ref.read(accountApiProvider) != null;
    if (online &&
        target == _FileTarget.draftImage &&
        ref
            .read(chatWorkspaceProvider)
            .selectedConversation
            .pendingAttachments
            .any(
              (file) => file.kind == ChatAttachmentKind.image,
            )) {
      setState(() => _fileError = '每条消息可发送一张图片。');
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
            extensions: ['png', 'jpg', 'jpeg', 'webp'],
            mimeTypes: [
              'image/png',
              'image/jpeg',
              'image/webp',
            ],
            uniformTypeIdentifiers: ['public.image'],
          ),
        _ => const XTypeGroup(
            label: 'PDF 或 Markdown 文档',
            extensions: ['pdf', 'md', 'txt'],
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
          ? const {'png', 'jpg', 'jpeg', 'webp'}
          : const {'pdf', 'md', 'txt'};
      if (!allowedExtensions.contains(extension)) {
        setState(() {
          _fileError = target == _FileTarget.draftImage
              ? '请选择 PNG、JPG 或 WebP 图片。'
              : '请选择 PDF、Markdown 或 TXT 文档。';
        });
        return;
      }
      final limit = target == _FileTarget.draftImage ? 10 : 20;
      if (await file.length() > limit * 1024 * 1024) {
        if (mounted) setState(() => _fileError = '文件大小需在 $limit MB 以内。');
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
          await notifier.addKnowledgeDocument(name: file.name, bytes: bytes);
      }
    } catch (error) {
      if (mounted) {
        setState(() => _fileError = apiErrorMessage(error));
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
    if (ref.watch(accountApiProvider) != null) {
      ref.listen(
          chatWorkspaceProvider
              .select((state) => state.selectedConversation.draft),
          (_, next) => _syncDraft(next));
      ref.listen(
          chatWorkspaceProvider
              .select((state) => state.selectedConversation.messages), (_, __) {
        if (!_scrollController.hasClients) return;
        if (_scrollController.position.extentAfter > 160) return;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && _scrollController.hasClients) {
            _scrollController
                .jumpTo(_scrollController.position.maxScrollExtent);
          }
        });
      });
    }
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
    final workspace = ref.watch(chatWorkspaceProvider);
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
          if (workspace.sendingId == conversation.id || !conversation.loaded)
            const LinearProgressIndicator(minHeight: 2),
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
                          return Padding(
                            padding: const EdgeInsets.only(top: AppSpacing.xl),
                            child: Text(
                              conversation.loaded
                                  ? '新对话已准备好，输入内容即可开始。'
                                  : workspace.error ?? '正在读取历史对话…',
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
                  canSend: workspace.sendingId == null &&
                      conversation.loaded &&
                      (conversation.draft.trim().isNotEmpty ||
                          conversation.pendingAttachments.isNotEmpty),
                  pickingFile: _pickingFile,
                  fileError: _fileError ?? workspace.error,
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
    return Container(
      height: 56,
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: AppColors.border)),
      ),
      child: Row(
        children: [
          if (narrow)
            IconButton(
              key: const Key('chat-drawer-button'),
              onPressed: onOpenDrawer,
              tooltip: '打开会话列表',
              icon: const Icon(LucideIcons.menu, size: 18),
            )
          else
            const SizedBox(width: AppSpacing.lg),
          Expanded(
            child: Text(
              title,
              overflow: TextOverflow.ellipsis,
              style: AppTextStyles.label,
            ),
          ),
          if (!narrow) const Text('本地演示', style: AppTextStyles.caption),
          const SizedBox(width: AppSpacing.md),
        ],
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
          SizedBox(
            height: 40,
            child: OutlinedButton.icon(
              key: const Key('new-conversation-button'),
              onPressed: onCreateConversation,
              icon: const Icon(LucideIcons.plus, size: 18),
              label: const Text('新建对话'),
              style: OutlinedButton.styleFrom(
                foregroundColor: AppColors.brand,
                side: const BorderSide(color: AppColors.brandBorder),
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.lg),
          const Text('历史对话', style: AppTextStyles.caption),
          const SizedBox(height: AppSpacing.xs),
          for (final conversation in state.conversations)
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.xxs),
              child: Material(
                color: conversation.id == state.selectedConversationId
                    ? AppColors.subtle
                    : AppColors.sidebar,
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
                        style: AppTextStyles.body,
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
          constraints: const BoxConstraints(minHeight: 64),
          padding: const EdgeInsets.all(AppSpacing.xs),
          decoration: BoxDecoration(
            color: AppColors.canvas,
            border: Border.all(color: AppColors.border),
            borderRadius: AppRadius.containerBorder,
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
                                icon: const Icon(LucideIcons.x, size: 14),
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
                    icon: LucideIcons.image,
                    tooltip: '上传通知图片',
                    onPressed: pickingFile ? null : onPickImage,
                  );
                  final documentButton = _DockIconButton(
                    key: const Key('pick-document-button'),
                    icon: LucideIcons.paperclip,
                    tooltip: '添加 PDF 或 MD 文档',
                    onPressed: pickingFile ? null : onPickDocument,
                  );
                  final sendButton = IconButton(
                    key: const Key('send-message-button'),
                    onPressed: canSend ? onSend : null,
                    tooltip: '发送',
                    style: IconButton.styleFrom(
                      foregroundColor: AppColors.canvas,
                      backgroundColor: AppColors.brand,
                      disabledForegroundColor: AppColors.textMuted,
                      disabledBackgroundColor: AppColors.subtle,
                    ),
                    icon: const Icon(LucideIcons.send, size: 18),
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
      icon: Icon(icon, size: 18),
    );
  }
}
