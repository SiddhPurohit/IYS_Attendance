/// Where a devotee stands with the programme. Dormant and left devotees keep
/// their records and history but are never marked or picked for follow-ups.
enum MemberStatus {
  active('active', 'Active'),
  dormant('dormant', 'Dormant'),
  left('left', 'Left');

  const MemberStatus(this.value, this.label);
  final String value;
  final String label;

  static MemberStatus parse(String? v) =>
      values.firstWhere((s) => s.value == v, orElse: () => MemberStatus.active);
}

enum DevoteeType {
  youth('youth', 'Youth'),
  grihastha('grihastha', 'Grihastha');

  const DevoteeType(this.value, this.label);
  final String value;
  final String label;

  static DevoteeType parse(String? v) =>
      values.firstWhere((t) => t.value == v, orElse: () => DevoteeType.youth);
}

enum OccupationStatus {
  student('student', 'Student'),
  working('working', 'Working'),
  selfEmployed('self_employed', 'Self-employed'),
  homemaker('homemaker', 'Homemaker'),
  notWorking('not_working', 'Not working'),
  retired('retired', 'Retired');

  const OccupationStatus(this.value, this.label);
  final String value;
  final String label;

  bool get isWorking => this == working || this == selfEmployed;

  static OccupationStatus? parse(String? v) {
    for (final o in values) {
      if (o.value == v) return o;
    }
    return null;
  }
}

enum QualificationLevel {
  school('school', 'School'),
  diploma('diploma', 'Diploma'),
  graduate('graduate', 'Graduate'),
  postgraduate('postgraduate', 'Postgraduate'),
  doctorate('doctorate', 'Doctorate'),
  professional('professional', 'Professional (CA, CS etc.)');

  const QualificationLevel(this.value, this.label);
  final String value;
  final String label;

  static QualificationLevel? parse(String? v) {
    for (final q in values) {
      if (q.value == v) return q;
    }
    return null;
  }
}

/// A devotee enrolled at a location.
class Member {
  final String id;
  final String fullName;
  final DateTime? dob;
  final String? phone;
  final String? email;
  final String locationId;
  final String? createdBy;
  final DateTime createdAt;

  /// The day this devotee started attending. Sessions before it do not
  /// count towards attendance. Defaults to today for new devotees.
  final DateTime joinedOn;

  final DevoteeType devoteeType;
  final MemberStatus status;
  final DateTime? statusChangedOn;
  final String? statusNote;
  final String? spouseMemberId;
  final String? notes;

  /// Day the type last changed (e.g. youth to grihastha). Set by the database.
  final DateTime? devoteeTypeChangedOn;

  /// Wedding date, if an admin entered it.
  final DateTime? marriedOn;

  // Work and education. Which of these apply depends on [occupationStatus].
  final OccupationStatus? occupationStatus;
  final String? orgName;
  final String? jobRole;
  final String? city;
  final String? studyInstitution;
  final String? studyCourse;
  final int? studyYear;
  final QualificationLevel? highestQualification;
  final String? qualificationField;
  final String? qualificationInstitution;
  final int? qualificationYear;

  const Member({
    required this.id,
    required this.fullName,
    this.dob,
    this.phone,
    this.email,
    required this.locationId,
    this.createdBy,
    required this.createdAt,
    required this.joinedOn,
    this.devoteeType = DevoteeType.youth,
    this.status = MemberStatus.active,
    this.statusChangedOn,
    this.statusNote,
    this.spouseMemberId,
    this.notes,
    this.devoteeTypeChangedOn,
    this.marriedOn,
    this.occupationStatus,
    this.orgName,
    this.jobRole,
    this.city,
    this.studyInstitution,
    this.studyCourse,
    this.studyYear,
    this.highestQualification,
    this.qualificationField,
    this.qualificationInstitution,
    this.qualificationYear,
  });

  bool get isActive => status == MemberStatus.active;

  /// A youth devotee with no spouse yet can be marked as married.
  bool get canMarkMarried =>
      devoteeType == DevoteeType.youth && spouseMemberId == null;

