import '../../../core/data/paged.dart';
import 'lashwana_strings.dart';

/// What the server says about this user and LashwanaAI
/// (`GET /lashwana-ai/access/`). The server enforces it on every call; this
/// only decides what the app shows.
class LashwanaAccess {
  const LashwanaAccess({
    required this.allowed,
    required this.reason,
    required this.message,
    required this.upgradeRequired,
    required this.configured,
  });

  factory LashwanaAccess.fromJson(Map<String, dynamic> j) => LashwanaAccess(
    allowed: j['allowed'] == true,
    reason: asString(j['reason']),
    message: asString(j['message']),
    upgradeRequired: j['upgrade_required'] == true,
    configured: j['configured'] != false,
  );

  final bool allowed;
  final String reason;
  final String message;
  final bool upgradeRequired;
  final bool configured;
}

enum LashwanaRole { user, assistant }

/// A document the agent attached to a message.
class LashwanaAttachment {
  const LashwanaAttachment({
    required this.name,
    this.pages,
    this.readBy,
    this.removed = '',
  });

  factory LashwanaAttachment.fromJson(Map<String, dynamic> j) =>
      LashwanaAttachment(
        name: asString(j['name']),
        pages: asInt(j['pages']),
        readBy: asString(j['read_by']),
      );

  final String name;
  final int? pages;
  final String? readBy;

  /// What the phone took out before sending ("2 names, 1 phone number");
  /// empty when nothing was found. Set on the phone, never by the server.
  final String removed;

  LashwanaAttachment withRemoved(String removed) => LashwanaAttachment(
    name: name,
    pages: pages,
    readBy: readBy,
    removed: removed,
  );

  String meta([LashwanaStrings s = LashwanaStrings.english]) {
    final p = pages;
    final pageText = p == null || p == 0 ? '' : s.pages(p);
    final read = switch (readBy) {
      'pdf_text' || 'ocr' => s.readOnPhone,
      _ => '',
    };
    final privacy = removed.isEmpty ? '' : s.detailsRemoved;
    return [
      s.document,
      pageText,
      read,
      privacy,
    ].where((s) => s.isNotEmpty).join(' · ');
  }
}

class LabelValue {
  const LabelValue(this.label, this.value);
  final String label;
  final String value;
}

class LabelAmount {
  const LabelAmount(this.label, this.amount, {this.includesAddons = false});
  final String label;
  final double amount;

  /// The own-damage line, which the add-ons are part of.
  final bool includesAddons;
}

/// A tag on the document card ("Renewal due", "Private Car"...).
class LashwanaTag {
  const LashwanaTag(this.label, this.tone);
  final String label;

  /// warning | danger | success | info
  final String tone;
}

/// Rich content under an assistant message. The server decides the type;
/// an unknown type is skipped rather than breaking the chat.
sealed class LashwanaCard {
  const LashwanaCard();

  static LashwanaCard? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final j = Map<String, dynamic>.from(raw);
    return switch (asString(j['type'])) {
      'document' => DocumentCard.fromJson(j),
      'premium' => PremiumCard.fromJson(j),
      'quote_saved' => QuoteSavedCard.fromJson(j),
      'quote_form' => QuoteFormCard.fromJson(j),
      _ => null,
    };
  }
}

List<Map<String, dynamic>> _maps(Object? v) =>
    v is List
        ? v.whereType<Map>().map((m) => Map<String, dynamic>.from(m)).toList()
        : const [];

class DocumentCard extends LashwanaCard {
  const DocumentCard({
    required this.fileName,
    required this.tags,
    required this.rows,
    required this.summary,
    this.policyNumber = '',
    this.registrationNumber = '',
  });

  factory DocumentCard.fromJson(Map<String, dynamic> j) {
    final keys = j['match_keys'];
    return DocumentCard(
      fileName: asString(j['file_name']),
      tags: [
        for (final t in _maps(j['tags']))
          LashwanaTag(asString(t['label']), asString(t['tone'])),
      ],
      rows: [
        for (final r in _maps(j['rows']))
          LabelValue(asString(r['label']), asString(r['value'])),
      ],
      summary: asString(j['summary']),
      policyNumber: keys is Map ? asString(keys['policy_number']) : '',
      registrationNumber:
          keys is Map ? asString(keys['registration_number']) : '',
    );
  }

