import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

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
  final note = await showDialog<String>(
    context: context,
    builder: (_) => _StatusDialog(status: status, explanation: explanation),
  );
  if (note == null) return false;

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
  final rounds = await showDialog<int>(
    context: context,
    builder: (_) => _RoundsDialog(name: member.fullName, current: current),
  );
  if (rounds == null) return false;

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

/// Asks who [member] married, then makes both of them grihastha and links
/// them, adding the spouse as a new devotee at the same centre if needed.
/// Returns true once saved.
Future<bool> promptAndMarkMarried(
  BuildContext context,
  WidgetRef ref,
  Member member,
) async {
  final answer = await showDialog<_MarriedAnswer>(
    context: context,
    builder: (_) => _MarriedDialog(member: member),
  );
  if (answer == null) return false;

  try {
    await markMarried(
      memberId: member.id,
      spouseId: answer.spouseId,
      spouseName: answer.spouseName,
      spousePhone: answer.spousePhone,
      marriedOn: answer.marriedOn,
    );
  } catch (e) {
    if (context.mounted) _snack(context, 'Error: $e', error: true);
    return false;
  }
  invalidateMemberCaches(ref);
  if (context.mounted) {
    _snack(context, '${member.fullName} is now grihastha');
  }
  return true;
}

class _MarriedAnswer {
  final String? spouseId;
  final String? spouseName;
  final String? spousePhone;
  final DateTime? marriedOn;
  const _MarriedAnswer({
    this.spouseId,
    this.spouseName,
    this.spousePhone,
    this.marriedOn,
  });
}

// These dialogs own their text controllers. Disposing a controller as soon as
// showDialog returns is too early: the dialog is still on screen, animating
// out, and the app freezes when it rebuilds with a disposed controller.

/// Confirms a status change. Pops the reason (empty if none was typed), or
/// null when cancelled.
class _StatusDialog extends StatefulWidget {
  final MemberStatus status;
  final String explanation;

  const _StatusDialog({required this.status, required this.explanation});

  @override
  State<_StatusDialog> createState() => _StatusDialogState();
}

class _StatusDialogState extends State<_StatusDialog> {
  final _note = TextEditingController();

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final label = widget.status.label.toLowerCase();
    return AlertDialog(
      scrollable: true,
      title: Text('Set as $label?'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(widget.explanation),
          if (widget.status != MemberStatus.active) ...[
            const SizedBox(height: 16),
            TextField(
              controller: _note,
              decoration: const InputDecoration(
                hintText: 'Reason (optional), e.g. moved to Pune',
              ),
            ),
          ],
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        TextButton(
          onPressed: () => Navigator.pop(context, _note.text.trim()),
          child: Text('Set as $label'),
        ),
      ],
    );
  }
}

/// Asks for a devotee's daily rounds. Pops the number, or null when
/// cancelled.
class _RoundsDialog extends StatefulWidget {
  final String name;
  final int? current;

  const _RoundsDialog({required this.name, this.current});

  @override
  State<_RoundsDialog> createState() => _RoundsDialogState();
}

class _RoundsDialogState extends State<_RoundsDialog> {
  final _formKey = GlobalKey<FormState>();
  late final _rounds =
      TextEditingController(text: widget.current?.toString() ?? '');

  @override
  void dispose() {
    _rounds.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Update rounds'),
      content: Form(
        key: _formKey,
        child: TextFormField(
          controller: _rounds,
          autofocus: true,
          keyboardType: TextInputType.number,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          decoration: InputDecoration(
            labelText: 'Rounds ${widget.name} chants daily',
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
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        TextButton(
          onPressed: () {
            if (_formKey.currentState!.validate()) {
              Navigator.pop(context, int.parse(_rounds.text.trim()));
            }
          },
          child: const Text('Save'),
        ),
      ],
    );
  }
}

/// Asks for the spouse (new, or a devotee already at the same centre) and an
/// optional wedding date. Pops a [_MarriedAnswer], or null when cancelled.
class _MarriedDialog extends ConsumerStatefulWidget {
  final Member member;
  const _MarriedDialog({required this.member});

  @override
  ConsumerState<_MarriedDialog> createState() => _MarriedDialogState();
}

class _MarriedDialogState extends ConsumerState<_MarriedDialog> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _phone = TextEditingController();
  bool _addNew = true;
  String? _spouseId;
  DateTime? _marriedOn;

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _marriedOn ?? now,
      firstDate: DateTime(now.year - 10),
      lastDate: now,
    );
    if (picked != null) setState(() => _marriedOn = picked);
  }

  @override
  Widget build(BuildContext context) {
    final candidates = (ref
                .watch(membersListProvider((
                  locationId: widget.member.locationId,
                  includeInactive: false,
                )))
                .value ??
            const <Member>[])
        .where((m) => m.id != widget.member.id && m.spouseMemberId == null)
        .toList();

    return AlertDialog(
      scrollable: true,
      title: const Text('Mark as married'),
      content: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${widget.member.fullName} and their spouse will both be '
              'grihastha, linked to each other, at this centre. '
              'Attendance history stays as it is.',
            ),
            const SizedBox(height: 16),
            SegmentedButton<bool>(
              segments: const [
                ButtonSegment(value: true, label: Text('Add spouse')),
                ButtonSegment(value: false, label: Text('Already a devotee')),
              ],
              selected: {_addNew},
              onSelectionChanged: (v) => setState(() => _addNew = v.first),
            ),
            const SizedBox(height: 12),
            if (_addNew) ...[
              TextFormField(
                controller: _name,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(labelText: "Spouse's name"),
                validator: (v) =>
                    (v == null || v.trim().isEmpty) ? 'Enter a name' : null,
              ),
              const SizedBox(height: 8),
              TextFormField(
                controller: _phone,
                keyboardType: TextInputType.phone,
                decoration:
                    const InputDecoration(labelText: 'Phone (optional)'),
              ),
            ] else
              DropdownButtonFormField<String>(
                isExpanded: true,
                initialValue: _spouseId,
                decoration: const InputDecoration(labelText: 'Spouse'),
                items: [
                  for (final m in candidates)
                    DropdownMenuItem(value: m.id, child: Text(m.fullName)),
                ],
                onChanged: (v) => setState(() => _spouseId = v),
                validator: (v) => v == null
                    ? (candidates.isEmpty
                        ? 'No unlinked devotee at this centre'
                        : 'Pick the spouse')
                    : null,
              ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: _pickDate,
              icon: const Icon(Icons.event_outlined),
              label: Text(_marriedOn == null
                  ? 'Wedding date (optional)'
                  : 'Married on ${DateFormat.yMMMd().format(_marriedOn!)}'),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        TextButton(
          onPressed: () {
            if (!_formKey.currentState!.validate()) return;
            final phone = _phone.text.trim();
            Navigator.pop(
              context,
              _addNew
                  ? _MarriedAnswer(
                      spouseName: _name.text.trim(),
                      spousePhone: phone.isEmpty ? null : phone,
                      marriedOn: _marriedOn,
                    )
                  : _MarriedAnswer(spouseId: _spouseId, marriedOn: _marriedOn),
            );
          },
          child: const Text('Save'),
        ),
      ],
    );
  }
}
