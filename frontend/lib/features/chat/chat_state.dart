import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';

enum ChatMessageKind { user, assistantText, policyDemo }

enum ChatAttachmentKind { image, document }

class ChatAttachment {
  const ChatAttachment({
    required this.id,
    required this.name,
    required this.bytes,
    required this.kind,
  });

  final String id;
  final String name;
  final Uint8List bytes;
  final ChatAttachmentKind kind;
}

class ChatMessage {
  const ChatMessage({
    required this.id,
    required this.kind,
    required this.text,
    this.attachments = const [],
  });

  final String id;
  final ChatMessageKind kind;
  final String text;
  final List<ChatAttachment> attachments;
}

class ChatConversation {
  const ChatConversation({
    required this.id,
    required this.title,
    required this.messages,
    this.draft = '',
    this.pendingAttachments = const [],
    this.scrollOffset = 0,
  });

  final String id;
  final String title;
  final List<ChatMessage> messages;
  final String draft;
  final List<ChatAttachment> pendingAttachments;
  final double scrollOffset;

  ChatConversation copyWith({
    String? title,
    List<ChatMessage>? messages,
    String? draft,
    List<ChatAttachment>? pendingAttachments,
    double? scrollOffset,
  }) {
    return ChatConversation(
      id: id,
      title: title ?? this.title,
      messages: messages ?? this.messages,
      draft: draft ?? this.draft,
      pendingAttachments: pendingAttachments ?? this.pendingAttachments,
      scrollOffset: scrollOffset ?? this.scrollOffset,
    );
  }
}

class KnowledgeDocument {
  const KnowledgeDocument({
    required this.id,
    required this.name,
    required this.statusLabel,
    required this.isPreset,
    this.bytes,
  });

  final String id;
  final String name;
  final String statusLabel;
  final bool isPreset;
  final Uint8List? bytes;
}

class ChatWorkspaceState {
  const ChatWorkspaceState({
    required this.conversations,
    required this.selectedConversationId,
    required this.documents,
    this.expandedToolMessageIds = const {},
  });

  final List<ChatConversation> conversations;
  final String selectedConversationId;
  final List<KnowledgeDocument> documents;
  final Set<String> expandedToolMessageIds;

  ChatConversation get selectedConversation => conversations.firstWhere(
        (conversation) => conversation.id == selectedConversationId,
      );

  ChatWorkspaceState copyWith({
    List<ChatConversation>? conversations,
    String? selectedConversationId,
    List<KnowledgeDocument>? documents,
    Set<String>? expandedToolMessageIds,
  }) {
    return ChatWorkspaceState(
      conversations: conversations ?? this.conversations,
      selectedConversationId:
          selectedConversationId ?? this.selectedConversationId,
      documents: documents ?? this.documents,
      expandedToolMessageIds:
          expandedToolMessageIds ?? this.expandedToolMessageIds,
    );
  }
}

class ChatWorkspaceNotifier extends Notifier<ChatWorkspaceState> {
  int _sequence = 0;

  String _nextId(String prefix) => '$prefix-local-${++_sequence}';

  @override
  ChatWorkspaceState build() {
    return const ChatWorkspaceState(
      selectedConversationId: 'policy-schedule',
      conversations: [
        ChatConversation(
          id: 'policy-schedule',
          title: '缓考政策与软工排程',
          messages: [
            ChatMessage(
              id: 'policy-user',
              kind: ChatMessageKind.user,
              text: '如何申请缓考？另外帮我安排软工文档的提交时间。',
            ),
            ChatMessage(
              id: 'policy-demo',
              kind: ChatMessageKind.policyDemo,
              text: '',
            ),
          ],
        ),
        ChatConversation(
          id: 'curriculum-credits',
          title: '24级培养方案学分核对',
          messages: [
            ChatMessage(
              id: 'curriculum-user',
              kind: ChatMessageKind.user,
              text: '24级培养方案里，学分核对应该先看哪些部分？',
            ),
            ChatMessage(
              id: 'curriculum-answer',
              kind: ChatMessageKind.assistantText,
              text: '可以先按演示文档核对**总学分、课程模块与必修环节**。\n\n'
                  '这里只展示本地核对顺序，不代表已经完成个人学分审核。',
            ),
          ],
        ),
        ChatConversation(
          id: 'english-plan',
          title: '六级冲刺时间拆解',
          messages: [
            ChatMessage(
              id: 'english-user',
              kind: ChatMessageKind.user,
              text: '六级冲刺可以怎样拆解时间？',
            ),
            ChatMessage(
              id: 'english-answer',
              kind: ChatMessageKind.assistantText,
              text: '演示计划可以分成**词汇复盘、专项训练、整套模拟**三段，'
                  '每周再按错题记录调整。\n\n这是本地示例，不是在线模型生成的个性化计划。',
            ),
          ],
        ),
      ],
      documents: [
        KnowledgeDocument(
          id: 'preset-curriculum',
          name: '24级软件工程培养方案.pdf',
          statusLabel: '已就绪 · 42 切片',
          isPreset: true,
        ),
      ],
    );
  }