  final String fileName;
  final List<LashwanaTag> tags;
  final List<LabelValue> rows;
  final String summary;

  /// What the document says, for looking the policy up in the agent's own
  /// register. The register is only on the phone, so the server sends the
  /// numbers and the app does the matching.
  final String policyNumber;
  final String registrationNumber;
}

class PremiumCard extends LashwanaCard {
  const PremiumCard({
    required this.product,
    this.group = 'vehicle',
    required this.facts,
    required this.lines,
    required this.addons,
    required this.netPremium,
    required this.gst,
    required this.totalPremium,
  });

  factory PremiumCard.fromJson(Map<String, dynamic> j) => PremiumCard(
    product: asString(j['product']),
    group: asString(j['group']).isEmpty ? 'vehicle' : asString(j['group']),
    facts: [
      for (final f in _maps(j['facts']))
        LabelValue(asString(f['label']), asString(f['value'])),
    ],
    lines: [
      for (final l in _maps(j['lines']))
        LabelAmount(
          asString(l['label']),
          asDouble(l['amount']) ?? 0,
          // The flag comes with translated labels; English ones say it.
          includesAddons:
              l['includes_addons'] == true ||
              asString(l['label']).startsWith('Own damage'),
        ),
    ],
    addons: [
      for (final a in _maps(j['addons']))
        LabelAmount(asString(a['label']), asDouble(a['amount']) ?? 0),
    ],
    netPremium: asDouble(j['net_premium']) ?? 0,
    gst: asDouble(j['gst']) ?? 0,
    totalPremium: asDouble(j['total_premium']) ?? 0,
  );

  final String product;

  /// 'vehicle' or 'health' (only the icon depends on it).
  final String group;
  final List<LabelValue> facts;

  /// Adds up to [netPremium]. The own-damage line already includes [addons].
  final List<LabelAmount> lines;
  final List<LabelAmount> addons;
  final double netPremium;
  final double gst;
  final double totalPremium;
}

class QuoteSavedCard extends LashwanaCard {
  const QuoteSavedCard({
    required this.quoteId,
    required this.quoteNumber,
    required this.customerName,
    required this.mobile,
    required this.totalPremium,
    this.kind = 'car',
    this.product = 'Private Car',
    this.iconKind = 'car',
  });

  factory QuoteSavedCard.fromJson(Map<String, dynamic> j) => QuoteSavedCard(
    quoteId: asInt(j['quote_id']) ?? 0,
    quoteNumber: asString(j['quote_number']),
    customerName: asString(j['customer_name']),
    mobile: asString(j['mobile']),
    totalPremium: asDouble(j['total_premium']) ?? 0,
    kind: asString(j['quote_kind']).isEmpty ? 'car' : asString(j['quote_kind']),
    product:
        asString(j['product']).isEmpty ? 'Private Car' : asString(j['product']),
    iconKind:
        asString(j['icon_kind']).isEmpty ? 'car' : asString(j['icon_kind']),
  );

  final int quoteId;

  /// The quotes API's kind: 'car' (Private Car, Two Wheeler, Commercial,
  /// Miscellaneous) or 'product' (health), so Open fetches the right table.
  final String kind;
  final String product;
  final String iconKind;
  final String quoteNumber;
  final String customerName;
  final String mobile;
  final double totalPremium;
}

/// Messages are numbered on the phone: the server keeps no chat, so it has
/// no ids to give.
int _lastId = 0;

class LashwanaMessage {
  const LashwanaMessage({
    required this.id,
    required this.role,
    required this.text,
    this.cards = const [],
    this.suggestions = const [],
    this.attachment,
    this.pending = false,
  });

