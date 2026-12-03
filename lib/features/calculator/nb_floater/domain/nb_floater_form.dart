/// The New India Floater Mediclaim calculator's state and rules, ported from
/// `apps/calculator/templates/calculator/health/nb_floater.html` in the Django
/// project. Each piece names the JS function it mirrors.
///
/// Nothing here prices anything: the server's `calculate_nb_floater_premium`
/// does, and it also says which riders each member and the policy may take
/// (and what they cost). The page only keeps what was ticked.
library;

// =============================================================================
// What the page view injects (`health_nb_floater` in views.py)
// =============================================================================

/// The values the web page receives from the database through the
/// `health_nb_floater` view's context. The app has no config API, so they are
/// snapshotted here.
///
/// SNAPSHOT of the live DB, 2 Dec 2026, taken in the Django shell from
/// `nb_floater_service.sum_insured_groups()`, `RELATIONSHIPS`,
/// `MAX_ADDITIONAL_MEMBERS`, `policy_term_options()`,
/// `family_discount_note()`, `MIN_MEMBERS_MESSAGE`,
/// `cataract_sums_insured()` and `health_riders.CATALOGUE_ORDER`. If the rate
/// chart is re-imported with other sums insured or terms, update this block.
class NbFloaterConfig {
  const NbFloaterConfig._();

  /// `sum_insured_groups`: (group label, [(value, label)]).
  static const sumInsuredGroups = <(String, List<(int, String)>)>[
    (
      'Basic plan',
      [
        (200000, '₹2 Lakh'),
        (300000, '₹3 Lakh'),
        (500000, '₹5 Lakh'),
        (800000, '₹8 Lakh'),
        (1000000, '₹10 Lakh'),
        (1200000, '₹12 Lakh'),
        (1500000, '₹15 Lakh'),
      ],
    ),
    (
      'Uplift plan',
      [
        (2500000, '₹25 Lakh'),
        (5000000, '₹50 Lakh'),
        (10000000, '₹1 Crore'),
        (20000000, '₹2 Crore'),
        (30000000, '₹3 Crore'),
        (50000000, '₹5 Crore'),
      ],
    ),
  ];

  /// `relationships` (nb_floater_service.RELATIONSHIPS), in order.
  static const relationships = <(String, String)>[
    ('spouse', 'Spouse'),
    ('son', 'Son'),
    ('daughter', 'Daughter'),
    ('father', 'Father'),
    ('mother', 'Mother'),
    ('father_in_law', 'Father-in-law'),
    ('mother_in_law', 'Mother-in-law'),
  ];

  /// `max_family_members`
  static const maxFamilyMembers = 5;

  /// `policy_term_options`
  static const termOptions = <(int, String)>[
    (1, '1 year'),
    (2, '2 years · 5% term discount'),
    (3, '3 years · 7% term discount'),
  ];

  /// `family_discount_note`
  static const familyDiscountNote =
      'Floater discount is applied automatically: 5% for 2 members, 10% for '
      '3, 15% for 4 or more';

  /// `min_members_message`
  static const minMembersMessage =
      "New India Floater Mediclaim covers at least 2 members: add a family "
      "member's date of birth.";

  /// `cataract_sums_insured`
  static const cataractSums = <int>[800000, 1000000, 1200000, 1500000];

  /// `cataract_sums_label`
  static const cataractSumsLabel = '₹8 Lakh, ₹10 Lakh, ₹12 Lakh, ₹15 Lakh';

