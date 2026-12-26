import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/models/member.dart';
import '../../../core/providers/auth_provider.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/motifs.dart';
import '../../dashboard/providers/dashboard_provider.dart';
import '../providers/members_provider.dart';
import '../widgets/member_actions.dart';

class ManageMembersScreen extends ConsumerStatefulWidget {
  const ManageMembersScreen({super.key});

  @override
  ConsumerState<ManageMembersScreen> createState() =>
      _ManageMembersScreenState();
}

class _ManageMembersScreenState extends ConsumerState<ManageMembersScreen> {
  /// Only used by super admin — null means "All Locations".
  String? _selectedLocationId;

  /// Also list dormant and left devotees, so they can be made active again.
  bool _showInactive = false;

  /// Narrows the list by name or phone, as typed.
  String _query = '';

  /// Null means both youth and grihastha.
  DevoteeType? _typeFilter;

  @override
  Widget build(BuildContext context) {
    final profileAsync = ref.watch(currentProfileProvider);

    return profileAsync.when(
      data: (profile) {
        if (profile == null) {
          return Scaffold(
            appBar: AppBar(title: const Text('Manage Devotees')),
            body: const Center(child: Text('Profile not found.')),
          );
        }
        // A null filter means "everything I'm allowed to see". RLS already
        // narrows that to this admin's locations, so no client-side location
        // guard is needed.
        return _buildScaffold(
          context,
          profile.isSuperAdmin,
          _selectedLocationId,
        );
      },
      loading: () => Scaffold(
        appBar: AppBar(title: const Text('Manage Devotees')),
        body: const Center(child: CircularProgressIndicator()),
      ),
      error: (_, __) => Scaffold(
        appBar: AppBar(title: const Text('Manage Devotees')),
        body: const Center(child: Text('Error loading profile.')),
      ),
    );
  }

