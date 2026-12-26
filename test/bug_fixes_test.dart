import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:iys_attendance/core/models/location.dart';
import 'package:iys_attendance/core/models/member.dart';
import 'package:iys_attendance/core/models/profile.dart';
import 'package:iys_attendance/core/providers/auth_provider.dart';
import 'package:iys_attendance/features/attendance/providers/attendance_provider.dart';
import 'package:iys_attendance/features/attendance/screens/mark_attendance_screen.dart';
import 'package:iys_attendance/features/dashboard/providers/dashboard_provider.dart';
import 'package:iys_attendance/features/dashboard/widgets/location_bar_chart.dart';
import 'package:iys_attendance/features/members/providers/members_provider.dart';
import 'package:iys_attendance/features/members/screens/add_edit_member_screen.dart';
import 'package:iys_attendance/features/members/widgets/member_actions.dart';

final _admin = Profile(
  id: 'p1',
  fullName: 'Admin',
  role: 'admin',
  createdAt: DateTime(2025),
);

final _vasai = Location(id: 'loc1', name: 'Vasai', createdAt: DateTime(2025));

Member _member(String id, String name, {DateTime? dob, DateTime? joinedOn}) =>
    Member(
      id: id,
      fullName: name,
      phone: '9800000000',
      dob: dob,
      locationId: 'loc1',
      createdAt: DateTime(2025),
      joinedOn: joinedOn ?? DateTime(2025),
    );

void _usePhone(WidgetTester tester, Size size) {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  addTearDown(tester.view.reset);
}

