import 'dart:async';

import 'package:equatable/equatable.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/realtime/realtime_connection_state.dart';
import '../../../core/realtime/realtime_event.dart';
import '../../../core/realtime/realtime_event_bus.dart';
import '../../../models/chat.dart';
import '../chat_repository.dart';

enum ChatStatus { initial, loading, loaded, error }

class ChatState extends Equatable {
  const ChatState({
    this.status = ChatStatus.initial,
    this.messages = const [],
    this.conversationId,
    this.error,
    this.sending = false,
    this.connected = false,
    this.hasMore = false,
    this.loadingOlder = false,
    this.typingUserId,
  });

  final ChatStatus status;
  final List<ChatMessage> messages;
  final String? conversationId;
  final Object? error;

  /// True while a send is in flight (disables the composer to prevent
  /// accidental duplicate sends).
  final bool sending;

  /// Socket connection state, surfaced to the UI as a connection banner.
  final bool connected;

  /// True when older messages exist above the currently loaded window.
  final bool hasMore;

  /// True while an older history page is being fetched.
  final bool loadingOlder;

  /// Id of the participant currently typing in the active conversation, or
  /// null when nobody is typing.
  final String? typingUserId;

  bool get isInitial => status == ChatStatus.initial;
  bool get isLoading => status == ChatStatus.loading;
  bool get isLoaded => status == ChatStatus.loaded;
  bool get hasError => status == ChatStatus.error;
  bool get isEmpty => status == ChatStatus.loaded && messages.isEmpty;

  ChatState copyWith({
    ChatStatus? status,
    List<ChatMessage>? messages,
    String? conversationId,
    Object? error,
    bool? sending,
    bool? connected,
    bool? hasMore,
    bool? loadingOlder,
    String? typingUserId,
    bool clearTypingUserId = false,
    bool clearError = false,
  }) {
    return ChatState(
      status: status ?? this.status,
      messages: messages ?? this.messages,
      conversationId: conversationId ?? this.conversationId,
      error: clearError ? null : (error ?? this.error),
      sending: sending ?? this.sending,
      connected: connected ?? this.connected,
      hasMore: hasMore ?? this.hasMore,
      loadingOlder: loadingOlder ?? this.loadingOlder,
      typingUserId:
          clearTypingUserId ? null : (typingUserId ?? this.typingUserId),
    );
  }

  @override
  List<Object?> get props => [
    status,
    messages,
    conversationId,
    error,
    sending,
    connected,
    hasMore,
    loadingOlder,
    typingUserId,
  ];
}

/// Owns one-to-one chat for a single friend.
///
/// Lifecycle:
///   open()  -> resolve conversation (REST) -> load history (REST)
///           -> subscribe to CHAT_MESSAGE on the shared socket
///   send()  -> persist via REST, reconcile the optimistic echo by id
///   reconnect -> reload history to load anything missed while offline
///
/// The shared socket used by live/matchmaking/calls is reused; this cubit
/// only adds/removes its own named-event subscription.
class ChatCubit extends Cubit<ChatState> {
  ChatCubit({
    required ChatRepository repo,
    required this.friendId,
    required RealtimeEventBus? socket,
    String? currentUserId,
  }) : _repo = repo,
       _socket = socket,
       _currentUserId = currentUserId,
       super(const ChatState()) {
    final bus = _socket;
    if (bus != null) {
      bus.subscribe(messageEvent);
      bus.subscribe(messageReceiptEvent);
      bus.subscribe(typingEvent);
      bus.subscribe(typingStopEvent);
      _eventsSub = bus.serverEvents.listen(_onServerEvent);
      _connectionSub = bus.connectionStateStream.listen(_onConnection);
      _connected = bus.connectionState == RealtimeConnectionState.connected;
      if (_connected) emit(state.copyWith(connected: true));
    }
  }

  /// Event name emitted by the NestJS backend after a message is persisted
  /// (`ConversationsService.sendMessage`). Delivered to both the sender and
  /// the recipient as a raw message object.
  static const String messageEvent = 'CHAT_MESSAGE';

  /// Event name emitted by the NestJS backend when a message is marked
  /// delivered or a conversation is marked read. Sent to the original sender
  /// so their ticks can be updated (see [Conversation] receipt flow).
  static const String messageReceiptEvent = 'MESSAGE_RECEIPT';

  /// Event name emitted by the backend when the conversation partner starts
  /// typing. Delivered only to the other participant.
  static const String typingEvent = 'CHAT_TYPING';

  /// Event name emitted by the backend when the conversation partner stops
  /// typing. Delivered only to the other participant.
  static const String typingStopEvent = 'CHAT_STOP_TYPING';

  /// Page size used for the initial load and for "load earlier messages".
  static const int pageSize = 50;

