/// Takes the client's personal details out of text read from a document, on
/// the phone, before LashwanaAI sends it to the server (and from there to the
/// AI model). The server and the model see `[NAME]`, `[ADDRESS]`, `[PHONE]`,
/// `[EMAIL]`, `[PAN]`, `[AADHAAR]` or `[PIN]` in their place.
///
/// Kept: what a quote needs (insurer, vehicle, registration and policy
/// numbers, dates, IDV, NCB, premiums, the city).
///
/// Best effort, by rule: phone numbers, emails, PAN and Aadhaar are caught by
/// their shape; names and addresses by the label printed before them
/// ("Insured Name", "Address", ...), by Mr/Mrs/Smt/Shri, and by the client
/// names already in the agent's renewal register on this phone. A name in
/// running text with none of these around it is not caught.
library;

/// The cleaned text and how many of each kind were taken out.
class Redaction {
  const Redaction(this.text, this.removed);

  final String text;

  /// Kind (`name`, `address`, `phone`, `email`, `pan`, `aadhaar`, `pin`) to
  /// count. Only kinds that were found.
  final Map<String, int> removed;

  bool get changed => removed.isNotEmpty;

  /// "2 names, 1 phone number" for the chat; empty when nothing was found.
  String get summary {
    const words = {
      'name': ('name', 'names'),
      'address': ('address', 'addresses'),
      'phone': ('phone number', 'phone numbers'),
      'email': ('email', 'emails'),
      'pan': ('PAN', 'PANs'),
      'aadhaar': ('Aadhaar number', 'Aadhaar numbers'),
      'pin': ('PIN code', 'PIN codes'),
    };
    return [
      for (final e in words.entries)
        if (removed[e.key] case final n? when n > 0)
          '$n ${n == 1 ? e.value.$1 : e.value.$2}',
    ].join(', ');
  }
}

class PiiRedactor {
  PiiRedactor({Iterable<String> knownNames = const []})
    : _knownNames = _usableNames(knownNames);

  final List<String> _knownNames;

  static const _placeholders = {
    'name': '[NAME]',
    'address': '[ADDRESS]',
    'phone': '[PHONE]',
    'email': '[EMAIL]',
    'pan': '[PAN]',
    'aadhaar': '[AADHAAR]',
    'pin': '[PIN]',
  };

