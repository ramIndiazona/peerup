// import 'package:flutter/material.dart';
// import 'package:flutter_bloc/flutter_bloc.dart';
// import 'package:intl/intl.dart';

// import '../../../core/widgets/user_avatar.dart';
// import '../../../models/chat.dart';
// import '../../../models/friend.dart';
// import '../bloc/chat_cubit.dart';

// const Color _bg = Color(0xFF0B1020);
// const Color _surface = Color(0xFF151B30);
// const Color _muted = Color(0xFF9AA5C4);
// const Color _accent = Color(0xFF9B8CFF);
// const Color _online = Color(0xFF37D67A);

// class ChatScreen extends StatefulWidget {
//   const ChatScreen({super.key, required this.friendId, this.friend});

//   final String friendId;
//   final Friend? friend;

//   @override
//   State<ChatScreen> createState() => _ChatScreenState();
// }

// class _ChatScreenState extends State<ChatScreen> with WidgetsBindingObserver {
//   final TextEditingController _input = TextEditingController();
//   final ScrollController _scroll = ScrollController();
//   bool _canSend = false;

//   /// Id of the newest message we have already auto-scrolled to.
//   ///
//   /// Lets the listener distinguish "a message arrived / was confirmed"
//   /// (scroll down) from "older history was prepended" (keep the viewport).
//   String? _lastMessageId;

//   /// The ids of messages already seen by this listener, used to detect newly
//   /// arrived messages while the conversation is open.
//   final Set<String> _seenMessageIds = {};

//   /// True while this chat screen is the active, visible conversation.
//   ///
//   /// Read receipts are only sent while the conversation is actually viewed,
//   /// not merely because the user is online or connected to Socket.IO.
//   bool _isActive =
//       WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed;

//   @override
//   void initState() {
//     super.initState();
//     _input.addListener(_onInputChanged);
//     WidgetsBinding.instance.addObserver(this);
//     WidgetsBinding.instance.addPostFrameCallback((_) async {
//       if (!mounted) return;
//       final cubit = context.read<ChatCubit>();
//       if (cubit.state.isInitial) await cubit.open();
//       if (!mounted) return;
//       if (_isActive) cubit.markRead();
//     });
//   }

//   @override
//   void didChangeAppLifecycleState(AppLifecycleState state) {
//     super.didChangeAppLifecycleState(state);
//     final wasActive = _isActive;
//     _isActive = state == AppLifecycleState.resumed;
//     // Mark the conversation as read when it becomes visible again, e.g. after
//     // the app returns from the background. While in the background no read
//     // receipt is sent, per the "read only when viewed" rule.
//     if (_isActive && !wasActive && mounted) {
//       context.read<ChatCubit>().markRead();
//     }
//   }

//   @override
//   void dispose() {
//     WidgetsBinding.instance.removeObserver(this);
//     _input.removeListener(_onInputChanged);
//     _input.dispose();
//     _scroll.dispose();
//     super.dispose();
//   }

//   void _onInputChanged() {
//     final can = _input.text.trim().isNotEmpty;
//     if (can != _canSend) setState(() => _canSend = can);
//   }

//   void _scrollToBottom({bool animate = true}) {
//     if (!_scroll.hasClients) return;
//     final target = _scroll.position.maxScrollExtent;
//     if (animate) {
//       _scroll.animateTo(
//         target,
//         duration: const Duration(milliseconds: 250),
//         curve: Curves.easeOut,
//       );
//     } else {
//       _scroll.jumpTo(target);
//     }
//   }

//   void _send() {
//     final text = _input.text.trim();
//     if (text.isEmpty) return;
//     final cubit = context.read<ChatCubit>();
//     if (cubit.state.sending) return;
//     _input.clear();
//     cubit.send(text);
//   }

//   @override
//   Widget build(BuildContext context) {
//     final title = widget.friend?.name ?? 'Chat';
//     final online = widget.friend?.online ?? false;