  final ChatRepository _repo;
  final RealtimeEventBus? _socket;
  final String friendId;
  final String? _currentUserId;

  StreamSubscription<RealtimeRawEvent>? _eventsSub;
  StreamSubscription<RealtimeConnectionState>? _connectionSub;

  bool _connected = false;
  int _localSeq = 0;

  /// Message ids for which a delivery receipt has already been acknowledged
  /// with the backend, preventing duplicate `markMessageDelivered` calls.
  final Set<String> _deliveryAcked = {};

  /// Guard against overlapping conversation read requests.
  bool _readInFlight = false;

  String? get currentUserId => _currentUserId;

  Conversation? _conversation;

  Conversation? get conversation => _conversation;

  /// Resolve the conversation, load history and subscribe to realtime updates.
  Future<void> open() async {
    emit(state.copyWith(status: ChatStatus.loading, clearError: true));
    try {
      final conversation = await _repo.getOrCreateConversation(friendId);
      _conversation = conversation;

      final history = await _repo.history(conversation.id, limit: pageSize);
      final messages = _merge(history.items);
      emit(
        state.copyWith(
          status: ChatStatus.loaded,
          conversationId: conversation.id,
          messages: messages,
          hasMore: history.items.length >= pageSize,
        ),
      );
    } catch (e) {
      if (isClosed) return;
      emit(state.copyWith(status: ChatStatus.error, error: e));
    }
  }

  Future<void> retry() => open();

  /// Reload the persisted history (used after reconnect).
  Future<void> reloadHistory() async {
    final conversationId = state.conversationId;
    if (conversationId == null) return;
    try {
      final history = await _repo.history(conversationId, limit: pageSize);
      if (isClosed) return;
      emit(
        state.copyWith(
          messages: _merge(history.items),
          status: ChatStatus.loaded,
          // Keep `hasMore` true if a full first page is already showing;
          // it is only cleared once a short (or empty) older page comes back.
          hasMore: state.hasMore || history.items.length >= pageSize,
        ),
      );
    } catch (e) {
      debugPrint('[CHAT] history reload failed: $e');
    }
  }

  /// Fetch the page of messages older than everything currently shown.
  Future<void> loadOlder() async {
    final conversationId = state.conversationId;
    if (conversationId == null || state.loadingOlder || !state.hasMore) return;
    if (state.messages.isEmpty) return;

    final before = state.messages.first.createdAt;

    emit(state.copyWith(loadingOlder: true, clearError: true));
    try {
      final page = await _repo.history(
        conversationId,
        limit: pageSize,
        before: before,
      );
      if (isClosed) return;
      emit(
        state.copyWith(
          messages: _merge(page.items),
          loadingOlder: false,
          hasMore: page.items.length >= pageSize,
        ),
      );
    } catch (e) {
      if (isClosed) return;
      emit(state.copyWith(loadingOlder: false, error: e));
    }
  }

  /// Persist [text] as a new message from the current user.
  ///
  /// Not retried automatically: the POST is not idempotent, so a failure is
  /// surfaced to the user instead of risking a duplicate message.
  Future<void> send(String text) async {
    final content = text.trim();
    final conversationId = state.conversationId;
    if (content.isEmpty || conversationId == null || state.sending) return;
    if (_currentUserId == null) {
      emit(state.copyWith(error: 'Session expired. Please sign in again.'));
      return;
    }

    final optimistic = ChatMessage(
      id: 'local-${_localSeq++}',
      conversationId: conversationId,
      senderId: _currentUserId,
      content: content,
      createdAt: DateTime.now(),
      pending: true,
    );

    emit(
      state.copyWith(
        messages: [...state.messages, optimistic],
        sending: true,
        clearError: true,
      ),
    );

    try {
      final server = await _repo.sendMessage(conversationId, content);
      if (isClosed) return;
      emit(state.copyWith(messages: _merge([server]), sending: false));
    } catch (e) {
      if (isClosed) return;
      emit(
        state.copyWith(
          messages: [
            for (final m in state.messages)
              m.id == optimistic.id
                  ? m.copyWith(pending: false, failed: true)
                  : m,
          ],
          sending: false,
          error: e,
        ),
      );
    }
  }

  /// Remove a failed optimistic message (user chose to discard it).
  void discardFailed(String id) {
    final next = state.messages.where((m) => m.id != id).toList();
    if (next.length == state.messages.length) return;
    emit(state.copyWith(messages: next));
  }