  Redaction redact(String input) {
    final counts = <String, int>{};
    void count(String kind) => counts[kind] = (counts[kind] ?? 0) + 1;
    String mark(String kind) {
      count(kind);
      return _placeholders[kind]!;
    }

    var text = input;

    // 1. Shapes that cannot be anything else.
    text = text.replaceAllMapped(_email, (_) => mark('email'));
    text = text.replaceAllMapped(_pan, (_) => mark('pan'));
    text = text.replaceAllMapped(_panLabelled, (m) => '${m[1]}${mark('pan')}');
    text = text.replaceAllMapped(_aadhaarSpaced, (_) => mark('aadhaar'));
    text = text.replaceAllMapped(_aadhaarLabelled, (m) => '${m[1]}${mark('aadhaar')}');

    // 2. Labelled lines: addresses (which may run over several lines) first,
    // so their PIN codes and phone numbers go with them; then names.
    final names = <String>{};
    text = _redactLetterBlock(text, () => mark('address'));
    text = _redactAddresses(text, () => mark('address'));
    text = text.replaceAllMapped(_phoneLabelled, (m) => '${m[1]}${mark('phone')}');
    text = _redactLabelledNames(text, names, () => mark('name'));
    text = text.replaceAllMapped(_honorificName, (m) {
      final name = _takeName(m[2]!, strict: true);
      if (name == null) return m[0]!;
      names.add(name);
      return '${m[1]}${mark('name')}${m[2]!.substring(name.length)}';
    });
    text = text.replaceAllMapped(_familyMember, (m) {
      final name = _takeName(m[2]!, strict: true);
      if (name == null || name.length != m[2]!.length) return m[0]!;
      names.add(name);
      return '${m[1]}${mark('name')}${m[3]}';
    });

    // 3. Bare mobile numbers, unless the line says it is a policy, receipt
    // or similar number.
    text = text.replaceAllMapped(_mobile, (m) {
      final lineStart = text.lastIndexOf('\n', m.start) + 1;
      final before = text.substring(lineStart, m.start);
      if (_notAPhone.hasMatch(before)) return m[0]!;
      return mark('phone');
    });
    // OCR reads 0 as O, 5 as S, 1 as I or l: "9876S43210".
    text = text.replaceAllMapped(_misreadNumber, (m) {
      final digits = m[0]!
          .replaceAll(RegExp('[Oo]'), '0')
          .replaceAll(RegExp('[Il]'), '1')
          .replaceAll('S', '5');
      if (!RegExp(r'^(?:\+?91|0)?[6-9][0-9]{9}$').hasMatch(digits)) return m[0]!;
      final lineStart = text.lastIndexOf('\n', m.start) + 1;
      if (_notAPhone.hasMatch(text.substring(lineStart, m.start))) return m[0]!;
      return mark('phone');
    });
    text = text.replaceAllMapped(_pinAfterPlace, (m) {
      final place = m[1]!.replaceAll(RegExp(r'[^A-Za-z]'), '').toLowerCase();
      if (_moneyWord.hasMatch(m[1]!) || _vocabulary.contains(place)) {
        return m[0]!;
      }
      return '${m[1]}${mark('pin')}';
    });
    text = text.replaceAllMapped(_pinLabelled, (m) => '${m[1]}${mark('pin')}');

    // 4. The same names wherever else they appear, and the register's names.
    // "VINEETH  R" is also looked for as "Vineeth" (tables drop initials).
    for (final name in names.toList()) {
      final full = _wordsOf(name).where((w) => w.replaceAll('.', '').length >= 3);
      if (full.isNotEmpty && full.length < _wordsOf(name).length) {
        names.add(full.join(' '));
      }
    }
    for (final name in {...names, ..._knownNames}) {
      if (name.replaceAll(RegExp(r'[^A-Za-z]'), '').length < 4) continue;
      if (_wordsOf(name).every((w) => _isVocabulary(w))) continue;
      final pattern = RegExp(
        '(?<![A-Za-z])${_spaced(name)}(?![A-Za-z])',
        caseSensitive: false,
      );
      text = text.replaceAllMapped(pattern, (_) => mark('name'));
    }

    return Redaction(text, Map.unmodifiable(counts));
  }

  // ---------------------------------------------------------------- names

  /// "Insured Name", "Name of the Proposer", "S/W/D of": clearly about a
  /// person, so even a single space may separate them from the name (OCR
  /// often loses the colon).
  static const _strongLabels =
      r"name\s+of\s+(?:the\s+)?(?:insured|proposer|policy\s*holder|owner|nominee|appointee|customer|client|person)"
      r"|(?:insured|proposer|policy[ \t]*holder|registered[ \t]+owner|owner|nominee|customer|client|appointee|guardian|father|mother|spouse|husband|wife)(?:'s)?[ \t]*(?:full[ \t]+)?name"
      r"|(?:father|husband|guardian)(?:'s)?\s*/\s*(?:father|husband|guardian)(?:'s)?\s*name"
      r"|s\s*/\s*w\s*/\s*d(?:\s*/\s*o|\s+of)"
      r"|[sdwc]\s*/\s*o"
      r"|(?:son|daughter|wife|care)\s+of";

  /// "Insured", "Owner", "Name": also used for other things ("Sum Insured",
  /// "Owner Driver"), so only with a colon, a dash, a wide gap or a new line.
  static const _weakLabels =
      r"insured|proposer|policy\s*holder|registered\s+owner|owner|nominee|appointee|name";