//     return Scaffold(
//       backgroundColor: _bg,
//       appBar: AppBar(
//         backgroundColor: _bg,

//         surfaceTintColor: Colors.transparent,

//         scrolledUnderElevation: 0,
//         elevation: 0,
//         foregroundColor: Colors.white,
//         iconTheme: const IconThemeData(color: Colors.white),

//         titleSpacing: 0,
//         title: Row(
//           children: [
//             UserAvatar(url: widget.friend?.avatar, name: title, radius: 18),
//             const SizedBox(width: 10),

//             Column(
//               crossAxisAlignment: CrossAxisAlignment.start,
//               mainAxisAlignment: MainAxisAlignment.center,
//               children: [
//                 Text(
//                   title,
//                   style: const TextStyle(
//                     color: Colors.white,
//                     fontWeight: FontWeight.w600,
//                     fontSize: 16,
//                   ),
//                 ),
//                 Text(
//                   online ? 'Online' : 'Offline',
//                   style: TextStyle(
//                     color: online ? _online : _muted,
//                     fontSize: 12,
//                   ),
//                 ),
//               ],
//             ),
//           ],
//         ),
//       ),
//       body: Column(
//         children: [
//           BlocBuilder<ChatCubit, ChatState>(
//             buildWhen: (a, b) => a.connected != b.connected,
//             builder:
//                 (context, state) =>
//                     state.connected
//                         ? const SizedBox.shrink()
//                         : const _ConnectionBanner(),
//           ),
//           Expanded(
//             child: BlocConsumer<ChatCubit, ChatState>(
//               listenWhen:
//                   (a, b) => a.messages != b.messages || a.status != b.status,
//               listener: (context, state) {
//                 final newestId =
//                     state.messages.isEmpty ? null : state.messages.last.id;
//                 final newestChanged = newestId != _lastMessageId;
//                 _lastMessageId = newestId;
//                 if (!newestChanged || newestId == null) return;
//                 WidgetsBinding.instance.addPostFrameCallback(
//                   (_) => _scrollToBottom(),
//                 );

//                 // When a new incoming message arrives while this conversation
//                 // is open and active, mark it (and any other unread incoming
//                 // messages) as read. The cubit collapses redundant requests.
//                 if (!_isActive) return;
//                 final cubit = context.read<ChatCubit>();
//                 final currentUserId = cubit.currentUserId;
//                 if (currentUserId == null) return;
//                 final newlyAdded =
//                     state.messages
//                         .where((m) => !_seenMessageIds.contains(m.id))
//                         .toList();
//                 _seenMessageIds.addAll(state.messages.map((m) => m.id));
//                 final hasNewIncoming = newlyAdded.any(
//                   (m) => m.senderId != currentUserId,
//                 );
//                 if (hasNewIncoming) cubit.markRead();
//               },
//               builder: (context, state) {
//                 if (state.isInitial || state.isLoading) {
//                   return const Center(
//                     child: CircularProgressIndicator(color: _accent),
//                   );
//                 }
//                 if (state.hasError && state.messages.isEmpty) {
//                   return _ErrorView(
//                     error: state.error,
//                     onRetry: () => context.read<ChatCubit>().retry(),
//                   );
//                 }
//                 if (state.isEmpty) {
//                   return const _EmptyView();
//                 }
//                 final showLoader = state.hasMore || state.loadingOlder;
//                 return ListView.builder(
//                   controller: _scroll,
//                   padding: const EdgeInsets.symmetric(
//                     horizontal: 16,
//                     vertical: 12,
//                   ),
//                   itemCount: state.messages.length + (showLoader ? 1 : 0),
//                   itemBuilder: (context, i) {
//                     if (showLoader && i == 0) {
//                       return _OlderLoader(
//                         loading: state.loadingOlder,
//                         onLoad: () => context.read<ChatCubit>().loadOlder(),
//                       );
//                     }
//                     final message = state.messages[i - (showLoader ? 1 : 0)];
//                     final mine =
//                         message.senderId ==
//                         context.read<ChatCubit>().currentUserId;
//                     return _MessageBubble(
//                       message: message,
//                       mine: mine,
//                       onDiscard:
//                           message.failed
//                               ? () => context.read<ChatCubit>().discardFailed(
//                                 message.id,
//                               )
//                               : null,
//                     );
//                   },
//                 );
//               },
//             ),
//           ),
//           _Composer(controller: _input, canSend: _canSend, onSend: _send),
//         ],
//       ),
//     );
//   }
// }

