import 'package:flutter/material.dart';

import '../../../core/constants/app_colors.dart';
import '../../../l10n/l10n.dart';
import '../../../shared/data/profile_service.dart';
import '../../../shared/widgets/kubo_avatar.dart';
import '../../../shared/widgets/kubo_page_app_bar.dart';
import 'profile_page.dart';

/// The accounts behind a profile's Followers and Following numbers, one tab
/// each. Opened on the tab whose number was tapped; a row opens that
/// account's profile.
class FollowListPage extends StatefulWidget {
  const FollowListPage({
    super.key,
    required this.userId,
    required this.displayName,
    this.initialKind = FollowListKind.followers,
    this.followersCount,
    this.followingCount,
  });

  /// Whose lists these are.
  final int userId;

  /// Their name, for the title.
  final String displayName;
  final FollowListKind initialKind;

  /// The numbers from the profile header, shown on the tabs.
  final int? followersCount;
  final int? followingCount;

  @override
  State<FollowListPage> createState() => _FollowListPageState();
}

class _FollowListPageState extends State<FollowListPage> {
  /// Goes up whenever a profile opened from either tab is closed: a follow
  /// or unfollow there can change both lists, so both tabs load again.
  final ValueNotifier<int> _changes = ValueNotifier<int>(0);

  @override
  void dispose() {
    _changes.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    String tabLabel(String label, int? count) => count == null ? label : '$count $label';
    final followersCount = widget.followersCount;
    final followingCount = widget.followingCount;
    return DefaultTabController(
      length: FollowListKind.values.length,
      initialIndex: widget.initialKind.index,
      child: Scaffold(
        backgroundColor: AppColors.white,
        appBar: KuboPageAppBar(title: widget.displayName),
        body: Column(
          children: [
            TabBar(
              labelColor: AppColors.green,
              unselectedLabelColor: AppColors.gray,
              indicatorColor: AppColors.green,
              dividerColor: AppColors.border,
              labelStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
              tabs: [
                Tab(text: tabLabel(tr('Followers'), followersCount)),
                Tab(text: tabLabel(tr('Following'), followingCount)),
              ],
            ),
            Expanded(
              child: TabBarView(
                children: [
                  for (final kind in FollowListKind.values)
                    _FollowListView(userId: widget.userId, kind: kind, changes: _changes),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _FollowListView extends StatefulWidget {
  const _FollowListView({required this.userId, required this.kind, required this.changes});

  final int userId;
  final FollowListKind kind;

  /// Bumped when a profile opened from either tab closes.
  final ValueNotifier<int> changes;

  @override
  State<_FollowListView> createState() => _FollowListViewState();
}

class _FollowListViewState extends State<_FollowListView> with AutomaticKeepAliveClientMixin {
  final ProfileService _service = ProfileService();
  List<FollowListEntry>? _entries;
  String? _error;

  /// Goes up with each load, so only the latest one's answer is shown.
  int _generation = 0;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    widget.changes.addListener(_load);
    _load();
  }

  @override
  void dispose() {
    widget.changes.removeListener(_load);
    _service.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final generation = ++_generation;
    try {
      final entries = await _service.fetchFollowList(widget.userId, widget.kind);
      if (!mounted || generation != _generation) return;
      setState(() {
        _entries = entries;
        _error = null;
      });
    } catch (error) {
      if (!mounted || generation != _generation) return;
      // The rows on screen may be what the error is about (the lists were
      // just hidden), so the error replaces them.
      setState(() {
        _entries = null;
        _error = error.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  Future<void> _openProfile(FollowListEntry entry) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ProfilePage.forSeller(sellerId: entry.userId, sellerName: entry.displayName),
      ),
    );
    // A follow or unfollow from that profile can change both lists. The
    // other tab, kept alive, loads again too; one not built yet loads when
    // first opened.
    if (mounted) widget.changes.value++;
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final entries = _entries;
    if (entries == null && _error == null) {
      return const Center(child: CircularProgressIndicator(color: AppColors.green));
    }
    return RefreshIndicator(
      color: AppColors.green,
      onRefresh: _load,
      child: entries == null || entries.isEmpty
          ? _message(
              _error ??
                  (widget.kind == FollowListKind.followers ? tr('No followers yet.') : tr('Not following anyone yet.')),
            )
          : ListView.separated(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.symmetric(vertical: 8),
              itemCount: entries.length,
              separatorBuilder: (_, __) => const Divider(height: 1, indent: 76, color: AppColors.border),
              itemBuilder: (_, index) {
                final entry = entries[index];
                return ListTile(
                  contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                  leading: KuboAvatar(
                    photoUrl: entry.photoUrl,
                    size: 44,
                    background: AppColors.softBackground,
                    iconColor: AppColors.gray,
                  ),
                  title: Text(
                    entry.displayName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: AppColors.black, fontSize: 15, fontWeight: FontWeight.w700),
                  ),
                  subtitle: entry.isFollowing
                      ? Text(tr('Following'), style: TextStyle(color: AppColors.green, fontSize: 12))
                      : null,
                  trailing: const Icon(Icons.chevron_right, color: AppColors.gray),
                  onTap: () => _openProfile(entry),
                );
              },
            ),
    );
  }

  // Scrollable, so an empty list or an error can still be pulled to refresh.
  Widget _message(String text) {
    return LayoutBuilder(
      builder: (context, constraints) => SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        child: SizedBox(
          height: constraints.maxHeight,
          child: Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Text(
                text,
                textAlign: TextAlign.center,
                style: const TextStyle(color: AppColors.gray, fontSize: 14),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
