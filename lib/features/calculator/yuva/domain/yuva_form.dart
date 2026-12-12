/// The Yuva Bharat calculator's state and rules, ported from
/// `apps/calculator/templates/calculator/health/yuva.html` in the Django
/// project. Each piece names the JS it mirrors.
///
/// Nothing here prices anything: the server's `price_yuva_quote` does. These
/// rules decide what the form shows, what it refuses before asking, and what
/// it sends.
library;

// --- Constants (the page's top-of-script block) -------------------------------

const yuvaMaxChildren = 4;
const yuvaMaxMembers = 6;
const yuvaFloaterMinMembers = 2;
const yuvaAdultAges = (18, 45);
const yuvaChildMaxAge = 25;
const yuvaChildMinDays = 91;
const yuvaHealthFromAge = 18;
const yuvaHeightRange = (120, 220);
const yuvaWeightRange = (35, 200);
const yuvaCiEntryAges = (18, 55);
const yuvaMaternityLimits = [50000, 75000, 100000];

const yuvaAgeUnderOneMessage =
    'For a child under 1, enter the date of birth: the 91-day minimum needs '
    'the exact date.';
const yuvaPlatinumNeedsSpouse =
    'Platinum covers husband and wife. Add the spouse to see the premium.';

/// `RIDER_CODES` / `RIDER_LABELS`, in the page's order.
const yuvaRiders = <(String, String)>[
  ('modern_treatment', 'Modern Treatment'),
  ('critical_illness', 'Critical Illness'),
  ('durable_medical', 'Durable Medical Devices'),
  ('pre_post', 'Pre & Post Hospitalisation'),
  ('consumables', 'Consumables / Non-Medical'),
];

/// `RIDER_MIN_SUM_INSURED`
const _riderMinSumInsured = {
  'critical_illness': 500000,
  'durable_medical': 500000,
  'pre_post': 500000,
  'consumables': 500000,
};

/// Sum insured options, value -> short label (`SI_SHORT`).
const yuvaSumInsuredOptions = <int, String>{
  500000: '₹5L',
  1000000: '₹10L',
  1500000: '₹15L',
  2500000: '₹25L',
  5000000: '₹50L',
  7500000: '₹75L',
  10000000: '₹1Cr',
};

const yuvaCoverOptions = {'individual': 'Individual', 'floater': 'Floater'};
const yuvaZoneOptions = {
  'zone_1': ('ZONE-1', 'Delhi, Mumbai, etc.'),
  'zone_2': ('ZONE-2', 'Rest of India'),
};
const yuvaPlanOptions = {
  'basic': 'Basic',
  'gold': 'Gold',
  'platinum': 'Platinum',
};
const yuvaTermOptions = {'1': '1 yr', '2': '2 yr', '3': '3 yr'};
const yuvaFrequencyOptions = {
  'yearly': 'Yearly',
  'half_yearly': 'Half-yearly',
  'quarterly': 'Quarterly',
  'monthly': 'Monthly',
};
const yuvaBpOptions = {
  'le_120_80': '≤120/80',
  'mid': '121–139/89',
  'gt_139_89': '>139/89',
};
const yuvaHba1cOptions = {'le_6_4': '≤ 6.4', 'gt_6_4': '> 6.4'};

/// `LONG_TERM_PERCENT`
const yuvaLongTermPercent = {'2': '5%', '3': '7%'};

// --- Members -------------------------------------------------------------------

enum YuvaRole { proposer, spouse, child }

/// One insured person (`newMember` + `MEMBER_DEFAULTS`).
class YuvaMember {
  YuvaMember(this.uid, this.role);

  /// Stable identity, so a result can be matched back to its card even after
  /// members are added or removed (`lastResultKeys`).
  final String uid;
  final YuvaRole role;

  /// 'age' or 'dob'.
  String entryMode = 'age';
  String dob = '';
  String age = '';
  int sumInsured = 500000;
  int? height = 170;
  int? weight = 70;
  String bpBand = 'le_120_80';
  String hba1c = 'le_6_4';
  bool hospitalised = false;
  final List<String> riders = [];
}

/// What [YuvaForm.memberCheck] found wrong with a member.
class MemberCheck {
  const MemberCheck({
    this.problems = const [],
    this.ageError,
    this.sizeError,
    this.badAge = false,
    this.badHeight = false,
    this.badWeight = false,
  });

  /// Short names of each problem, e.g. "Child 1: age".
  final List<String> problems;

  /// Shown under the age / date of birth box.
  final String? ageError;

  /// Shown under height and weight.
  final String? sizeError;

