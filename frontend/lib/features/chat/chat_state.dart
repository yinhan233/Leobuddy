import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

import '../../core/api_client.dart';
import '../../core/auth_state.dart';
import '../../core/demo_model_state.dart';
import '../../core/memory_state.dart';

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
    this.citations = const [],
    this.tools = const {},
    this.plan,
    this.memoryCount = 0,
    this.forgottenMemoryCount = 0,
    this.error,
  });

  final String id;
  final ChatMessageKind kind;
  final String text;
  final List<ChatAttachment> attachments;
  final List<Json> citations;
  final Map<String, String> tools;
  final Json? plan;
  final int memoryCount;
  final int forgottenMemoryCount;
  final String? error;
}

class ChatConversation {
  const ChatConversation({
    required this.id,
    required this.title,
    required this.messages,
    this.draft = '',
    this.pendingAttachments = const [],
    this.scrollOffset = 0,
    this.serverId,
    this.loaded = true,
  });

  final String id;
  final String title;
  final List<ChatMessage> messages;
  final String draft;
  final List<ChatAttachment> pendingAttachments;
  final double scrollOffset;
  final String? serverId;
  final bool loaded;

  ChatConversation copyWith({
    String? title,
    List<ChatMessage>? messages,
    String? draft,
    List<ChatAttachment>? pendingAttachments,
    double? scrollOffset,
    String? serverId,
    bool? loaded,
  }) {
    return ChatConversation(
      id: id,
      title: title ?? this.title,
      messages: messages ?? this.messages,
      draft: draft ?? this.draft,
      pendingAttachments: pendingAttachments ?? this.pendingAttachments,
      scrollOffset: scrollOffset ?? this.scrollOffset,
      serverId: serverId ?? this.serverId,
      loaded: loaded ?? this.loaded,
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
    this.sendingId,
    this.error,
  });

  final List<ChatConversation> conversations;
  final String selectedConversationId;
  final List<KnowledgeDocument> documents;
  final Set<String> expandedToolMessageIds;
  final String? sendingId;
  final String? error;

  ChatConversation get selectedConversation => conversations.firstWhere(
        (conversation) => conversation.id == selectedConversationId,
      );

  ChatWorkspaceState copyWith({
    List<ChatConversation>? conversations,
    String? selectedConversationId,
    List<KnowledgeDocument>? documents,
    Set<String>? expandedToolMessageIds,
    String? sendingId,
    bool finishSending = false,
    String? error,
    bool clearError = false,
  }) {
    return ChatWorkspaceState(
      conversations: conversations ?? this.conversations,
      selectedConversationId:
          selectedConversationId ?? this.selectedConversationId,
      documents: documents ?? this.documents,
      expandedToolMessageIds:
          expandedToolMessageIds ?? this.expandedToolMessageIds,
      sendingId: finishSending ? null : sendingId ?? this.sendingId,
      error: clearError ? null : error ?? this.error,
    );
  }
}

class ChatWorkspaceNotifier extends Notifier<ChatWorkspaceState> {
  int _sequence = 0;

  String _nextId(String prefix) => '$prefix-local-${++_sequence}';

