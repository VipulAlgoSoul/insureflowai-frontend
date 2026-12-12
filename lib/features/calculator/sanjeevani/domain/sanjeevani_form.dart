/// The Arogya Sanjeevani calculator's state and rules, ported from
/// `apps/calculator/templates/calculator/health/sanjeevani.html` in the
/// Django project. Each piece names the JS it mirrors.
///
/// Nothing here prices anything: the server's `calculate_sanjeevani_premium`
/// does, and it also applies every rule (entry ages, who may be covered,
/// which riders a member may take). Like the web page, the form sends what
/// the agent entered and shows the server's answer, refusal included.
library;

import 'dart:convert';

// --- The page view's context (`sanjeevani_service.page_context()`) -----------
//
// Snapshot of `health_sanjeevani`'s template context, taken from the live
// Django backend on 2026-12-02 (`sanjeevani_service.page_context()` and
// `health_riders.CATALOGUE_ORDER`). The app has no config API, so these are
// copied here; the server refuses anything outside them whatever the app does.

/// `sum_insured_options`: ₹50,000 to ₹10 Lakh in steps of ₹50,000, labelled
/// as the server labels them.
const sanjeevaniSumInsuredOptions = <(int, String)>[
  (50000, '₹50,000'),
  (100000, '₹1 Lakh'),
  (150000, '₹150,000'),
  (200000, '₹2 Lakh'),
  (250000, '₹250,000'),
  (300000, '₹3 Lakh'),
  (350000, '₹350,000'),
  (400000, '₹4 Lakh'),
  (450000, '₹450,000'),
  (500000, '₹5 Lakh'),
  (550000, '₹550,000'),
  (600000, '₹6 Lakh'),
  (650000, '₹650,000'),
  (700000, '₹7 Lakh'),
  (750000, '₹750,000'),
  (800000, '₹8 Lakh'),
  (850000, '₹850,000'),
  (900000, '₹9 Lakh'),
  (950000, '₹950,000'),
  (1000000, '₹10 Lakh'),
];

/// The option the page selects by default.
const sanjeevaniDefaultSumInsured = 500000;

/// `payment_terms`
const sanjeevaniPaymentTerms = <(String, String)>[
  ('annual', 'Annual'),
  ('half_yearly', 'Half-yearly'),
  ('quarterly', 'Quarterly'),
  ('monthly', 'Monthly'),
];

/// The `mode` select.
const sanjeevaniModes = <(String, String)>[
  ('individual', 'Individual (sum insured per member)'),
  ('floater', 'Floater (one sum insured for the family)'),
];

/// `relationships` (every one but the Proposer, whose card is fixed).
const sanjeevaniRelationships = <(String, String)>[
  ('spouse', 'Spouse'),
  ('son', 'Son'),
  ('daughter', 'Daughter'),
  ('father', 'Father'),
  ('mother', 'Mother'),
  ('father_in_law', 'Father-in-law'),
  ('mother_in_law', 'Mother-in-law'),
];

/// The `gender` select.
const sanjeevaniGenders = <(String, String)>[
  ('', 'Not given'),
  ('male', 'Male'),
  ('female', 'Female'),
];

/// `MAX_MEMBERS` / `max_members_message`
const sanjeevaniMaxMembers = 10;
const sanjeevaniMaxMembersMessage =
    'Arogya Sanjeevani covers at most 10 people.';

const sanjeevaniLoadingLabel = 'Hypertension, diabetes or BMI over 32';
const sanjeevaniLoadingPct = '5';
const sanjeevaniLocationLabel =
    'Policyholder lives outside Greater Mumbai, Gujarat, Delhi NCR, '
    'Bengaluru, Chennai, Hyderabad, Secunderabad, Pune and Kolkata';