  /// Mark incoming messages in the current conversation as read.
  ///
  /// Safe to call repeatedly: it is a no-op when there are no unread incoming
  /// messages, and overlapping requests are collapsed by [_readInFlight].
  /// Updates local receipt state so the tick indicators change immediately.
  Future<void> markRead() async {
    final conversationId = state.conversationId;
    if (conversationId == null || _currentUserId == null) return;
    if (_readInFlight) return;

    final unread = state.messages
        .where((m) => m.senderId != _currentUserId && !m.isRead)
        .toList();
    if (unread.isEmpty) return;

    _readInFlight = true;
    try {
      await _repo.markConversationAsRead(conversationId);
      if (isClosed) return;

      // Apply the read timestamp locally so the UI reflects it immediately.
      // The backend also pushes MESSAGE_RECEIPT to the sender(s), which this
      // cubit reconciles via [_onMessageReceipt] (never overwrites newer data).
      final now = DateTime.now();
      final unreadIds = unread.map((m) => m.id).toSet();
      final updated = state.messages.map((m) {
        if (!unreadIds.contains(m.id)) return m;
        return m.copyWith(readAt: now, deliveredAt: m.deliveredAt ?? now);
      }).toList();

      if (!_messagesEqual(state.messages, updated)) {
        emit(state.copyWith(messages: updated));
      }
    } catch (e) {
      debugPrint('[CHAT] mark conversation as read failed: $e');
    } finally {
      _readInFlight = false;
    }
  }

  /// Acknowledge delivery of a single incoming message to the backend.
  ///
  /// Called only for messages received from the peer in the active
  /// conversation. Duplicates are suppressed by [_deliveryAcked]; network
  /// failures are logged but never surface to the user.
  Future<void> _deliver(String messageId) async {
    if (messageId.isEmpty || _deliveryAcked.contains(messageId)) return;
    _deliveryAcked.add(messageId);
    try {
      await _repo.markMessageDelivered(messageId);
    } catch (e) {
      debugPrint('[CHAT] delivery ack failed for $messageId: $e');
    }
  }

  /// Handle a `MESSAGE_RECEIPT` socket event.
  ///
  /// Supports both single-message receipts (`messageId` + `deliveredAt` /
  /// `readAt`) and conversation read updates (`messageIds`). Never overwrites
  /// a newer local receipt state with an older event.
  void _onMessageReceipt(RealtimeRawEvent event) {
    final data = event.data;

    final collected = <String>{};
    final single = data['messageId'];
    if (single is String && single.isNotEmpty) collected.add(single);
    final list = data['messageIds'];
    if (list is List) {
      for (final entry in list) {
        if (entry is String && entry.isNotEmpty) collected.add(entry);
      }
    }
    if (collected.isEmpty) return;

    final deliveredAt = _parseTimestamp(data['deliveredAt']);
    final readAt = _parseTimestamp(data['readAt']);
    final status = data['status'] as String?;

    final updated = state.messages.map((m) {
      if (!collected.contains(m.id)) return m;
      return _applyReceipt(
        message: m,
        status: status,
        deliveredAt: deliveredAt,
        readAt: readAt,
      );
    }).toList();

    if (!_messagesEqual(state.messages, updated)) {
      emit(state.copyWith(messages: updated));
    }
  }

  /// Handle an incoming `CHAT_TYPING` socket event.
  ///
  /// Only the friend's typing in the active conversation is surfaced; the
  /// user's own typing and events for other conversations are ignored.
  void _onTyping(RealtimeRawEvent event) {
    final data = event.data;
    final senderId = data['senderId'];
    if (senderId is! String || senderId.isEmpty) return;
    if (senderId == _currentUserId) return;

    final activeId = state.conversationId;
    if (activeId == null || data['conversationId'] != activeId) return;
    if (senderId != friendId) return;

    if (isClosed) return;
    emit(state.copyWith(typingUserId: senderId));
  }

  /// Handle an incoming `CHAT_STOP_TYPING` socket event.
  void _onStopTyping(RealtimeRawEvent event) {
    final data = event.data;
    final senderId = data['senderId'];
    if (senderId is! String || senderId.isEmpty) return;

    final activeId = state.conversationId;
    if (activeId == null || data['conversationId'] != activeId) return;
    if (senderId != friendId) return;

    if (isClosed) return;
    if (state.typingUserId == senderId) {
      emit(state.copyWith(clearTypingUserId: true));
    }
  }

  /// Apply a single receipt event to [message] without regressing its state.
  ChatMessage _applyReceipt({
    required ChatMessage message,
    String? status,
    DateTime? deliveredAt,
    DateTime? readAt,
  }) {
    DateTime? newDelivered = message.deliveredAt;
    DateTime? newRead = message.readAt;

    if (readAt != null) {
      if (newRead == null || readAt.isAfter(newRead)) newRead = readAt;
      // A read message is also considered delivered.
      if (deliveredAt != null) {
        if (newDelivered == null || deliveredAt.isAfter(newDelivered)) {
          newDelivered = deliveredAt;
        }
      } else {
        newDelivered ??= newRead;
      }
    } else if (deliveredAt != null || status == 'DELIVERED') {
      final d = deliveredAt ?? DateTime.now();
      if (newDelivered == null || d.isAfter(newDelivered)) {
        newDelivered = d;
      }
    }

    if (newDelivered == message.deliveredAt &&
        newRead == message.readAt) {
      return message;
    }
    return message.copyWith(deliveredAt: newDelivered, readAt: newRead);
  }