  static DateTime? _date(Object? v) =>
      v == null ? null : DateTime.parse(v as String);

  factory Member.fromJson(Map<String, dynamic> json) {
    return Member(
      id: json['id'] as String,
      fullName: json['full_name'] as String,
      dob: _date(json['dob']),
      phone: json['phone'] as String?,
      email: json['email'] as String?,
      locationId: json['location_id'] as String,
      createdBy: json['created_by'] as String?,
      createdAt: DateTime.parse(json['created_at'] as String),
      joinedOn: DateTime.parse(json['joined_on'] as String),
      devoteeType: DevoteeType.parse(json['devotee_type'] as String?),
      status: MemberStatus.parse(json['status'] as String?),
      statusChangedOn: _date(json['status_changed_on']),
      statusNote: json['status_note'] as String?,
      spouseMemberId: json['spouse_member_id'] as String?,
      notes: json['notes'] as String?,
      devoteeTypeChangedOn: _date(json['devotee_type_changed_on']),
      marriedOn: _date(json['married_on']),
      occupationStatus:
          OccupationStatus.parse(json['occupation_status'] as String?),
      orgName: json['org_name'] as String?,
      jobRole: json['job_role'] as String?,
      city: json['city'] as String?,
      studyInstitution: json['study_institution'] as String?,
      studyCourse: json['study_course'] as String?,
      studyYear: (json['study_year'] as num?)?.toInt(),
      highestQualification:
          QualificationLevel.parse(json['highest_qualification'] as String?),
      qualificationField: json['qualification_field'] as String?,
      qualificationInstitution: json['qualification_institution'] as String?,
      qualificationYear: (json['qualification_year'] as num?)?.toInt(),
    );
  }
}

/// The profile fields an admin edits on the devotee form, beyond name,
/// contact and dates. Kept as one value so the save functions stay short.
class MemberProfileInput {
  final DevoteeType devoteeType;
  final String? notes;
  final OccupationStatus? occupationStatus;
  final String? orgName;
  final String? jobRole;
  final String? city;
  final String? studyInstitution;
  final String? studyCourse;
  final int? studyYear;
  final QualificationLevel? highestQualification;
  final String? qualificationField;
  final String? qualificationInstitution;
  final int? qualificationYear;

  const MemberProfileInput({
    this.devoteeType = DevoteeType.youth,
    this.notes,
    this.occupationStatus,
    this.orgName,
    this.jobRole,
    this.city,
    this.studyInstitution,
    this.studyCourse,
    this.studyYear,
    this.highestQualification,
    this.qualificationField,
    this.qualificationInstitution,
    this.qualificationYear,
  });

  /// Column values to write. Work fields are cleared unless the devotee is
  /// working, and study fields unless they are a student, so a devotee who
  /// moves from college to a job doesn't keep stale college details.
  Map<String, dynamic> toJson() {
    final working = occupationStatus?.isWorking ?? false;
    final student = occupationStatus == OccupationStatus.student;
    return {
      'devotee_type': devoteeType.value,
      'notes': notes,
      'occupation_status': occupationStatus?.value,
      'org_name': working ? orgName : null,
      'job_role': working ? jobRole : null,
      'city': city,
      'study_institution': student ? studyInstitution : null,
      'study_course': student ? studyCourse : null,
      'study_year': student ? studyYear : null,
      'highest_qualification': highestQualification?.value,
      'qualification_field': qualificationField,
      'qualification_institution': qualificationInstitution,
      'qualification_year': qualificationYear,
    };
  }
}

/// One recorded change in a devotee's daily rounds.
class ChantingUpdate {
  final String id;
  final int rounds;
  final DateTime recordedOn;
  final String? note;

  const ChantingUpdate({
    required this.id,
    required this.rounds,
    required this.recordedOn,
    this.note,
  });

  factory ChantingUpdate.fromJson(Map<String, dynamic> json) => ChantingUpdate(
        id: json['id'] as String,
        rounds: (json['rounds'] as num).toInt(),
        recordedOn: DateTime.parse(json['recorded_on'] as String),
        note: json['note'] as String?,
      );
}