  @override
  ChatWorkspaceState build() {
    ref.watch(authSessionProvider);
    final api = ref.watch(accountApiProvider);
    if (api != null) {
      Future.microtask(() => _loadSessions(api));
      Future.microtask(() => _loadDocuments(api));
      return const ChatWorkspaceState(
        selectedConversationId: 'first-conversation',
        conversations: [
          ChatConversation(id: 'first-conversation', title: '新对话', messages: [])
        ],
        documents: [],
      );
    }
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

  Future<void> _loadSessions(ApiClient api) async {
    if (api.closed) return;
    try {
      final response = await api.get('/api/chat/sessions');
      if (api.closed) return;
      final known = state.conversations.map((item) => item.serverId).toSet();
      state = state.copyWith(conversations: [
        ...state.conversations,
        for (final row in jsonRows(response['sessions']))
          if (!known.contains(row['session_id']))
            ChatConversation(
              id: row['session_id'] as String,
              serverId: row['session_id'] as String,
              title: row['title'] as String,
              messages: const [],
              loaded: false,
            ),
      ]);
    } catch (error) {
      if (!api.closed) state = state.copyWith(error: apiErrorMessage(error));
    }
  }

  Future<void> _loadDocuments(ApiClient api) async {
    if (api.closed) return;
    try {
      final response = await api.get('/api/kb/documents');
      if (api.closed) return;
      state = state.copyWith(documents: [
        for (final row in jsonRows(response['documents']))
          KnowledgeDocument(
            id: row['doc_id'] as String,
            name: row['doc_name'] as String,
            statusLabel: row['status'] == 'READY'
                ? '已就绪 · ${row['chunk_count']} 切片'
                : '解析受限',
            isPreset: false,
          ),
      ]);
    } catch (error) {
      if (!api.closed) state = state.copyWith(error: apiErrorMessage(error));
    }
  }

  Future<void> _loadMessages(ApiClient api, String id) async {
    try {
      final response = await api.get('/api/chat/sessions/$id/messages');
      if (api.closed) return;
      _changeConversation(
          id,
          (conversation) => conversation.copyWith(
                loaded: true,
                messages: [
                  for (final row in jsonRows(response['messages']))
                    ChatMessage(
                      id: row['msg_id'].toString(),
                      kind: row['role'] == 'user'
                          ? ChatMessageKind.user
                          : ChatMessageKind.assistantText,
                      text: row['content']?.toString() ?? '',
                      citations: jsonRows(row['citations'])
                          .where((row) => row.containsKey('doc_title'))
                          .toList(),
                    ),
                ],
              ));
    } catch (error) {
      if (!api.closed) state = state.copyWith(error: apiErrorMessage(error));
    }
  }

  Future<void> deleteConversation(String id) async {
    final api = ref.read(accountApiProvider);
    if (api == null || state.sendingId == id) return;
    final conversation =
        state.conversations.firstWhere((item) => item.id == id);
    if (conversation.serverId != null) {
      await api.request(
          'DELETE', '/api/chat/sessions/${conversation.serverId}');
    }
    if (api.closed) return;
    final remaining =
        state.conversations.where((item) => item.id != id).toList();
    if (remaining.isEmpty) {
      remaining.add(ChatConversation(
          id: _nextId('conversation'), title: '新对话', messages: const []));
    }
    final next = state.selectedConversationId == id
        ? remaining.first.id
        : state.selectedConversationId;
    state =
        state.copyWith(conversations: remaining, selectedConversationId: next);
    if (!state.selectedConversation.loaded) await _loadMessages(api, next);
  }

  Future<void> deleteDocument(String id) async {
    final api = ref.read(accountApiProvider);
    if (api == null) return;
    await api.request('DELETE', '/api/kb/documents/$id');
    await _loadDocuments(api);
  }

  void selectConversation(String id) {
    if (state.conversations.any((conversation) => conversation.id == id)) {
      state = state.copyWith(selectedConversationId: id, clearError: true);
      final api = ref.read(accountApiProvider);
      if (api != null && !state.selectedConversation.loaded) {
        _loadMessages(api, id);
      }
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

  Future<void> addKnowledgeDocument({
    required String name,
    required Uint8List bytes,
  }) async {
    final api = ref.read(accountApiProvider);
    if (api != null) {
      await api.upload('/api/kb/upload', _multipart('file', name, bytes));
      await _loadDocuments(api);
      return;
    }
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

  Future<void> sendCurrent() async {
    final selected = state.selectedConversation;
    if (state.sendingId != null || !selected.loaded) return;
    final text = selected.draft.trim();
    if (text.isEmpty && selected.pendingAttachments.isEmpty) {
      return;
    }
    final api = ref.read(accountApiProvider);
    if (api != null) {
      await _sendRemote(api, selected, text);
      return;
    }
    final demo = ref.read(demoModelProvider);
    if (demo != null) {
      await _sendDemo(demo, selected, text);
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

  Future<void> _sendDemo(DemoModelConfig config, ChatConversation conversation,
      String text) async {
    if (conversation.pendingAttachments.isNotEmpty) {
      state = state.copyWith(error: '演示模式的在线对话支持文本。移除附件后即可发送。');
      return;
    }
    final session = ref.read(authSessionProvider);
    final id = conversation.id;
    final previousMessages = conversation.messages.reversed
        .where((message) =>
            message.text.isNotEmpty &&
            message.kind != ChatMessageKind.policyDemo)
        .take(10)
        .toList()
        .reversed;
    state = state.copyWith(sendingId: id, clearError: true);
    try {
      final response = await ref.read(guestApiProvider).post('/api/chat/demo', {
        'api_key': config.apiKey,
        'model_name': config.model,
        'prompt': text,
        'history': [
          for (final message in previousMessages)
            {
              'role':
                  message.kind == ChatMessageKind.user ? 'user' : 'assistant',
              'content': String.fromCharCodes(message.text.runes.take(4000)),
            },
        ],
      });
      if (!identical(ref.read(authSessionProvider), session)) return;
      _changeConversation(
          id,
          (current) => current.copyWith(
                draft: current.draft == conversation.draft ? '' : current.draft,
                messages: [
                  ...current.messages,
                  ChatMessage(
                      id: _nextId('message'),
                      kind: ChatMessageKind.user,
                      text: text),
                  ChatMessage(
                      id: _nextId('message'),
                      kind: ChatMessageKind.assistantText,
                      text: response['reply'] as String),
                ],
              ));
    } catch (error) {
      if (identical(ref.read(authSessionProvider), session)) {
        state = state.copyWith(error: apiErrorMessage(error));
      }
    } finally {
      if (identical(ref.read(authSessionProvider), session)) {
        state = state.copyWith(finishSending: true);
      }
    }
  }

  http.MultipartFile _multipart(String field, String name, Uint8List bytes) =>
      http.MultipartFile.fromBytes(field, bytes, filename: name);

  Future<void> _sendRemote(
      ApiClient api, ChatConversation conversation, String text) async {
    final id = conversation.id;
    state = state.copyWith(sendingId: id, clearError: true);
    final attachments = conversation.pendingAttachments;
    final image = attachments
        .where((file) => file.kind == ChatAttachmentKind.image)
        .firstOrNull;
    final documents = attachments
        .where((file) => file.kind == ChatAttachmentKind.document)
        .toList();
    final prompt = [
      if (text.isNotEmpty) text else if (image != null) '请解读附件图片。',
      if (documents.isNotEmpty)
        '请检索私有知识库中的 ${documents.map((file) => file.name).join('、')}。',
    ].join('\n');
    final userMessage = ChatMessage(
        id: _nextId('message'),
        kind: ChatMessageKind.user,
        text: text,
        attachments: attachments);
    final assistantId = _nextId('message');
    final reply = StringBuffer();
    final tools = <String, String>{};
    var citations = <Json>[];
    Json? plan;
    var memoryCount = 0;
    var forgottenMemoryCount = 0;
    String? messageError;
    var started = false;
    var finished = false;

    void updateReply() {
      _changeConversation(
          id,
          (current) => current.copyWith(messages: [
                ...current.messages
                    .where((message) => message.id != assistantId),
                ChatMessage(
                  id: assistantId,
                  kind: ChatMessageKind.assistantText,
                  text: reply.toString(),
                  tools: Map.of(tools),
                  citations: citations,
                  plan: plan,
                  memoryCount: memoryCount,
                  forgottenMemoryCount: forgottenMemoryCount,
                  error: messageError,
                ),
              ]));
    }

    try {
      String? imageId;
      if (image != null) {
        final uploaded = await api.upload('/api/chat/upload-image',
            _multipart('image', image.name, image.bytes));
        imageId = uploaded['image_id'] as String;
      }
      for (final document in documents) {
        await api.upload('/api/kb/upload',
            _multipart('file', document.name, document.bytes));
      }
      if (documents.isNotEmpty) await _loadDocuments(api);
      if (api.closed) return;
      await for (final event in api.chat({
        'prompt': prompt,
        if (conversation.serverId != null) 'session_id': conversation.serverId,
        if (imageId != null) 'image_id': imageId,
      })) {
        if (api.closed) return;
        switch (event.name) {
          case 'session':
            started = true;
            _changeConversation(
                id,
                (current) => current.copyWith(
                      serverId: event.data['id'] as String,
                      title: current.serverId == null
                          ? (text.isEmpty ? attachments.first.name : text)
                          : current.title,
                      draft: current.draft == conversation.draft
                          ? ''
                          : current.draft,
                      pendingAttachments: current.pendingAttachments
                          .where((file) => !attachments.contains(file))
                          .toList(),
                      messages: [...current.messages, userMessage],
                    ));
          case 'token':
            reply.write(event.data['text'] ?? '');
          case 'citations':
            citations = jsonRows(event.data['citations']);
          case 'tool_call':
            tools[event.data['tool'].toString()] =
                event.data['status'].toString();
          case 'plan_preview':
            plan = event.data;
          case 'memory_updated':
            final items = jsonRows(event.data['items']);
            final deleted =
                items.where((item) => item['action'] == 'DELETED').length;
            forgottenMemoryCount += deleted;
            memoryCount +=
                (event.data['count'] as int? ?? items.length) - deleted;
          case 'error':
            messageError = event.data['message']?.toString() ?? '回答生成失败。';
          case 'done':
            finished = true;
        }
        if (started) updateReply();
      }
      if (!finished && !api.closed) {
        throw const ApiException('对话连接中断，可从历史对话继续。');
      }
    } catch (error) {
      if (api.closed) return;
      if (started) {
        messageError = apiErrorMessage(error);
        updateReply();
      } else {
        state = state.copyWith(error: apiErrorMessage(error));
      }
    } finally {
      if (!api.closed) {
        state = state.copyWith(finishSending: true);
        if (memoryCount + forgottenMemoryCount > 0) {
          await ref
              .read(memoryStoreProvider.notifier)
              .refresh(background: true);
        }
      }
    }
  }

  void _changeConversation(
      String id, ChatConversation Function(ChatConversation) update) {
    state = state.copyWith(conversations: [
      for (final current in state.conversations)
        if (current.id == id) update(current) else current,
    ]);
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
