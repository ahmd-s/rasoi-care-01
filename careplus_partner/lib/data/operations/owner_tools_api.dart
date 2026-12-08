import 'dart:convert';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:http/http.dart' as http;

import '../api/api_config.dart';

/// Calls for the Owner tools screens (see app.py "owner tools"). Each
/// returns the decoded body on success, or throws [OwnerToolsError] with
/// the server's reason so the screen can show it.
class OwnerToolsError implements Exception {
  OwnerToolsError(this.message);
  final String message;
  @override
  String toString() => message;
}

class OwnerToolsApi {
  static const _timeout = Duration(seconds: 60);

  static Future<Map<String, String>> _headers() async {
    final token = await FirebaseAuth.instance.currentUser?.getIdToken();
    if (token == null) throw OwnerToolsError('Please sign in again.');
    return {'Authorization': 'Bearer $token', 'Content-Type': 'application/json'};
  }

  static Future<dynamic> _send(String method, String path, [Object? body]) async {
    final uri = Uri.parse('${ApiConfig.baseUrl}$path');
    final h = await _headers();
    late http.Response res;
    try {
      res = switch (method) {
        'GET' => await http.get(uri, headers: h).timeout(_timeout),
        'POST' => await http.post(uri, headers: h, body: jsonEncode(body ?? {})).timeout(_timeout),
        _ => await http.patch(uri, headers: h, body: jsonEncode(body ?? {})).timeout(_timeout),
      };
    } catch (_) {
      throw OwnerToolsError('Could not reach the server. Try again.');
    }
    dynamic data;
    try {
      data = jsonDecode(res.body);
    } catch (_) {}
    if (res.statusCode >= 200 && res.statusCode < 300) return data;
    if (res.statusCode == 403) {
      throw OwnerToolsError('Only the owner (signed in with Google) can do this.');
    }
    final msg = data is Map ? (data['message'] ?? data['error']) : null;
    throw OwnerToolsError(msg is String ? msg : 'Something went wrong (${res.statusCode}).');
  }

  static Future<List<Map<String, dynamic>>> catalog() async =>
      ((await _send('GET', '/api/owner/catalog')) as List).cast<Map<String, dynamic>>();

  static Future<void> updatePrices(String serviceId,
          {int? price, Map<String, int?> variantPrices = const {}}) =>
      _send('PATCH', '/api/owner/services/$serviceId', {
        if (price != null) 'price': price,
        if (variantPrices.isNotEmpty) 'variantPrices': variantPrices,
      });

  static Future<List<Map<String, dynamic>>> payouts(String month) async =>
      ((await _send('GET', '/api/owner/payouts?month=$month')) as List).cast<Map<String, dynamic>>();

  static Future<void> recordPayout(String technicianId,
          {required String month, required int amountPaise, String? reference}) =>
      _send('POST', '/api/owner/payouts/$technicianId',
          {'month': month, 'amountPaise': amountPaise, if (reference != null) 'reference': reference});

  static Future<List<Map<String, dynamic>>> escalations() async =>
      ((await _send('GET', '/api/escalations')) as List).cast<Map<String, dynamic>>();

  static Future<void> resolveEscalation(String id) => _send('PATCH', '/api/escalations/$id/resolve');

  static Future<List<Map<String, dynamic>>> liveJourneys() async =>
      ((await _send('GET', '/api/owner/live-journeys')) as List).cast<Map<String, dynamic>>();
}
