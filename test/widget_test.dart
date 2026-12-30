import 'package:flutter_test/flutter_test.dart';
import 'package:iys_attendance/core/models/location.dart';
import 'package:iys_attendance/core/models/member.dart';
import 'package:iys_attendance/core/models/session.dart';

void main() {
  group('Model Serialization Tests', () {
    test('Location.fromJson creates valid Location', () {
      final json = {
        'id': 'loc-1',
        'name': 'Vasai',
        'created_at': '2025-01-01T00:00:00.000Z',
      };
      final location = Location.fromJson(json);
      expect(location.id, 'loc-1');
      expect(location.name, 'Vasai');
    });

    test('Member.fromJson creates valid Member', () {
      final json = {
        'id': 'mem-1',
        'full_name': 'Rohit Sharma',
        'dob': '2005-04-30T00:00:00.000Z',
        'phone': '9876543210',
        'email': 'rohit@example.com',
        'location_id': 'loc-1',
        'status': 'dormant',
        'devotee_type': 'grihastha',
        'occupation_status': 'working',
        'org_name': 'Acme',
        'study_year': 3,
        'created_by': 'user-1',
        'created_at': '2025-01-01T00:00:00.000Z',
        'joined_on': '2025-01-01',
      };
      final member = Member.fromJson(json);
      expect(member.id, 'mem-1');
      expect(member.fullName, 'Rohit Sharma');
      expect(member.status, MemberStatus.dormant);
      expect(member.isActive, false);
      expect(member.devoteeType, DevoteeType.grihastha);
      expect(member.occupationStatus, OccupationStatus.working);
      expect(member.studyYear, 3);
    });

    test('Member.fromJson defaults new fields for old rows', () {
      final member = Member.fromJson({
        'id': 'mem-2',
        'full_name': 'A',
        'location_id': 'loc-1',
        'created_by': 'user-1',
        'created_at': '2025-01-01T00:00:00.000Z',
        'joined_on': '2025-01-01',
      });
      expect(member.status, MemberStatus.active);
      expect(member.devoteeType, DevoteeType.youth);
      expect(member.occupationStatus, isNull);
      expect(member.marriedOn, isNull);
      expect(member.canMarkMarried, true);
    });

    test('Member.fromJson reads the marriage fields', () {
      final member = Member.fromJson({
        'id': 'mem-3',
        'full_name': 'Pritesh',
        'location_id': 'loc-1',
        'created_at': '2025-01-01T00:00:00.000Z',
        'joined_on': '2025-01-01',
        'devotee_type': 'grihastha',
        'spouse_member_id': 'mem-4',
        'married_on': '2026-12-01',
        'devotee_type_changed_on': '2026-12-30',
      });
      expect(member.marriedOn, DateTime(2026, 12, 1));
      expect(member.devoteeTypeChangedOn, DateTime(2026, 12, 30));
      expect(member.canMarkMarried, false);
    });

    test('MemberProfileInput clears fields that no longer apply', () {
      final json = const MemberProfileInput(
        occupationStatus: OccupationStatus.student,
        orgName: 'Old job',
        studyInstitution: 'SPIT',
        studyYear: 2,
      ).toJson();
      expect(json['org_name'], isNull);
      expect(json['study_institution'], 'SPIT');
      expect(json['occupation_status'], 'student');

      final working = const MemberProfileInput(
        occupationStatus: OccupationStatus.selfEmployed,
        orgName: 'Own shop',
        studyInstitution: 'Old college',
      ).toJson();
      expect(working['org_name'], 'Own shop');
      expect(working['study_institution'], isNull);
    });

    test('Location kind defaults to centre', () {
      final loc = Location.fromJson({
        'id': 'l', 'name': 'TVP group', 'kind': 'group',
        'created_at': '2025-01-01T00:00:00.000Z',
      });
      expect(loc.isGroup, true);
    });

    test('Session.fromJson creates valid Session', () {
      final json = {
        'id': 'sess-1',
        'location_id': 'loc-1',
        'session_date': '2025-01-05',
        'created_by': 'user-1',
        'created_at': '2025-01-01T00:00:00.000Z',
      };
      final session = Session.fromJson(json);
      expect(session.id, 'sess-1');
      expect(session.sessionDate, DateTime.parse('2025-01-05'));
    });
  });
}