  factory LashwanaMessage.fromJson(Map<String, dynamic> j) {
    final attachment = j['attachment'];
    return LashwanaMessage(
      id: asInt(j['id']) ?? ++_lastId,
      role:
          asString(j['role']) == 'user'
              ? LashwanaRole.user
              : LashwanaRole.assistant,
      text: asString(j['text']),
      cards: [
        for (final c in (j['cards'] as List? ?? const []))
          if (LashwanaCard.fromJson(c) case final card?) card,
      ],
      suggestions: [
        for (final s in (j['suggestions'] as List? ?? const [])) asString(s),
      ],
      attachment:
          attachment is Map
              ? LashwanaAttachment.fromJson(
                Map<String, dynamic>.from(attachment),
              )
              : null,
    );
  }

  /// Shown at once while the phone reads or the server answers; replaced by
  /// the server's copy.
  factory LashwanaMessage.local({
    required String text,
    LashwanaAttachment? attachment,
  }) => LashwanaMessage(
    id: -DateTime.now().microsecondsSinceEpoch,
    role: LashwanaRole.user,
    text: text,
    attachment: attachment,
    pending: true,
  );

  final int id;
  final LashwanaRole role;
  final String text;
  final List<LashwanaCard> cards;
  final List<String> suggestions;
  final LashwanaAttachment? attachment;
  final bool pending;

  bool get isUser => role == LashwanaRole.user;

  LashwanaMessage withAttachment(LashwanaAttachment? attachment) =>
      LashwanaMessage(
        id: id,
        role: role,
        text: text,
        cards: cards,
        suggestions: suggestions,
        attachment: attachment,
        pending: pending,
      );
}

/// One choice on a form field. [when] hides it unless every named field
/// holds one of the listed values (e.g. Bundled covers only for a new car).
class FormOption {
  const FormOption(this.value, this.label, {this.when = const {}});

  factory FormOption.fromJson(Map<String, dynamic> j) => FormOption(
    asString(j['value']),
    asString(j['label']),
    when: _conds(j['when']),
  );

  final String value;
  final String label;
  final Map<String, List<String>> when;
}

Map<String, List<String>> _conds(Object? raw) =>
    raw is Map
        ? {
          for (final e in raw.entries)
            '${e.key}': [
              if (e.value is List)
                for (final v in e.value as List) '$v',
            ],
        }
        : const {};

bool _matches(Map<String, List<String>> conds, Map<String, Object?> values) =>
    conds.entries.every((e) => e.value.contains(values[e.key]));

/// A field of a quote form, exactly as the server describes it.
class FormFieldSpec {
  const FormFieldSpec({
    required this.key,
    required this.label,
    required this.type,
    this.options = const [],
    this.showIf = const {},
    this.required = false,
    this.hint = '',
    this.unit = '',
    this.presets = const [],
    this.fields = const [],
    this.min = 0,
    this.max = 20,
    this.itemLabel = 'Row',
    this.addLabel = 'Add',
    this.defaultRows = const [],
  });

  factory FormFieldSpec.fromJson(Map<String, dynamic> j) => FormFieldSpec(
    key: asString(j['key']),
    label: asString(j['label']),
    type: asString(j['type']),
    options: [for (final o in _maps(j['options'])) FormOption.fromJson(o)],
    showIf: _conds(j['show_if']),
    required: j['required'] == true,
    hint: asString(j['hint']),
    unit: asString(j['unit']),
    presets: [for (final o in _maps(j['presets'])) FormOption.fromJson(o)],
    fields: [for (final f in _maps(j['fields'])) FormFieldSpec.fromJson(f)],
    min: asInt(j['min']) ?? 0,
    max: asInt(j['max']) ?? 20,
    itemLabel:
        asString(j['item_label']).isEmpty ? 'Row' : asString(j['item_label']),
    addLabel:
        asString(j['add_label']).isEmpty ? 'Add' : asString(j['add_label']),
    defaultRows: [
      if (j['type'] == 'group')
        for (final r in _maps(j['default'])) formValues(r),
    ],
  );

  final String key;
  final String label;

  /// choice | multi | number | money | date | text | group
  final String type;
  final List<FormOption> options;
  final Map<String, List<String>> showIf;
  final bool required;
  final String hint;
  final String unit;
  final List<FormOption> presets;