// class _ConnectionBanner extends StatelessWidget {
//   const _ConnectionBanner();

//   @override
//   Widget build(BuildContext context) {
//     return Container(
//       width: double.infinity,
//       color: const Color(0x33FF5A7A),
//       padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 16),
//       child: const Text(
//         'Reconnecting… messages may be delayed',
//         textAlign: TextAlign.center,
//         style: TextStyle(color: Colors.white70, fontSize: 12),
//       ),
//     );
//   }
// }

// class _OlderLoader extends StatelessWidget {
//   const _OlderLoader({required this.loading, required this.onLoad});

//   final bool loading;
//   final VoidCallback onLoad;

//   @override
//   Widget build(BuildContext context) {
//     return Padding(
//       padding: const EdgeInsets.symmetric(vertical: 8),
//       child: Center(
//         child:
//             loading
//                 ? const SizedBox(
//                   width: 18,
//                   height: 18,
//                   child: CircularProgressIndicator(
//                     strokeWidth: 2,
//                     color: _accent,
//                   ),
//                 )
//                 : TextButton(
//                   onPressed: onLoad,
//                   child: const Text(
//                     'Load earlier messages',
//                     style: TextStyle(color: _muted, fontSize: 13),
//                   ),
//                 ),
//       ),
//     );
//   }
// }

// /// WhatsApp-style tick icon for an outgoing message.
// IconData _tickIcon(ChatMessage message) {
//   if (message.failed) return Icons.error_outline_rounded;
//   if (message.pending) return Icons.schedule_rounded;
//   switch (message.receiptStatus) {
//     case MessageReceiptStatus.read:
//     case MessageReceiptStatus.delivered:
//       return Icons.done_all_rounded;
//     case MessageReceiptStatus.sent:
//       return Icons.done_rounded;
//     case MessageReceiptStatus.sending:
//       return Icons.schedule_rounded;
//   }
// }

// /// Tick color for an outgoing message.
// Color _tickColor(ChatMessage message, Color textColor) {
//   if (message.failed) return const Color(0xFFFF5A7A);
//   if (message.pending) return textColor.withValues(alpha: 0.75);
//   switch (message.receiptStatus) {
//     case MessageReceiptStatus.read:
//       return _accent; // blue = read
//     case MessageReceiptStatus.delivered:
//     case MessageReceiptStatus.sent:
//     case MessageReceiptStatus.sending:
//       return textColor.withValues(alpha: 0.75); // grey
//   }
// }

// class _MessageBubble extends StatelessWidget {
//   const _MessageBubble({
//     required this.message,
//     required this.mine,
//     this.onDiscard,
//   });

//   final ChatMessage message;
//   final bool mine;
//   final VoidCallback? onDiscard;

//   @override
//   Widget build(BuildContext context) {
//     final time = DateFormat.Hm().format(message.createdAt.toLocal());
//     final bubbleColor = mine ? _accent : _surface;
//     final textColor = mine ? Colors.white : const Color(0xFFE7EAF5);
//     debugPrint(
//       '[CHAT TICK] id=${message.id} '
//       'mine=$mine '
//       'pending=${message.pending} '
//       'failed=${message.failed} '
//       'deliveredAt=${message.deliveredAt} '
//       'readAt=${message.readAt} '
//       'status=${message.receiptStatus}',
//     );

