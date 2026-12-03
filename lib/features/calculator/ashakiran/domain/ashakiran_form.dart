/// The New India Asha Kiran calculator's state and rules, ported from
/// `apps/calculator/templates/calculator/health/ashakiran.html` in the Django
/// project. Each piece names the JS it mirrors.
///
/// Nothing here prices anything: the server's `calculate_asha_kiran_premium`
/// does, riders and Optional Cover I included. These rules decide what the
/// form shows, what it refuses before asking, and what it sends.
library;

import 'dart:convert';

// --- What the page view injects (`health_ashakiran`) ---------------------------

/// A snapshot of the values `apps/calculator/views.py: health_ashakiran` puts
/// in the page from the database and `asha_kiran_service` (taken from the
/// dev DB through the Django shell on 2 Dec 2026). The app has no config API,
/// so these are copied here; the server still refuses anything it does not
/// sell.
class AshakiranConfig {
  const AshakiranConfig._();

  /// `zones` (`asha_kiran_service.ZONES`). The page selects "II".
  static const zones = <(String, String)>[
    ('I', 'Zone I'),
    ('II', 'Zone II'),
    ('III', 'Zone III'),
  ];
  static const defaultZone = 'II';

  /// `sum_insured_options()`: the sums `AshakiranRate` holds. The page
  /// selects 500000.
  static const sumInsuredOptions = <(String, String)>[
    ('200000', '₹2 Lakh'),
    ('300000', '₹3 Lakh'),
    ('500000', '₹5 Lakh'),
    ('800000', '₹8 Lakh'),
    ('1000000', '₹10 Lakh'),
    ('1200000', '₹12 Lakh'),
    ('1500000', '₹15 Lakh'),
  ];
  static const defaultSumInsured = '500000';

  /// `relationships` (`RELATIONSHIPS_COVERED`).
  static const relationships = <(String, String)>[
    ('spouse', 'Spouse'),
    ('daughter', 'Daughter'),
  ];

  /// `max_family_members` (`MAX_ADDITIONAL_MEMBERS`) and `max_daughters`.
  static const maxFamilyMembers = 4;
  static const maxDaughters = 3;

  /// `MAX_MEMBERS` in the page's script.
  static const maxMembers = maxFamilyMembers + 1;

  /// `max_members_message` (`MAX_MEMBERS_MESSAGE`).
  static const maxMembersMessage =
      'New India Asha Kiran covers at most 5 members: the Proposer, Spouse '
      'and up to 3 Daughters.';

  /// `no_girl_child_message` (`NO_GIRL_CHILD_MESSAGE`).
  static const noGirlChildMessage =
      'New India Asha Kiran is only for families with a girl child: add a '
      'Daughter, with gender Female.';

  /// `cataract_sums_insured` (`cataract_sums_insured()`), as strings like the
  /// page's `CATARACT_SUMS`.
  static const cataractSumsInsured = [
    '800000',
    '1000000',
    '1200000',
    '1500000',
  ];

  /// `cataract_sums_text`.
  static const cataractSumsText = '₹8, 10, 12 or 15 Lakh';

  /// `rider_order` (`health_riders.CATALOGUE_ORDER`): the order riders are
  /// sent in.
  static const riderOrder = [
    'critical_illness',
    'restoration',
    'deductible',
    'cb_protect',
    'enhanced_cataract',
    'day1_protection',
    'durable_medical',
    'pre_post',
    'maternity',
    'no_proportionate_deduction',
    'consumables',
    'cataract_revision',
    'modern_treatment',
  ];
}

/// `GENDER_OF`: a relationship that fixes the gender fills it in.
const ashakiranGenderOf = {
  'son': 'male',
  'father': 'male',
  'father_in_law': 'male',
  'daughter': 'female',
  'mother': 'female',
  'mother_in_law': 'female',
};

/// The gender select's options.
const ashakiranGenders = <(String, String)>[
  ('', 'Not given'),
  ('male', 'Male'),
  ('female', 'Female'),
];