  /// Safely parse a timestamp that may be an ISO-8601 string, a DateTime, or
  /// null. Missing/unparseable values become null rather than throwing.
  DateTime? _parseTimestamp(dynamic value) {
    if (value == null) return null;
    if (value is DateTime) return value;
    if (value is String) return DateTime.tryParse(value);
    return null;
  }

  /// True when two message lists have identical ids and receipt timestamps.
  bool _messagesEqual(List<ChatMessage> a, List<ChatMessage> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i].id != b[i].id ||
          a[i].deliveredAt != b[i].deliveredAt ||
          a[i].readAt != b[i].readAt) {
        return false;
      }
    }
    return true;
  }

  void _onServerEvent(RealtimeRawEvent event) {
    if (event.name == messageReceiptEvent) {
      _onMessageReceipt(event);
      return;
    }
    if (event.name == typingEvent) {
      _onTyping(event);
      return;
    }
    if (event.name == typingStopEvent) {
      _onStopTyping(event);
      return;
    }
    if (event.name != messageEvent) return;

    final raw = event.data['message'] ?? event.data;
    if (raw is! Map) return;

    final ChatMessage message;
    try {
      message = ChatMessage.fromJson(
        Map<String, dynamic>.from(raw),
        fallbackConversationId: state.conversationId,
      );
    } catch (e) {
      debugPrint('[CHAT] message parse error: $e');
      return;
    }

    if (message.id.isEmpty) return;

    // Ignore events for other conversations (the socket is shared app-wide).
    final activeId = state.conversationId;
    if (activeId != null &&
        message.conversationId.isNotEmpty &&
        message.conversationId != activeId) {
      return;
    }

    // Ignore messages that belong to neither side of this conversation.
    final peerMatches =
        message.senderId == friendId || message.senderId == _currentUserId;
    if (!peerMatches) return;

    // A message received from the peer is delivered to this device. Acknowledge
    // delivery with the backend so the sender's ticks can be updated. Never
    // acknowledge our own messages, and never acknowledge twice for the same id.
    if (_currentUserId != null && message.senderId != _currentUserId) {
      unawaited(_deliver(message.id));
    }

    final merged = _merge([message]);
    if (merged.length == state.messages.length &&
        !_replacesPending(state.messages, merged)) {
      return;
    }
    emit(state.copyWith(messages: merged, status: ChatStatus.loaded));
  }

  void _onConnection(RealtimeConnectionState connection) {
    final connected = connection == RealtimeConnectionState.connected;
    if (connected == _connected) return;
    _connected = connected;
    if (isClosed) return;
    emit(state.copyWith(connected: connected));
    if (connected) {
      unawaited(reloadHistory());
    }
  }

  /// Merge incoming messages into the current list:
  ///   * de-duplicate by id,
  ///   * replace a matching optimistic message with its server copy,
  ///   * otherwise append,
  /// keeping chronological order.
  List<ChatMessage> _merge(List<ChatMessage> incoming) {
    final result = [...state.messages];

    for (final message in incoming) {
      final existingIndex = result.indexWhere(
        (m) => m.id.isNotEmpty && m.id == message.id,
      );
      if (existingIndex >= 0) {
        result[existingIndex] = message;
        continue;
      }

      // Reconcile an optimistic echo (same sender + content) with the row the
      // backend just persisted, instead of appending a duplicate.
      final pendingIndex = result.indexWhere(
        (m) =>
            m.pending &&
            m.senderId == message.senderId &&
            m.content == message.content,
      );
      if (pendingIndex >= 0) {
        result[pendingIndex] = message;
        continue;
      }

      result.add(message);
    }

    result.sort((a, b) {
      final byTime = a.createdAt.compareTo(b.createdAt);
      if (byTime != 0) return byTime;
      // Tie-break with the id so ordering is stable when the server clock
      // returns the same millisecond for several rows.
      return a.id.compareTo(b.id);
    });
    return result;
  }

  bool _replacesPending(List<ChatMessage> before, List<ChatMessage> after) {
    if (after.length != before.length) return true;
    for (var i = 0; i < after.length; i++) {
      if (after[i].id != before[i].id) return true;
    }
    return false;
  }

  @override
  Future<void> close() async {
    _socket?.unsubscribe(messageEvent);
    _socket?.unsubscribe(messageReceiptEvent);
    _socket?.unsubscribe(typingEvent);
    _socket?.unsubscribe(typingStopEvent);
    await _eventsSub?.cancel();
    await _connectionSub?.cancel();
    return super.close();
  }
}