  /// A group's own fields, repeated per row (a member of a family policy).
  final List<FormFieldSpec> fields;
  final int min;
  final int max;
  final String itemLabel;
  final String addLabel;
  final List<Map<String, Object?>> defaultRows;

  bool get isChoice => type == 'choice' || type == 'multi';
  bool get isGroup => type == 'group';

  List<FormOption> optionsFor(Map<String, Object?> values) =>
      options.where((o) => _matches(o.when, values)).toList();

  bool visibleFor(Map<String, Object?> values) =>
      _matches(showIf, values) && (!isChoice || optionsFor(values).isNotEmpty);
}

/// Form values from JSON: strings, lists of strings (multi) and lists of
/// rows (group).
Map<String, Object?> formValues(Map<String, dynamic> raw) => {
  for (final e in raw.entries)
    e.key: switch (e.value) {
      final List l when l.isNotEmpty && l.first is Map => [
        for (final r in l.whereType<Map>())
          formValues(Map<String, dynamic>.from(r)),
      ],
      final List l => [for (final v in l) '$v'],
      null => null,
      final v => '$v',
    },
};

bool _blank(Object? v) =>
    v == null || (v is String && v.trim().isEmpty) || (v is List && v.isEmpty);

/// The fields of [fields] to show, in order, for [values]; a row's
/// conditions also see the form's answers in [scope]. A field appears once
/// the answers it depends on are in.
List<FormFieldSpec> visibleFields(
  List<FormFieldSpec> fields,
  Map<String, Object?> values, {
  Map<String, Object?> scope = const {},
}) {
  final shown = <FormFieldSpec>[];
  final seen = <String, Object?>{...scope};
  for (final f in fields) {
    if (f.visibleFor(seen)) {
      shown.add(f);
      seen[f.key] = values[f.key];
    }
  }
  return shown;
}

/// A fill-in form for a premium: the agent completes it and taps Calculate,
/// which sends the values (not a typed message) to the server.
class QuoteFormCard extends LashwanaCard {
  const QuoteFormCard({
    required this.product,
    required this.title,
    required this.fields,
    required this.values,
    required this.error,
    required this.submitLabel,
  });

  factory QuoteFormCard.fromJson(Map<String, dynamic> j) => QuoteFormCard(
    product: asString(j['product']),
    title: asString(j['title']),
    fields: [for (final f in _maps(j['fields'])) FormFieldSpec.fromJson(f)],
    values:
        j['values'] is Map
            ? formValues(Map<String, dynamic>.from(j['values'] as Map))
            : const {},
    error: asString(j['error']),
    submitLabel:
        asString(j['submit_label']).isEmpty
            ? 'Calculate premium'
            : asString(j['submit_label']),
  );

  final String product;
  final String title;
  final List<FormFieldSpec> fields;

  /// Strings, lists of strings (multi) and lists of rows (group).
  final Map<String, Object?> values;
  final String error;
  final String submitLabel;

  List<FormFieldSpec> visible(Map<String, Object?> values) =>
      visibleFields(fields, values);

  /// What still has to be answered, as the agent reads it
  /// ("Zone", "Member 2: Age", "at least 1 family member").
  List<String> missing(
    Map<String, Object?> values, [
    LashwanaStrings strings = LashwanaStrings.english,
  ]) {
    final out = <String>[];
    final seen = <String, Object?>{};
    for (final f in visible(values)) {
      final v = values[f.key];
      if (f.isGroup) {
        final rows =
            v is List ? v.whereType<Map<String, Object?>>().toList() : const [];
        for (var i = 0; i < rows.length; i++) {
          final scope = {...seen, ...values};
          for (final sub in visibleFields(f.fields, rows[i], scope: scope)) {
            if (sub.required && _blank(rows[i][sub.key])) {
              out.add('${f.itemLabel} ${i + 1}: ${sub.label}');
            }
          }
        }
        if (rows.length < f.min) {
          out.add(strings.atLeast(f.min, f.itemLabel));
        }
      } else if (f.required && _blank(v)) {
        out.add(f.label);
      }
      seen[f.key] = v;
    }
    return out;
  }
}
