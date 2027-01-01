import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../components/sheet_messenger.dart';
import '../models/split_request.dart';
import '../providers/auth_provider.dart';
import '../providers/split_request_providers.dart';
import '../theme/app_theme.dart';
import '../utils/split_request_text.dart';
import '../widgets/empty_state.dart';
import '../widgets/list_row_shimmer.dart';
import '../widgets/load_error_state.dart';
import '../widgets/split_request_actions.dart';
import '../widgets/sub_screen_header.dart';

/// Payment requests the user sent and received, with their status and
/// history. Loads when it opens and on pull-to-refresh only: there is no
/// timer, and Packurbag can't alert the user while the app is closed.
class SplitRequestsScreen extends ConsumerStatefulWidget {
  const SplitRequestsScreen({super.key});

  @override
  ConsumerState<SplitRequestsScreen> createState() => _SplitRequestsScreenState();
}

class _SplitRequestsScreenState extends ConsumerState<SplitRequestsScreen> {
  bool _showOpen = true;

  @override
  void initState() {
    super.initState();
    // A list already loaded elsewhere (the split screen's counter) is
    // refreshed; one that isn't loaded yet loads when first watched.
    final userId = ref.read(authProvider).value?.id;
    if (userId != null) {
      for (final box in const ['received', 'sent']) {
        final provider = splitRequestsProvider((userId: userId, box: box));
        if (ref.read(provider.exists)) ref.invalidate(provider);
      }
    }
  }

  Future<void> _refresh(String userId) async {
    final sent = splitRequestsProvider((userId: userId, box: 'sent'));
    final received = splitRequestsProvider((userId: userId, box: 'received'));
    ref.invalidate(sent);
    ref.invalidate(received);
    try {
      await Future.wait([ref.read(sent.future), ref.read(received.future)]);
    } catch (_) {
      // The lists show their own error state.
    }
  }

  @override
  Widget build(BuildContext context) {
    final userId = ref.watch(authProvider).value?.id;
    final muted = AppTheme.textMuted(context, opacity: 0.7);
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        body: SafeArea(
          child: Column(
            children: [
              const SubScreenHeader(title: 'Payment requests'),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                child: Text(
                  'Packurbag can only alert you while the app is open. Open it to see new requests.',
                  key: const Key('requestsLimitation'),
                  style: AppTextStyles.caption(color: muted),
                ),
              ),
              const TabBar(tabs: [Tab(text: 'Received'), Tab(text: 'Sent')]),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                child: SegmentedButton<bool>(
                  segments: const [
                    ButtonSegment(value: true, label: Text('Open')),
                    ButtonSegment(value: false, label: Text('Closed')),
                  ],
                  selected: {_showOpen},
                  onSelectionChanged: (s) => setState(() => _showOpen = s.first),
                ),
              ),
              Expanded(
                child: userId == null
                    ? const SizedBox.shrink()
                    : TabBarView(
                        children: [
                          _RequestList(userId: userId, box: 'received', showOpen: _showOpen, onRefresh: _refresh),
                          _RequestList(userId: userId, box: 'sent', showOpen: _showOpen, onRefresh: _refresh),
                        ],
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _RequestList extends ConsumerWidget {
  const _RequestList({
    required this.userId,
    required this.box,
    required this.showOpen,
    required this.onRefresh,
  });

  final String userId;
  final String box;
  final bool showOpen;
  final Future<void> Function(String userId) onRefresh;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final provider = splitRequestsProvider((userId: userId, box: box));
    final async = ref.watch(provider);
    return async.when(
      loading: () => const ListRowShimmerList(),
      error: (error, _) => LoadErrorState(
        error: error,
        title: "Couldn't load requests",
        onRetry: () => ref.invalidate(provider),
      ),
      data: (all) {
        final list = all.where((r) => r.isOpen == showOpen).toList();
        return RefreshIndicator(
          onRefresh: () => onRefresh(userId),
          child: list.isEmpty
              ? ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  children: [
                    SizedBox(
                      height: 320,
                      child: EmptyState(
                        icon: LucideIcons.handCoins,
                        title: showOpen ? 'No open requests' : 'No closed requests',
                        message: box == 'sent'
                            ? 'To ask a nearby traveler for money, open Split expenses on a trip and tap Send request.'
                            : 'Requests other travelers send you appear here.',
                      ),
                    ),
                  ],
                )
              : ListView.builder(
                  physics: const AlwaysScrollableScrollPhysics(),
                  itemCount: list.length,
                  itemBuilder: (context, index) => _RequestRow(
                    request: list[index],
                    userId: userId,
                    onChanged: () => onRefresh(userId),
                  ),
                ),
        );
      },
    );
  }
}

class _RequestRow extends StatelessWidget {
  const _RequestRow({required this.request, required this.userId, required this.onChanged});

  final SplitRequest request;
  final String userId;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) {
    final r = request;
    final about = r.tripTitle.isNotEmpty ? r.tripTitle : r.note;
    return ListTile(
      key: Key('request_${r.id}'),
      leading: const Icon(LucideIcons.handCoins),
      title: Text('${r.otherName(userId)} · ${splitRequestAmountText(r.currency, r.amountMinor)}'),
      subtitle: Text([if (about.isNotEmpty) about, splitRequestStatusText(r, userId)].join(' · ')),
      onTap: () async {
        await showFormSheet<void>(
          context,
          builder: (_) => _RequestDetail(request: r, userId: userId),
        );
        onChanged();
      },
    );
  }
}

class _RequestDetail extends StatelessWidget {
  const _RequestDetail({required this.request, required this.userId});

  final SplitRequest request;
  final String userId;

  @override
  Widget build(BuildContext context) {
    final r = request;
    final muted = AppTheme.textMuted(context, opacity: 0.7);
    final when = DateFormat('d MMM yyyy, h:mm a');
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 20),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              splitRequestAmountText(r.currency, r.amountMinor),
              style: AppTextStyles.appBarTitle(color: AppTheme.textPrimary(context)),
            ),
            const SizedBox(height: 4),
            Text(
              r.roleOf(userId) == SplitRequestRole.requester
                  ? 'You asked ${r.payerName}'
                  : '${r.requesterName} asked you',
              style: AppTextStyles.body(color: muted),
            ),
            if (r.note.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(r.note, style: AppTextStyles.body(color: AppTheme.textPrimary(context))),
            ],
            if (r.tripTitle.isNotEmpty) ...[
              const SizedBox(height: 2),
              Text(r.tripTitle, style: AppTextStyles.caption(color: muted)),
            ],
            const SizedBox(height: 8),
            Text(
              splitRequestStatusText(r, userId),
              key: const Key('detailStatus'),
              style: AppTextStyles.bodyBold(color: AppTheme.textPrimary(context)),
            ),
            const SizedBox(height: 12),
            Text('History', style: AppTextStyles.label(color: muted)),
            const SizedBox(height: 4),
            for (final e in r.events)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: Text(
                  '${splitRequestEventText(r, e, userId)} · ${when.format(e.at.toLocal())}',
                  style: AppTextStyles.body(color: AppTheme.textPrimary(context)),
                ),
              ),
            const SizedBox(height: 12),
            SplitRequestActions(
              request: r,
              userId: userId,
              onChanged: (_) => Navigator.pop(context),
            ),
          ],
        ),
      ),
    );
  }
}
