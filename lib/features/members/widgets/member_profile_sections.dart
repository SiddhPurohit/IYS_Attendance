import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../core/models/member.dart';
import '../../../core/theme/app_theme.dart';
import '../../dashboard/providers/dashboard_provider.dart';
import '../providers/members_provider.dart';
import 'member_actions.dart';

/// Everything known about a devotee, in sections: header with status,
/// chanting, contact, work or study, education and notes. Used on the
/// devotee profile page for both admins and super admins.
class MemberProfileSections extends ConsumerWidget {
  final Member member;

  /// '/admin' or '/dashboard', for links to other devotees.
  final String routeBase;

  const MemberProfileSections({
    super.key,
    required this.member,
    required this.routeBase,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final rounds = ref.watch(chantingHistoryProvider(member.id)).value ??
        const <ChantingUpdate>[];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _HeaderCard(member: member),
        const SizedBox(height: 12),
        _ChantingCard(member: member, history: rounds),
        const SizedBox(height: 12),
        _ContactCard(member: member, routeBase: routeBase),
        const SizedBox(height: 12),
        _WorkStudyCard(member: member),
        const SizedBox(height: 12),
        _EducationCard(member: member),
        if (member.notes != null && member.notes!.isNotEmpty) ...[
          const SizedBox(height: 12),
          _Section(
            icon: Icons.notes_outlined,
            title: 'Notes',
            children: [Text(member.notes!)],
          ),
        ],
      ],
    );
  }
}

class _Section extends StatelessWidget {
  final IconData icon;
  final String title;
  final Widget? action;
  final List<Widget> children;

  const _Section({
    required this.icon,
    required this.title,
    this.action,
    required this.children,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, size: 20, color: AppColors.teal),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    title,
                    style: Theme.of(context)
                        .textTheme
                        .titleSmall
                        ?.copyWith(fontWeight: FontWeight.w700),
                  ),
                ),
                if (action != null) action!,
              ],
            ),
            const SizedBox(height: 10),
            ...children,
          ],
        ),
      ),
    );
  }
}

/// One label and value line. Hidden when [value] is empty.
class _Field extends StatelessWidget {
  final String label;
  final String? value;
  final Widget? trailing;
  final VoidCallback? onTap;

  const _Field(this.label, this.value, {this.trailing, this.onTap});

  @override
  Widget build(BuildContext context) {
    if (value == null || value!.isEmpty) return const SizedBox.shrink();
    final row = Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: trailing == null
            ? CrossAxisAlignment.start
            : CrossAxisAlignment.center,
        children: [
          SizedBox(
            width: 112,
            child: Text(
              label,
              style: const TextStyle(
                color: AppColors.onSurfaceVariant,
                fontSize: 14,
              ),
            ),
          ),
          Expanded(
            child: Text(
              value!,
              style: TextStyle(
                fontWeight: FontWeight.w500,
                fontSize: 14,
                color: onTap != null ? AppColors.teal : null,
              ),
            ),
          ),
          if (trailing != null) trailing!,
        ],
      ),
    );
    return onTap == null ? row : InkWell(onTap: onTap, child: row);
  }
}

class _Empty extends StatelessWidget {
  final String text;
  const _Empty(this.text);

  @override
  Widget build(BuildContext context) => Text(
        text,
        style: const TextStyle(color: AppColors.onSurfaceVariant),
      );
}

class _Badge extends StatelessWidget {
  final String text;
  final Color color;
  const _Badge(this.text, this.color);

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(6),
        ),
        child: Text(
          text,
          style: TextStyle(
            color: color,
            fontWeight: FontWeight.w600,
            fontSize: 12,
          ),
        ),
      );
}

Color _statusColor(MemberStatus s) => switch (s) {
      MemberStatus.active => AppColors.presentGreen,
      MemberStatus.dormant => AppColors.saffronDark,
      MemberStatus.left => Colors.grey,
    };

/// Menu value for "Mark as married" in the header card.
const _markMarried = 'mark_married';