const ashakiranProposerMissing = "Enter the proposer's date of birth or age.";

// --- Members -------------------------------------------------------------------

/// One member card (`memberRowTemplate`). The proposer's has no relationship.
class AshakiranMember {
  AshakiranMember(this.uid, {required this.isProposer, this.relationship = ''});

  /// Stable identity, so the server's answer can be matched back to the card.
  final String uid;
  final bool isProposer;
  String relationship;
  String name = '';
  String dob = '';
  String age = '';
  String gender = '';

  /// `row._riders`: the riders chosen, kept across the server's answers.
  final Set<String> riders = {};
}

class AshakiranForm {
  AshakiranForm({DateTime Function()? clock}) : _clock = clock ?? DateTime.now {
    policyStartDate = iso(_clock());
    // DOMContentLoaded: the proposer, then a Daughter (Asha Kiran needs a
    // girl child).
    addMember(isProposer: true);
    addMember(relationship: 'daughter');
  }

  final DateTime Function() _clock;
  int _seq = 0;

  String zone = AshakiranConfig.defaultZone;
  String sumInsured = AshakiranConfig.defaultSumInsured;
  late String policyStartDate;
  String cataractCover = 'no';

  final List<AshakiranMember> members = [];

  AshakiranMember get proposer => members.first;

  // ===========================================================================
  // Dates and ages
  // ===========================================================================

