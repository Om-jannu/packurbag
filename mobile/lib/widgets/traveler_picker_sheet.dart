import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../components/global_snackbar.dart';
import '../components/sheet_messenger.dart';
import '../data/app_exception.dart';
import '../models/nearby_traveler.dart';
import '../providers/auth_provider.dart';
import '../providers/discovery_providers.dart';
import '../providers/repository_providers.dart';
import '../theme/app_theme.dart';
import 'empty_state.dart';
import 'list_row_shimmer.dart';
import 'load_error_state.dart';

/// One chat message to send: plain text, or a structured card with its text
/// fallback.
class OutgoingMessage {
  const OutgoingMessage(this.text, {this.type, this.payload});

  final String text;
  final String? type;
  final Map<String, dynamic>? payload;
}

/// Lets the user pick a nearby traveler and sends [messages] to them, in
/// order. Pops with true once everything was sent.
///
/// Blocks, opt-outs and the message rate limit are enforced by the server. Its
/// answer is shown as it is, and the sending stops at the first failure
/// without retrying.
class TravelerPickerSheet extends ConsumerStatefulWidget {
  const TravelerPickerSheet({
    super.key,
    required this.messages,
    this.omittedItems = 0,
  }) : pickOnly = false;

  /// Only lets the user choose a traveler and pops with it. Nothing is sent
  /// and nothing is asked; the caller decides what to do with the choice.
  const TravelerPickerSheet.pick({super.key})
      : messages = const [],
        omittedItems = 0,
        pickOnly = true;

  final bool pickOnly;

  final List<OutgoingMessage> messages;

  /// Activities that did not fit in [messages]; the last message says so.
  final int omittedItems;

  @override
  ConsumerState<TravelerPickerSheet> createState() => _TravelerPickerSheetState();
}

class _TravelerPickerSheetState extends ConsumerState<TravelerPickerSheet> {
  bool _sending = false;

  bool get _isCard => widget.messages.length == 1 && widget.messages.first.type != null;

  Future<void> _choose(NearbyTraveler traveler) async {
    if (widget.pickOnly) {
      Navigator.pop(context, traveler);
      return;
    }
    final userId = ref.read(authProvider).value?.id;
    if (userId == null || _sending) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(_isCard
            ? 'Send itinerary card to ${traveler.username}?'
            : widget.messages.length == 1
                ? 'Send to ${traveler.username}?'
                : 'Send as ${widget.messages.length} messages to ${traveler.username}?'),
        content: Text(_isCard
            ? widget.omittedItems > 0
                ? "${widget.omittedItems} ${widget.omittedItems == 1 ? "activity doesn't" : "activities don't"} "
                    'fit in the card and are left out. They can open it and save it as their own trip.'
                : 'They can open it and save it as their own trip.'
            : widget.omittedItems > 0
                ? "${widget.omittedItems} ${widget.omittedItems == 1 ? "activity doesn't" : "activities don't"} "
                    'fit; the last message says so.'
                : 'Only the itinerary is sent. No budget, expenses or documents.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Send'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() => _sending = true);
    final repository = ref.read(messageRepositoryProvider);
    var sent = 0;
    try {
      for (final message in widget.messages) {
        await repository.sendMessage(
          senderId: userId,
          receiverId: traveler.userId,
          text: message.text,
          type: message.type,
          payload: message.payload,
        );
        sent++;
      }
      if (!mounted) return;
      GlobalSnackbar.show(
        context,
        sent == 1 ? 'Sent to ${traveler.username}' : 'Sent $sent messages to ${traveler.username}',
        success: true,
      );
      Navigator.pop(context, true);
    } on AppException catch (error) {
      if (!mounted) return;
      final progress = sent == 0 ? '' : 'Sent $sent of ${widget.messages.length} messages. ';
      SheetMessenger.show(context, '$progress${error.message}');
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final userId = ref.watch(authProvider).value?.id;
    final travelers = userId == null ? null : ref.watch(nearbyTravelersProvider(userId));
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 8),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(widget.pickOnly ? 'Choose a nearby traveler' : 'Send to a nearby traveler',
              style: AppTextStyles.appBarTitle(color: AppTheme.textPrimary(context))),
          const SizedBox(height: 12),
          Flexible(
            child: SizedBox(
              height: 320,
              child: travelers == null
                  ? const SizedBox.shrink()
                  : travelers.when(
                      loading: () => const ListRowShimmerList(),
                      error: (error, _) => LoadErrorState(
                        error: error,
                        title: "Couldn't load nearby travelers",
                        onRetry: () => ref.invalidate(nearbyTravelersProvider(userId!)),
                      ),
                      data: (list) {
                        if (list.isEmpty) {
                          return const EmptyState(
                            icon: LucideIcons.users,
                            title: 'No travelers nearby',
                            message: 'Turn on Nearby Travelers to message people.',
                          );
                        }
                        return ListView.builder(
                          itemCount: list.length,
                          itemBuilder: (context, index) {
                            final traveler = list[index];
                            return ListTile(
                              enabled: !_sending,
                              leading: const Icon(LucideIcons.user),
                              title: Text(traveler.username),
                              subtitle: Text('${traveler.distanceKm.toStringAsFixed(1)} km away'),
                              onTap: () => _choose(traveler),
                            );
                          },
                        );
                      },
                    ),
            ),
          ),
          if (_sending) const LinearProgressIndicator(),
        ],
      ),
    );
  }
}

/// Lets the user choose a nearby traveler and returns them, or null when the
/// sheet is dismissed. Nothing is sent.
Future<NearbyTraveler?> showTravelerPicker(BuildContext context) {
  return showFormSheet<NearbyTraveler>(
    context,
    builder: (_) => const TravelerPickerSheet.pick(),
  );
}
