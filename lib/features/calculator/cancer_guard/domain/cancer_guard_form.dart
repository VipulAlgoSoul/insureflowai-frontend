/// The Cancer Guard calculator's state and rules, ported from
/// `apps/calculator/templates/calculator/health/cancer_guard.html` in the
/// Django project. Each piece names the JS it mirrors.
///
/// Nothing here prices anything: the server's
/// `calculate_cancer_guard_premium` does, and decides every rule. Like the
/// page, this only greys out the sums insured the chart's new-business table
/// does not allow, and decides what is sent.
library;

// --- What the page view injects (`health_cancer_guard`) ----------------------
//
// Snapshot of the page's context, taken from the live backend on 2 Dec 2026:
//   genders    = list(cancer_guard_service.GENDERS.items())
//   categories = list(cancer_guard_service.CATEGORIES.items())
//   rules      = cancer_guard_service.page_rules()   (the `cgRules` JSON)
// The app has no config API, so these are copied here. The server applies the
// same table and refuses regardless, so a stale copy can only grey out too
// much or too little; it can never price wrongly.

/// The page's gender select, in order; the first is selected.
const cancerGuardGenders = <(String, String)>[
  ('male', 'Male'),
  ('female', 'Female'),
  ('third_gender', 'Third Gender'),
];

/// The page's "Tobacco use" select, in order; the first is selected.
const cancerGuardCategories = <(String, String)>[
  ('non_tobacco', 'Non-tobacco user / non-smoker'),
  ('aggregate', 'Tobacco user / smoker (Aggregate rates)'),
];

/// `cgRules`, from `cancer_guard_service.page_rules()`.
class CancerGuardRules {
  const CancerGuardRules({
    required this.sumsInsured,
    required this.newBusiness,
    required this.minEntryAgeMonths,
    required this.maxEntryAge,
    required this.entryAgeRefusal,
  });

  /// `sums_insured`: (value, label), in order.
  final List<(int, String)> sumsInsured;

  /// `new_business`: (highest age, sums insured); the first row the age fits
  /// wins.
  final List<(int, List<int>)> newBusiness;
  final int minEntryAgeMonths;
  final int maxEntryAge;
  final String entryAgeRefusal;

  /// The live backend's `page_rules()` on 2 Dec 2026.
  static const snapshot = CancerGuardRules(
    sumsInsured: [
      (500000, '₹5 Lakh'),
      (1000000, '₹10 Lakh'),
      (1500000, '₹15 Lakh'),
      (2500000, '₹25 Lakh'),
      (5000000, '₹50 Lakh'),
    ],
    newBusiness: [
      (50, [500000, 1000000, 1500000, 2500000, 5000000]),
      (55, [500000, 1000000, 1500000]),
      (60, [500000, 1000000]),
      (65, [500000]),
    ],
    minEntryAgeMonths: 3,
    maxEntryAge: 65,
    entryAgeRefusal:
        'New Cancer Guard policies are for ages 3 months to 65. '
        "Tick 'Renewing' for an existing policy.",
  );

  /// `SI_LABELS`
  String label(int value) {
    for (final (v, l) in sumsInsured) {
      if (v == value) return l;
    }
    return '$value';
  }
}

/// A day, as the page's `parseDay` reads `yyyy-mm-dd`.
typedef Day = ({int y, int m, int d});

/// One sum insured option as `syncSumInsured` leaves it.
class SumInsuredOption {
  const SumInsuredOption(this.value, this.label, {this.disabled = false});
  final int value;

  /// With " (not for a new policy at this age)" when [disabled].
  final String label;
  final bool disabled;
}

class CancerGuardForm {
  CancerGuardForm({
    DateTime Function()? clock,
    this.rules = CancerGuardRules.snapshot,
  }) : _clock = clock ?? DateTime.now {
    // `value="{{ today }}"`; the first gender, category and sum insured are
    // selected.
    policyStartDate = _iso(_clock());
    sumInsured = rules.sumsInsured.first.$1;
    syncSumInsured();
  }

  final DateTime Function() _clock;
  final CancerGuardRules rules;

  late String policyStartDate;
  String dob = '';
  String gender = cancerGuardGenders.first.$1;
  String category = cancerGuardCategories.first.$1;

  /// Null is the page's "Choose a sum insured" (value '').
  int? sumInsured;
  bool isRenewal = false;

  /// `chosenRiders`: rider codes, in the order ticked.
  List<String> chosenRiders = [];

  // What `syncSumInsured` last decided.
  String ageText = '';
  String siNotice = '';

  /// `clearedNote`: why a chosen sum insured was cleared; it stays until the
  /// agent picks a sum insured again.
  String clearedNote = '';

  /// Sums insured the entry age allows; null when every one is (renewal, or
  /// no age yet).
  List<int>? _allowed;
  String _reason = '';

  DateTime today() {
    final now = _clock();
    return DateTime(now.year, now.month, now.day);
  }

