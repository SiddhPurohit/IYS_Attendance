import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/models/member.dart';
import '../../../core/providers/auth_provider.dart';
import '../../../core/theme/app_theme.dart';
import '../providers/members_provider.dart';

/// Active devotees to call about a yatra or event. Dormant and left
/// devotees are never listed. Filters narrow the list, and Copy puts the
/// names and phone numbers on the clipboard for a WhatsApp message.
class FollowUpScreen extends ConsumerStatefulWidget {
  const FollowUpScreen({super.key});

  @override
  ConsumerState<FollowUpScreen> createState() => _FollowUpScreenState();
}

class _FollowUpScreenState extends ConsumerState<FollowUpScreen> {
  String? _location;
  DevoteeType? _type;
  OccupationStatus? _occupation;

  /// Only devotees chanting at least this many rounds. 0 means everyone.
  int _minRounds = 0;

  List<FollowUpEntry> _filter(List<FollowUpEntry> all) => all.where((e) {
        if (_location != null && e.locationName != _location) return false;
        if (_type != null && e.devoteeType != _type) return false;
        if (_occupation != null && e.occupationStatus != _occupation) {
          return false;
        }
        if (_minRounds > 0 && (e.currentRounds ?? 0) < _minRounds) {
          return false;
        }
        return true;
      }).toList();

  Future<void> _copy(List<FollowUpEntry> list) async {
    final text = list
        .map((e) => '${e.fullName} (${e.locationName})'
            '${e.phone != null ? ': ${e.phone}' : ''}')
        .join('\n');
    await Clipboard.setData(ClipboardData(text: text));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Copied ${list.length} devotees'),
        backgroundColor: AppColors.presentGreen,
      ),
    );
  }

  Widget _chip(String label, bool selected, VoidCallback onTap) => Padding(
        padding: const EdgeInsets.only(right: 8),
        child: FilterChip(
          label: Text(label),
          selected: selected,
          selectedColor: AppColors.saffron.withValues(alpha: 0.2),
          checkmarkColor: AppColors.saffronDark,
          onSelected: (_) => onTap(),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final isSuperAdmin =
        ref.watch(currentProfileProvider).value?.isSuperAdmin ?? false;
    final base = isSuperAdmin ? '/dashboard' : '/admin';
    final listAsync = ref.watch(followUpListProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Follow-up list'),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () =>
              context.canPop() ? context.pop() : context.go('$base/members'),
        ),
      ),
      body: listAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('Could not load the list.\n$e', textAlign: TextAlign.center),
              const SizedBox(height: 12),
              OutlinedButton(
                onPressed: () => ref.invalidate(followUpListProvider),
                child: const Text('Retry'),
              ),
            ],
          ),
        ),
        data: (all) {
          final locations = {for (final e in all) e.locationName}.toList()
            ..sort();
          final list = _filter(all);
          return Column(
            children: [
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                child: Row(
                  children: [
                    if (locations.length > 1)
                      for (final loc in locations)
                        _chip(loc, _location == loc, () {
                          setState(() => _location = _location == loc ? null : loc);
                        }),
                    for (final t in DevoteeType.values)
                      _chip(t.label, _type == t, () {
                        setState(() => _type = _type == t ? null : t);
                      }),
                  ],
                ),
              ),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                child: Row(
                  children: [
                    for (final o in const [
                      OccupationStatus.student,
                      OccupationStatus.working,
                    ])
                      _chip(o.label, _occupation == o, () {
                        setState(
                            () => _occupation = _occupation == o ? null : o);
                      }),
                    for (final r in const [4, 8, 16])
                      _chip('$r+ rounds', _minRounds == r, () {
                        setState(() => _minRounds = _minRounds == r ? 0 : r);
                      }),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 8, 4),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        '${list.length} active '
                        '${list.length == 1 ? 'devotee' : 'devotees'}',
                        style: Theme.of(context).textTheme.titleSmall,
                      ),
                    ),
                    TextButton.icon(
                      onPressed: list.isEmpty ? null : () => _copy(list),
                      icon: const Icon(Icons.copy, size: 18),
                      label: const Text('Copy list'),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: list.isEmpty
                    ? Center(
                        child: Text(
                          all.isEmpty
                              ? 'No active devotees yet'
                              : 'No devotees match these filters',
                          style: Theme.of(context)
                              .textTheme
                              .bodyLarge
                              ?.copyWith(color: AppColors.onSurfaceVariant),
                        ),
                      )
                    : ListView.separated(
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                        itemCount: list.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 6),
                        itemBuilder: (context, i) {
                          final e = list[i];
                          return Card(
                            margin: EdgeInsets.zero,
                            child: ListTile(
                              onTap: () =>
                                  context.push('$base/member/${e.memberId}'),
                              title: Text(e.fullName),
                              subtitle: Text([
                                e.locationName,
                                if (e.devoteeType == DevoteeType.grihastha)
                                  e.devoteeType.label,
                                if (e.occupationStatus != null)
                                  e.occupationStatus!.label,
                                if (e.phone != null) e.phone!,
                              ].join(' • ')),
                              trailing: e.currentRounds == null
                                  ? null
                                  : Column(
                                      mainAxisAlignment:
                                          MainAxisAlignment.center,
                                      children: [
                                        Text(
                                          '${e.currentRounds}',
                                          style: const TextStyle(
                                            fontWeight: FontWeight.w700,
                                            fontSize: 16,
                                            color: AppColors.saffronDark,
                                          ),
                                        ),
                                        const Text(
                                          'rounds',
                                          style: TextStyle(fontSize: 11),
                                        ),
                                      ],
                                    ),
                            ),
                          );
                        },
                      ),
              ),
            ],
          );
        },
      ),
    );
  }
}