//     return Align(
//       alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
//       child: GestureDetector(
//         onLongPress: onDiscard,
//         child: Container(
//           constraints: BoxConstraints(
//             maxWidth: MediaQuery.of(context).size.width * 0.72,
//           ),
//           margin: const EdgeInsets.symmetric(vertical: 4),
//           padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
//           decoration: BoxDecoration(
//             color: bubbleColor,
//             borderRadius: BorderRadius.only(
//               topLeft: const Radius.circular(16),
//               topRight: const Radius.circular(16),
//               bottomLeft: Radius.circular(mine ? 16 : 4),
//               bottomRight: Radius.circular(mine ? 4 : 16),
//             ),
//           ),
//           child: Column(
//             crossAxisAlignment:
//                 mine ? CrossAxisAlignment.end : CrossAxisAlignment.start,
//             children: [
//               Text(
//                 message.content,
//                 style: TextStyle(color: textColor, height: 1.3),
//               ),
//               const SizedBox(height: 4),
//               Row(
//                 mainAxisSize: MainAxisSize.min,
//                 children: [
//                   Text(
//                     time,
//                     style: TextStyle(
//                       color: textColor.withValues(alpha: 0.65),
//                       fontSize: 10,
//                     ),
//                   ),
//                   if (mine) ...[
//                     const SizedBox(width: 4),
//                     Icon(
//                       _tickIcon(message),
//                       size: 13,
//                       color: _tickColor(message, textColor),
//                     ),
//                   ],
//                 ],
//               ),

//             ],
//           ),
//         ),
//       ),
//     );
//   }
// }

// class _Composer extends StatelessWidget {
//   const _Composer({
//     required this.controller,
//     required this.canSend,
//     required this.onSend,
//   });

//   final TextEditingController controller;
//   final bool canSend;
//   final VoidCallback onSend;

//   @override
//   Widget build(BuildContext context) {
//     return SafeArea(
//       top: false,
//       child: Container(
//         padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
//         decoration: const BoxDecoration(
//           color: _bg,
//           border: Border(top: BorderSide(color: Color(0x22FFFFFF))),
//         ),
//         child: Row(
//           crossAxisAlignment: CrossAxisAlignment.end,
//           children: [
//             Expanded(
//               child: TextField(
//                 controller: controller,
//                 minLines: 1,
//                 maxLines: 5,
//                 textInputAction: TextInputAction.newline,
//                 style: const TextStyle(color: Colors.white),
//                 decoration: InputDecoration(
//                   hintText: 'Message…',
//                   hintStyle: const TextStyle(color: _muted),
//                   filled: true,
//                   fillColor: _surface,
//                   contentPadding: const EdgeInsets.symmetric(
//                     horizontal: 16,
//                     vertical: 12,
//                   ),
//                   border: OutlineInputBorder(
//                     borderRadius: BorderRadius.circular(22),
//                     borderSide: BorderSide.none,
//                   ),
//                 ),
//               ),
//             ),
//             const SizedBox(width: 8),
//             ValueListenableBuilder<TextEditingValue>(
//               valueListenable: controller,
//               builder: (context, value, _) {
//                 final enabled = canSend && value.text.trim().isNotEmpty;
//                 return IconButton(
//                   onPressed: enabled ? onSend : null,
//                   style: IconButton.styleFrom(
//                     backgroundColor: enabled ? _accent : _surface,
//                   ),
//                   icon: Icon(
//                     Icons.send_rounded,
//                     color: enabled ? Colors.white : _muted,
//                   ),
//                 );
//               },
//             ),
//           ],
//         ),
//       ),
//     );
//   }
// }

// class _EmptyView extends StatelessWidget {
//   const _EmptyView();

//   @override
//   Widget build(BuildContext context) {
//     return const Center(
//       child: Column(
//         mainAxisSize: MainAxisSize.min,
//         children: [
//           Icon(Icons.forum_outlined, size: 52, color: _muted),
//           SizedBox(height: 12),
//           Text('Say hello 👋', style: TextStyle(color: _muted)),
//         ],
//       ),
//     );
//   }
// }

