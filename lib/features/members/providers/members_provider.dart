import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/models/member.dart';

final _client = Supabase.instance.client;

/// Fetches members, optionally filtered to one location.
/// Pass null (or empty) [params.locationId] to fetch across all accessible
/// locations (used by super admin's "All Locations" view). Active devotees
/// only, unless [params.includeInactive] is set to also list dormant and
/// left devotees (so they can be made active again).
final membersListProvider = FutureProvider.autoDispose.family<List<Member>,
    ({String? locationId, bool includeInactive})>((ref, params) async {
  var query = _client.from('members').select();
  if (!params.includeInactive) {
    query = query.eq('status', MemberStatus.active.value);
  }
  final locationId = params.locationId;
  if (locationId != null && locationId.isNotEmpty) {
    query = query.eq('location_id', locationId);
  }
  final response = await query.order('full_name', ascending: true);

  return (response as List).map((e) => Member.fromJson(e)).toList();
});

/// Fetches a single member by ID.
final memberByIdProvider =
    FutureProvider.autoDispose.family<Member?, String>((ref, memberId) async {
  final response = await _client
      .from('members')
      .select()
      .eq('id', memberId)
      .maybeSingle();

  if (response == null) return null;
  return Member.fromJson(response);
});

/// A devotee's rounds history, newest first. The first entry is their
/// current rounds.
final chantingHistoryProvider =
    FutureProvider.autoDispose.family<List<ChantingUpdate>, String>((ref, memberId) async {
  final response = await _client
      .from('chanting_updates')
      .select('id, rounds, recorded_on, note')
      .eq('member_id', memberId)
      .order('recorded_on', ascending: false);
  return (response as List).map((e) => ChantingUpdate.fromJson(e)).toList();
});

String _day(DateTime d) => d.toIso8601String().split('T').first;

/// Adds a new member and returns their id.
Future<String> addMember({
  required String fullName,
  DateTime? dob,
  String? phone,
  String? email,
  required String locationId,
  required DateTime joinedOn,
  MemberProfileInput profile = const MemberProfileInput(),
}) async {
  final userId = _client.auth.currentUser!.id;
  final row = await _client
      .from('members')
      .insert({
        'full_name': fullName,
        if (dob != null) 'dob': _day(dob),
        if (phone != null && phone.isNotEmpty) 'phone': phone,
        if (email != null && email.isNotEmpty) 'email': email,
        'location_id': locationId,
        'created_by': userId,
        'joined_on': _day(joinedOn),
        ...profile.toJson(),
      })
      .select('id')
      .single();
  return row['id'] as String;
}

/// Updates an existing member. Throws if no row was changed, e.g. the devotee
/// is at a location this admin doesn't hold.
Future<void> updateMember({
  required String memberId,
  required String fullName,
  DateTime? dob,
  String? phone,
  String? email,
  required DateTime joinedOn,
  required MemberProfileInput profile,
}) async {
  final rows = await _client.from('members').update({
    'full_name': fullName,
    'dob': dob == null ? null : _day(dob),
    'phone': phone,
    'email': email,
    'joined_on': _day(joinedOn),
    ...profile.toJson(),
  }).eq('id', memberId).select('id');
  if ((rows as List).isEmpty) {
    throw StateError('This devotee could not be updated.');
  }
}

/// Records today's rounds for a devotee. A second change on the same day
/// replaces the first rather than adding a row.
Future<void> recordRounds({
  required String memberId,
  required int rounds,
  String? note,
}) async {
  await _client.from('chanting_updates').upsert(
    {
      'member_id': memberId,
      'rounds': rounds,
      'recorded_on': _day(DateTime.now()),
      'note': note,
    },
    onConflict: 'member_id,recorded_on',
  );
}