  static String _iso(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-'
      '${d.month.toString().padLeft(2, '0')}-'
      '${d.day.toString().padLeft(2, '0')}';

  // ===========================================================================
  // Dates and ages
  // ===========================================================================

  /// `parseDay`
  static Day? parseDay(String value) {
    final m = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$').firstMatch(value);
    if (m == null) return null;
    return (y: int.parse(m[1]!), m: int.parse(m[2]!), d: int.parse(m[3]!));
  }

  /// `completedAge`: completed years on the start date, as the server's
  /// `age_on`.
  static int completedAge(Day dob, Day start) {
    final beforeBirthday =
        start.m < dob.m || (start.m == dob.m && start.d < dob.d);
    return start.y - dob.y - (beforeBirthday ? 1 : 0);
  }

  /// `underMinimumMonths`
  bool underMinimumMonths(Day dob, Day start) {
    var months = (start.y - dob.y) * 12 + (start.m - dob.m);
    if (start.d < dob.d) months -= 1;
    return months < rules.minEntryAgeMonths;
  }

  /// `allowedSums`
  List<int> allowedSums(int age) {
    for (final (highest, sums) in rules.newBusiness) {
      if (age <= highest) return sums;
    }
    return const [];
  }

  /// `ruleText`: "At age 58 a new policy may take ₹5 Lakh or ₹10 Lakh."
  String ruleText(int age, List<int> sums) {
    final labels = sums.map(rules.label).toList();
    final allowed =
        labels.length == 1
            ? labels.first
            : '${labels.sublist(0, labels.length - 1).join(', ')} or '
                '${labels.last}';
    return 'At age $age a new policy may take $allowed.';
  }

  // ===========================================================================
  // Sum insured
  // ===========================================================================

  /// `syncSumInsured`: grey out the sums insured the entry age does not allow
  /// (new business only). A chosen one that is no longer allowed is cleared,
  /// with one line saying why.
  void syncSumInsured() {
    final dobDay = parseDay(dob);
    final start = parseDay(policyStartDate);
    var reason = '';
    List<int>? allowed;
    ageText = '';
    if (dobDay != null && start != null) {
      final age = completedAge(dobDay, start);
      if (age >= 0) ageText = 'Age $age on the policy start date';
      if (!isRenewal && age >= 0) {
        if (underMinimumMonths(dobDay, start) || age > rules.maxEntryAge) {
          allowed = const [];
          reason = rules.entryAgeRefusal;
        } else {
          allowed = allowedSums(age);
          reason = ruleText(age, allowed);
        }
      }
    }
    _allowed = allowed;
    _reason = reason;

    final chosen = sumInsured;
    if (chosen != null && allowed != null && !allowed.contains(chosen)) {
      sumInsured = null;
      clearedNote = '${rules.label(chosen)} was cleared. $reason';
    }
    if (clearedNote.isNotEmpty && sumInsured == null) {
      siNotice = clearedNote;
    } else if (allowed != null && allowed.length < rules.sumsInsured.length) {
      siNotice = reason;
    } else {
      siNotice = '';
    }
  }

  /// The select's options as `syncSumInsured` leaves them.
  List<SumInsuredOption> get sumInsuredOptions => [
    for (final (value, label) in rules.sumsInsured)
      if (_allowed != null && !_allowed!.contains(value))
        SumInsuredOption(
          value,
          '$label (not for a new policy at this age)',
          disabled: true,
        )
      else
        SumInsuredOption(value, label),
  ];

  /// Why a greyed-out option is off (the option's `title`).
  String get disabledReason => _reason;

  /// The sum insured select's `change`: the cleared line goes.
  void chooseSumInsured(int? value) {
    clearedNote = '';
    sumInsured = value;
  }

  // ===========================================================================
  // Checks before pricing and the request
  // ===========================================================================

  /// The two checks `calculatePremium` makes before sending; null when it
  /// may send.
  String? get blockingMessage {
    if (dob.isEmpty) return "Enter the proposer's date of birth.";
    if (sumInsured == null) return 'Choose a sum insured.';
    return null;
  }

  /// `quotePayload`: field for field what the page sends.
  Map<String, dynamic> buildPayload() => {
    'policyStartDate': policyStartDate,
    'dob': dob,
    'gender': gender,
    'category': category,
    'sumInsured': sumInsured == null ? '' : '$sumInsured',
    'isRenewal': isRenewal,
    'riders': [...chosenRiders],
  };

  /// A rider box's `change`.
  void setRider(String code, bool on) {
    if (on) {
      if (!chosenRiders.contains(code)) chosenRiders = [...chosenRiders, code];
    } else {
      chosenRiders = chosenRiders.where((c) => c != code).toList();
    }
  }

  /// After a priced answer: `chosenRiders = result.riders.map(r => r.code)`.
  void takeRidersFrom(Map<String, dynamic> result) {
    final riders = result['riders'];
    if (riders is List) {
      chosenRiders = [
        for (final r in riders)
          if (r is Map && r['code'] is String) r['code'] as String,
      ];
    }
  }

  /// The `calcNotice` line after a priced answer: each rider the server
  /// unticked, and why.
  static String removedNotice(Map<String, dynamic> result) {
    final removed = result['riders_removed'];
    if (removed is! List) return '';
    return [
      for (final r in removed)
        if (r is Map) '${r['label']} was unticked: ${r['reason']}',
    ].join(' ');
  }
}