void main() {
  group('Mark Attendance', () {
    late List<Member> roster;
    late Map<String, bool> marks;

    setUp(() {
      roster = [_member('a', 'Arjun'), _member('b', 'Bhima')];
      marks = {};
    });

    Widget app({required bool open}) => ProviderScope(
          overrides: [
            currentProfileProvider.overrideWith((ref) async => _admin),
            programCentresProvider.overrideWith((ref) async => [_vasai]),
            activeMembersProvider.overrideWith((ref, _) async => [...roster]),
            existingAttendanceForDateProvider
                .overrideWith((ref, _) async => {...marks}),
          ],
          child: MaterialApp(
            home: open ? const MarkAttendanceScreen() : const SizedBox(),
          ),
        );

    testWidgets('everyone starts present in an unmarked session',
        (tester) async {
      _usePhone(tester, const Size(402, 874));
      await tester.pumpWidget(app(open: true));
      await tester.pumpAndSettle();
      expect(find.text('2/2 present'), findsOneWidget);
    });

    testWidgets('a devotee without a mark in a marked session starts absent',
        (tester) async {
      _usePhone(tester, const Size(402, 874));
      marks = {'a': true};
      await tester.pumpWidget(app(open: true));
      await tester.pumpAndSettle();
      expect(find.text('1/2 present'), findsOneWidget);
      expect(find.text('Absent'), findsOneWidget);
    });

    testWidgets('reopening uses the latest roster and marks', (tester) async {
      _usePhone(tester, const Size(402, 874));
      await tester.pumpWidget(app(open: true));
      await tester.pumpAndSettle();
      await tester.pumpWidget(app(open: false));
      await tester.pumpAndSettle();

      roster.add(_member('c', 'Chaitanya'));
      marks = {'a': true, 'b': false, 'c': true};
      await tester.pumpWidget(app(open: true));
      await tester.pumpAndSettle();
      expect(find.text('2/3 present'), findsOneWidget);
    });

    testWidgets('date bar fits a narrow phone', (tester) async {
      _usePhone(tester, const Size(320, 640));
      await tester.pumpWidget(app(open: true));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('Change').hitTestable(), findsOneWidget);
    });
  });

  group('Devotee dialogs', () {
    Future<void> pump(
      WidgetTester tester,
      Future<bool> Function(BuildContext, WidgetRef) open,
    ) async {
      await tester.pumpWidget(ProviderScope(
        child: MaterialApp(
          home: Scaffold(
            body: Consumer(
              builder: (context, ref, _) => TextButton(
                onPressed: () => open(context, ref),
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      ));
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
    }

    testWidgets('rounds box closes cleanly', (tester) async {
      await pump(
        tester,
        (c, ref) => promptAndRecordRounds(c, ref, _member('a', 'Arjun')),
      );
      await tester.enterText(find.byType(TextFormField), '16');
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.byType(AlertDialog), findsNothing);
    });

    testWidgets('status box with a reason closes cleanly', (tester) async {
      await pump(
        tester,
        (c, ref) => confirmAndSetStatus(
            c, ref, _member('a', 'Arjun'), MemberStatus.dormant),
      );
      await tester.enterText(find.byType(TextField), 'Moved to Pune');
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.byType(AlertDialog), findsNothing);
    });
  });

  group('Devotee form', () {
    Future<void> pump(WidgetTester tester, {Member? member}) async {
      _usePhone(tester, const Size(402, 874));
      await tester.pumpWidget(ProviderScope(
        overrides: [
          currentProfileProvider.overrideWith((ref) async => _admin),
          accessibleLocationsProvider.overrideWith((ref) async => [_vasai]),
          memberByIdProvider.overrideWith((ref, _) async => member),
          chantingHistoryProvider.overrideWith((ref, _) async => [
                ChantingUpdate(
                    id: 'c', rounds: 16, recordedOn: DateTime(2026, 12, 1)),
              ]),
        ],
        child: MaterialApp(home: AddEditMemberScreen(memberId: member?.id)),
      ));
      await tester.pumpAndSettle();
    }

    testWidgets('dates open for older devotees', (tester) async {
      await pump(
        tester,
        member: _member('a', 'Arjun',
            dob: DateTime(1958, 5, 5), joinedOn: DateTime(1999, 2, 2)),
      );
      for (final date in ['5 May 1958', '2 February 1999']) {
        await tester.tap(find.text(date));
        await tester.pumpAndSettle();
        expect(find.byType(DatePickerDialog), findsOneWidget);
        await tester.tap(find.text('Cancel'));
        await tester.pumpAndSettle();
      }
      expect(tester.takeException(), isNull);
    });

    testWidgets('missing fields are brought into view', (tester) async {
      await pump(tester);
      await tester.ensureVisible(find.widgetWithText(ElevatedButton, 'Add Devotee'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(ElevatedButton, 'Add Devotee'));
      await tester.pumpAndSettle();
      expect(find.text('Name is required').hitTestable(), findsOneWidget);
      expect(find.text('Date of birth is required'), findsOneWidget);
    });

    testWidgets('recorded rounds cannot be silently blanked', (tester) async {
      await pump(tester, member: _member('a', 'Arjun', dob: DateTime(2000)));
      final rounds = find.widgetWithText(TextFormField, '16');
      await tester.ensureVisible(rounds);
      await tester.enterText(rounds, '');
      await tester.ensureVisible(find.text('Update'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Update'));
      await tester.pumpAndSettle();
      expect(find.text('Enter 0 if they have stopped chanting'), findsOneWidget);
    });
  });

  testWidgets('location chart names places with no sessions', (tester) async {
    await tester.pumpWidget(const MaterialApp(
      home: Scaffold(
        body: LocationBarChart(data: [
          {'locationName': 'Vasai', 'percentage': 60.0},
          {'locationName': 'Malad', 'percentage': null},
        ]),
      ),
    ));
    expect(find.text('No sessions yet: Malad'), findsOneWidget);
  });

  test('a devotee with no recorded creator still loads', () {
    final member = Member.fromJson({
      'id': 'm',
      'full_name': 'A',
      'location_id': 'loc1',
      'created_by': null,
      'created_at': '2026-01-01T00:00:00Z',
      'joined_on': '2026-01-01',
    });
    expect(member.createdBy, isNull);
  });
}
