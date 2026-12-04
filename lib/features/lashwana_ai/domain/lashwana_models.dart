import '../../../core/data/paged.dart';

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
  const LashwanaAttachment({required this.name, this.pages, this.readBy});

  factory LashwanaAttachment.fromJson(Map<String, dynamic> j) =>
      LashwanaAttachment(
        name: asString(j['name']),
        pages: asInt(j['pages']),
        readBy: asString(j['read_by']),
      );

  final String name;
  final int? pages;
  final String? readBy;

  String get meta {
    final p = pages;
    final pageText = p == null || p == 0 ? '' : '$p page${p == 1 ? '' : 's'}';
    return pageText.isEmpty ? 'Document' : 'Document · $pageText';
  }
}

class LabelValue {
  const LabelValue(this.label, this.value);
  final String label;
  final String value;
}

class LabelAmount {
  const LabelAmount(this.label, this.amount);
  final String label;
  final double amount;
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
      'renewals' => RenewalsCard.fromJson(j),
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
    this.renewalClient,
  });

  factory DocumentCard.fromJson(Map<String, dynamic> j) {
    final match = j['renewal_match'];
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
      renewalClient: match is Map ? asString(match['client_name']) : null,
    );
  }

  final String fileName;
  final List<LashwanaTag> tags;
  final List<LabelValue> rows;
  final String summary;
  final String? renewalClient;
}

class PremiumCard extends LashwanaCard {
  const PremiumCard({
    required this.product,
    required this.facts,
    required this.lines,
    required this.addons,
    required this.netPremium,
    required this.gst,
    required this.totalPremium,
  });

  factory PremiumCard.fromJson(Map<String, dynamic> j) => PremiumCard(
    product: asString(j['product']),
    facts: [
      for (final f in _maps(j['facts']))
        LabelValue(asString(f['label']), asString(f['value'])),
    ],
    lines: [
      for (final l in _maps(j['lines']))
        LabelAmount(asString(l['label']), asDouble(l['amount']) ?? 0),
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
  });

  factory QuoteSavedCard.fromJson(Map<String, dynamic> j) => QuoteSavedCard(
    quoteId: asInt(j['quote_id']) ?? 0,
    quoteNumber: asString(j['quote_number']),
    customerName: asString(j['customer_name']),
    mobile: asString(j['mobile']),
    totalPremium: asDouble(j['total_premium']) ?? 0,
  );

  final int quoteId;
  final String quoteNumber;
  final String customerName;
  final String mobile;
  final double totalPremium;
}

class RenewalItem {
  const RenewalItem({
    required this.clientName,
    required this.policyNumber,
    required this.registrationNo,
    required this.productName,
    required this.expiryDate,
    required this.daysLeft,
    required this.status,
  });

  factory RenewalItem.fromJson(Map<String, dynamic> j) => RenewalItem(
    clientName: asString(j['client_name']),
    policyNumber: asString(j['policy_number']),
    registrationNo: asString(j['registration_no']),
    productName: asString(j['product_name']),
    expiryDate: asDate(j['expiry_date']),
    daysLeft: asInt(j['days_left']) ?? 0,
    status: asString(j['status']),
  );

  final String clientName;
  final String policyNumber;
  final String registrationNo;
  final String productName;
  final DateTime? expiryDate;
  final int daysLeft;
  final String status;
}

class RenewalsCard extends LashwanaCard {
  const RenewalsCard({
    required this.title,
    required this.total,
    required this.items,
  });

  factory RenewalsCard.fromJson(Map<String, dynamic> j) => RenewalsCard(
    title: asString(j['title']),
    total: asInt(j['total']) ?? 0,
    items: [for (final i in _maps(j['items'])) RenewalItem.fromJson(i)],
  );

  final String title;
  final int total;
  final List<RenewalItem> items;
}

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
      id: asInt(j['id']) ?? 0,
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

  /// Shown at once while the server works; replaced by the server's copy.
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
}