  /// Group 1: a strong label, 2 its separator; 3: a weak label, 4 its
  /// separator.
  static final _nameLabel = RegExp(
    "(?<![A-Za-z])(?:($_strongLabels)"
    r"(\s*(?:[:\-–|]|\.\s)\s*|\s+)"
    "|($_weakLabels)"
    r"(\s*(?:[:\-–|]|\.\s)\s*|\s{2,}|\s*\n\s*))",
    caseSensitive: false,
  );

  /// Words before "name" that make it something other than a person's name.
  static final _notAPersonName = RegExp(
    r'(?:sum|total|insurer|insurance|company|product|plan|policy|branch|office|bank|financier|hypothecat\w*|hospital|tpa|garage|dealer|model|make|variant|scheme|rto|intermediary|agent|broker|file|document|cover|vehicle|scan|user)\s*$',
    caseSensitive: false,
  );

  /// A person's name: letters, spaces, dots and apostrophes, up to 6 words,
  /// stopping at two spaces, a separator, a digit or the next label.
  static final _nameValue = RegExp(
    r"^(?:[A-Za-z][A-Za-z.']*)(?:[ ][A-Za-z][A-Za-z.']*|[ ]{2}[A-Z]\.?(?![A-Za-z])){0,6}",
  );

  static final _stopWords = RegExp(
    r'^(?:address|mobile|phone|email|e-mail|reg|dob|relation|relationship|no|occupation|pan|aadhaar|id|gstin|customer|client|proposer|owner|of|and|for|the|with|in|on|at|or|by|is|be|as|per)$',
    caseSensitive: false,
  );

  /// Words of insurance and vehicle documents that are never part of a
  /// client's name: a "name" that reaches one stops there ("ANIL KUMAR
  /// Maruti Swift" keeps the car), and one that starts with one is no name
  /// ("Name: Comprehensive Package", "Insured / Declared Value").
  static const _vocabulary = {
    'policy', 'schedule', 'insurance', 'insured', 'insurer', 'assurance',
    'general', 'company', 'co', 'ltd', 'limited', 'private', 'car', 'package',
    'comprehensive', 'liability', 'only', 'third', 'party', 'standalone',
    'own', 'damage', 'od', 'tp', 'motor', 'two', 'wheeler', 'commercial',
    'vehicle', 'goods', 'carrying', 'passenger', 'health', 'mediclaim',
    'floater', 'individual', 'family', 'cover', 'premium', 'value', 'declared',
    'sum', 'idv', 'ncb', 'bonus', 'addon', 'addons', 'zero', 'dep',
    'depreciation', 'rsa', 'roadside', 'assistance', 'engine', 'protect',
    'key', 'return', 'invoice', 'consumables', 'tyre', 'personal', 'accident',
    'pa', 'driver', 'paid', 'unnamed', 'petrol', 'diesel', 'cng', 'lpg',
    'electric', 'hybrid', 'cc', 'kw', 'seating', 'capacity', 'make', 'maker',
    'model', 'variant', 'year', 'manufacture', 'registration', 'date',
    'chassis', 'number', 'rto', 'zone', 'state', 'india', 'total', 'net',
    'gross', 'gst', 'tax', 'amount', 'rs', 'inr', 'rupees', 'receipt',
    'period', 'from', 'to', 'expiry', 'start', 'end', 'details',
    'particulars', 'plan', 'product', 'type', 'hypothecation', 'financier',
    'bank', 'nominee', 'gender', 'male', 'female', 'age', 'sex', 'self',
    'spouse', 'son', 'daughter', 'father', 'mother', 'wife', 'husband',
    'occupation', 'salaried', 'business', 'agent', 'code', 'branch',
    'office', 'issued', 'issue', 'previous', 'renewal', 'new', 'old',
    'maruti', 'suzuki', 'hyundai', 'honda', 'tata', 'mahindra', 'toyota',
    'kia', 'renault', 'nissan', 'ford', 'skoda', 'volkswagen', 'mg', 'jeep',
    'bmw', 'audi', 'mercedes', 'benz', 'bajaj', 'hero', 'tvs', 'yamaha',
    'royal', 'enfield', 'ktm', 'ather', 'ola', 'swift', 'dzire', 'alto',
    'wagon', 'baleno', 'brezza', 'ertiga', 'celerio', 'creta', 'venue',
    'verna', 'amaze', 'nexon', 'punch', 'tiago', 'altroz', 'xuv', 'scorpio',
    'thar', 'bolero', 'innova', 'fortuner', 'glanza', 'seltos', 'sonet',
    'kwid', 'splendor', 'activa', 'pulsar', 'apache', 'jupiter', 'classic',
    'vxi', 'lxi', 'zxi', 'vdi', 'ldi', 'zdi',
    // Policy wording and table fillers.
    'section', 'clause', 'maximum', 'minimum', 'limit', 'limits', 'any',
    'all', 'see', 'none', 'na', 'nil', 'not', 'applicable', 'yes',
    'basic', 'cumulative', 'cumulat', 'pre', 'post', 'hospitalisation',
    'hospitalization', 'rider', 'riders', 'maternity', 'optional', 'critical',
    'illness', 'medical', 'expenses', 'treatment', 'modern', 'durable',
    'devices', 'proportionate', 'deduction', 'platinum', 'gold', 'silver',
    'diamond', 'opted', 'loss', 'theft', 'fire', 'death', 'injury',
    'disability', 'hospital', 'claim', 'claims', 'exclusion', 'exclusions',
    'condition', 'conditions', 'subject', 'including', 'provided', 'shall',
    'deemed', 'liable', 'such', 'this', 'that', 'which', 'where', 'person',
    'persons', 'member', 'members', 'contact', 'email', 'mobile',
    'phone', 'customer', 'id', 'abha', 'relation', 'relationship', 'dob',
    'birth', 'tpa', 'unit', 'division', 'colour', 'color', 'body', 'sac',
    'hsn', 'uin', 'cin', 'irda', 'irdai', 'reg', 'regn',
  };

