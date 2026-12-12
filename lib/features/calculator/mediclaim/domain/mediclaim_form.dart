/// The New India Mediclaim (individual) calculator's state and rules, ported
/// from `apps/calculator/templates/calculator/health/mediclaim.html` in the
/// Django project. Each piece names the JS it mirrors.
///
/// Nothing here prices anything, and, as on the web page, nothing here
/// refuses a quote either: the page sends every card as it stands (blanks
/// included) and shows the server's message when `calculate_mediclaim_premium`
/// refuses it. These rules decide what the form shows and what it sends.
library;

import 'dart:convert';

// --- The page view's context (`health_mediclaim` in views.py) -----------------
//
// The app has no config API, so these are snapshotted from the backend
// (mediclaim_service.plan_options(), RELATIONSHIPS, MAX_MEMBERS, POLICY_TERMS,
// health_riders.CATALOGUE_ORDER) via the Django shell on 2 Dec 2026. If the
// backend changes them, update them here.

/// `{{ max_members }}` (mediclaim_service.MAX_MEMBERS).
const mediclaimMaxMembers = 6;

/// `{{ policy_terms }}` (mediclaim_service.POLICY_TERMS).
const mediclaimPolicyTerms = [1, 2, 3];

class MediclaimPlan {
  const MediclaimPlan(this.label, this.sums);
  final String label;

  /// (value, label) pairs, as the server's `sums` lists them.
  final List<(String, String)> sums;
}

/// `PLANS` (mediclaim_service.plan_options()).
const mediclaimPlans = <String, MediclaimPlan>{
  'basic': MediclaimPlan('Basic', [
    ('100000', '₹1 Lakh'),
    ('200000', '₹2 Lakh'),
    ('300000', '₹3 Lakh'),
    ('400000', '₹4 Lakh'),
    ('500000', '₹5 Lakh'),
    ('600000', '₹6 Lakh'),
    ('700000', '₹7 Lakh'),
    ('800000', '₹8 Lakh'),
    ('1000000', '₹10 Lakh'),
    ('1200000', '₹12 Lakh'),
    ('1500000', '₹15 Lakh'),
  ]),
  'uplift': MediclaimPlan('Uplift', [
    ('2500000', '₹25 Lakh'),
    ('5000000', '₹50 Lakh'),
    ('10000000', '₹1 Crore'),
    ('20000000', '₹2 Crore'),
    ('30000000', '₹3 Crore'),
    ('50000000', '₹5 Crore'),
  ]),
};

/// `RELATIONSHIPS` (every relationship but the Proposer's).
const mediclaimRelationships = <(String, String)>[
  ('spouse', 'Spouse'),
  ('member', 'Member'),
];