  static String iso(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-'
      '${d.month.toString().padLeft(2, '0')}-'
      '${d.day.toString().padLeft(2, '0')}';

  static DateTime? _parse(String v) {
    final m = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$').firstMatch(v);
    if (m == null) return null;
    return DateTime(int.parse(m[1]!), int.parse(m[2]!), int.parse(m[3]!));
  }

  /// `ageOn`: completed years on [onText], the engine's own rule (`age_on`);
  /// null when either date is missing or the age would be negative.
  static int? ageOn(String dobText, String onText) {
    final dob = _parse(dobText), on = _parse(onText);
    if (dob == null || on == null) return null;
    var age = on.year - dob.year;
    final before =
        on.month < dob.month || (on.month == dob.month && on.day < dob.day);
    if (before) age -= 1;
    return age >= 0 ? age : null;
  }

  /// `fillAgeFromDob`
  void _fillAgeFromDob(AshakiranMember m) {
    final age = m.dob.isNotEmpty ? ageOn(m.dob, policyStartDate) : null;
    m.age = age == null ? '' : '$age';
  }

  /// The date of birth's `input` listener: a date of birth fills the age.
  void setDob(AshakiranMember m, String value) {
    m.dob = value;
    _fillAgeFromDob(m);
  }

  /// The age's `input` listener: an age typed directly replaces the date.
  void setAge(AshakiranMember m, String value) {
    m.age = value;
    m.dob = '';
  }

  /// The start date's `change` listener (`refreshAgesFromDob`).
  void setPolicyStartDate(String value) {
    policyStartDate = value;
    for (final m in members) {
      if (m.dob.isNotEmpty) _fillAgeFromDob(m);
    }
  }

  // ===========================================================================
  // Roster
  // ===========================================================================

  bool get isFull => members.length >= AshakiranConfig.maxMembers;

  /// `countRelationship`
  int countRelationship(String value) =>
      members.where((m) => !m.isProposer && m.relationship == value).length;

  /// `addMember`. Returns the new member, or null when the roster is full.
  AshakiranMember? addMember({bool isProposer = false, String? relationship}) {
    if (isFull) return null;
    final member = AshakiranMember(
      'm${++_seq}',
      isProposer: isProposer,
      // A new member starts as a Daughter, never as a second Spouse; once
      // the Daughters are full, the only one left to add is the Spouse.
      relationship:
          isProposer
              ? ''
              : relationship ??
                  (countRelationship('daughter') < AshakiranConfig.maxDaughters
                      ? 'daughter'
                      : 'spouse'),
    );
    members.add(member);
    if (!isProposer) _fillGender(member);
    return member;
  }

  /// `removeMember`: never the proposer.
  void removeMember(AshakiranMember m) {
    if (m.isProposer) return;
    members.remove(m);
  }

  /// The relationship select's `change` listener.
  void setRelationship(AshakiranMember m, String value) {
    m.relationship = value;
    _fillGender(m);
  }

  /// `fillGender`
  void _fillGender(AshakiranMember m) {
    final fixed = ashakiranGenderOf[m.relationship];
    if (fixed != null) m.gender = fixed;
  }

  /// `syncRelationshipOptions`: whether [m]'s relationship list may offer
  /// [value]. One Spouse, and up to three Daughters.
  bool relationshipEnabled(AshakiranMember m, String value) {
    if (value == 'spouse') {
      final spouse =
          members
              .where((x) => !x.isProposer && x.relationship == 'spouse')
              .firstOrNull;
      return spouse == null || spouse == m;
    }
    if (value == 'daughter') {
      final full =
          countRelationship('daughter') >= AshakiranConfig.maxDaughters;
      return !full || m.relationship == 'daughter';
    }
    return true;
  }

  /// `renumberRows`: "Proposer", then "Family member 1", 2... as the engine
  /// names them in a refusal.
  String memberTitle(AshakiranMember m) =>
      m.isProposer ? 'Proposer' : 'Family member ${members.indexOf(m)}';

  /// The `memberCount` badge.
  String get memberCountText =>
      '${members.length} member${members.length == 1 ? '' : 's'}';

  /// `memberLimitNote` / `memberLimitReached`: only one shows.
  String get memberLimitText =>
      isFull
          ? AshakiranConfig.maxMembersMessage
          : 'Up to ${AshakiranConfig.maxMembers} members in total: the '
              'Proposer, one Spouse and up to ${AshakiranConfig.maxDaughters} '
              'Daughters.';

  // ===========================================================================
  // Cataract cover (Optional Cover I)
  // ===========================================================================

  /// `syncCataract`: offered only at some sums insured. A "Yes" chosen before
  /// is left for the server to untick.
  bool get cataractOffered =>
      AshakiranConfig.cataractSumsInsured.contains(sumInsured);

  String get cataractReason =>
      'Offered only for sum insured ${AshakiranConfig.cataractSumsText}.';

  // ===========================================================================
  // The request
  // ===========================================================================

  /// `memberEntry`: the date of birth when there is one (the server's age
  /// from it is the one that prices), otherwise the age.
  Map<String, dynamic> memberEntry(AshakiranMember m) {
    final dob = m.dob.trim(), age = m.age.trim(), gender = m.gender.trim();
    final riders = [
      for (final code in AshakiranConfig.riderOrder)
        if (m.riders.contains(code)) code,
    ];
    return {
      'name': m.name.trim(),
      if (dob.isNotEmpty) 'dob': dob else if (age.isNotEmpty) 'age': age,
      if (gender.isNotEmpty) 'gender': gender,
      if (riders.isNotEmpty) 'riders': riders,
    };
  }

  bool _hasEntry(AshakiranMember m) {
    final e = memberEntry(m);
    return e.containsKey('dob') || e.containsKey('age');
  }

  /// `sentRows`: the members the server prices, in its `members` order.
  List<AshakiranMember> get sentMembers => members.where(_hasEntry).toList();

  /// `buildPayload`: field for field what the web sends.
  Map<String, dynamic> buildPayload() => {
    ...memberEntry(proposer),
    'zone': zone,
    'sumInsured': sumInsured,
    'policyStartDate': policyStartDate,
    'cataractCover': cataractCover,
    // Rows in order, blanks included, so a refusal can name the row.
    'familyMembers': [
      for (final m in members.skip(1))
        {'relationship': m.relationship, ...memberEntry(m)},
    ],
  };

  /// `payloadKey`
  String payloadKey() => jsonEncode(buildPayload());

  /// The check `scheduleCalc` makes before asking the server: the proposer
  /// needs a date of birth or an age.
  String? get blockingProblem =>
      _hasEntry(proposer) ? null : ashakiranProposerMissing;
}