  /// A family member in a health policy's table: "2. RAHUL VARMA (Son)".
  static final _familyMember = RegExp(
    r"((?:^|\n)[ \t]*(?:\d{1,2}[.)][ \t]*)?)([A-Z][A-Za-z.']+(?:[ ][A-Z][A-Za-z.']+){0,4})"
    r"((?:[ \t]*[(\-–,][ \t]*|[ \t]+)(?:self|spouse|wife|husband|son|daughter|father|mother|brother|sister|father-in-law|mother-in-law)\b)",
    caseSensitive: false,
  );

  static String _redactLabelledNames(
    String text,
    Set<String> names,
    String Function() mark,
  ) {
    final out = StringBuffer();
    var from = 0;
    for (final m in _nameLabel.allMatches(text)) {
      if (m.start < from) continue;
      final lineStart = text.lastIndexOf('\n', m.start) + 1;
      if (_notAPersonName.hasMatch(text.substring(lineStart, m.start))) {
        continue;
      }
      final strong = m[1] != null;
      final punctuated = RegExp(r'[:\-–|.]').hasMatch(m[2] ?? m[4]!);
      var valueStart = m.end;
      String? take(int at) =>
          strong
              ? _takeLabelledName(text.substring(at))
              : _takeName(
                text.substring(at),
                strict: true,
                twoWords: !punctuated,
              );
      var value = take(valueStart);
      if (value == null && strong) {
        // A row of column titles ("Insured Name   Policy Number") with the
        // values on the next line: the name starts that line.
        final lineEnd = text.indexOf('\n', valueStart);
        if (lineEnd < 0) continue;
        final restOfLine = text.substring(valueStart, lineEnd);
        if (!RegExp(r'^[A-Za-z ./()]*$').hasMatch(restOfLine)) continue;
        valueStart = lineEnd + 1;
        value = take(valueStart);
      }
      if (value == null) continue;
      // A loose label's single word is not looked for elsewhere: one wrong
      // guess ("Insured - Maximum") must not spread through the document.
      if (strong || _wordsOf(value).length >= 2) names.add(value.trim());
      out
        ..write(text.substring(from, valueStart))
        ..write(mark());
      from = valueStart + value.length;
    }
    out.write(text.substring(from));
    return out.toString();
  }