/// `RIDER_ORDER` (health_riders.CATALOGUE_ORDER): the order riders are sent in.
const mediclaimRiderOrder = [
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

// --- The page's own constants ----------------------------------------------------

/// `DEFAULT_SUM`
const mediclaimDefaultSum = {'basic': '500000', 'uplift': '2500000'};

/// The zone select's options; Zone 2 is selected.
const mediclaimZones = <(String, String)>[
  ('zone1', 'Zone 1 — Maharashtra & Gujarat'),
  ('zone2', 'Zone 2 — Rest of India'),
];

/// The gender select's options.
const mediclaimGenders = <(String, String)>[
  ('', 'Not given'),
  ('male', 'Male'),
  ('female', 'Female'),
];

/// `DEBOUNCE_MS`
const mediclaimDebounceMs = 400;

// --- Members -------------------------------------------------------------------

/// One rider the server offers a member (`rider_options[]`), for the term.
class RiderOption {
  const RiderOption({
    required this.code,
    required this.label,
    required this.note,
    this.amount,
    this.levels = const [],
  });

  final String code;
  final String label;
  final String note;

  /// The rider's amount for the term (not on the deductible).
  final num? amount;

  /// The deductible's (deductible, discount) levels.
  final List<(int, num)> levels;

  static RiderOption fromJson(Map m) => RiderOption(
    code: '${m['code']}',
    label: '${m['label']}',
    note: '${m['note'] ?? ''}',
    amount: m['amount'] as num?,
    levels: [
      for (final l in (m['levels'] as List? ?? const []))
        if (l is Map)
          ((l['deductible'] as num).toInt(), l['amount'] as num? ?? 0),
    ],
  );
}

/// One member card (`memberRowTemplate`).
class MediclaimMember {
  MediclaimMember(this.uid, {this.isProposer = false, this.relationship = ''});

  /// Stable identity for widget keys (`nextRowUid`).
  final String uid;
  final bool isProposer;

  /// 'spouse' or 'member' ('' for the Proposer, whose is fixed).
  String relationship;
  String plan = 'basic';
  String sumInsured = mediclaimDefaultSum['basic']!;

  /// ISO yyyy-mm-dd, or ''.
  String dob = '';

  /// What the Age box holds: typed, or filled from the date of birth.
  String age = '';
  String gender = '';

  /// `row._riders`: the riders chosen, kept here because the list of riders
  /// on offer is rebuilt from each answer of the server.
  final Set<String> riders = {};

  /// `row._deductible`: '' or e.g. '10000'.
  String deductible = '';

  /// What the server last offered this member (`rider_options`).
  List<RiderOption> riderOptions = const [];

  /// `riderNote`: why a chosen rider was unticked, or ''.
  String riderNote = '';
}

class MediclaimForm {
  MediclaimForm({DateTime Function()? clock}) : _clock = clock ?? DateTime.now {
    startDate = iso(_clock());
    addMember(isProposer: true);
  }

  final DateTime Function() _clock;
  int _nextRowUid = 1;

  String zone = 'zone2';
  late String startDate;
  String policyTerm = '1';
  final List<MediclaimMember> members = [];

  // ===========================================================================
  // Dates
  // ===========================================================================

  static String iso(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-'
      '${d.month.toString().padLeft(2, '0')}-'
      '${d.day.toString().padLeft(2, '0')}';

  static DateTime? parse(String v) {
    final m = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$').firstMatch(v.trim());
    if (m == null) return null;
    return DateTime(int.parse(m[1]!), int.parse(m[2]!), int.parse(m[3]!));
  }

  static const _months = [
    'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', //
    'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
  ];

  /// `dayText`: "01 Dec 2027" (en-GB, short month).
  static String dayText(DateTime d) =>
      '${d.day.toString().padLeft(2, '0')} ${_months[d.month - 1]} ${d.year}';

  /// `endDate`: start + term years - 1 day (29 February rolls to 1 March
  /// first, so such a term ends on 28 February, the engine's rule too).
  static DateTime? endDate(String startText, int years) {
    final s = parse(startText);
    if (s == null) return null;
    return DateTime(s.year + years, s.month, s.day - 1);
  }

  /// `showEndDate`
  String get endDateText {
    final end = endDate(startDate, int.parse(policyTerm));
    return end == null ? '—' : dayText(end);
  }

  /// `ageOn`: completed years on [onText], or null (also when negative).
  static int? ageOn(String dobText, String onText) {
    final dob = parse(dobText), on = parse(onText);
    if (dob == null || on == null) return null;
    var age = on.year - dob.year;
    final before =
        on.month < dob.month || (on.month == dob.month && on.day < dob.day);
    if (before) age -= 1;
    return age >= 0 ? age : null;
  }

  // ===========================================================================
  // Members
  // ===========================================================================

  bool get isFull => members.length >= mediclaimMaxMembers;

  /// `relationshipOf`
  String relationshipOf(MediclaimMember m) =>
      m.isProposer ? 'proposer' : m.relationship;

  /// `hasSpouse`
  bool hasSpouse({MediclaimMember? except}) =>
      members.any((m) => m != except && relationshipOf(m) == 'spouse');

  /// `addMember`: a new card is the Spouse while there is none, otherwise a
  /// Member. Returns null when the policy is full.
  MediclaimMember? addMember({bool isProposer = false}) {
    if (isFull) return null;
    final member = MediclaimMember(
      'm${_nextRowUid++}',
      isProposer: isProposer,
      relationship: isProposer ? '' : (hasSpouse() ? 'member' : 'spouse'),
    );
    members.add(member);
    return member;
  }

  /// `removeMember`: never the Proposer.
  void removeMember(MediclaimMember m) {
    if (m.isProposer) return;
    members.remove(m);
  }

  /// `renumberRows`: Proposer, Spouse, and Member 1, Member 2 ... in order.
  String title(MediclaimMember m) {
    final r = relationshipOf(m);
    if (r == 'proposer') return 'Proposer';
    if (r == 'spouse') return 'Spouse';
    var n = 0;
    for (final x in members) {
      if (relationshipOf(x) == 'member') n++;
      if (x == m) break;
    }
    return 'Member $n';
  }

  /// `renumberRows`: only one card can be the Spouse.
  bool spouseOptionDisabled(MediclaimMember m) =>
      relationshipOf(m) != 'spouse' && hasSpouse(except: m);

  /// `#memberCount`
  String get memberCountText =>
      '${members.length} member${members.length == 1 ? '' : 's'}';

  /// `fillSums`: changing the plan resets the sum insured to its default.
  void setPlan(MediclaimMember m, String plan) {
    m.plan = plan;
    m.sumInsured = mediclaimDefaultSum[plan]!;
  }

  /// `fillAgeFromDob`: a date of birth fills the Age box.
  void setDob(MediclaimMember m, String dob) {
    m.dob = dob;
    final age = dob.isEmpty ? null : ageOn(dob, startDate);
    m.age = age == null ? '' : '$age';
  }

  /// The age box's `input`: an age typed directly replaces the date.
  void setAge(MediclaimMember m, String age) {
    m.age = age;
    m.dob = '';
  }

  /// The start date's `change` (`refreshAgesFromDob`).
  void setStartDate(String value) {
    startDate = value;
    for (final m in members) {
      if (m.dob.isNotEmpty) setDob(m, m.dob);
    }
  }

  // ===========================================================================
  // Riders
  // ===========================================================================

  /// A rider checkbox's `change` (clears the member's rider note).
  void setRider(MediclaimMember m, String code, bool on) {
    on ? m.riders.add(code) : m.riders.remove(code);
    m.riderNote = '';
  }

  /// The deductible select's `change`.
  void setDeductible(MediclaimMember m, String value) {
    m.deductible = value;
    m.riderNote = '';
  }

  /// `renderRiders` and `applyServerAges`: takes in the server's answer,
  /// member by member in order. Returns whether a chosen rider was unticked
  /// (the inputs changed, so the page prices again).
  bool applyResult(Map<String, dynamic> result) {
    final priced = result['members'] as List? ?? const [];
    var removedAny = false;
    for (var i = 0; i < members.length && i < priced.length; i++) {
      final row = members[i];
      final member = priced[i];
      if (member is! Map) continue;
      // `applyServerAges`: the server's age is the one that prices.
      if (row.dob.isNotEmpty && member['age'] != null) {
        row.age = '${member['age']}';
      }
      final removed = member['riders_removed'] as List? ?? const [];
      if (removed.isNotEmpty) {
        removedAny = true;
        for (final gone in removed) {
          if (gone is! Map) continue;
          if (gone['code'] == 'deductible') {
            row.deductible = '';
          } else {
            row.riders.remove(gone['code']);
          }
        }
        row.riderNote = removed
            .whereType<Map>()
            .map((g) => '${g['label']} removed: ${g['reason']}')
            .join(' ');
      }
      row.riderOptions = [
        for (final o in (member['rider_options'] as List? ?? const []))
          if (o is Map) RiderOption.fromJson(o),
      ];
    }
    return removedAny;
  }

  // ===========================================================================
  // The request
  // ===========================================================================

  /// `memberEntry`: the date of birth when there is one (the server's age
  /// from it is the one that prices), otherwise the age; blanks left out.
  Map<String, dynamic> memberEntry(MediclaimMember m) {
    final entry = <String, dynamic>{
      'relationship': relationshipOf(m),
      'plan': m.plan,
      'sumInsured': m.sumInsured,
    };
    if (m.dob.trim().isNotEmpty) {
      entry['dob'] = m.dob.trim();
    } else if (m.age.trim().isNotEmpty) {
      entry['age'] = m.age.trim();
    }
    if (m.gender.isNotEmpty) entry['gender'] = m.gender;
    // In the server's order, so the same choice always sends the same payload.
    final riders = mediclaimRiderOrder.where(m.riders.contains).toList();
    if (riders.isNotEmpty) entry['riders'] = riders;
    if (m.deductible.isNotEmpty) entry['deductible'] = m.deductible;
    return entry;
  }

  /// `buildPayload`: field for field what the web sends (selects as strings).
  Map<String, dynamic> buildPayload() => {
    'zone': zone,
    'policyStartDate': startDate,
    'policyTerm': policyTerm,
    // Every card in order, blanks included, so a refusal can name it.
    'members': [for (final m in members) memberEntry(m)],
  };

  /// `payloadKey`
  String payloadKey() => jsonEncode(buildPayload());
}