// class _ErrorView extends StatelessWidget {
//   const _ErrorView({required this.error, required this.onRetry});

//   final Object? error;
//   final VoidCallback onRetry;

//   @override
//   Widget build(BuildContext context) {
//     return Center(
//       child: Padding(
//         padding: const EdgeInsets.all(24),
//         child: Column(
//           mainAxisSize: MainAxisSize.min,
//           children: [
//             const Icon(Icons.cloud_off_rounded, size: 44, color: _muted),
//             const SizedBox(height: 12),
//             Text(
//               '$error',
//               textAlign: TextAlign.center,
//               style: const TextStyle(color: _muted),
//             ),
//             const SizedBox(height: 16),
//             FilledButton(
//               style: FilledButton.styleFrom(backgroundColor: _accent),
//               onPressed: onRetry,
//               child: const Text('Retry'),
//             ),
//           ],
//         ),
//       ),
//     );
//   }
// }

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:intl/intl.dart';

import '../../../core/realtime/realtime_socket_service.dart';
import '../../../core/widgets/user_avatar.dart';
import '../../../models/chat.dart';
import '../../../models/friend.dart';
import '../bloc/chat_cubit.dart';

const Color _bg = Color(0xFF0B1020);
const Color _surface = Color(0xFF151B30);
const Color _muted = Color(0xFF9AA5C4);
const Color _accent = Color(0xFF9B8CFF);
const Color _online = Color(0xFF37D67A);

// Receipt colors
const Color _sentTickColor = Color(0xFFD0D5E2);
const Color _deliveredTickColor = Color(0xFFD0D5E2);
const Color _readTickColor = Color(0xFF34B7F1);

class ChatScreen extends StatefulWidget {
  const ChatScreen({super.key, required this.friendId, this.friend});

