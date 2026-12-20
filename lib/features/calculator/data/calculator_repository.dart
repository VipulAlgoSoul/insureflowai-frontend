import '../../../core/network/api_client.dart';
import '../../../core/network/api_exception.dart';
import '../../crm/data/crm_store.dart';
import 'calc_product.dart';

/// The engine's answer to a quote request.
sealed class PriceOutcome {
  const PriceOutcome();
}

/// Priced. [result] is the engine's result dict, unmodified.
class Priced extends PriceOutcome {
  const Priced(this.result);
  final Map<String, dynamic> result;
}

/// The engine refused this combination (HTTP 400) and said why. This is an
/// answer about the quote, not a failure: the message is meant for the agent.
class Refused extends PriceOutcome {
  const Refused(this.message);
  final String message;
}

/// The server was not reached, or failed (network, timeout, 5xx, 403...).
/// Not an answer about the quote.
class Unreachable extends PriceOutcome {
  const Unreachable(this.message);
  final String message;
}

/// A saved quote.
class SavedQuote {
  const SavedQuote({
    required this.id,
    required this.totalPremium,
    required this.addedToCrm,
    required this.message,
    this.alreadySaved = false,
    this.crmFailed = false,
  });

  final int id;
  final num totalPremium;

  /// The customer was put into the CRM on this phone.
  final bool addedToCrm;

  /// "Also add to my CRM" was ticked but the CRM on this phone could
  /// not take them (the quote itself is saved).
  final bool crmFailed;
  final String message;

  /// The line under "Quote saved" about the CRM on this phone, or ''.
  String get crmNote =>
      addedToCrm
          ? '\nCustomer added to your CRM on this phone.'
          : crmFailed
          ? '\nThe customer could not be added to your CRM on this phone.'
          : '';

  /// The server had already saved this attempt (same `save_token`) and
  /// returned that quote rather than a second one.
  final bool alreadySaved;
}

/// Talks to `/api/v1/calculator/...`. Pricing lives entirely on the server;
/// this class only moves payloads and results.
class CalculatorRepository {
  const CalculatorRepository({
    required ApiClient client,
    Future<bool> Function(QuoteContact contact)? addToCrm,
  }) : _client = client,
       _addToCrm = addToCrm;

  final ApiClient _client;

  /// Puts a saved quote's customer into the CRM on this phone. The server
  /// keeps no CRM (and no customer name), so "Also add to my CRM"
  /// is done here, after the server has saved the quote.
  final Future<bool> Function(QuoteContact contact)? _addToCrm;

  /// Prices [payload] on [product]'s engine. Never throws.
  Future<PriceOutcome> price(
    CalcProduct product,
    Map<String, dynamic> payload,
  ) => _price(product.pricePath, payload);

  /// Saves a quote for [product]. Throws [ApiException]: `validation` when the
  /// server refused it (the message says why); `network`/`timeout` when the
  /// save MAY have gone through, so retry with the same `save_token`.
  ///
  /// With `add_to_crm: true` in [payload] the customer then joins the CRM on
  /// this phone; [SavedQuote.addedToCrm] says whether that worked. A CRM
  /// failure never fails the save.
  Future<SavedQuote> save(
    CalcProduct product,
    Map<String, dynamic> payload,
  ) async {
    final quote = await _save(product.savePath, payload);
    if (payload['add_to_crm'] != true || _addToCrm == null) return quote;
    var added = false;
    try {
      added = await _addToCrm(quoteContactFor(product, payload, quote));
    } catch (_) {
      added = false;
    }
    return SavedQuote(
      id: quote.id,
      totalPremium: quote.totalPremium,
      addedToCrm: added,
      crmFailed: !added,
      message: quote.message,
      alreadySaved: quote.alreadySaved,
    );
  }

  Future<PriceOutcome> _price(String path, Map<String, dynamic> payload) async {
    try {
      final body = await _client.post(path, body: payload);
      final result = body['result'];
      if (body['status'] == 'ok' && result is Map) {
        return Priced(Map<String, dynamic>.from(result));
      }
      return Refused(
        body['message'] as String? ?? 'This combination cannot be priced.',
      );
    } on ApiException catch (e) {
      if (e.kind == ApiErrorKind.validation) return Refused(e.message);
      // Profile first: the app is already switching to the profile screen.
      if (e.isProfileIncomplete) return Unreachable(e.message);
      if (e.kind == ApiErrorKind.forbidden) {
        return const Unreachable(
          'Your account cannot use the calculators.',
        );
      }
      return Unreachable(e.message);
    }
  }

  Future<SavedQuote> _save(String path, Map<String, dynamic> payload) async {
    final body = await _client.post(path, body: payload);
    if (body['status'] != 'ok') {
      throw ApiException(
        message: body['message'] as String? ?? 'The quote was not saved.',
        kind: ApiErrorKind.validation,
      );
    }
    return SavedQuote(
      id: (body['quote_id'] as num).toInt(),
      totalPremium: body['total_premium'] as num? ?? 0,
      // The server never adds to a CRM any more; [save] does it here.
      addedToCrm: false,
      message: body['message'] as String? ?? 'Quote saved.',
      alreadySaved: body['already_saved'] == true,
    );
  }
}

/// The CRM contact for a quote just saved: the customer box's name, mobile,
/// email and registration, the product and its premium.
QuoteContact quoteContactFor(
  CalcProduct product,
  Map<String, dynamic> payload,
  SavedQuote quote,
) {
  String text(String key) => '${payload[key] ?? ''}'.trim();
  final premium = quote.totalPremium.toDouble();
  return QuoteContact(
    // Every vehicle quote (car, two wheeler, commercial, misc) is the
    // server's `car` kind (PrivateCarQuote); health quotes are `product`.
    quoteKey:
        '${product.group == CalcGroup.vehicle ? 'car' : 'product'}:${quote.id}',
    name: text('proposer_name'),
    mobile: text('mobile'),
    email: text('email'),
    vehicleReg: text('reg_no').toUpperCase(),
    productType: switch (product.group) {
      CalcGroup.health => 'health',
      CalcGroup.vehicle =>
        product == CalcProduct.commercial ? 'commercial' : 'motor',
    },
    productLabel: product.label,
    premium: premium > 0 ? premium : null,
  );
}