  /// After a strong label: everything up to the next field on the line, so
  /// a business ("THE MANAGING PARTNER RAHIM K A", "M/S LOTUS
  /// TILES") goes as well as a person. Stops at a bracket, a digit, a
  /// wide gap or the next label; cut at the first insurance word.
  static String? _takeLabelledName(String rest) {
    final m = _labelledValue.firstMatch(rest);
    if (m == null) return null;
    final value = m[1]!;
    // "Insured / Name of the Appointee": a value never starts with "of".
    if (RegExp(r'^(?:of|and|for|with|in|on|at|or|by|is|be|as|per)\b', caseSensitive: false)
        .hasMatch(value)) {
      return null;
    }
    var end = 0;
    for (final w in RegExp(r"\S+").allMatches(value)) {
      if (_isVocabulary(w[0]!)) break;
      end = w.end;
    }
    final name = value.substring(0, end);
    if (!_looksLikeAName(name)) return null;
    return name;
  }

  static final _labelledValue = RegExp(
    r"^([A-Za-z][A-Za-z.'&/ ]{0,80}?)"
    r"(?=[ \t]*(?:\(|\||:|[0-9]|\n|$)|[ \t]{3,}|[ \t]+(?:customer|cust|client|policy|pan|gstin|mobile|phone|contact|email|e-mail|period|age|gender|sex|relation|relationship|date|dob|address|vehicle|reg|registration|nominee|sum|premium|member|id)\b)",
    caseSensitive: false,
  );

  /// The name at the start of [rest]: letters, initials and up to six
  /// words, ending at an insurance word, a label word or where capitals
  /// stop. [strict]: it must start with a capital and not run into a code
  /// ("DI_TOWNBRANCH"). [twoWords]: at least two real words (after a label
  /// with no colon, where a stray word is likely).
  static String? _takeName(
    String rest, {
    bool strict = false,
    bool twoWords = false,
  }) {
    final m = _nameValue.firstMatch(rest);
    if (m == null) return null;
    final span = m[0]!;
    bool allCaps(String w) =>
        w.length > 1 && w == w.toUpperCase() && w != w.toLowerCase();
    final words = RegExp(r"[A-Za-z][A-Za-z.']*").allMatches(span).toList();
    // Initials ("T.K.") do not decide whether the name is in capitals.
    final firstFull = words
        .map((w) => w[0]!)
        .firstWhere(
          (w) => w.replaceAll(RegExp(r"[.']"), '').length >= 3 && !w.contains('.'),
          orElse: () => '',
        );
    final capsName = allCaps(firstFull);
    var end = 0;
    var kept = 0;
    for (final w in words) {
      final bare = w[0]!.replaceAll(RegExp(r"[.']"), '');
      if (_stopWords.hasMatch(bare) || _isVocabulary(bare)) break;
      // "RAMESH NAIR Policy": a name in capitals ends where they do.
      if (capsName &&
          kept > 0 &&
          bare.length > 2 &&
          !w[0]!.contains('.') &&
          !allCaps(bare)) {
        break;
      }
      end = w.end;
      kept++;
    }
    final name = span.substring(0, end);
    if (!_looksLikeAName(name)) return null;
    if (strict) {
      if (!RegExp('^[A-Z]').hasMatch(name)) return null;
      if (end < rest.length && RegExp(r'[A-Za-z0-9_]').hasMatch(rest[end])) {
        return null;
      }
    }
    if (twoWords &&
        _wordsOf(name).where((w) => w.replaceAll('.', '').length >= 2).length < 2) {
      return null;
    }
    return name;
  }

