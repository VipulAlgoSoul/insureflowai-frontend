import '../../../core/network/api_client.dart';
import '../../../core/network/api_exception.dart';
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
  });

  final int id;
  final num totalPremium;
  final bool addedToCrm;
  final String message;

  /// The server had already saved this attempt (same `save_token`) and
  /// returned that quote rather than a second one.
  final bool alreadySaved;
}

/// Talks to `/api/v1/calculator/...`. Pricing lives entirely on the server;
/// this class only moves payloads and results.
class CalculatorRepository {
  const CalculatorRepository({required ApiClient client}) : _client = client;

  final ApiClient _client;

  /// Prices [payload] on [product]'s engine. Never throws.
  Future<PriceOutcome> price(
    CalcProduct product,
    Map<String, dynamic> payload,
  ) => _price(product.pricePath, payload);

  /// Saves a quote for [product]. Throws [ApiException]: `validation` when the
  /// server refused it (the message says why); `network`/`timeout` when the
  /// save MAY have gone through, so retry with the same `save_token`.
  Future<SavedQuote> save(CalcProduct product, Map<String, dynamic> payload) =>
      _save(product.savePath, payload);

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
          'Your account cannot use the calculators. They are open to agent '
          'and staff accounts.',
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
      addedToCrm: body['added_to_crm'] == true,
      message: body['message'] as String? ?? 'Quote saved.',
      alreadySaved: body['already_saved'] == true,
    );
  }
}
