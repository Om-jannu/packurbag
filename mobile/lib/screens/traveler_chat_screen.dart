import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../components/global_snackbar.dart';
import '../components/sheet_messenger.dart';
import '../data/app_exception.dart';
import '../data/repositories/safety_repository.dart';
import '../models/nearby_traveler.dart';
import '../models/shared_itinerary.dart';
import '../models/split_request_card.dart';
import '../models/traveler_message.dart';
import '../providers/auth_provider.dart';
import '../providers/discovery_providers.dart';
import '../providers/repository_providers.dart';
import '../providers/split_request_providers.dart';
import '../theme/app_theme.dart';
import '../utils/chat_poll_controller.dart';
import '../widgets/app_text_field.dart';
import '../widgets/chat_bubble_tile.dart';
import '../widgets/conversation_shimmer.dart';
import '../widgets/itinerary_card_bubble.dart';
import '../widgets/load_error_state.dart';
import '../widgets/saved_itinerary_sheet.dart';
import '../widgets/split_request_card_bubble.dart';
import '../widgets/sub_screen_header.dart';

/// 1:1 chat with a nearby traveler. Polls the conversation while open rather
/// than using a websocket, consistent with the rest of the app's plain-REST
/// data layer. To save data and battery, each poll only downloads new
/// messages, the wait grows from 4 to 60 seconds while the chat is quiet
/// (ChatPollController), and polling stops while the app is in the
/// background. A natural candidate for a future real-time upgrade if
/// polling ever feels laggy.
class TravelerChatScreen extends ConsumerStatefulWidget {
  const TravelerChatScreen({super.key, required this.traveler});

  final NearbyTraveler traveler;

  @override
  ConsumerState<TravelerChatScreen> createState() => _TravelerChatScreenState();
}