/// Moves a devotee between active, dormant and left. Nothing is deleted:
/// their details and attendance history stay. The database stamps the date
/// of the change.
///
/// Throws if no row was changed (e.g. the devotee is at a location this
/// admin doesn't hold), so the caller never reports a change that didn't
/// happen.
Future<void> setMemberStatus(
  String memberId,
  MemberStatus status, {
  String? note,
}) async {
  final rows = await _client
      .from('members')
      .update({'status': status.value, 'status_note': note})
      .eq('id', memberId)
      .select('id');
  if ((rows as List).isEmpty) {
    throw StateError('This devotee could not be updated.');
  }
}

/// A row of the follow-up list: active devotees only, with what a follow-up
/// call needs at a glance.
class FollowUpEntry {
  final String memberId;
  final String fullName;
  final String? phone;
  final String locationName;
  final DevoteeType devoteeType;
  final int? currentRounds;
  final OccupationStatus? occupationStatus;

  const FollowUpEntry({
    required this.memberId,
    required this.fullName,
    this.phone,
    required this.locationName,
    required this.devoteeType,
    this.currentRounds,
    this.occupationStatus,
  });

  factory FollowUpEntry.fromJson(Map<String, dynamic> json) => FollowUpEntry(
        memberId: json['member_id'] as String,
        fullName: json['full_name'] as String,
        phone: json['phone'] as String?,
        locationName: json['location_name'] as String,
        devoteeType: DevoteeType.parse(json['devotee_type'] as String?),
        currentRounds: (json['current_rounds'] as num?)?.toInt(),
        occupationStatus:
            OccupationStatus.parse(json['occupation_status'] as String?),
      );
}

/// Active devotees across every location this user may see. Dormant and
/// left devotees never appear here. RLS narrows it to the admin's centres.
final followUpListProvider =
    FutureProvider.autoDispose<List<FollowUpEntry>>((ref) async {
  final response = await _client
      .from('followup_candidates')
      .select()
      .order('location_name', ascending: true)
      .order('full_name', ascending: true);
  return (response as List).map((e) => FollowUpEntry.fromJson(e)).toList();
});

/// Links two grihastha devotees as spouses, both ways, and clears any
/// earlier link either of them had. Pass null [spouseId] to remove the link.
Future<void> setSpouse(String memberId, String? spouseId) async {
  final current = await _client
      .from('members')
      .select('spouse_member_id')
      .eq('id', memberId)
      .maybeSingle();
  final oldSpouse = current?['spouse_member_id'] as String?;
  if (oldSpouse == spouseId) return;

  if (oldSpouse != null) {
    await _client
        .from('members')
        .update({'spouse_member_id': null})
        .eq('id', oldSpouse)
        .eq('spouse_member_id', memberId);
  }
  if (spouseId != null) {
    // The new spouse may have been linked to someone else; unlink that side.
    await _client
        .from('members')
        .update({'spouse_member_id': null})
        .eq('spouse_member_id', spouseId)
        .neq('id', memberId);
    await _client
        .from('members')
        .update({'spouse_member_id': memberId})
        .eq('id', spouseId);
  }
  await _client
      .from('members')
      .update({'spouse_member_id': spouseId})
      .eq('id', memberId);
}

/// Marks [memberId] as married in one step on the server: both devotees
/// become grihastha and are linked to each other. Pass [spouseId] to link a
/// devotee already in the app, or [spouseName] (and optionally
/// [spousePhone]) to add the spouse as a new devotee at the same centre.
/// Attendance history is untouched. Returns the spouse's id.
Future<String> markMarried({
  required String memberId,
  String? spouseId,
  String? spouseName,
  String? spousePhone,
  DateTime? marriedOn,
}) async {
  final id = await _client.rpc('mark_married', params: {
    'p_member': memberId,
    'p_spouse': spouseId,
    'p_spouse_name': spouseName,
    'p_spouse_phone': spousePhone,
    'p_married_on': marriedOn == null ? null : _day(marriedOn),
  });
  return id as String;
}