  static bool _looksLikeAName(String name) {
    final letters = name.replaceAll(RegExp(r"[^A-Za-z]"), '');
    if (letters.length < 2) return false;
    if (_honorificOnly.hasMatch(name.trim())) return false;
    final words = _wordsOf(name);
    return !words.every((w) => _stopWords.hasMatch(w) || _isVocabulary(w));
  }

  static List<String> _wordsOf(String s) => [
    for (final w in s.split(RegExp(r'\s+')))
      if (w.isNotEmpty) w,
  ];

  static bool _isVocabulary(String word) => _vocabulary.contains(
    word.replaceAll(RegExp(r"[^A-Za-z]"), '').toLowerCase(),
  );

  static final _honorificOnly = RegExp(
    r'^(?:mr|mrs|ms|miss|smt|shri|sri|kum|dr|m/s)\.?$',
    caseSensitive: false,
  );

  static final _honorificName = RegExp(
    r"(?<![A-Za-z])((?:Mr|Mrs|Ms|Miss|Smt|Shri|Sri|Kum|Dr|M/s|MR|MRS|MS|SMT|SHRI|SRI|DR)\.?\s+)"
    r"([A-Z][A-Za-z.']*(?:[ ][A-Z][A-Za-z.']*|[ ]{2}[A-Z]\.?(?![A-Za-z])){0,4})",
  );

  // ------------------------------------------------------------ addresses

  /// A label that clearly means the client's address takes a single space
  /// before it (OCR loses colons); a bare "Address" needs a colon, a dash,
  /// a wide gap or a new line.
  static final _addressLabel = RegExp(
    r"(?<![A-Za-z])(?:(?:"
    r"name\s*(?:&|and)\s*address(?:\s+of\s+(?:the\s+)?(?:insured|proposer|policy\s*holder|owner|nominee))?"
    r"|address\s+of\s+(?:the\s+)?(?:insured|proposer|policy\s*holder|owner|nominee|customer|client)"
    r"|address\s+for\s+(?:communication|correspondence)"
    r"|(?:communication|correspondence|permanent|residential|present|current|registered|insured(?:'s)?|proposer(?:'s)?|owner(?:'s)?|policy\s*holder(?:'s)?|customer(?:'s)?|client(?:'s)?|nominee(?:'s)?|home|postal|mailing)\s+(?:address|addr\.?)(?:\s*line\s*\d)?"
    r")(?:\s*(?:[:\-–|]|\.\s)\s*|\s+)"
    r"|(?:address|addr\.?)(?:\s*line\s*\d)?(?:\s*(?:[:\-–|]|\.\s)\s*|\s{2,}|\s*\n\s*))",
    caseSensitive: false,
  );

  static final _notAPersonAddress = RegExp(
    r'(?:office|branch|insurer|company|issuing|servicing|corporate|head|hospital|garage|dealer|email|e-mail|mail|web|website|ip|bank|financier|registered\s+office)\s*$',
    caseSensitive: false,
  );

  /// The start of a line that begins another field ("Mobile: ...").
  static final _nextLabel = RegExp(
    r'^\s*[A-Za-z][A-Za-z ./()]{1,40}\s*:',
  );

  /// A letter's "To," block (renewal notices): the name and address lines
  /// under it, up to the line with the PIN code, at most five lines.
  static final _toLine = RegExp(r'^[ \t]*To[ \t]*[,:]?[ \t]*$', multiLine: true);

  static String _redactLetterBlock(String text, String Function() mark) {
    final m = _toLine.firstMatch(text);
    if (m == null || m.end >= text.length) return text;
    final start = m.end + 1;
    var pos = start;
    for (var line = 0; line < 5 && pos < text.length; line++) {
      var lineEnd = text.indexOf('\n', pos);
      if (lineEnd < 0) lineEnd = text.length;
      final content = text.substring(pos, lineEnd);
      if (content.trim().isEmpty) break;
      if (_pinAnywhere.hasMatch(content)) {
        return '${text.substring(0, start)}${mark()}${text.substring(lineEnd)}';
      }
      pos = lineEnd + 1;
    }
    // No PIN code within five lines: not clearly an address block.
    return text;
  }

