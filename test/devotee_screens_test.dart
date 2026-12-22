import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:iys_attendance/core/models/location.dart';
import 'package:iys_attendance/core/models/member.dart';
import 'package:iys_attendance/core/models/profile.dart';
import 'package:iys_attendance/core/providers/auth_provider.dart';
import 'package:iys_attendance/features/dashboard/providers/dashboard_provider.dart';
import 'package:iys_attendance/features/members/providers/members_provider.dart';
import 'package:iys_attendance/features/members/screens/add_edit_member_screen.dart';
import 'package:iys_attendance/features/members/screens/follow_up_screen.dart';
import 'package:iys_attendance/features/members/widgets/member_profile_sections.dart';

final _admin = Profile(
  id: 'p1',
  fullName: 'Admin',
  role: 'admin',
  createdAt: DateTime(2025),
);

Member _member({
  String id = 'm1',
  String name = 'Arjun Das',
  MemberStatus status = MemberStatus.active,
  OccupationStatus? occupation,
  String? org,
  String? institution,
  QualificationLevel? qualification,
}) =>
    Member(
      id: id,
      fullName: name,
      phone: '9800000000',
      locationId: 'loc1',
      createdBy: 'p1',
      createdAt: DateTime(2025),
      joinedOn: DateTime(2025, 1, 5),
      status: status,
      statusChangedOn: DateTime(2026, 12, 1),
      statusNote: status == MemberStatus.active ? null : 'Moved to Pune',
      occupationStatus: occupation,
      orgName: org,
      studyInstitution: institution,
      highestQualification: qualification,
    );

Widget _wrap(Widget child, List<Override> overrides) => ProviderScope(
      overrides: overrides,
      child: MaterialApp(home: Scaffold(body: SingleChildScrollView(child: child))),
    );

void main() {
  group('Profile sections', () {
    testWidgets('shows status, rounds history, work and empty education',
        (tester) async {
      final m = _member(
        status: MemberStatus.dormant,
        occupation: OccupationStatus.working,
        org: 'Acme',
      );
      await tester.pumpWidget(_wrap(
        MemberProfileSections(member: m, routeBase: '/admin'),
        [
          chantingHistoryProvider(m.id).overrideWith((ref) async => [
                ChantingUpdate(
                    id: 'c2', rounds: 16, recordedOn: DateTime(2026, 12, 1)),
                ChantingUpdate(
                    id: 'c1', rounds: 8, recordedOn: DateTime(2026, 6, 1)),
              ]),
          locationNameProvider('loc1').overrideWith((ref) async => 'Mira Road'),
        ],
      ));
      await tester.pumpAndSettle();

      expect(find.text('Dormant'), findsOneWidget);
      expect(find.text('Mira Road'), findsOneWidget);
      expect(find.textContaining('Moved to Pune'), findsOneWidget);
      expect(find.text('16'), findsOneWidget);
      expect(find.textContaining('8 rounds'), findsOneWidget);
      expect(find.text('Acme'), findsOneWidget);
      expect(find.text('Education'), findsOneWidget);
      expect(find.text('Not added yet. Tap edit to add.'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('student shows study fields, not work fields', (tester) async {
      final m = _member(
        occupation: OccupationStatus.student,
        institution: 'SPIT',
        qualification: QualificationLevel.school,
      );
      await tester.pumpWidget(_wrap(
        MemberProfileSections(member: m, routeBase: '/admin'),
        [
          chantingHistoryProvider(m.id).overrideWith((ref) async => []),
          locationNameProvider('loc1').overrideWith((ref) async => 'Vasai'),
        ],
      ));
      await tester.pumpAndSettle();
      expect(find.text('Studies'), findsOneWidget);
      expect(find.text('SPIT'), findsOneWidget);
      expect(find.text('Organisation'), findsNothing);
      expect(find.text('Rounds not recorded yet.'), findsOneWidget);
    });
  });

  group('Follow-up list', () {
    final entries = [
      const FollowUpEntry(
          memberId: 'a',
          fullName: 'Arjun',
          phone: '1',
          locationName: 'Mira Road',
          devoteeType: DevoteeType.youth,
          currentRounds: 16,
          occupationStatus: OccupationStatus.student),
      const FollowUpEntry(
          memberId: 'b',
          fullName: 'Bhima',
          phone: '2',
          locationName: 'Vasai',
          devoteeType: DevoteeType.grihastha,
          currentRounds: 4),
      const FollowUpEntry(
          memberId: 'c',
          fullName: 'Chaitanya',
          locationName: 'Vasai',
          devoteeType: DevoteeType.youth),
    ];

    Future<void> pump(WidgetTester tester) async {
      await tester.pumpWidget(ProviderScope(
        overrides: [
          followUpListProvider.overrideWith((ref) async => entries),
          currentProfileProvider.overrideWith((ref) async => _admin),
        ],
        child: const MaterialApp(home: FollowUpScreen()),
      ));
      await tester.pumpAndSettle();
    }

    testWidgets('filters by location and rounds', (tester) async {
      await pump(tester);
      expect(find.text('3 active devotees'), findsOneWidget);

      await tester.tap(find.widgetWithText(FilterChip, 'Vasai'));
      await tester.pumpAndSettle();
      expect(find.text('2 active devotees'), findsOneWidget);

      await tester.tap(find.widgetWithText(FilterChip, 'Vasai'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('8+ rounds'));
      await tester.pumpAndSettle();
      expect(find.text('1 active devotees'), findsOneWidget);
      expect(find.text('Arjun'), findsOneWidget);
    });

    testWidgets('copies names and phones', (tester) async {
      String? copied;
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'Clipboard.setData') {
            copied = (call.arguments as Map)['text'] as String;
          }
          return null;
        },
      );
      await pump(tester);
      await tester.tap(find.widgetWithText(FilterChip, 'Grihastha'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Copy list'));
      await tester.pumpAndSettle();
      expect(copied, 'Bhima (Vasai): 2');
    });
  });

  group('Devotee form', () {
    testWidgets('shows work fields for working, study fields for student',
        (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.5;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(ProviderScope(
        overrides: [
          currentProfileProvider.overrideWith((ref) async => _admin),
          accessibleLocationsProvider.overrideWith((ref) async => [
                Location(id: 'loc1', name: 'Mira Road', createdAt: DateTime(2025)),
              ]),
          membersListProvider.overrideWith((ref, key) async => <Member>[]),
        ],
        child: const MaterialApp(home: AddEditMemberScreen()),
      ));
      await tester.pumpAndSettle();

      expect(find.text('Basic details'), findsOneWidget);
      expect(find.text('Company or organisation'), findsNothing);

      await tester.ensureVisible(find.text('Working'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Working'));
      await tester.pumpAndSettle();
      expect(find.text('Company or organisation'), findsOneWidget);
      expect(find.text('College or school'), findsNothing);

      await tester.tap(find.text('Student'));
      await tester.pumpAndSettle();
      expect(find.text('Company or organisation'), findsNothing);
      expect(find.text('College or school'), findsOneWidget);

      await tester.ensureVisible(find.text('Grihastha'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Grihastha'));
      await tester.pumpAndSettle();
      expect(find.text('Spouse'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