  Widget _buildScaffold(
    BuildContext context,
    bool isSuperAdmin,
    String? effectiveLocationId,
  ) {
    final listKey = (
      locationId: effectiveLocationId,
      includeInactive: _showInactive,
    );
    final membersAsync = ref.watch(membersListProvider(listKey));
    final accessible = ref.watch(accessibleLocationsProvider).value ?? const [];
    // Only worth a filter row when this admin holds more than one location.
    final showLocationFilter = accessible.length > 1;
    final showAll = effectiveLocationId == null || effectiveLocationId.isEmpty;
    // Naming each devotee's location only helps when the list actually
    // mixes several — for a single-location admin it is just noise.
    final showLocationLabels = showAll && accessible.length > 1;

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => context.go(isSuperAdmin ? '/dashboard' : '/admin'),
        ),
        title: const Text('Manage Devotees'),
        actions: [
          IconButton(
            icon: const Icon(Icons.campaign_outlined),
            tooltip: 'Follow-up list',
            onPressed: () => context
                .push('${isSuperAdmin ? '/dashboard' : '/admin'}/follow-up'),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () {
          final base = isSuperAdmin ? '/dashboard' : '/admin';
          context.push(
            '$base/members/add',
            // Pre-selects the location when the list is already filtered to
            // one, so the form opens on the location being looked at.
            extra: showAll ? null : effectiveLocationId,
          );
        },
        icon: const Icon(Icons.person_add_outlined),
        label: const Text('Add'),
      ),
      body: Column(
        children: [
          if (showLocationFilter) ...[
            const SizedBox(height: 12),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                children: [
                  FilterChip(
                    selected: showAll,
                    label: const Text('All Locations'),
                    selectedColor: AppColors.saffron.withValues(alpha: 0.2),
                    checkmarkColor: AppColors.saffronDark,
                    onSelected: (_) =>
                        setState(() => _selectedLocationId = null),
                  ),
                  const SizedBox(width: 8),
                  ...accessible.map((loc) {
                    final isSelected = _selectedLocationId == loc.id;
                    return Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: FilterChip(
                        selected: isSelected,
                        label: Text(loc.name),
                        selectedColor:
                            AppColors.saffron.withValues(alpha: 0.2),
                        checkmarkColor: AppColors.saffronDark,
                        onSelected: (_) =>
                            setState(() => _selectedLocationId = loc.id),
                      ),
                    );
                  }),
                ],
              ),
            ),
            const SizedBox(height: 4),
          ],
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: TextField(
              autocorrect: false,
              decoration: const InputDecoration(
                hintText: 'Search by name or phone',
                prefixIcon: Icon(Icons.search),
                isDense: true,
              ),
              onChanged: (v) => setState(() => _query = v.trim().toLowerCase()),
            ),
          ),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: Row(
              children: [
                for (final t in DevoteeType.values) ...[
                  FilterChip(
                    selected: _typeFilter == t,
                    label: Text(t.label),
                    selectedColor: AppColors.saffron.withValues(alpha: 0.2),
                    checkmarkColor: AppColors.saffronDark,
                    onSelected: (on) =>
                        setState(() => _typeFilter = on ? t : null),
                  ),
                  const SizedBox(width: 8),
                ],
                FilterChip(
                  selected: _showInactive,
                  label: const Text('Show dormant and left'),
                  selectedColor: AppColors.saffron.withValues(alpha: 0.2),
                  checkmarkColor: AppColors.saffronDark,
                  onSelected: (v) => setState(() => _showInactive = v),
                ),
              ],
            ),
          ),
          Expanded(
            child: membersAsync.when(
              data: (allMembers) {
                final digits = _query.replaceAll(RegExp(r'\D'), '');
                final members = allMembers.where((m) {
                  if (_typeFilter != null && m.devoteeType != _typeFilter) {
                    return false;
                  }
                  if (_query.isEmpty) return true;
                  if (m.fullName.toLowerCase().contains(_query)) return true;
                  return digits.isNotEmpty &&
                      (m.phone ?? '').replaceAll(RegExp(r'\D'), '').contains(digits);
                }).toList();
                if (members.isEmpty && allMembers.isNotEmpty) {
                  return Center(
                    child: Text(
                      'No devotees match these filters',
                      style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                            color: AppColors.onSurfaceVariant,
                          ),
                    ),
                  );
                }
                if (members.isEmpty) {
                  return Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const LotusIcon(size: 64),
                        const SizedBox(height: 12),
                        Text(
                          'No devotees added yet',
                          style:
                              Theme.of(context).textTheme.bodyLarge?.copyWith(
                                    color: AppColors.onSurfaceVariant,
                                  ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'Tap + Add to get started',
                          style:
                              Theme.of(context).textTheme.bodyMedium?.copyWith(
                                    color: AppColors.onSurfaceVariant
                                        .withValues(alpha: 0.6),
                                  ),
                        ),
                      ],
                    ),
                  );
                }

                final locationNames = <String, String>{
                  for (final loc in accessible) loc.id: loc.name,
                };

                return ListView.builder(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 80),
                  itemCount: members.length,
                  itemBuilder: (context, index) {
                    final member = members[index];
                    final locationLabel = showLocationLabels
                        ? locationNames[member.locationId]
                        : null;
                    return Card(
                      margin: const EdgeInsets.symmetric(vertical: 4),
                      child: ListTile(
                        onTap: () => context.push(
                          '${isSuperAdmin ? '/dashboard' : '/admin'}/member/${member.id}',
                        ),
                        contentPadding: const EdgeInsets.symmetric(
                            horizontal: 16, vertical: 8),
                        leading: CircleAvatar(
                          backgroundColor:
                              AppColors.teal.withValues(alpha: 0.1),
                          child: Text(
                            member.fullName.isNotEmpty
                                ? member.fullName[0].toUpperCase()
                                : '?',
                            style: const TextStyle(
                              color: AppColors.teal,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        title: Text(
                          member.fullName,
                          style: Theme.of(context).textTheme.bodyLarge
                              ?.copyWith(fontWeight: FontWeight.w500),
                        ),
                        subtitle: Text(
                          [
                            if (!member.isActive) member.status.label,
                            if (locationLabel != null) locationLabel,
                            if (member.devoteeType == DevoteeType.grihastha)
                              member.devoteeType.label,
                            if (member.occupationStatus != null)
                              member.occupationStatus!.label,
                            if (member.phone != null) member.phone!,
                          ].join(' • '),
                          style: Theme.of(context)
                              .textTheme
                              .bodySmall
                              ?.copyWith(color: AppColors.onSurfaceVariant),
                        ),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton(
                              icon: const Icon(Icons.edit_outlined, size: 20),
                              onPressed: () {
                                final base =
                                    isSuperAdmin ? '/dashboard' : '/admin';
                                context.push('$base/members/edit/${member.id}');
                              },
                            ),
                            PopupMenuButton<MemberStatus>(
                              tooltip: 'Change status',
                              icon: const Icon(Icons.more_vert, size: 20),
                              onSelected: (status) => confirmAndSetStatus(
                                context,
                                ref,
                                member,
                                status,
                              ),
                              itemBuilder: (context) => [
                                for (final status in MemberStatus.values)
                                  if (status != member.status)
                                    PopupMenuItem(
                                      value: status,
                                      child: Text('Set as ${status.label.toLowerCase()}'),
                                    ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                );
              },
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (e, _) => Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.error_outline,
                          size: 48, color: AppColors.error),
                      const SizedBox(height: 16),
                      Text('Error: $e', textAlign: TextAlign.center),
                      const SizedBox(height: 16),
                      OutlinedButton(
                        onPressed: () => ref.invalidate(
                            membersListProvider(listKey)),
                        child: const Text('Retry'),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