class _TravelerChatScreenState extends ConsumerState<TravelerChatScreen>
    with WidgetsBindingObserver {
  final _controller = TextEditingController();
  late final ChatPollController _poller;
  bool _isSending = false;

  String? get _userId => ref.read(authProvider).value?.id;

  ConversationNotifier? get _conversation {
    final id = _userId;
    if (id == null) return null;
    return ref.read(
      conversationProvider((userId: id, otherUserId: widget.traveler.userId)).notifier,
    );
  }

  ConversationRequestsNotifier? get _requests {
    final id = _userId;
    if (id == null) return null;
    return ref.read(
      conversationRequestsProvider((userId: id, otherUserId: widget.traveler.userId)).notifier,
    );
  }

  /// The ids of the payment request cards in [messages].
  static Set<String> _cardIds(List<TravelerMessage> messages) => {
        for (final m in messages)
          if (m.type == 'split_request')
            if (SplitRequestCard.tryParse(m.payload) case final card?) card.requestId,
      };

  /// Loads the live state of the request cards on screen. Does nothing (and
  /// makes no request) unless a card hasn't loaded yet or is still open.
  Future<bool?> _refreshRequests() async {
    final userId = _userId;
    if (userId == null) return null;
    final messages = ref
        .read(conversationProvider((userId: userId, otherUserId: widget.traveler.userId)))
        .value;
    if (messages == null) return null;
    return _requests?.refreshIfNeeded(_cardIds(messages));
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _poller = ChatPollController(poll: () async {
      final conversation = _conversation;
      // Not `?? false`: null means skipped, which mustn't count as quiet.
      final gotNew = conversation == null ? false : await conversation.poll();
      // The same poll also refreshes open request cards (one more call, only
      // when such a card is on screen). A changed card counts as activity.
      final requestsChanged = await _refreshRequests();
      return requestsChanged == true ? true : gotNew;
    })
      ..start();
  }

  // Polling in the background would use data and battery for messages
  // nobody is looking at; coming back checks for new ones straight away.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    switch (state) {
      case AppLifecycleState.paused:
      case AppLifecycleState.hidden:
      case AppLifecycleState.detached:
        _poller.pause();
      case AppLifecycleState.resumed:
        _poller.resume();
      case AppLifecycleState.inactive:
        break;
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _poller.dispose();
    _controller.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final userId = _userId;
    final text = _controller.text.trim();
    if (userId == null || text.isEmpty) return;
    setState(() => _isSending = true);
    try {
      final sent = await ref.read(messageRepositoryProvider).sendMessage(
            senderId: userId,
            receiverId: widget.traveler.userId,
            text: text,
          );
      if (!mounted) return;
      _controller.clear();
      final conversation = _conversation;
      if (sent != null) {
        conversation?.addSent(sent);
      } else {
        await conversation?.poll();
      }
      // A reply is likely soon, so go back to polling every few seconds.
      _poller.reset();
    } on AppException catch (error) {
      if (mounted) GlobalSnackbar.show(context, error.message);
    } finally {
      if (mounted) setState(() => _isSending = false);
    }
  }

  Future<void> _block() async {
    final name = widget.traveler.username;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Block $name?'),
        content: const Text(
          "They won't be able to message you, and you won't see each other in "
          'Nearby Travelers. You can unblock them in Profile.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            style: TextButton.styleFrom(foregroundColor: AppTheme.coral),
            child: const Text('Block'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      await ref.read(safetyRepositoryProvider).block(widget.traveler.userId);
      if (!mounted) return;
      final userId = _userId;
      if (userId != null) ref.invalidate(nearbyTravelersProvider(userId));
      ref.invalidate(blockedTravelersProvider);
      GlobalSnackbar.show(context, '$name blocked', success: true);
      context.pop();
    } on AppException catch (error) {
      if (mounted) GlobalSnackbar.show(context, error.message);
    }
  }

  void _report() {
    showFormSheet<void>(
      context,
      builder: (context) => _ReportSheet(traveler: widget.traveler),
    );
  }

  @override
  Widget build(BuildContext context) {
    final userId = ref.watch(authProvider).value?.id;
    final conversationIds =
        userId == null ? null : (userId: userId, otherUserId: widget.traveler.userId);
    final conversationAsync =
        conversationIds == null ? null : ref.watch(conversationProvider(conversationIds));
    if (conversationIds != null) {
      // Keeps the request state alive for as long as the chat is open.
      ref.listen(conversationRequestsProvider(conversationIds), (_, _) {});
      // Cards that arrive with the first load or a later poll load their
      // state right away instead of waiting for the next poll.
      ref.listen(conversationProvider(conversationIds), (previous, next) {
        final messages = next.value;
        if (messages != null) _requests?.refreshIfNeeded(_cardIds(messages));
      });
    }

    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            Container(
              padding: const EdgeInsets.fromLTRB(4, 8, 16, 8),
              decoration: BoxDecoration(
                border: Border(bottom: BorderSide(color: AppTheme.borderMuted(context))),
              ),
              child: Row(
                children: [
                  IconButton(
                    onPressed: () => context.pop(),
                    icon: Icon(LucideIcons.arrowLeft, color: AppTheme.textPrimary(context)),
                  ),
                  Expanded(
                    child: Text(
                      widget.traveler.username,
                      style: AppTextStyles.appBarTitle(color: AppTheme.textPrimary(context)),
                    ),
                  ),
                  PopupMenuButton<_ChatAction>(
                    tooltip: 'More',
                    icon: Icon(LucideIcons.ellipsisVertical, color: AppTheme.textPrimary(context)),
                    onSelected: (action) => switch (action) {
                      _ChatAction.report => _report(),
                      _ChatAction.block => _block(),
                    },
                    itemBuilder: (context) => const [
                      PopupMenuItem(
                        value: _ChatAction.report,
                        child: ListTile(
                          leading: Icon(LucideIcons.flag),
                          title: Text('Report'),
                          contentPadding: EdgeInsets.zero,
                        ),
                      ),
                      PopupMenuItem(
                        value: _ChatAction.block,
                        child: ListTile(
                          leading: Icon(LucideIcons.ban),
                          title: Text('Block'),
                          contentPadding: EdgeInsets.zero,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            Expanded(
              child: conversationAsync == null
                  ? const SizedBox.shrink()
                  : conversationAsync.when(
                      loading: () => const ConversationShimmer(),
                      // Only when the first load failed: a failed poll keeps
                      // the messages already on screen.
                      error: (error, _) => LoadErrorState(
                        error: error,
                        title: "Couldn't load messages",
                        onRetry: () => ref.invalidate(conversationProvider(conversationIds!)),
                      ),
                      data: (messages) {
                        if (messages.isEmpty) {
                          return Center(
                            child: Text(
                              'Say hi to ${widget.traveler.username}!',
                              style: AppTextStyles.caption(
                                color: AppTheme.textMuted(context, opacity: 0.4),
                              ),
                            ),
                          );
                        }
                        // Reversed, so the chat opens on the newest message
                        // and stays there as new ones arrive.
                        return ListView.builder(
                          reverse: true,
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          itemCount: messages.length,
                          itemBuilder: (context, index) {
                            final message = messages[messages.length - 1 - index];
                            final isMe = message.senderId == userId;
                            // A card whose payload doesn't check out (or a type
                            // this version doesn't know) shows its text, which
                            // is the plain-text version of the same itinerary.
                            final itinerary = message.type == 'itinerary'
                                ? SharedItinerary.tryParse(message.payload)
                                : null;
                            if (itinerary != null) {
                              return ItineraryCardBubble(
                                itinerary: itinerary,
                                isMe: isMe,
                                onView: () => showSharedItinerarySheet(context, itinerary),
                              );
                            }
                            // A payment request card shows its live state; a
                            // card that doesn't check out, or an app without
                            // cards, shows the text.
                            final requestCard = message.type == 'split_request'
                                ? SplitRequestCard.tryParse(message.payload)
                                : null;
                            if (requestCard != null) {
                              final live = ref.watch(conversationRequestsProvider(
                                  (userId: userId!, otherUserId: widget.traveler.userId)));
                              return SplitRequestCardBubble(
                                card: requestCard,
                                request: live.byId[requestCard.requestId],
                                removed: live.removed.contains(requestCard.requestId),
                                isMe: isMe,
                                userId: userId,
                                onChanged: (_) => _poller.reset(),
                              );
                            }
                            return ChatBubbleTile(text: message.text, isMe: isMe);
                          },
                        );
                      },
                    ),
            ),
            Container(
              decoration: BoxDecoration(
                border: Border(top: BorderSide(color: AppTheme.borderMuted(context))),
              ),
              child: SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _controller,
                          // Matches the server's limit (messages.routes.ts).
                          maxLength: 1000,
                          style: AppTextStyles.body(color: AppTheme.textPrimary(context)),
                          decoration: InputDecoration(
                            counterText: '',
                            hintText: 'Message',
                            hintStyle: AppTextStyles.body(
                              color: AppTheme.textMuted(context, opacity: 0.35),
                            ),
                            filled: true,
                            fillColor: AppTheme.surfaceInput(context),
                            contentPadding:
                                const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(999),
                              borderSide: BorderSide.none,
                            ),
                            enabledBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(999),
                              borderSide: BorderSide.none,
                            ),
                            focusedBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(999),
                              borderSide: BorderSide.none,
                            ),
                          ),
                          onSubmitted: (_) => _send(),
                        ),
                      ),
                      const SizedBox(width: 8),
                      SizedBox(
                        width: 40,
                        height: 40,
                        child: IconButton(
                          style: IconButton.styleFrom(
                            backgroundColor: AppTheme.accentStrong(context),
                            shape: const CircleBorder(),
                            padding: EdgeInsets.zero,
                            disabledBackgroundColor:
                                AppTheme.accentStrong(context).withValues(alpha: 0.5),
                          ),
                          onPressed: _isSending ? null : _send,
                          icon: Icon(LucideIcons.send, color: AppTheme.onAccentStrong(context), size: 18),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

enum _ChatAction { report, block }

/// Asks why the traveler is being reported and sends the report. The server
/// keeps a copy of the recent messages for a person to review.
class _ReportSheet extends ConsumerStatefulWidget {
  const _ReportSheet({required this.traveler});

  final NearbyTraveler traveler;

  @override
  ConsumerState<_ReportSheet> createState() => _ReportSheetState();
}

class _ReportSheetState extends ConsumerState<_ReportSheet> {
  final _formKey = GlobalKey<FormState>();
  final _noteController = TextEditingController();
  ReportReason? _reason;
  bool _isSending = false;

  @override
  void dispose() {
    _noteController.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final reason = _reason;
    if (reason == null || !_formKey.currentState!.validate()) return;
    setState(() => _isSending = true);
    try {
      await ref.read(safetyRepositoryProvider).report(
            userId: widget.traveler.userId,
            reason: reason,
            note: _noteController.text.trim(),
          );
      if (!mounted) return;
      GlobalSnackbar.show(context, 'Report sent. Thanks for letting us know.', success: true);
      Navigator.pop(context);
    } on AppException catch (error) {
      if (mounted) {
        setState(() => _isSending = false);
        SheetMessenger.show(context, error.message);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(
        left: 20,
        right: 20,
        top: 20,
        bottom: MediaQuery.of(context).viewInsets.bottom + 20,
      ),
      child: Form(
        key: _formKey,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Report ${widget.traveler.username}',
                style: AppTextStyles.appBarTitle(color: AppTheme.textPrimary(context)),
              ),
              const SizedBox(height: 6),
              Text(
                'The report includes a copy of your last 20 messages with them, '
                'so a person can review what happened.',
                style: AppTextStyles.caption(color: AppTheme.textMuted(context, opacity: 0.7)),
              ),
              const SizedBox(height: 12),
              RadioGroup<ReportReason>(
                groupValue: _reason,
                onChanged: (value) => setState(() => _reason = value),
                child: Column(
                  children: [
                    for (final reason in ReportReason.values)
                      RadioListTile<ReportReason>(
                        value: reason,
                        title: Text(reason.label),
                        contentPadding: EdgeInsets.zero,
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              AppTextField(
                controller: _noteController,
                label: 'Anything else we should know? (optional)',
                // Matches the server's limit (lib/validation.ts parseReport).
                maxLength: 500,
                maxLines: 4,
                validator: (v) => Validators.maxLength(v, 500, field: 'Note'),
              ),
              const SizedBox(height: 12),
              PrimaryButton(
                label: 'Send report',
                busy: _isSending,
                onPressed: _reason == null ? null : _send,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