  final String friendId;
  final Friend? friend;

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> with WidgetsBindingObserver {
  final TextEditingController _input = TextEditingController();
  final ScrollController _scroll = ScrollController();

  bool _canSend = false;

  String? _lastMessageId;

  final Set<String> _seenMessageIds = {};

  bool _isActive =
      WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed;

  /// True while the local user has typed something and a CHAT_TYPING event
  /// is outstanding (or within the stop-typing debounce window).
  bool _locallyTyping = false;

  Timer? _typingTimer;

  @override
  void initState() {
    super.initState();

    _input.addListener(_onInputChanged);
    WidgetsBinding.instance.addObserver(this);

    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;

      final cubit = context.read<ChatCubit>();

      if (cubit.state.isInitial) {
        await cubit.open();
      }

      if (!mounted) return;

      if (_isActive) {
        cubit.markRead();
      }
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    super.didChangeAppLifecycleState(state);

    final wasActive = _isActive;

    _isActive = state == AppLifecycleState.resumed;

    // The app went to the background / was paused: stop advertising typing.
    if (!_isActive && mounted) {
      _stopTyping();
    }

    if (_isActive && !wasActive && mounted) {
      context.read<ChatCubit>().markRead();
    }
  }

  @override
  void dispose() {
    // Advertise that typing has stopped before the chat closes.
    _stopTyping();

    WidgetsBinding.instance.removeObserver(this);

    _input.removeListener(_onInputChanged);
    _input.dispose();
    _scroll.dispose();

    super.dispose();
  }

  void _onInputChanged() {
    final can = _input.text.trim().isNotEmpty;

    if (can != _canSend) {
      setState(() => _canSend = can);
    }

    _handleTypingChanged();
  }

  /// React to local composer changes: advertise typing when text appears and
  /// restart the 2-second stop-typing debounce on every keystroke.
  void _handleTypingChanged() {
    final hasText = _input.text.trim().isNotEmpty;

    if (hasText) {
      if (!_locallyTyping) {
        _locallyTyping = true;
        _sendTyping();
      }
      _typingTimer?.cancel();
      _typingTimer = Timer(const Duration(seconds: 2), _stopTyping);
    } else {
      _stopTyping();
    }
  }

  /// Emit a single CHAT_TYPING event for the active conversation. Called only
  /// once when typing starts, not on every character.
  void _sendTyping() {
    if (!mounted) return;
    final cubit = context.read<ChatCubit>();
    final conversationId = cubit.state.conversationId;
    if (conversationId == null) return;
    context.read<RealtimeSocketService>().sendTyping(conversationId);
  }

  /// Emit CHAT_STOP_TYPING for the active conversation and clear the debounce.
  void _stopTyping() {
    _typingTimer?.cancel();
    _typingTimer = null;
    if (!_locallyTyping) return;
    _locallyTyping = false;
    if (!mounted) return;
    final cubit = context.read<ChatCubit>();
    final conversationId = cubit.state.conversationId;
    if (conversationId == null) return;
    context.read<RealtimeSocketService>().sendStopTyping(conversationId);
  }

  void _scrollToBottom({bool animate = true}) {
    if (!_scroll.hasClients) return;

    final target = _scroll.position.maxScrollExtent;

    if (animate) {
      _scroll.animateTo(
        target,
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOut,
      );
    } else {
      _scroll.jumpTo(target);
    }
  }

  void _send() {
    final text = _input.text.trim();

    if (text.isEmpty) return;

    final cubit = context.read<ChatCubit>();

    if (cubit.state.sending) return;

    // Typing ends as soon as a message is sent.
    _stopTyping();

    _input.clear();
    cubit.send(text);
  }

  @override
  Widget build(BuildContext context) {
    final title = widget.friend?.name ?? 'Chat';
    final online = widget.friend?.online ?? false;

    return Scaffold(
      backgroundColor: _bg,
      appBar: AppBar(
        backgroundColor: _bg,
        surfaceTintColor: Colors.transparent,
        scrolledUnderElevation: 0,
        elevation: 0,
        foregroundColor: Colors.white,
        iconTheme: const IconThemeData(color: Colors.white),
        titleSpacing: 0,
        title: BlocSelector<ChatCubit, ChatState, String?>(
          selector: (state) => state.typingUserId,
          builder: (context, typingUserId) {
            final isTyping = typingUserId == widget.friendId;

            // While the friend is typing, temporarily replace the
            // Online/Offline status with "Typing…".
            final status =
                isTyping ? 'Typing…' : (online ? 'Online' : 'Offline');
            final statusColor =
                isTyping ? _online : (online ? _online : _muted);

            return Row(
              children: [
                UserAvatar(url: widget.friend?.avatar, name: title, radius: 18),
                const SizedBox(width: 10),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w600,
                        fontSize: 16,
                      ),
                    ),
                    Text(
                      status,
                      style: TextStyle(color: statusColor, fontSize: 12),
                    ),
                  ],
                ),
              ],
            );
          },
        ),
      ),
      body: Column(
        children: [
          BlocBuilder<ChatCubit, ChatState>(
            buildWhen: (a, b) => a.connected != b.connected,
            builder: (context, state) {
              return state.connected
                  ? const SizedBox.shrink()
                  : const _ConnectionBanner();
            },
          ),
          Expanded(
            child: BlocConsumer<ChatCubit, ChatState>(
              listenWhen:
                  (a, b) => a.messages != b.messages || a.status != b.status,
              listener: (context, state) {
                final newestId =
                    state.messages.isEmpty ? null : state.messages.last.id;

                final newestChanged = newestId != _lastMessageId;

                _lastMessageId = newestId;

                if (!newestChanged || newestId == null) {
                  return;
                }

                WidgetsBinding.instance.addPostFrameCallback(
                  (_) => _scrollToBottom(),
                );

                if (!_isActive) return;

                final cubit = context.read<ChatCubit>();
                final currentUserId = cubit.currentUserId;

                if (currentUserId == null) return;

                final newlyAdded =
                    state.messages
                        .where((m) => !_seenMessageIds.contains(m.id))
                        .toList();

                _seenMessageIds.addAll(state.messages.map((m) => m.id));

                final hasNewIncoming = newlyAdded.any(
                  (m) => m.senderId != currentUserId,
                );

                if (hasNewIncoming) {
                  cubit.markRead();
                }
              },
              builder: (context, state) {
                if (state.isInitial || state.isLoading) {
                  return const Center(
                    child: CircularProgressIndicator(color: _accent),
                  );
                }

                if (state.hasError && state.messages.isEmpty) {
                  return _ErrorView(
                    error: state.error,
                    onRetry: () => context.read<ChatCubit>().retry(),
                  );
                }

                if (state.isEmpty) {
                  return const _EmptyView();
                }

                final showLoader = state.hasMore || state.loadingOlder;

                return ListView.builder(
                  controller: _scroll,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 12,
                  ),
                  itemCount: state.messages.length + (showLoader ? 1 : 0),
                  itemBuilder: (context, i) {
                    if (showLoader && i == 0) {
                      return _OlderLoader(
                        loading: state.loadingOlder,
                        onLoad: () => context.read<ChatCubit>().loadOlder(),
                      );
                    }

                    final message = state.messages[i - (showLoader ? 1 : 0)];

                    final mine =
                        message.senderId ==
                        context.read<ChatCubit>().currentUserId;

                    return _MessageBubble(
                      message: message,
                      mine: mine,
                      onDiscard:
                          message.failed
                              ? () => context.read<ChatCubit>().discardFailed(
                                message.id,
                              )
                              : null,
                    );
                  },
                );
              },
            ),
          ),
          _Composer(controller: _input, canSend: _canSend, onSend: _send),
        ],
      ),
    );
  }
}