const sanjeevaniLocationPct = '20';
const sanjeevaniLocationPlaces =
    'Greater Mumbai (includes Mira-Bhayandar, Thane, Navi Mumbai, '
    'Kalyan-Dombivli, Ulhasnagar, Ambarnath, Badlapur), entire State of '
    'Gujarat, Delhi NCR (includes Faridabad, Gurgaon, Mewat, Rohtak, Sonepat, '
    'Rewari, Jhajjhar, Panipat and Palwal, Meerut, Ghaziabad, Gautam Budha '
    'Nagar, Bulandshahr, and Baghpat, Alwar and NCT of Delhi), and cities '
    'namely Bengaluru, Chennai, Hyderabad, Secunderabad, Pune and Kolkata.';
const sanjeevaniRidersAnnualOnly =
    'Riders are available with annual payment only.';
const sanjeevaniCopayNote = '5% co-pay on each and every claim.';

/// `RIDER_ORDER` (`health_riders.CATALOGUE_ORDER`): the order riders are sent
/// in. Which riders a member may take, and at what price, comes from the
/// server with each estimate.
const sanjeevaniRiderOrder = <String>[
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

// --- The page's top-of-script block ------------------------------------------

/// `GROUP_LIMITS`: how many of each relationship a policy may have.
const _groupLimits = <(List<String>, int)>[
  (['spouse'], 1),
  (['son', 'daughter'], 4),
  (['father', 'mother'], 2),
  (['father_in_law', 'mother_in_law'], 2),
];

/// `NEW_MEMBER_ORDER`
const _newMemberOrder = [
  'spouse',
  'son',
  'daughter',
  'father',
  'mother',
  'father_in_law',
  'mother_in_law',
];

/// `GENDER_OF`: a relationship that fixes the gender fills it in.
const _genderOf = {
  'son': 'male',
  'father': 'male',
  'father_in_law': 'male',
  'daughter': 'female',
  'mother': 'female',
  'mother_in_law': 'female',
};

// --- Members -------------------------------------------------------------------

/// One member card (`memberRowTemplate`).
class SanjeevaniMember {
  SanjeevaniMember(
    this.uid, {
    required this.isProposer,
    this.relationship = '',
  });

  /// Stable identity, so a result can be matched back to its card.
  final String uid;
  final bool isProposer;

  /// Not used for the Proposer (`relationshipOf` answers 'proposer').
  String relationship;
  String name = '';
  String dob = '';
  String age = '';
  String gender = '';
  int sumInsured = sanjeevaniDefaultSumInsured;
  bool loading = false;

  /// `row._riders`: the riders chosen, kept across the server's answers.
  final Set<String> riders = {};

  /// The server's `rider_options` for this member, from the last answer on
  /// annual payment (`fillRiderList`). Each: code, label, amount, note.
  List<Map<String, dynamic>> riderOptions = const [];

  /// `riderNote`: "X removed: why", from the server's `riders_removed`.
  String riderNote = '';
}

class SanjeevaniForm {
  SanjeevaniForm({DateTime Function()? clock})
    : _clock = clock ?? DateTime.now {
    policyStartDate = isoDate(_clock());
    addMember(isProposer: true);
  }

  final DateTime Function() _clock;
  int _uid = 0;

  String mode = 'individual';

  /// The family's sum insured (Floater only).
  int sumInsured = sanjeevaniDefaultSumInsured;
  String paymentTerm = 'annual';
  late String policyStartDate;
  bool isRenewal = false;
  bool outsideMetro = false;

  final List<SanjeevaniMember> members = [];

  /// `isFloater`
  bool get isFloater => mode == 'floater';

  /// `isAnnual`
  bool get isAnnual => paymentTerm == 'annual';

  static String isoDate(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-'
      '${d.month.toString().padLeft(2, '0')}-'
      '${d.day.toString().padLeft(2, '0')}';

  static DateTime? _parse(String v) {
    final m = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$').firstMatch(v);
    if (m == null) return null;
    return DateTime(int.parse(m[1]!), int.parse(m[2]!), int.parse(m[3]!));
  }

  // ===========================================================================
  // Members
  // ===========================================================================

  /// `relationshipOf`
  String relationshipOf(SanjeevaniMember m) =>
      m.isProposer ? 'proposer' : m.relationship;

  /// `countIn`
  int _countIn(List<String> group, SanjeevaniMember? except) =>
      members
          .where((m) => m != except && group.contains(relationshipOf(m)))
          .length;

  /// `isFull`: the relationship's group already has its most.
  bool isFull(String relationship, {SanjeevaniMember? except}) {
    for (final (group, most) in _groupLimits) {
      if (group.contains(relationship)) {
        return _countIn(group, except) >= most;
      }
    }
    return false;
  }

  /// `syncRelationshipOptions`: a full relationship is not offered on the
  /// other cards (it stays on the card that holds it).
  bool relationshipOffered(SanjeevaniMember m, String relationship) =>
      relationship == m.relationship || !isFull(relationship, except: m);

  bool get canAddMember => members.length < sanjeevaniMaxMembers;

  /// `addMember`. A new member starts as the first relationship that is not
  /// full, with the gender it fixes. Returns null when the policy is full.
  SanjeevaniMember? addMember({bool isProposer = false}) {
    if (!canAddMember) return null;
    final m = SanjeevaniMember('m${++_uid}', isProposer: isProposer);
    if (!isProposer) {
      m.relationship =
          _newMemberOrder.where((r) => !isFull(r)).firstOrNull ?? 'son';
    }
    members.add(m);
    if (!isProposer) _fillGender(m);
    syncTerm();
    return m;
  }

  /// `removeMember`: never the Proposer.
  void removeMember(SanjeevaniMember m) {
    if (m.isProposer) return;
    members.remove(m);
  }

  /// The relationship select's `change`: `fillGender` with it.
  void setRelationship(SanjeevaniMember m, String relationship) {
    if (m.isProposer) return;
    m.relationship = relationship;
    _fillGender(m);
  }

  /// `fillGender`
  void _fillGender(SanjeevaniMember m) {
    final fixed = _genderOf[relationshipOf(m)];
    if (fixed != null) m.gender = fixed;
  }

  /// `renumberRows`: the card's title.
  String memberTitle(SanjeevaniMember m) =>
      m.isProposer ? 'Proposer' : 'Member ${members.indexOf(m) + 1}';

  /// The `memberCount` badge.
  String get memberCountLabel =>
      '${members.length} member${members.length == 1 ? '' : 's'}';

  // ===========================================================================
  // Policy choices
  // ===========================================================================

  /// The `paymentTerm` change: `syncTerm`.
  void setPaymentTerm(String value) {
    paymentTerm = value;
    syncTerm();
  }

  /// `syncTerm`: riders are a year's price, offered with Annual payment
  /// only. On any other term every tick is cleared.
  void syncTerm() {
    if (isAnnual) return;
    for (final m in members) {
      m.riders.clear();
    }
  }

  /// The policy start date's `change`: `refreshAgesFromDob`.
  void setPolicyStartDate(String value) {
    policyStartDate = value;
    for (final m in members) {
      if (m.dob.isNotEmpty) _fillAgeFromDob(m);
    }
  }

  // ===========================================================================
  // Dates and ages
  // ===========================================================================

  /// `ageOn`: completed years on the policy start date, null when negative
  /// or a date is missing.
  static int? ageOn(String dobText, String onText) {
    final dob = _parse(dobText), on = _parse(onText);
    if (dob == null || on == null) return null;
    final age = on.year - dob.year;
    final before =
        on.month < dob.month || (on.month == dob.month && on.day < dob.day);
    final years = before ? age - 1 : age;
    return years >= 0 ? years : null;
  }

  /// The date of birth's `input`: `fillAgeFromDob`.
  void setDob(SanjeevaniMember m, String value) {
    m.dob = value;
    _fillAgeFromDob(m);
  }

  /// The age's `input`: an age typed directly replaces the date.
  void setAge(SanjeevaniMember m, String value) {
    m.age = value;
    m.dob = '';
  }

  /// `maxlength="100"` on the name box.
  void setName(SanjeevaniMember m, String value) {
    m.name = value.length > 100 ? value.substring(0, 100) : value;
  }

  /// `fillAgeFromDob`
  void _fillAgeFromDob(SanjeevaniMember m) {
    final age = m.dob.isEmpty ? null : ageOn(m.dob, policyStartDate);
    m.age = age == null ? '' : '$age';
  }

  // ===========================================================================
  // Riders
  // ===========================================================================

  /// A rider box's `change`; it also clears the member's removed note
  /// (`clearNote`). Refused on any term but Annual (the box is disabled).
  void setRider(SanjeevaniMember m, String code, bool on) {
    if (!isAnnual) return;
    on ? m.riders.add(code) : m.riders.remove(code);
    m.riderNote = '';
  }

  /// Whether the card shows its Riders box (`renderRiders` + `syncTerm`).
  bool showsRiders(SanjeevaniMember m) =>
      !isAnnual || m.riderOptions.isNotEmpty || m.riderNote.isNotEmpty;

  /// `renderRiders` and `applyServerAges`, for a priced [result] whose
  /// members were [keys] (member uids, in the order sent). Returns true when
  /// the server left out a chosen rider: it is unticked here, so the inputs
  /// changed and the estimate must be priced again.
  bool applyResult(Map<String, dynamic> result, List<String> keys) {
    final priced = result['members'];
    if (priced is! List) return false;
    var removedAny = false;
    for (final m in members) {
      final i = keys.indexOf(m.uid);
      if (i < 0 || i >= priced.length || priced[i] is! Map) continue;
      final member = Map<String, dynamic>.from(priced[i] as Map);
      // applyServerAges: the server's age is the one that prices.
      if (m.dob.isNotEmpty && member['age'] != null) m.age = '${member['age']}';
      final removed = member['riders_removed'];
      if (removed is List && removed.isNotEmpty) {
        removedAny = true;
        for (final g in removed) {
          if (g is Map) m.riders.remove(g['code']);
        }
        // showRemoved
        m.riderNote = [
          for (final g in removed)
            if (g is Map) '${g['label']} removed: ${g['reason']}',
        ].join(' ');
      }
      // On another term the last list stays, greyed out (syncTerm).
      if (result['riders_available'] != true) continue;
      final options = member['rider_options'];
      m.riderOptions = [
        if (options is List)
          for (final o in options)
            if (o is Map) Map<String, dynamic>.from(o),
      ];
    }
    syncTerm();
    return removedAny;
  }

  // ===========================================================================
  // The request
  // ===========================================================================

  /// `memberEntry`: the date of birth when there is one (the server's age
  /// from it is the one that prices), otherwise the age. Values go as the
  /// web's inputs hold them: strings, trimmed.
  Map<String, dynamic> _memberEntry(SanjeevaniMember m) {
    final dob = m.dob.trim(), age = m.age.trim();
    return {
      'relationship': relationshipOf(m),
      'name': m.name.trim(),
      if (dob.isNotEmpty) 'dob': dob else if (age.isNotEmpty) 'age': age,
      if (m.gender.isNotEmpty) 'gender': m.gender,
      if (!isFloater) 'sumInsured': '${m.sumInsured}',
      if (m.loading) 'loading': true,
      if (m.riders.isNotEmpty)
        'riders': [
          for (final code in sanjeevaniRiderOrder)
            if (m.riders.contains(code)) code,
        ],
    };
  }

  /// `buildPayload`: field for field what the web sends.
  Map<String, dynamic> buildPayload() => {
    'mode': mode,
    'paymentTerm': paymentTerm,
    'policyStartDate': policyStartDate,
    'isRenewal': isRenewal,
    'outsideMetro': outsideMetro,
    'members': [for (final m in members) _memberEntry(m)],
    if (isFloater) 'sumInsured': '$sumInsured',
  };

  /// `payloadKey`
  String payloadKey() => jsonEncode(buildPayload());
}
