import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/models/member.dart';
import '../../../core/theme/app_theme.dart';
import '../../attendance/providers/attendance_provider.dart';
import '../../dashboard/providers/dashboard_provider.dart';
import '../providers/members_provider.dart';

/// Drops every cached list that shows devotees, so a change shows up at once
/// on Manage Devotees, Mark Attendance, the dashboard and the profile page.
void invalidateMemberCaches(WidgetRef ref) {
  ref.invalidate(membersListProvider);
  ref.invalidate(memberByIdProvider);
  ref.invalidate(memberDetailProvider);
  ref.invalidate(chantingHistoryProvider);
  ref.invalidate(followUpListProvider);
  ref.invalidate(activeMembersProvider);
  ref.invalidate(allActiveMembersProvider);
  ref.invalidate(memberCountByLocationProvider);
  ref.invalidate(memberSummaryProvider);
  // Roster changes shift each session's total member count too.
  ref.invalidate(locationSummaryProvider);
}

void _snack(BuildContext context, String text, {bool error = false}) {
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(
      content: Text(text),
      backgroundColor: error ? AppColors.error : AppColors.presentGreen,
    ),
  );
}

/// Asks to confirm, then moves [member] to [status]. Returns true once the
/// change is saved.
Future<bool> confirmAndSetStatus(
  BuildContext context,
  WidgetRef ref,
  Member member,
  MemberStatus status,
) async {
  final noteController = TextEditingController();
  final explanation = switch (status) {
    MemberStatus.active =>
      '${member.fullName} will be back on the attendance list.',
    MemberStatus.dormant =>
      '${member.fullName} will leave the attendance and follow-up lists. '
          'Their details and history stay, and you can make them active again.',
    MemberStatus.left =>
      '${member.fullName} will leave the attendance and follow-up lists. '
          'Their details and history stay.',
  };
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text('Set as ${status.label.toLowerCase()}?'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(explanation),
          if (status != MemberStatus.active) ...[
            const SizedBox(height: 16),
            TextField(
              controller: noteController,
              decoration: const InputDecoration(
                hintText: 'Reason (optional), e.g. moved to Pune',
              ),
            ),
          ],
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Cancel'),
        ),
        TextButton(
          onPressed: () => Navigator.pop(context, true),
          child: Text('Set as ${status.label.toLowerCase()}'),
        ),
      ],
    ),
  );
  final note = noteController.text.trim();
  noteController.dispose();
  if (confirmed != true) return false;

  try {
    await setMemberStatus(member.id, status, note: note.isEmpty ? null : note);
  } catch (e) {
    if (context.mounted) _snack(context, 'Error: $e', error: true);
    return false;
  }
  invalidateMemberCaches(ref);
  if (context.mounted) {
    _snack(context, '${member.fullName} set as ${status.label.toLowerCase()}');
  }
  return true;
}

/// Asks for today's rounds and records them. Returns true once saved.
Future<bool> promptAndRecordRounds(
  BuildContext context,
  WidgetRef ref,
  Member member, {
  int? current,
}) async {
  final controller = TextEditingController(text: current?.toString() ?? '');
  final formKey = GlobalKey<FormState>();
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('Update rounds'),
      content: Form(
        key: formKey,
        child: TextFormField(
          controller: controller,
          autofocus: true,
          keyboardType: TextInputType.number,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          decoration: InputDecoration(
            labelText: 'Rounds ${member.fullName} chants daily',
          ),
          validator: (v) {
            final n = int.tryParse(v?.trim() ?? '');
            if (n == null || n < 0 || n > 64) return 'Enter 0 to 64';
            return null;
          },
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Cancel'),
        ),
        TextButton(
          onPressed: () {
            if (formKey.currentState!.validate()) Navigator.pop(context, true);
          },
          child: const Text('Save'),
        ),
      ],
    ),
  );
  final rounds = int.tryParse(controller.text.trim());
  controller.dispose();
  if (confirmed != true || rounds == null) return false;

  try {
    await recordRounds(memberId: member.id, rounds: rounds);
  } catch (e) {
    if (context.mounted) _snack(context, 'Error: $e', error: true);
    return false;
  }
  ref.invalidate(chantingHistoryProvider(member.id));
  ref.invalidate(followUpListProvider);
  if (context.mounted) _snack(context, 'Rounds updated to $rounds');
  return true;
}