class _ConnectionBanner extends StatelessWidget {
  const _ConnectionBanner();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      color: const Color(0x33FF5A7A),
      padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 16),
      child: const Text(
        'Reconnecting… messages may be delayed',
        textAlign: TextAlign.center,
        style: TextStyle(color: Colors.white70, fontSize: 12),
      ),
    );
  }
}

class _OlderLoader extends StatelessWidget {
  const _OlderLoader({required this.loading, required this.onLoad});

  final bool loading;
  final VoidCallback onLoad;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Center(
        child:
            loading
                ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: _accent,
                  ),
                )
                : TextButton(
                  onPressed: onLoad,
                  child: const Text(
                    'Load earlier messages',
                    style: TextStyle(color: _muted, fontSize: 13),
                  ),
                ),
      ),
    );
  }
}

/// Returns the correct icon for an outgoing message.
IconData _tickIcon(ChatMessage message) {
  if (message.failed) {
    return Icons.error_outline_rounded;
  }

  if (message.pending) {
    return Icons.schedule_rounded;
  }

  switch (message.receiptStatus) {
    case MessageReceiptStatus.read:
    case MessageReceiptStatus.delivered:
      return Icons.done_all_rounded;

    case MessageReceiptStatus.sent:
      return Icons.done_rounded;

    case MessageReceiptStatus.sending:
      return Icons.schedule_rounded;
  }
}

/// Returns a clearly visible color for the receipt status.
Color _tickColor(ChatMessage message, Color textColor) {
  if (message.failed) {
    return const Color(0xFFFF5A7A);
  }

  if (message.pending) {
    return Colors.white70;
  }

  switch (message.receiptStatus) {
    case MessageReceiptStatus.read:
      return _readTickColor;

    case MessageReceiptStatus.delivered:
      return _deliveredTickColor;

    case MessageReceiptStatus.sent:
      return _sentTickColor;

    case MessageReceiptStatus.sending:
      return Colors.white70;
  }
}

class _MessageBubble extends StatelessWidget {
  const _MessageBubble({
    required this.message,
    required this.mine,
    this.onDiscard,
  });