  void selectConversation(String id) {
    if (state.conversations.any((conversation) => conversation.id == id)) {
      state = state.copyWith(selectedConversationId: id);
    }
  }

  void createConversation() {
    final id = _nextId('conversation');
    state = state.copyWith(
      conversations: [
        ChatConversation(id: id, title: '新对话', messages: const []),
        ...state.conversations,
      ],
      selectedConversationId: id,
    );
  }

  void updateDraft(String draft) {
    _replaceSelected(
      state.selectedConversation.copyWith(draft: draft),
    );
  }

  void addDraftAttachment({
    required String name,
    required Uint8List bytes,
    required ChatAttachmentKind kind,
  }) {
    final attachment = ChatAttachment(
      id: _nextId('attachment'),
      name: name,
      bytes: bytes,
      kind: kind,
    );
    _replaceSelected(
      state.selectedConversation.copyWith(
        pendingAttachments: [
          ...state.selectedConversation.pendingAttachments,
          attachment,
        ],
      ),
    );
  }

  void removeDraftAttachment(String id) {
    final selected = state.selectedConversation;
    _replaceSelected(
      selected.copyWith(
        pendingAttachments: selected.pendingAttachments
            .where((attachment) => attachment.id != id)
            .toList(),
      ),
    );
  }

  void addKnowledgeDocument({
    required String name,
    required Uint8List bytes,
  }) {
    state = state.copyWith(
      documents: [
        ...state.documents,
        KnowledgeDocument(
          id: _nextId('document'),
          name: name,
          bytes: bytes,
          statusLabel: '已选择 · 本地文件，尚未上传或索引',
          isPreset: false,
        ),
      ],
    );
  }

  void sendCurrent() {
    final selected = state.selectedConversation;
    final text = selected.draft.trim();
    if (text.isEmpty && selected.pendingAttachments.isEmpty) {
      return;
    }
    final messages = [
      ...selected.messages,
      ChatMessage(
        id: _nextId('message'),
        kind: ChatMessageKind.user,
        text: text,
        attachments: selected.pendingAttachments,
      ),
      ChatMessage(
        id: _nextId('message'),
        kind: ChatMessageKind.assistantText,
        text: '已收到你的本地输入。当前为演示模式，未调用在线模型或后端服务。',
      ),
    ];
    _replaceSelected(
      selected.copyWith(
        messages: messages,
        draft: '',
        pendingAttachments: const [],
      ),
    );
  }

  void toggleTool(String messageId) {
    final expanded = {...state.expandedToolMessageIds};
    if (!expanded.remove(messageId)) {
      expanded.add(messageId);
    }
    state = state.copyWith(expandedToolMessageIds: expanded);
  }

  void updateScrollOffset(String conversationId, double offset) {
    final conversations = [
      for (final conversation in state.conversations)
        if (conversation.id == conversationId)
          conversation.copyWith(scrollOffset: offset)
        else
          conversation,
    ];
    state = state.copyWith(conversations: conversations);
  }

  void _replaceSelected(ChatConversation replacement) {
    state = state.copyWith(
      conversations: [
        for (final conversation in state.conversations)
          if (conversation.id == replacement.id) replacement else conversation,
      ],
    );
  }
}

final chatWorkspaceProvider =
    NotifierProvider<ChatWorkspaceNotifier, ChatWorkspaceState>(
  ChatWorkspaceNotifier.new,
);