  /// Parts of an address that carry their own label ("Flat No: 12").
  static final _addressPart = RegExp(
    r'^\s*(?:h\.?\s*no|house|door|flat|plot|building|bldg|street|road|lane|area|locality|landmark|village|post|po|taluk|tehsil|mandal|district|dist|city|town|state|country|pin|pincode|pin\s*code)\b',
    caseSensitive: false,
  );

  static bool _startsAnotherField(String line) =>
      _nextLabel.hasMatch(line) && !_addressPart.hasMatch(line);

  static String _redactAddresses(String text, String Function() mark) {
    final out = StringBuffer();
    var from = 0;
    for (final m in _addressLabel.allMatches(text)) {
      if (m.start < from) continue;
      final lineStart = text.lastIndexOf('\n', m.start) + 1;
      if (_notAPersonAddress.hasMatch(text.substring(lineStart, m.start))) {
        continue;
      }
      final valueStart = m.end;
      final end = _addressEnd(text, valueStart);
      if (end <= valueStart ||
          text.substring(valueStart, end).trim().length < 4) {
        continue;
      }
      out
        ..write(text.substring(from, valueStart))
        ..write(mark());
      from = end;
    }
    out.write(text.substring(from));
    return out.toString();
  }

  /// Where an address that starts at [start] ends: the end of a line with a
  /// PIN code, a blank line, the next labelled field, or four lines at most.
  static int _addressEnd(String text, int start) {
    var pos = start;
    for (var line = 0; line < 4 && pos < text.length; line++) {
      var lineEnd = text.indexOf('\n', pos);
      if (lineEnd < 0) lineEnd = text.length;
      final content = text.substring(pos, lineEnd);
      if (line > 0 && (content.trim().isEmpty || _startsAnotherField(content))) {
        // Do not eat the newline before the next field.
        return pos - 1;
      }
      // On the label's own line, stop at a gap of 3+ spaces followed by a
      // label (two columns side by side).
      final column = RegExp(
        r'\s{3,}[A-Za-z][A-Za-z ./()]{1,40}\s*:|\s*\|',
      ).firstMatch(content);
      if (column != null) return pos + column.start;
      if (_pinAnywhere.hasMatch(content)) {
        final pin = _pinAnywhere.allMatches(content).last;
        return pos + pin.end;
      }
      pos = lineEnd + 1;
    }
    return (pos - 1).clamp(start, text.length);
  }

  // ------------------------------------------------- numbers and contacts

  /// Also with the stray spaces OCR adds: "ramesh. nair @gmail .com".
  static final _email = RegExp(
    r'[A-Za-z0-9._%+\-]+(?:\.\s[A-Za-z0-9._%+\-]+)?\s?@\s?[A-Za-z0-9\-]+'
    r'(?:\.[A-Za-z0-9\-]+)*(?:\.[A-Za-z]{2,6}|\s\.[A-Za-z]{2,6}|\.\s[a-z]{2,6})',
  );

  static final _panLabelled = RegExp(
    r'((?<![A-Za-z])pan(?:\s*(?:no\.?|number|card))?\s*[:\-.]?\s*)'
    r'[A-Za-z]{5}\s?[0-9]{4}\s?[A-Za-z](?![A-Za-z0-9])',
    caseSensitive: false,
  );

  /// A 10-13 character run of digits and the letters OCR mistakes for them.
  static final _misreadNumber = RegExp(
    r'(?<![A-Za-z0-9])\+?(?=[0-9OoSIl]*[0-9]{6})[0-9OoSIl]{10,13}(?![A-Za-z0-9])',
  );

  static final _pan = RegExp(r'(?<![A-Za-z0-9])[A-Z]{5}[0-9]{4}[A-Z](?![A-Za-z0-9])');

  static final _aadhaarSpaced = RegExp(
    r'(?<![0-9])[2-9][0-9]{3}[ \-][0-9]{4}[ \-][0-9]{4}(?![0-9])',
  );