  final ChatMessage message;
  final bool mine;
  final VoidCallback? onDiscard;

  @override
  Widget build(BuildContext context) {
    final time = DateFormat.Hm().format(message.createdAt.toLocal());

    final bubbleColor = mine ? _accent : _surface;

    final textColor = mine ? Colors.white : const Color(0xFFE7EAF5);

    debugPrint(
      '[CHAT TICK] '
      'id=${message.id} '
      'mine=$mine '
      'pending=${message.pending} '
      'failed=${message.failed} '
      'deliveredAt=${message.deliveredAt} '
      'readAt=${message.readAt} '
      'status=${message.receiptStatus}',
    );

    return Align(
      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
      child: GestureDetector(
        onLongPress: onDiscard,
        child: Container(
          constraints: BoxConstraints(
            maxWidth: MediaQuery.of(context).size.width * 0.72,
          ),
          margin: const EdgeInsets.symmetric(vertical: 4),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: bubbleColor,
            borderRadius: BorderRadius.only(
              topLeft: const Radius.circular(16),
              topRight: const Radius.circular(16),
              bottomLeft: Radius.circular(mine ? 16 : 4),
              bottomRight: Radius.circular(mine ? 4 : 16),
            ),
          ),
          child: Column(
            crossAxisAlignment:
                mine ? CrossAxisAlignment.end : CrossAxisAlignment.start,
            children: [
              Text(
                message.content,
                style: TextStyle(color: textColor, height: 1.3),
              ),
              const SizedBox(height: 4),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    time,
                    style: TextStyle(
                      color: textColor.withValues(alpha: 0.65),
                      fontSize: 10,
                    ),
                  ),
                  if (mine) ...[
                    const SizedBox(width: 5),
                    Icon(
                      _tickIcon(message),
                      size: 16,
                      color: _tickColor(message, textColor),
                    ),
                  ],
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Composer extends StatelessWidget {
  const _Composer({
    required this.controller,
    required this.canSend,
    required this.onSend,
  });

  final TextEditingController controller;
  final bool canSend;
  final VoidCallback onSend;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      child: Container(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
        decoration: const BoxDecoration(
          color: _bg,
          border: Border(top: BorderSide(color: Color(0x22FFFFFF))),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Expanded(
              child: TextField(
                controller: controller,
                minLines: 1,
                maxLines: 5,
                textInputAction: TextInputAction.newline,
                style: const TextStyle(color: Colors.white),
                decoration: InputDecoration(
                  hintText: 'Message…',
                  hintStyle: const TextStyle(color: _muted),
                  filled: true,
                  fillColor: _surface,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 12,
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(22),
                    borderSide: BorderSide.none,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            ValueListenableBuilder<TextEditingValue>(
              valueListenable: controller,
              builder: (context, value, _) {
                final enabled = canSend && value.text.trim().isNotEmpty;

                return IconButton(
                  onPressed: enabled ? onSend : null,
                  style: IconButton.styleFrom(
                    backgroundColor: enabled ? _accent : _surface,
                  ),
                  icon: Icon(
                    Icons.send_rounded,
                    color: enabled ? Colors.white : _muted,
                  ),
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _EmptyView extends StatelessWidget {
  const _EmptyView();

  @override
  Widget build(BuildContext context) {
    return const Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.forum_outlined, size: 52, color: _muted),
          SizedBox(height: 12),
          Text('Say hello 👋', style: TextStyle(color: _muted)),
        ],
      ),
    );
  }
}

class _ErrorView extends StatelessWidget {
  const _ErrorView({required this.error, required this.onRetry});

  final Object? error;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.cloud_off_rounded, size: 44, color: _muted),
            const SizedBox(height: 12),
            Text(
              '$error',
              textAlign: TextAlign.center,
              style: const TextStyle(color: _muted),
            ),
            const SizedBox(height: 16),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: _accent),
              onPressed: onRetry,
              child: const Text('Retry'),
            ),
          ],
        ),
      ),
    );
  }
}
