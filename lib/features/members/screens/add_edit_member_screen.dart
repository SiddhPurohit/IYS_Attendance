import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../core/models/member.dart';
import '../../../core/providers/auth_provider.dart';
import '../../../core/theme/app_theme.dart';
import '../../dashboard/providers/dashboard_provider.dart';
import '../providers/members_provider.dart';
import '../widgets/member_actions.dart';

class AddEditMemberScreen extends ConsumerStatefulWidget {
  final String? memberId;

  /// Pre-selects a location in the dropdown when adding a new member as
  /// super admin (e.g. arriving from a location-filtered members list).
  final String? initialLocationId;

  const AddEditMemberScreen({super.key, this.memberId, this.initialLocationId});

  bool get isEditing => memberId != null;

  @override
  ConsumerState<AddEditMemberScreen> createState() =>
      _AddEditMemberScreenState();
}

class _AddEditMemberScreenState extends ConsumerState<AddEditMemberScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _phoneController = TextEditingController();
  final _emailController = TextEditingController();
  final _roundsController = TextEditingController();
  final _orgController = TextEditingController();
  final _roleController = TextEditingController();
  final _workCityController = TextEditingController();
  final _institutionController = TextEditingController();
  final _courseController = TextEditingController();
  final _studyYearController = TextEditingController();
  final _qualFieldController = TextEditingController();
  final _qualInstitutionController = TextEditingController();
  final _qualYearController = TextEditingController();
  final _notesController = TextEditingController();
  DevoteeType _devoteeType = DevoteeType.youth;
  OccupationStatus? _occupation;
  QualificationLevel? _qualification;
  // Rounds as loaded, so a save only records a chanting update on a change.
  int? _savedRounds;
  // Spouse link (grihastha only), and the link as loaded.
  String? _spouseId;
  String? _savedSpouseId;
  DateTime? _dob;
  // Defaults to today for a new devotee; overwritten with the stored
  // value when editing an existing one.
  DateTime _joinedOn = DateTime.now();
  bool _saving = false;
  bool _dobMissing = false;
  final _dobKey = GlobalKey();
  // Set once a new devotee is stored, so that trying again after a later step
  // failed (spouse or rounds) finishes the same devotee, not a second one.
  String? _addedId;
  bool _loaded = false;
  late String? _selectedLocationId = widget.initialLocationId;
  // The member's actual location when editing — the location dropdown is
  // hidden in edit mode, so this is what we use for cache invalidation and
  // for knowing which location's list to refresh.
  String? _memberLocationId;

  @override
  void dispose() {
    _nameController.dispose();
    _phoneController.dispose();
    _emailController.dispose();
    for (final c in [
      _roundsController,
      _orgController,
      _roleController,
      _workCityController,
      _institutionController,
      _courseController,
      _studyYearController,
      _qualFieldController,
      _qualInstitutionController,
      _qualYearController,
      _notesController,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final title = widget.isEditing ? 'Edit Devotee' : 'Add Devotee';

    // If editing, load existing data
    if (widget.isEditing && !_loaded) {
      final memberAsync = ref.watch(memberByIdProvider(widget.memberId!));
      final roundsAsync =
          ref.watch(chantingHistoryProvider(widget.memberId!));
      if (roundsAsync.isLoading) {
        return Scaffold(
          appBar: AppBar(title: Text(title)),
          body: const Center(child: CircularProgressIndicator()),
        );
      }
      return memberAsync.when(
        data: (member) {
          if (member != null && !_loaded) {
            final history = roundsAsync.value ?? const <ChantingUpdate>[];
            _savedRounds = history.isEmpty ? null : history.first.rounds;
            _roundsController.text = _savedRounds?.toString() ?? '';
            _devoteeType = member.devoteeType;
            _occupation = member.occupationStatus;
            _qualification = member.highestQualification;
            _orgController.text = member.orgName ?? '';
            _roleController.text = member.jobRole ?? '';
            _workCityController.text = member.workCity ?? '';
            _institutionController.text = member.studyInstitution ?? '';
            _courseController.text = member.studyCourse ?? '';
            _studyYearController.text = member.studyYear?.toString() ?? '';
            _qualFieldController.text = member.qualificationField ?? '';
            _qualInstitutionController.text =
                member.qualificationInstitution ?? '';
            _qualYearController.text =
                member.qualificationYear?.toString() ?? '';
            _notesController.text = member.notes ?? '';
            _spouseId = member.spouseMemberId;
            _savedSpouseId = member.spouseMemberId;
            _nameController.text = member.fullName;
            _phoneController.text = member.phone ?? '';
            _emailController.text = member.email ?? '';
            _dob = member.dob;
            _joinedOn = member.joinedOn;
            _memberLocationId = member.locationId;
            _loaded = true;
          }
          return _buildForm(context, title);
        },
        loading: () => Scaffold(
          appBar: AppBar(title: Text(title)),
          body: const Center(child: CircularProgressIndicator()),
        ),
        error: (e, _) => Scaffold(
          appBar: AppBar(title: Text(title)),
          body: Center(child: Text('Error: $e')),
        ),
      );
    }

    return _buildForm(context, title);
  }

  /// Returns to whichever screen opened the editor (Manage Devotees, the
  /// dashboard, or a devotee's detail page). Falls back to the list when
  /// there is nothing to pop — e.g. the edit URL was opened directly.
  void _leave(bool isSuperAdmin) {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go(isSuperAdmin ? '/dashboard/members' : '/admin/members');
    }
  }

  Widget _buildForm(BuildContext context, String title) {
    final profileAsync = ref.watch(currentProfileProvider);
    final profile = profileAsync.asData?.value;
    final isSuperAdmin = profile?.isSuperAdmin ?? false;
    final accessibleAsync = ref.watch(accessibleLocationsProvider);
    final accessible = accessibleAsync.value ?? const [];

    // The location is only a choice when this admin holds more than one.
    // With exactly one there is nothing to ask, so it's assigned silently.
    if (!widget.isEditing &&
        _selectedLocationId == null &&
        accessible.length == 1) {
      _selectedLocationId = accessible.first.id;
    }
    final showLocationPicker =
        !widget.isEditing && _addedId == null && accessible.length > 1;

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => _leave(isSuperAdmin),
        ),
        title: Text(title),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 500),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _sectionHeader(context, 'Basic details'),
                // Full name (required)
                Text(
                  'Full Name *',
                  style: Theme.of(context).textTheme.labelLarge,
                ),
                const SizedBox(height: 8),
                TextFormField(
                  controller: _nameController,
                  // Autocorrect turns devotee names into English words.
                  autocorrect: false,
                  textCapitalization: TextCapitalization.words,
                  decoration: const InputDecoration(
                    hintText: 'Enter full name',
                    prefixIcon: Icon(Icons.person_outline),
                  ),
                  validator: (v) {
                    if (v == null || v.trim().isEmpty) {
                      return 'Name is required';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 24),

                if (showLocationPicker) ...[
                  Text(
                    'Location *',
                    style: Theme.of(context).textTheme.labelLarge,
                  ),
                  const SizedBox(height: 8),
                  accessibleAsync.when(
                    data: (locations) => DropdownButtonFormField<String>(
                      isExpanded: true,
                      initialValue: _selectedLocationId,
                      decoration: const InputDecoration(
                        hintText: 'Select location',
                        prefixIcon: Icon(Icons.location_on_outlined),
                      ),
                      items: locations
                          .map(
                            (loc) => DropdownMenuItem<String>(
                              value: loc.id,
                              child: Text(loc.name),
                            ),
                          )
                          .toList(),
                      onChanged: (value) {
                        setState(() => _selectedLocationId = value);
                      },
                      validator: (value) {
                        if (value == null || value.isEmpty) {
                          return 'Location is required';
                        }
                        return null;
                      },
                    ),
                    loading: () => const LinearProgressIndicator(),
                    error: (e, _) => Text('Error loading locations: $e'),
                  ),
                  const SizedBox(height: 24),
                ],

                // Date of birth (required)
                Text(
                  'Date of Birth *',
                  style: Theme.of(context).textTheme.labelLarge,
                ),
                const SizedBox(height: 8),
                InkWell(
                  key: _dobKey,
                  onTap: () async {
                    final picked = await showDatePicker(
                      context: context,
                      initialDate: _dob ?? DateTime(2005),
                      firstDate: DateTime(1920),
                      lastDate: DateTime.now(),
                      builder: (context, child) {
                        return Theme(
                          data: Theme.of(context).copyWith(
                            colorScheme:
                                Theme.of(context).colorScheme.copyWith(
                                      primary: AppColors.saffron,
                                    ),
                          ),
                          child: child!,
                        );
                      },
                    );
                    if (picked != null) {
                      setState(() {
                        _dob = picked;
                        _dobMissing = false;
                      });
                    }
                  },
                  child: InputDecorator(
                    decoration: InputDecoration(
                      prefixIcon: const Icon(Icons.cake_outlined),
                      hintText: 'Select date of birth',
                      errorText:
                          _dobMissing ? 'Date of birth is required' : null,
                    ),
                    child: Text(
                      _dob != null
                          ? DateFormat('d MMMM yyyy').format(_dob!)
                          : 'Not set',
                      style: _dob != null
                          ? Theme.of(context).textTheme.bodyLarge
                          : Theme.of(context).textTheme.bodyLarge?.copyWith(
                                color: AppColors.onSurfaceVariant.withValues(alpha: 0.6),
                              ),
                    ),
                  ),
                ),
                const SizedBox(height: 24),

                // Joining date (required, defaults to today)
                Text(
                  'Joining Date *',
                  style: Theme.of(context).textTheme.labelLarge,
                ),
                const SizedBox(height: 4),
                Text(
                  'Sessions before this date are not counted in their attendance.',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: AppColors.onSurfaceVariant,
                      ),
                ),
                const SizedBox(height: 8),
                InkWell(
                  onTap: () async {
                    final picked = await showDatePicker(
                      context: context,
                      initialDate: _joinedOn,
                      firstDate: DateTime(1970),
                      lastDate: DateTime.now(),
                      builder: (context, child) {
                        return Theme(
                          data: Theme.of(context).copyWith(
                            colorScheme:
                                Theme.of(context).colorScheme.copyWith(
                                      primary: AppColors.saffron,
                                    ),
                          ),
                          child: child!,
                        );
                      },
                    );
                    if (picked != null) {
                      setState(() => _joinedOn = picked);
                    }
                  },
                  child: InputDecorator(
                    decoration: const InputDecoration(
                      prefixIcon: Icon(Icons.event_available_outlined),
                    ),
                    child: Text(
                      DateFormat('d MMMM yyyy').format(_joinedOn),
                      style: Theme.of(context).textTheme.bodyLarge,
                    ),
                  ),
                ),
                const SizedBox(height: 24),

                // Phone (required)
                Text(
                  'Phone *',
                  style: Theme.of(context).textTheme.labelLarge,
                ),
                const SizedBox(height: 8),
                TextFormField(
                  controller: _phoneController,
                  keyboardType: TextInputType.phone,
                  decoration: const InputDecoration(
                    hintText: 'Phone number',
                    prefixIcon: Icon(Icons.phone_outlined),
                  ),
                  validator: (v) {
                    if (v == null || v.trim().isEmpty) {
                      return 'Phone is required';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 24),

                // Email (optional)
                Text(
                  'Email',
                  style: Theme.of(context).textTheme.labelLarge,
                ),
                const SizedBox(height: 8),
                TextFormField(
                  controller: _emailController,
                  autocorrect: false,
                  keyboardType: TextInputType.emailAddress,
                  decoration: const InputDecoration(
                    hintText: 'Email address',
                    prefixIcon: Icon(Icons.email_outlined),
                  ),
                  validator: (v) {
                    if (v != null && v.isNotEmpty && !v.contains('@')) {
                      return 'Enter a valid email';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 24),

                ..._buildProfileFields(context),
                const SizedBox(height: 40),

                // Save button
                SizedBox(
                  width: double.infinity,
                  height: 56,
                  child: ElevatedButton(
                    onPressed: _saving ? null : _save,
                    child: _saving
                        ? const SizedBox(
                            width: 24,
                            height: 24,
                            child: CircularProgressIndicator(
                              strokeWidth: 2.5,
                              color: Colors.white,
                            ),
                          )
                        : Text(widget.isEditing ? 'Update' : 'Add Devotee'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  String? _text(TextEditingController c) {
    final v = c.text.trim();
    return v.isEmpty ? null : v;
  }

  MemberProfileInput _profileInput() => MemberProfileInput(
        devoteeType: _devoteeType,
        notes: _text(_notesController),
        occupationStatus: _occupation,
        orgName: _text(_orgController),
        jobRole: _text(_roleController),
        workCity: _text(_workCityController),
        studyInstitution: _text(_institutionController),
        studyCourse: _text(_courseController),
        studyYear: int.tryParse(_studyYearController.text.trim()),
        highestQualification: _qualification,
        qualificationField:
            _qualification == null ? null : _text(_qualFieldController),
        qualificationInstitution:
            _qualification == null ? null : _text(_qualInstitutionController),
        qualificationYear: _qualification == null
            ? null
            : int.tryParse(_qualYearController.text.trim()),
      );

  Widget _label(BuildContext context, String text) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Text(text, style: Theme.of(context).textTheme.labelLarge),
      );

  Widget _field(
    TextEditingController controller,
    String hint, {
    IconData? icon,
    bool number = false,
    String? Function(String?)? validator,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: TextFormField(
        controller: controller,
        // These hold names of companies, colleges and places.
        autocorrect: false,
        keyboardType: number ? TextInputType.number : TextInputType.text,
        textCapitalization:
            number ? TextCapitalization.none : TextCapitalization.words,
        decoration: InputDecoration(
          hintText: hint,
          prefixIcon: icon == null ? null : Icon(icon),
        ),
        validator: validator,
      ),
    );
  }

  String? Function(String?) _intRange(int min, int max, String what) =>
      (v) {
        if (v == null || v.trim().isEmpty) return null;
        final n = int.tryParse(v.trim());
        if (n == null || n < min || n > max) {
          return '$what must be between $min and $max';
        }
        return null;
      };

  Widget _sectionHeader(BuildContext context, String text) => Padding(
        padding: const EdgeInsets.only(top: 8, bottom: 16),
        child: Row(
          children: [
            Flexible(
              child: Text(
                text,
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      color: AppColors.teal,
                      fontWeight: FontWeight.w700,
                    ),
              ),
            ),
            const SizedBox(width: 12),
            const Expanded(child: Divider()),
          ],
        ),
      );

  /// Picks the devotee's spouse among grihastha devotees at the same
  /// location. Saving links both of them to each other.
  List<Widget> _buildSpouseField(BuildContext context) {
    final locationId = widget.isEditing ? _memberLocationId : _selectedLocationId;
    if (locationId == null || locationId.isEmpty) {
      return [
        _label(context, 'Spouse'),
        const Text('Choose a location first.'),
        const SizedBox(height: 24),
      ];
    }
    final candidatesAsync = ref.watch(
      membersListProvider((locationId: locationId, includeInactive: true)),
    );
    final candidates = (candidatesAsync.value ?? const <Member>[])
        .where((m) =>
            m.id != widget.memberId &&
            m.devoteeType == DevoteeType.grihastha)
        .toList();
    // Keep a saved spouse selectable even if they've since moved location.
    final ids = {for (final m in candidates) m.id};
    final value = _spouseId != null && ids.contains(_spouseId) ? _spouseId : null;
    return [
      _label(context, 'Spouse'),
      DropdownButtonFormField<String?>(
        isExpanded: true,
        initialValue: value,
        decoration: const InputDecoration(
          hintText: 'Not linked',
          prefixIcon: Icon(Icons.favorite_border),
        ),
        items: [
          const DropdownMenuItem(value: null, child: Text('Not linked')),
          for (final m in candidates)
            DropdownMenuItem(value: m.id, child: Text(m.fullName)),
        ],
        onChanged: (v) => setState(() => _spouseId = v),
      ),
      if (candidates.isEmpty)
        const Padding(
          padding: EdgeInsets.only(top: 6),
          child: Text(
            'Add the spouse as a grihastha devotee first, then link them here.',
            style: TextStyle(fontSize: 12, color: AppColors.onSurfaceVariant),
          ),
        ),
      const SizedBox(height: 24),
    ];
  }

  /// Type, chanting, work or study, education and notes. All optional, so
  /// an admin can add a devotee quickly and fill these in over time.
  List<Widget> _buildProfileFields(BuildContext context) {
    final working = _occupation?.isWorking ?? false;
    final student = _occupation == OccupationStatus.student;
    return [
      _sectionHeader(context, 'Devotee type and chanting'),
      _label(context, 'Type'),
      SegmentedButton<DevoteeType>(
        segments: [
          for (final t in DevoteeType.values)
            ButtonSegment(value: t, label: Text(t.label)),
        ],
        selected: {_devoteeType},
        onSelectionChanged: (v) => setState(() => _devoteeType = v.first),
      ),
      const SizedBox(height: 24),
      if (_devoteeType == DevoteeType.grihastha) ..._buildSpouseField(context),

      _label(context, 'Rounds chanted daily'),
      _field(
        _roundsController,
        'e.g. 16',
        icon: Icons.self_improvement_outlined,
        number: true,
        validator: (v) {
          // Rounds are a history, so the last entry can't be blanked out.
          if (_savedRounds != null && (v == null || v.trim().isEmpty)) {
            return 'Enter 0 if they have stopped chanting';
          }
          return _intRange(0, 64, 'Rounds')(v);
        },
      ),
      const SizedBox(height: 8),

      _sectionHeader(context, 'Work or study'),
      _label(context, 'Occupation'),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final o in OccupationStatus.values)
            ChoiceChip(
              label: Text(o.label),
              selected: _occupation == o,
              selectedColor: AppColors.saffron.withValues(alpha: 0.2),
              onSelected: (on) => setState(() => _occupation = on ? o : null),
            ),
        ],
      ),
      const SizedBox(height: 16),
      if (working) ...[
        _field(_orgController, 'Company or organisation',
            icon: Icons.business_outlined),
        _field(_roleController, 'Role or designation',
            icon: Icons.badge_outlined),
        _field(_workCityController, 'Work location (city or area)',
            icon: Icons.place_outlined),
      ],
      if (student) ...[
        _field(_institutionController, 'College or school',
            icon: Icons.school_outlined),
        _field(_courseController, 'Course (e.g. BE Computer, or School)',
            icon: Icons.menu_book_outlined),
        _field(_studyYearController, 'Year or class (1 to 12)',
            icon: Icons.format_list_numbered, number: true,
            validator: _intRange(1, 12, 'Year')),
      ],
      const SizedBox(height: 8),

      _sectionHeader(context, 'Education'),
      _label(context, 'Highest qualification completed'),
      DropdownButtonFormField<QualificationLevel?>(
        isExpanded: true,
        initialValue: _qualification,
        decoration: const InputDecoration(
          hintText: 'Select',
          prefixIcon: Icon(Icons.workspace_premium_outlined),
        ),
        items: [
          const DropdownMenuItem(value: null, child: Text('Not set')),
          for (final q in QualificationLevel.values)
            DropdownMenuItem(value: q, child: Text(q.label)),
        ],
        onChanged: (v) => setState(() => _qualification = v),
      ),
      const SizedBox(height: 16),
      if (_qualification != null) ...[
        _field(_qualFieldController, 'Field (e.g. Commerce, IT)'),
        _field(_qualInstitutionController, 'Institution'),
        _field(_qualYearController, 'Year completed', number: true,
            validator: _intRange(1950, 2100, 'Year')),
      ],

      _sectionHeader(context, 'Notes'),
      TextFormField(
        controller: _notesController,
        maxLines: 3,
        decoration: const InputDecoration(hintText: 'Anything else to remember'),
      ),
    ];
  }

  Future<void> _save() async {
    final invalid = _formKey.currentState!.validateGranularly();
    setState(() => _dobMissing = _dob == null);
    if (invalid.isNotEmpty || _dobMissing) {
      // The Save button is far below most fields, so bring the first problem
      // into view. Name is the only field above the date of birth that can
      // be wrong together with it.
      final nameMissing = _nameController.text.trim().isEmpty;
      final target = _dobMissing && !nameMissing
          ? _dobKey.currentContext
          : invalid.first.context;
      if (target != null) {
        Scrollable.ensureVisible(
          target,
          alignment: 0.2,
          duration: const Duration(milliseconds: 300),
        );
      }
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please check the highlighted fields'),
          backgroundColor: AppColors.error,
        ),
      );
      return;
    }

    setState(() => _saving = true);

    try {
      // When editing, the location dropdown is hidden — use the member's
      // actual location, not the (empty) dropdown selection. When adding,
      // _selectedLocationId is either what the admin picked or the single
      // location auto-assigned in _buildForm.
      final locationId = widget.isEditing
          ? (_memberLocationId ?? '')
          : (_selectedLocationId ?? '');

      final profile = _profileInput();
      final rounds = int.tryParse(_roundsController.text.trim());
      String memberId;

      final existingId = widget.memberId ?? _addedId;
      if (existingId != null) {
        memberId = existingId;
        await updateMember(
          memberId: existingId,
          fullName: _nameController.text.trim(),
          dob: _dob,
          phone: _phoneController.text.trim().isEmpty
              ? null
              : _phoneController.text.trim(),
          email: _emailController.text.trim().isEmpty
              ? null
              : _emailController.text.trim(),
          joinedOn: _joinedOn,
          profile: profile,
        );
      } else {
        memberId = await addMember(
          fullName: _nameController.text.trim(),
          dob: _dob,
          phone: _phoneController.text.trim().isEmpty
              ? null
              : _phoneController.text.trim(),
          email: _emailController.text.trim().isEmpty
              ? null
              : _emailController.text.trim(),
          locationId: locationId,
          joinedOn: _joinedOn,
          profile: profile,
        );
        _addedId = memberId;
      }

      final spouse =
          _devoteeType == DevoteeType.grihastha ? _spouseId : null;
      if (spouse != _savedSpouseId) {
        await setSpouse(memberId, spouse);
        _savedSpouseId = spouse;
      }

      if (rounds != null && rounds != _savedRounds) {
        await recordRounds(memberId: memberId, rounds: rounds);
        _savedRounds = rounds;
      }

      if (!mounted) return;

      // Invalidate every member/attendance/dashboard list that could be
      // showing this member, across all locations and filters, so the
      // change is reflected immediately everywhere (Manage Boys, Mark
      // Attendance, and the super admin dashboard).
      invalidateMemberCaches(ref);

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            widget.isEditing
                ? 'Devotee updated successfully!'
                : 'Devotee added successfully!',
          ),
          backgroundColor: AppColors.presentGreen,
        ),
      );

      _leave(ref.read(currentProfileProvider).value?.isSuperAdmin ?? false);
    } catch (e) {
      if (!mounted) return;
      if (_addedId != null) invalidateMemberCaches(ref);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            _addedId == null
                ? 'Error: $e'
                : 'The devotee was added, but not every detail was saved. '
                    'Tap Add Devotee to finish. ($e)',
          ),
          backgroundColor: AppColors.error,
        ),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }
}