  final bool badAge;
  final bool badHeight;
  final bool badWeight;

  bool get ok => problems.isEmpty;
}

class YuvaForm {
  YuvaForm({DateTime Function()? clock}) : _clock = clock ?? DateTime.now {
    startDate = _iso(_clock());
    members.add(_newMember(YuvaRole.proposer));
  }

  final DateTime Function() _clock;
  int _seq = 0;

  // `uiState`
  String coverType = 'individual';
  String zoneType = 'zone_1';
  String planType = 'basic';
  late String startDate;
  String term = '1';
  String paymentFrequency = 'yearly';

  /// The policy's sum insured, used on floater cover only.
  int sumInsured = 500000;
  int maternityLimit = 0;

  final List<YuvaMember> members = [];

  bool get isFloater => coverType == 'floater';

  YuvaMember _newMember(YuvaRole role) => YuvaMember('m${++_seq}', role);

  // ===========================================================================
  // Dates and ages
  // ===========================================================================

  static String _iso(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-'
      '${d.month.toString().padLeft(2, '0')}-'
      '${d.day.toString().padLeft(2, '0')}';

  static DateTime? _parse(String v) {
    final m = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$').firstMatch(v);
    if (m == null) return null;
    return DateTime(int.parse(m[1]!), int.parse(m[2]!), int.parse(m[3]!));
  }

  static String ddmmyyyy(DateTime d) =>
      '${d.day.toString().padLeft(2, '0')}-'
      '${d.month.toString().padLeft(2, '0')}-${d.year}';

  /// `calculatePolicyDates`: the end is the day before the term's anniversary.
  String get endDateText {
    final s = _parse(startDate);
    if (s == null) return '';
    return ddmmyyyy(DateTime(s.year + int.parse(term), s.month, s.day - 1));
  }

  String get startDateText {
    final s = _parse(startDate);
    return s == null ? '' : ddmmyyyy(s);
  }

  /// `ageOn`: completed years on [onText].
  static int? ageOn(String dobText, String onText) {
    final dob = _parse(dobText), on = _parse(onText);
    if (dob == null || on == null) return null;
    var age = on.year - dob.year;
    final before =
        on.month < dob.month || (on.month == dob.month && on.day < dob.day);
    return before ? age - 1 : age;
  }

  /// `memberAge`
  int? memberAge(YuvaMember m) {
    if (m.entryMode == 'age') return int.tryParse(m.age.trim());
    return m.dob.isEmpty ? null : ageOn(m.dob, startDate);
  }

  /// `ageNoteText`: "Age 30 on 02-12-2026" under a date of birth.
  String ageNote(YuvaMember m) {
    if (m.entryMode == 'age' || m.dob.isEmpty) return '';
    final age = memberAge(m);
    final start = _parse(startDate);
    if (age == null || age < 0 || start == null) return '';
    return 'Age $age on ${ddmmyyyy(start)}';
  }

  /// `hasHealthAnswers`: children under 18 answer no health questions.
  bool hasHealthAnswers(YuvaMember m) {
    if (m.role != YuvaRole.child) return true;
    final age = memberAge(m);
    return age != null && age >= yuvaHealthFromAge;
  }

  static double bmiOf(int heightCm, int weightKg) {
    final metres = heightCm / 100;
    return weightKg / (metres * metres);
  }

  /// `sizeProblem`
  static String? sizeProblem(YuvaMember m) {
    bool outside(int? v, (int, int) r) => v == null || v < r.$1 || v > r.$2;
    if (outside(m.height, yuvaHeightRange)) {
      return 'Enter a height of ${yuvaHeightRange.$1} to ${yuvaHeightRange.$2} '
          'cm.';
    }
    if (outside(m.weight, yuvaWeightRange)) {
      return 'Enter a weight of ${yuvaWeightRange.$1} to ${yuvaWeightRange.$2} '
          'kg.';
    }
    return null;
  }

  String? bmiText(YuvaMember m) =>
      sizeProblem(m) != null
          ? 'BMI —'
          : 'BMI ${bmiOf(m.height!, m.weight!).toStringAsFixed(2)}';

  // ===========================================================================
  // Names
  // ===========================================================================

  int childOrdinal(YuvaMember m) =>
      members.where((x) => x.role == YuvaRole.child).toList().indexOf(m) + 1;

  /// `memberTitle`
  String memberTitle(YuvaMember m) => switch (m.role) {
    YuvaRole.child => 'Child ${childOrdinal(m)}',
    YuvaRole.proposer =>
      'Proposer (${yuvaAdultAges.$1} to ${yuvaAdultAges.$2} years)',
    YuvaRole.spouse =>
      'Spouse (${yuvaAdultAges.$1} to ${yuvaAdultAges.$2} years)',
  };

  /// `displayMemberName`
  String memberName(YuvaMember m) => switch (m.role) {
    YuvaRole.child => 'Child ${childOrdinal(m)}',
    YuvaRole.spouse => 'Spouse',
    YuvaRole.proposer => 'Proposer',
  };

  /// `summaryText`: the line a folded card shows.
  String summary(YuvaMember m) {
    final age = memberAge(m);
    final riders = m.riders.length;
    return [
      memberName(m),
      if (age != null) '$age yrs',
      if (!isFloater) yuvaSumInsuredOptions[m.sumInsured] ?? '',
      riders == 0
          ? 'no riders'
          : riders == 1
          ? '1 rider'
          : '$riders riders',
    ].where((s) => s.isNotEmpty).join(' · ');
  }

  // ===========================================================================
  // Roster
  // ===========================================================================

  int get spouseCount => members.where((m) => m.role == YuvaRole.spouse).length;
  int get childCount => members.where((m) => m.role == YuvaRole.child).length;
  bool get isFull => members.length >= yuvaMaxMembers;
  bool get canAddSpouse => spouseCount < 1 && !isFull;
  bool get canAddChild => childCount < yuvaMaxChildren && !isFull;

  YuvaMember? get spouse {
    for (final m in members) {
      if (m.role == YuvaRole.spouse) return m;
    }
    return null;
  }

  static const _rank = {
    YuvaRole.proposer: 0,
    YuvaRole.spouse: 1,
    YuvaRole.child: 2,
  };

  /// `addMember`. Returns the new member, or null when the roster is full.
  YuvaMember? addMember(YuvaRole role) {
    if (role == YuvaRole.spouse ? !canAddSpouse : !canAddChild) return null;
    if (role == YuvaRole.proposer) return null;
    final member = _newMember(role);
    members.add(member);
    // Stable sort by role: proposer, spouse, children in the order added.
    final ordered = [...members]
      ..sort((a, b) => _rank[a.role]!.compareTo(_rank[b.role]!));
    members
      ..clear()
      ..addAll(ordered);
    _afterRosterChange();
    return member;
  }

  /// `removeMember`: never the proposer.
  void removeMember(YuvaMember m) {
    if (m.role == YuvaRole.proposer) return;
    members.remove(m);
    _afterRosterChange();
  }

  void _afterRosterChange() {
    pruneAllRiders();
    if (!maternityAvailable) maternityLimit = 0;
  }

  /// `memberNote`
  String get memberNote =>
      isFull
          ? 'Six members is the maximum: the proposer, a spouse and up to '
              '$yuvaMaxChildren children.'
          : 'A policy covers the proposer, a spouse and up to $yuvaMaxChildren '
              'children — six members in all. ${members.length} on this quote.';

  // ===========================================================================
  // Policy choices
  // ===========================================================================

  /// `setMatrixChoice('coverType', ...)`: a floater starts from the
  /// proposer's sum insured.
  void setCoverType(String value) {
    if (value == coverType) return;
    coverType = value;
    if (isFloater) sumInsured = members.first.sumInsured;
    pruneAllRiders();
  }

  /// `setMatrixChoice('planType', ...)`: Platinum adds the spouse it needs.
  /// Returns the spouse if one was added.
  YuvaMember? setPlan(String value) {
    planType = value;
    YuvaMember? added;
    if (value == 'platinum' && spouse == null && !isFull) {
      added = addMember(YuvaRole.spouse);
    }
    if (!maternityAvailable) maternityLimit = 0;
    return added;
  }

  void setSumInsured(int value) {
    sumInsured = value;
    pruneAllRiders();
  }

  void setMemberSumInsured(YuvaMember m, int value) {
    m.sumInsured = value;
    pruneAllRiders();
  }

  /// `refreshPlanNote`
  String get planNote =>
      spouse != null
          ? 'Platinum covers husband and wife, and this policy has both.'
          : planType == 'platinum'
          ? yuvaPlatinumNeedsSpouse
          : 'Platinum covers husband and wife: choosing it adds the spouse.';

  /// `maternityAvailable`: Platinum with a spouse only.
  bool get maternityAvailable => planType == 'platinum' && spouse != null;

  /// `totalLabel`
  String get totalLabel {
    final years = int.parse(term);
    return years > 1
        ? 'Total for $years years, paid now'
        : 'Total premium (whole term)';
  }

  // ===========================================================================
  // Riders
  // ===========================================================================

  /// `riderUnavailable`: why [m] cannot take [code], or null.
  String? riderUnavailable(YuvaMember m, String code) {
    final minimum = _riderMinSumInsured[code];
    final si = isFloater ? sumInsured : m.sumInsured;
    if (minimum != null && si < minimum) {
      return 'Needs a sum insured of at least ₹${_indian(minimum)}.';
    }
    if (code == 'critical_illness') {
      final age = memberAge(m);
      if (age == null) {
        return m.entryMode == 'age'
            ? 'Enter the age first.'
            : 'Enter the date of birth first.';
      }
      if (age < yuvaCiEntryAges.$1 || age > yuvaCiEntryAges.$2) {
        return 'Entry ages ${yuvaCiEntryAges.$1} to ${yuvaCiEntryAges.$2} '
            'only; this member is $age.';
      }
    }
    return null;
  }

  static String _indian(int n) {
    final s = '$n';
    if (s.length <= 3) return s;
    final head = s.substring(0, s.length - 3);
    final pairs = <String>[];
    for (var end = head.length; end > 0; end -= 2) {
      pairs.insert(0, head.substring(end - 2 < 0 ? 0 : end - 2, end));
    }
    return '${pairs.join(',')},${s.substring(s.length - 3)}';
  }

  /// `pruneRiders` for everyone: drop riders a member can no longer take.
  void pruneAllRiders() {
    for (final m in members) {
      m.riders.removeWhere((code) => riderUnavailable(m, code) != null);
    }
  }

  /// `setRider`
  void setRider(YuvaMember m, String code, bool on) {
    if (on && riderUnavailable(m, code) != null) return;
    if (on == m.riders.contains(code)) return;
    on ? m.riders.add(code) : m.riders.remove(code);
  }

  List<YuvaMember> eligibleFor(String code) =>
      members.where((m) => riderUnavailable(m, code) == null).toList();

  /// `columnState`: 'off', 'partial' or 'all'.
  String columnState(String code) {
    final able = eligibleFor(code);
    final taken = able.where((m) => m.riders.contains(code)).length;
    if (able.isEmpty || taken == 0) return 'off';
    return taken == able.length ? 'all' : 'partial';
  }

  /// `toggleRiderColumn`: tick for everyone eligible, or untick everyone.
  void toggleRiderColumn(String code) {
    final turnOn = columnState(code) != 'all';
    for (final m in eligibleFor(code)) {
      setRider(m, code, turnOn);
    }
  }

  // ===========================================================================
  // Checks before pricing
  // ===========================================================================

  static int _daysBetween(String from, String to) {
    final a = _parse(from), b = _parse(to);
    if (a == null || b == null) return 0;
    return DateTime.utc(
      b.year,
      b.month,
      b.day,
    ).difference(DateTime.utc(a.year, a.month, a.day)).inDays;
  }

  /// `memberProblems`
  MemberCheck memberCheck(YuvaMember m) {
    final problems = <String>[];
    String? ageError;
    String? sizeError;
    var badAge = false, badHeight = false, badWeight = false;
    final who = memberTitle(m).replaceFirst(RegExp(r' \(.*\)$'), '');
    final byAge = m.entryMode == 'age';
    final age = memberAge(m);
    String adultRange() =>
        'Yuva Bharat covers ages ${yuvaAdultAges.$1} to ${yuvaAdultAges.$2}.';
    String childRange() =>
        'Dependent children are covered up to $yuvaChildMaxAge.';

    if (byAge && m.age.trim().isEmpty) {
      problems.add('$who: age');
    } else if (byAge && age == 0) {
      ageError = yuvaAgeUnderOneMessage;
      problems.add('$who: age');
    } else if (byAge) {
      if (age == null) {
        problems.add('$who: age');
      } else if (m.role == YuvaRole.child) {
        if (age > yuvaChildMaxAge) {
          ageError = '$who is $age on the policy start date. ${childRange()}';
          problems.add('$who: age');
        }
      } else if (age < yuvaAdultAges.$1 || age > yuvaAdultAges.$2) {
        ageError = '$who is $age on the policy start date. ${adultRange()}';
        problems.add('$who: age');
      }
    } else if (m.dob.isEmpty) {
      problems.add('$who: date of birth');
    } else if (m.role == YuvaRole.child) {
      if (_daysBetween(m.dob, startDate) < yuvaChildMinDays) {
        ageError =
            'A dependent child must be at least $yuvaChildMinDays days old on '
            'the policy start date.';
        problems.add('$who: age');
      } else if (age != null && age > yuvaChildMaxAge) {
        ageError = '$who is $age on the policy start date. ${childRange()}';
        problems.add('$who: age');
      }
    } else if (age != null &&
        (age < yuvaAdultAges.$1 || age > yuvaAdultAges.$2)) {
      ageError = '$who is $age on the policy start date. ${adultRange()}';
      problems.add('$who: age');
    }
    badAge = problems.isNotEmpty;

    if (hasHealthAnswers(m)) {
      final size = sizeProblem(m);
      if (size != null) {
        sizeError = size;
        problems.add('$who: height and weight');
        if (size.contains('height')) {
          badHeight = true;
        } else {
          badWeight = true;
        }
      } else {
        final bmi = bmiOf(m.height!, m.weight!);
        if (bmi < 18.5) {
          sizeError =
              'BMI ${bmi.toStringAsFixed(2)} is below the minimum of 18.5 — '
              'check the height and weight.';
          problems.add('$who: BMI');
          badHeight = badWeight = true;
        }
      }
    }
    return MemberCheck(
      problems: problems,
      ageError: ageError,
      sizeError: sizeError,
      badAge: badAge,
      badHeight: badHeight,
      badWeight: badWeight,
    );
  }

  /// `platinumProblem`
  String? get platinumProblem {
    if (planType != 'platinum') return null;
    final s = spouse;
    if (s == null) return yuvaPlatinumNeedsSpouse;
    if (!memberCheck(s).ok) {
      return 'Platinum covers husband and wife. Finish the spouse’s details '
          'to see the premium.';
    }
    return null;
  }

  /// `yuvaMemberError`: a floater needs two members.
  String? get rosterError =>
      isFloater && members.length < yuvaFloaterMinMembers
          ? 'A floater covers $yuvaFloaterMinMembers to $yuvaMaxMembers members — '
              'add a spouse or a child, or choose individual cover.'
          : null;

  /// `inputProblems`
  List<String> inputProblems() => [
    for (final m in members) ...memberCheck(m).problems,
    if (rosterError != null) 'members',
    if (platinumProblem != null) 'platinum',
  ];

  bool _entryBlank(YuvaMember m) =>
      m.entryMode == 'age' ? m.age.trim().isEmpty : m.dob.isEmpty;

  /// `blockingMessage`: the one line shown instead of a premium.
  String blockingMessage(List<String> problems) {
    final platinum = platinumProblem;
    if (platinum != null) return platinum;
    final blank = members.where(_entryBlank).toList();
    if (blank.isNotEmpty && problems.length == blank.length) {
      if (blank.length == 1) {
        final m = blank.first;
        final box = m.entryMode == 'age' ? 'age' : 'date of birth';
        final whose =
            m.role == YuvaRole.child
                ? "${memberName(m)}'s"
                : "the ${m.role.name}'s";
        return 'Enter $whose $box to see the premium.';
      }
      if (blank.every((m) => m.entryMode == 'dob')) {
        return 'Enter each member’s date of birth to see the premium.';
      }
      if (blank.every((m) => m.entryMode == 'age')) {
        return "Enter each member's age to see the premium.";
      }
      return "Enter each member's age or date of birth to see the premium.";
    }
    return 'Correct the highlighted details to see the premium.';
  }

  // ===========================================================================
  // The request
  // ===========================================================================

  /// `memberPayload`
  Map<String, dynamic> _memberPayload(YuvaMember m) => {
    'role': m.role.name,
    if (m.entryMode == 'age')
      'age': int.tryParse(m.age.trim())
    else
      'dob': m.dob,
    if (!isFloater) 'sumInsured': m.sumInsured,
    if (m.riders.isNotEmpty) 'riders': [...m.riders],
    if (hasHealthAnswers(m)) ...{
      'bpBand': m.bpBand,
      'hba1c': m.hba1c,
      'heightCm': m.height,
      'weightKg': m.weight,
      'hospitalisedLast3y': m.hospitalised,
    },
  };

  /// `buildYuvaPayload`: field for field what the web sends.
  Map<String, dynamic> buildPayload() => {
    'planType': planType,
    'zoneType': zoneType,
    'coverType': coverType,
    'paymentFrequency': paymentFrequency,
    'policyTerm': int.parse(term),
    'policyStartDate': startDate,
    'members': [for (final m in members) _memberPayload(m)],
    if (isFloater) 'sumInsured': sumInsured,
    if (maternityLimit > 0 && maternityAvailable)
      'maternityLimit': maternityLimit,
  };
}