  static final _aadhaarLabelled = RegExp(
    r'((?:aadhaar|aadhar|uid|uidai)(?:\s*(?:no\.?|number|card))?\s*[:\-]?\s*)[0-9Xx][0-9Xx \-]{10,14}[0-9]',
    caseSensitive: false,
  );

  /// Indian mobile: optional +91 / 91 / 0, then 10 digits starting 6-9,
  /// possibly split 5+5 or 3+3+4.
  static final _mobile = RegExp(
    r'(?<![0-9A-Za-z/])(?:\+?91[ \-]?|0)?[6-9][0-9]{2}[ \-]?[0-9]{2}[ \-]?[0-9]{5}(?![0-9])',
  );

  static final _phoneLabelled = RegExp(
    r'((?<![A-Za-z])(?:mobile|mob|phone|ph|tel|telephone|contact|cell|whatsapp|landline)(?:\s*(?:no\.?|number|#))?\s*[:\-.]?\s*)'
    r'(?:\+?[0-9][0-9OoSIl \-()]{6,22}(?:[0-9]|[OoSIl](?![A-Za-z])))(?:\s*[,/]\s*\+?[0-9][0-9OoSIl \-()]{6,22}(?:[0-9]|[OoSIl](?![A-Za-z])))*',
    caseSensitive: false,
  );

  /// Text before a 10-digit number on the same line that makes it something
  /// other than a phone number.
  static final _notAPhone = RegExp(
    r'(?:policy|certificate|cert|receipt|invoice|chassis|engine|proposal|cover\s*note|claim|account|a/c|ifsc|gstin|ckyc|transaction|txn|ref|reference|bill)[^\n]{0,30}$',
    caseSensitive: false,
  );

  static final _pinAnywhere = RegExp(r'(?<![0-9])[1-9][0-9]{2} ?[0-9]{3}(?![0-9])');

  /// "Kochi - 682001", "KOCHI-682 001", "Aluva 683101": keeps the place.
  static final _pinAfterPlace = RegExp(
    r'([A-Za-z]{3,}[ \t]*[-–,]?[ \t]*)[1-8][0-9]{2} ?[0-9]{3}(?![0-9])(?=\s*(?:$|\n|,|\.|\)|India))',
  );

  /// "IDV - 500000" is an amount, not a place and PIN.
  static final _moneyWord = RegExp(
    r'^(?:idv|premium|value|amount|rs|inr|sum|total|cover|limit|deductible|excess|gst|tax|od|tp|cc|kw|km|year|years|insured|si|net|gross|payable|paid|discount|ncb|liability|driver|no|number)\b',
    caseSensitive: false,
  );

  static final _pinLabelled = RegExp(
    r'((?:pin|pincode|pin\s*code|postal\s*code|zip)\s*[:\-.]?\s*)[1-9][0-9]{2} ?[0-9]{3}(?![0-9])',
    caseSensitive: false,
  );

  // ---------------------------------------------------------------- utils

  /// Register names worth looking for: at least two letters per word and
  /// at least 4 letters in all, so "A K" does not wipe every "a".
  static List<String> _usableNames(Iterable<String> names) {
    final out = <String>{};
    for (final raw in names) {
      final name = raw.trim().replaceAll(RegExp(r'\s+'), ' ');
      final letters = name.replaceAll(RegExp(r'[^A-Za-z]'), '');
      if (letters.length < 4) continue;
      if (!name.split(' ').any((w) => w.replaceAll('.', '').length >= 3)) {
        continue;
      }
      out.add(name);
    }
    // Longest first, so "Ramesh Kumar" goes before "Ramesh".
    return out.toList()..sort((a, b) => b.length.compareTo(a.length));
  }

  /// [name] as a pattern that allows any run of spaces between its words.
  static String _spaced(String name) =>
      name.split(RegExp(r'\s+')).map(RegExp.escape).join(r'\s+');
}