  /// `rider_order` (health_riders.CATALOGUE_ORDER): the order riders are sent.
  static const riderOrder = <String>[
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

/// `MAX_MEMBERS`: the proposer and up to five family members.
const nbFloaterMaxMembers = NbFloaterConfig.maxFamilyMembers + 1;

/// The page's estimate notice when the server cannot be reached.
const nbFloaterNetworkError =
    'Network error. The estimate will update when the connection is back.';

const nbFloaterZones = <(String, String)>[
  ('zone1', 'Zone 1 — Maharashtra & Gujarat'),
  ('zone2', 'Zone 2 — Rest of India'),
];

const nbFloaterGenders = <(String, String)>[
  ('', 'Not given'),
  ('male', 'Male'),
  ('female', 'Female'),
];

// =============================================================================
// Members
// =============================================================================

/// One member row (`memberRowTemplate`). The proposer's row has no
/// relationship ("Self") and cannot be removed.
class NbMember {
  NbMember(this.uid, {this.isProposer = false});

  final String uid;
  final bool isProposer;

  /// A select's default: its first option.
  String relationship = NbFloaterConfig.relationships.first.$1;
  String name = '';

  /// ISO yyyy-mm-dd, or ''.
  String dob = '';

  /// What the Age box holds (text, as the page sends it).
  String age = '';

  /// '', 'male' or 'female'.
  String gender = '';

  /// `row._riders`: the riders ticked for this member, kept across answers.
  final Set<String> riders = {};

  /// `riderNote`: "Maternity removed: …", until a rider here is touched.
  String riderNote = '';
}

/// One rider the server offers (`rider_options` / `policy_rider_options`).
class RiderOption {
  const RiderOption({
    required this.code,
    required this.label,
    required this.note,
    this.amount,
    this.levels = const [],
  });

  factory RiderOption.fromJson(Map<String, dynamic> j) => RiderOption(
    code: '${j['code']}',
    label: '${j['label']}',
    note: '${j['note'] ?? ''}',
    amount: j['amount'] as num?,
    levels: [
      for (final l in (j['levels'] as List? ?? const []))
        if (l is Map)
          ((l['deductible'] as num).toInt(), (l['amount'] as num?) ?? 0),
    ],
  );

  final String code;
  final String label;
  final String note;
  final num? amount;

  /// The deductible's (deductible, discount) levels.
  final List<(int, num)> levels;
}

// =============================================================================
// The form
// =============================================================================

class NbFloaterForm {
  NbFloaterForm({DateTime Function()? clock}) : _clock = clock ?? DateTime.now {
    startDate = iso(_clock());
    // DOMContentLoaded: the proposer, then a second row (a floater needs two).
    members
      ..add(NbMember('m${++_seq}', isProposer: true))
      ..add(NbMember('m${++_seq}'));
  }

  final DateTime Function() _clock;
  int _seq = 0;

  String zone = 'zone2';
  int sumInsured = 500000;
  int termYears = 1;
  late String startDate;

  /// 'no' or 'yes'.
  String cataractCover = 'no';

  final List<NbMember> members = [];

  /// `policyRiders` / `policyDeductible`
  final Set<String> policyRiders = {};
  String deductible = '';
  String policyRiderNote = '';

  /// The rider menus from the last answer: per member uid, and the policy's
  /// (null until the server has answered once). A member absent from
  /// [memberOptions] has its riders box hidden.
  final Map<String, List<RiderOption>> memberOptions = {};
  List<RiderOption>? policyOptions;

  /// The term the shown rider amounts are for.
  int optionsTermYears = 1;

  DateTime today() => _clock();

  // ---------------------------------------------------------------------------
  // Dates and ages
  // ---------------------------------------------------------------------------

  static String iso(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-'
      '${d.month.toString().padLeft(2, '0')}-'
      '${d.day.toString().padLeft(2, '0')}';

  static DateTime? parse(String v) {
    final m = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$').firstMatch(v.trim());
    if (m == null) return null;
    return DateTime(int.parse(m[1]!), int.parse(m[2]!), int.parse(m[3]!));
  }

  /// `ageOn`: completed years on [onText]; null for a bad date or a birth
  /// after it.
  static int? ageOn(String dobText, String onText) {
    final dob = parse(dobText), on = parse(onText);
    if (dob == null || on == null) return null;
    var age = on.year - dob.year;
    final before =
        on.month < dob.month || (on.month == dob.month && on.day < dob.day);
    if (before) age -= 1;
    return age >= 0 ? age : null;
  }

  /// `fillAgeFromDob`: a date of birth fills the Age box.
  void fillAgeFromDob(NbMember m) {
    final age = m.dob.isNotEmpty ? ageOn(m.dob, startDate) : null;
    m.age = age == null ? '' : '$age';
  }

  /// The dob input's `input` handler.
  void setDob(NbMember m, String value) {
    m.dob = value;
    fillAgeFromDob(m);
  }

  /// The age input's `input` handler: an age typed directly replaces the date.
  void setAge(NbMember m, String value) {
    m.age = value;
    m.dob = '';
  }

  /// The start date's `change` handler (`refreshAgesFromDob`).
  void setStartDate(String value) {
    startDate = value;
    for (final m in members) {
      if (m.dob.isNotEmpty) fillAgeFromDob(m);
    }
  }

  // ---------------------------------------------------------------------------
  // Roster (`addMember`, `removeMember`, `renumberRows`)
  // ---------------------------------------------------------------------------

  bool get canAddMember => members.length < nbFloaterMaxMembers;

  NbMember? addMember() {
    if (!canAddMember) return null;
    final m = NbMember('m${++_seq}');
    members.add(m);
    return m;
  }

  void removeMember(NbMember m) {
    if (m.isProposer) return;
    members.remove(m);
    memberOptions.remove(m.uid);
  }

  /// `renumberRows`: numbered as the engine names them in a refusal.
  String memberTitle(NbMember m) =>
      m.isProposer ? 'Proposer' : 'Family member ${members.indexOf(m)}';

  /// `#memberCount`
  String get memberCountText =>
      '${members.length} member${members.length == 1 ? '' : 's'}';

  /// `#memberLimitNote`
  static const memberLimitNote = 'Up to $nbFloaterMaxMembers members in total.';

  // ---------------------------------------------------------------------------
  // Cataract (`syncCataract`)
  // ---------------------------------------------------------------------------

  bool get cataractOffered => NbFloaterConfig.cataractSums.contains(sumInsured);

  void setSumInsured(int value) {
    sumInsured = value;
    syncCataract();
  }

  void syncCataract() {
    if (!cataractOffered) cataractCover = 'no';
  }

  static const cataractReason =
      'Offered only for sum insured ${NbFloaterConfig.cataractSumsLabel}.';

  // ---------------------------------------------------------------------------
  // Riders
  // ---------------------------------------------------------------------------

  /// A member rider checkbox's `change` (with `clearNote`).
  void setMemberRider(NbMember m, String code, bool on) {
    on ? m.riders.add(code) : m.riders.remove(code);
    m.riderNote = '';
  }

  /// A policy rider checkbox's `change` (with `clearNote`).
  void setPolicyRider(String code, bool on) {
    on ? policyRiders.add(code) : policyRiders.remove(code);
    policyRiderNote = '';
  }

  /// The deductible select's `change`.
  void setDeductible(String value) {
    deductible = value;
    policyRiderNote = '';
  }

  static List<String> _ordered(Set<String> chosen) =>
      NbFloaterConfig.riderOrder.where(chosen.contains).toList();

  // ---------------------------------------------------------------------------
  // The request
  // ---------------------------------------------------------------------------

  /// `memberEntry`: the date of birth when there is one (the server's age
  /// from it is the one that prices), otherwise the age.
  Map<String, dynamic> memberEntry(NbMember m) {
    final dob = m.dob.trim(), age = m.age.trim(), gender = m.gender.trim();
    final riders = _ordered(m.riders);
    return {
      'name': m.name.trim(),
      if (dob.isNotEmpty) 'dob': dob else if (age.isNotEmpty) 'age': age,
      if (gender.isNotEmpty) 'gender': gender,
      if (riders.isNotEmpty) 'riders': riders,
    };
  }

  bool isFilled(NbMember m) =>
      m.dob.trim().isNotEmpty || m.age.trim().isNotEmpty;

  /// `filledCount`
  int get filledCount => members.where(isFilled).length;

  /// Below two filled rows the page sends nothing and shows
  /// [NbFloaterConfig.minMembersMessage] (`scheduleCalc`).
  bool get canPrice => filledCount >= 2;

  /// `buildPayload`: field for field what the web sends. Values are strings
  /// where the page reads them from inputs.
  Map<String, dynamic> buildPayload() {
    final proposer = members.first;
    return {
      ...memberEntry(proposer),
      'zone': zone,
      'sumInsured': '$sumInsured',
      'policyStartDate': startDate,
      'termYears': '$termYears',
      'cataractCover': cataractCover,
      // Rows in order, blanks included, so a refusal can name the row.
      'familyMembers': [
        for (final m in members.skip(1))
          {'relationship': m.relationship, ...memberEntry(m)},
      ],
      'policyRiders': _ordered(policyRiders),
      'deductible': deductible,
    };
  }

  // ---------------------------------------------------------------------------
  // The answer
  // ---------------------------------------------------------------------------

  /// `applyServerAges`: where a member has a date of birth, the server's age
  /// goes in the Age box.
  void applyServerAges(Map<String, dynamic> result) {
    final priced = (result['members'] as List?) ?? const [];
    final sent = members.where(isFilled).toList();
    for (var i = 0; i < sent.length && i < priced.length; i++) {
      final member = priced[i];
      if (member is Map && sent[i].dob.isNotEmpty) {
        sent[i].age = '${member['age']}';
      }
    }
  }

  static String _removedText(List removed) => removed
      .whereType<Map>()
      .map((g) => '${g['label']} removed: ${g['reason']}')
      .join(' ');

  /// `renderRiders`: keeps the server's rider menus, and unticks any chosen
  /// rider it left out. Returns true when it left one out (the inputs
  /// changed, so the page prices again).
  bool renderRiders(Map<String, dynamic> result) {
    var removedAny = false;
    optionsTermYears = (result['term_years'] as num?)?.toInt() ?? termYears;
    final priced = (result['members'] as List?) ?? const [];
    final sent = members.where(isFilled).toList();
    for (final m in members) {
      if (!sent.contains(m)) memberOptions.remove(m.uid);
    }
    for (var i = 0; i < sent.length; i++) {
      if (i >= priced.length || priced[i] is! Map) continue;
      final member = priced[i] as Map;
      final row = sent[i];
      final removed = (member['riders_removed'] as List?) ?? const [];
      if (removed.isNotEmpty) {
        removedAny = true;
        for (final g in removed) {
          if (g is Map) row.riders.remove('${g['code']}');
        }
        row.riderNote = _removedText(removed);
      }
      memberOptions[row.uid] = [
        for (final o in (member['rider_options'] as List? ?? const []))
          if (o is Map) RiderOption.fromJson(o.cast<String, dynamic>()),
      ];
    }

    final policyRemoved =
        (result['policy_riders_removed'] as List?) ?? const [];
    if (policyRemoved.isNotEmpty) {
      removedAny = true;
      for (final g in policyRemoved) {
        if (g is! Map) continue;
        if (g['code'] == 'deductible') {
          deductible = '';
        } else {
          policyRiders.remove('${g['code']}');
        }
      }
      policyRiderNote = _removedText(policyRemoved);
    }
    policyOptions = [
      for (final o in (result['policy_rider_options'] as List? ?? const []))
        if (o is Map) RiderOption.fromJson(o.cast<String, dynamic>()),
    ];
    return removedAny;
  }

  /// The member's riders box is shown when the server priced the member and
  /// it has options or a removal note.
  bool showMemberRiders(NbMember m) {
    final options = memberOptions[m.uid];
    if (options == null) return false;
    return options.isNotEmpty || m.riderNote.isNotEmpty;
  }

  /// The policy rider checkboxes (the deductible is its own select).
  List<RiderOption> get policyCheckboxes =>
      (policyOptions ?? const []).where((o) => o.code != 'deductible').toList();

  RiderOption? get deductibleOption {
    for (final o in policyOptions ?? const <RiderOption>[]) {
      if (o.code == 'deductible') return o;
    }
    return null;
  }

  /// `#ridersTerm`: "· amounts for 2 years".
  String get ridersTermText =>
      '· amounts for $optionsTermYears year${optionsTermYears > 1 ? 's' : ''}';
}

// =============================================================================
// Rendering the estimate
// =============================================================================

/// One line of the estimate panel.
class EstimateLine {
  const EstimateLine(this.label, this.amount, {this.discount = false});
  final String label;
  final num amount;
  final bool discount;
}

/// `renderEstimate`'s caption: "Total premium · 2 members · 1 year".
String estimateCaption(Map<String, dynamic> r) {
  final years = (r['term_years'] as num?)?.toInt() ?? 1;
  return 'Total premium · ${r['member_count']} members · $years '
      'year${years > 1 ? 's' : ''}';
}

/// `renderEstimate`'s lines, which add up to the total: base - family -
/// long-term + cataract, the deductible and each rider as the server priced
/// them, then GST.
List<EstimateLine> estimateLines(Map<String, dynamic> r) {
  num n(String key) => (r[key] as num?) ?? 0;
  final years = (r['term_years'] as num?)?.toInt() ?? 1;
  final lines = <EstimateLine>[
    EstimateLine(
      'Base premium${years > 1 ? ' ($years years)' : ''}',
      n('term_base_premium'),
    ),
    EstimateLine(
      'Family discount (${r['member_count']} members, '
      '${_pct(r['family_discount_pct'])}%)',
      n('family_discount_amount'),
      discount: true,
    ),
    if (years > 1)
      EstimateLine(
        'Long-term discount (${_pct(r['long_term_discount_pct'])}%)',
        n('long_term_discount_amount'),
        discount: true,
      ),
    if (r['cataract_cover'] == true)
      EstimateLine('Cataract cover', n('cataract_term_total')),
  ];
  for (final line in (r['breakup'] as List? ?? const [])) {
    if (line is! Map) continue;
    final code = '${line['code']}';
    if (code == 'deductible' ||
        code.startsWith('policy_') ||
        code.startsWith('member_')) {
      lines.add(
        EstimateLine(
          '${line['label']}',
          (line['amount'] as num?) ?? 0,
          discount: line['kind'] == 'discount',
        ),
      );
    }
  }
  lines.add(EstimateLine('GST (nil)', n('gst')));
  return lines;
}

/// JS prints a number as its shortest form: 5.0 -> "5", 7.5 -> "7.5".
String _pct(Object? v) {
  if (v is! num) return '$v';
  return v == v.roundToDouble() ? '${v.toInt()}' : '$v';
}