class _HeaderCard extends ConsumerWidget {
  final Member member;
  const _HeaderCard({required this.member});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final location =
        ref.watch(locationNameProvider(member.locationId)).value ?? '';
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                CircleAvatar(
                  radius: 28,
                  backgroundColor: AppColors.saffron.withValues(alpha: 0.15),
                  child: Text(
                    member.fullName.isNotEmpty
                        ? member.fullName[0].toUpperCase()
                        : '?',
                    style: const TextStyle(
                      color: AppColors.saffronDark,
                      fontWeight: FontWeight.w700,
                      fontSize: 24,
                    ),
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        member.fullName,
                        style: Theme.of(context)
                            .textTheme
                            .titleLarge
                            ?.copyWith(fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          _Badge(member.status.label,
                              _statusColor(member.status)),
                          _Badge(member.devoteeType.label, AppColors.teal),
                          if (location.isNotEmpty)
                            _Badge(location, AppColors.peacockBlue),
                        ],
                      ),
                    ],
                  ),
                ),
                // Values are a MemberStatus, or _markMarried.
                PopupMenuButton<Object>(
                  tooltip: 'More actions',
                  icon: const Icon(Icons.more_vert),
                  onSelected: (v) => v is MemberStatus
                      ? confirmAndSetStatus(context, ref, member, v)
                      : promptAndMarkMarried(context, ref, member),
                  itemBuilder: (_) => [
                    for (final s in MemberStatus.values)
                      if (s != member.status)
                        PopupMenuItem<Object>(
                          value: s,
                          child: Text('Set as ${s.label.toLowerCase()}'),
                        ),
                    if (member.canMarkMarried)
                      const PopupMenuItem<Object>(
                        value: _markMarried,
                        child: Text('Mark as married'),
                      ),
                  ],
                ),
              ],
            ),
            if (!member.isActive) ...[
              const SizedBox(height: 12),
              Text(
                [
                  '${member.status.label} since '
                      '${member.statusChangedOn == null ? 'unknown' : DateFormat.yMMMd().format(member.statusChangedOn!)}',
                  if (member.statusNote != null) member.statusNote!,
                ].join(' · '),
                style: const TextStyle(color: AppColors.onSurfaceVariant),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _ChantingCard extends ConsumerWidget {
  final Member member;
  final List<ChantingUpdate> history;
  const _ChantingCard({required this.member, required this.history});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final current = history.isEmpty ? null : history.first;
    return _Section(
      icon: Icons.self_improvement_outlined,
      title: 'Chanting',
      action: TextButton(
        onPressed: () => promptAndRecordRounds(
          context,
          ref,
          member,
          current: current?.rounds,
        ),
        child: const Text('Update'),
      ),
      children: [
        if (current == null)
          const _Empty('Rounds not recorded yet.')
        else ...[
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                '${current.rounds}',
                style: const TextStyle(
                  fontSize: 32,
                  fontWeight: FontWeight.w700,
                  color: AppColors.saffronDark,
                  height: 1,
                ),
              ),
              const SizedBox(width: 8),
              Text(
                'rounds daily, since ${DateFormat.yMMMd().format(current.recordedOn)}',
                style: const TextStyle(color: AppColors.onSurfaceVariant),
              ),
            ],
          ),
          if (history.length > 1) ...[
            const SizedBox(height: 10),
            for (final h in history.skip(1).take(5))
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Text(
                  '${DateFormat.yMMMd().format(h.recordedOn)}: ${h.rounds} rounds',
                  style: const TextStyle(
                    color: AppColors.onSurfaceVariant,
                    fontSize: 13,
                  ),
                ),
              ),
          ],
        ],
      ],
    );
  }
}

class _ContactCard extends ConsumerWidget {
  final Member member;
  final String routeBase;
  const _ContactCard({required this.member, required this.routeBase});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final spouseId = member.spouseMemberId;
    final spouse =
        spouseId == null ? null : ref.watch(memberByIdProvider(spouseId)).value;
    return _Section(
      icon: Icons.person_outline,
      title: 'Contact and details',
      children: [
        _Field(
          'Phone',
          member.phone,
          trailing: member.phone == null
              ? null
              : IconButton(
                  visualDensity: VisualDensity.compact,
                  padding: EdgeInsets.zero,
                  constraints:
                      const BoxConstraints(minWidth: 40, minHeight: 32),
                  tooltip: 'Copy phone',
                  icon: const Icon(Icons.copy, size: 18),
                  onPressed: () async {
                    await Clipboard.setData(
                        ClipboardData(text: member.phone!));
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Phone copied')),
                      );
                    }
                  },
                ),
        ),
        _Field('Email', member.email),
        _Field(
          'Birthday',
          member.dob == null ? null : DateFormat.yMMMMd().format(member.dob!),
        ),
        _Field('Joined', DateFormat.yMMMd().format(member.joinedOn)),
        if (spouseId != null)
          _Field(
            'Spouse',
            spouse?.fullName ?? 'Linked devotee',
            onTap: () => context.push('$routeBase/member/$spouseId'),
          ),
        if (member.marriedOn != null)
          _Field('Married on', DateFormat.yMMMd().format(member.marriedOn!)),
      ],
    );
  }
}

class _WorkStudyCard extends StatelessWidget {
  final Member member;
  const _WorkStudyCard({required this.member});

  @override
  Widget build(BuildContext context) {
    final o = member.occupationStatus;
    final student = o == OccupationStatus.student;
    return _Section(
      icon: student ? Icons.school_outlined : Icons.work_outline,
      title: student ? 'Studies' : 'Work',
      children: [
        if (o == null && member.city == null)
          const _Empty('Not added yet. Tap edit to add.')
        else ...[
          if (o != null) _Field('Occupation', o.label),
          _Field('City', member.city),
          if (o != null && o.isWorking) ...[
            _Field('Organisation', member.orgName),
            _Field('Role', member.jobRole),
          ],
          if (student) ...[
            _Field('Studying at', member.studyInstitution),
            _Field('Course', member.studyCourse),
            _Field('Year or class', member.studyYear?.toString()),
          ],
        ],
      ],
    );
  }
}

class _EducationCard extends StatelessWidget {
  final Member member;
  const _EducationCard({required this.member});

  @override
  Widget build(BuildContext context) {
    final q = member.highestQualification;
    return _Section(
      icon: Icons.workspace_premium_outlined,
      title: 'Education',
      children: [
        if (q == null)
          const _Empty('Not added yet. Tap edit to add.')
        else ...[
          _Field('Highest', q.label),
          _Field('Field', member.qualificationField),
          _Field('Institution', member.qualificationInstitution),
          _Field('Year', member.qualificationYear?.toString()),
        ],
      ],
    );
  }
}
