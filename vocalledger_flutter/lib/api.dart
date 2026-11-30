import 'dart:convert';

import 'package:http/http.dart' as http;

import 'config.dart';

class ApiException implements Exception {
  ApiException(this.message);
  final String message;

  @override
  String toString() => message;
}

class ParsedEntry {
  ParsedEntry({
    required this.intent,
    this.amount,
    this.contactName,
    this.item,
    this.source,
    this.message,
  });

  final String intent;
  final double? amount;
  final String? contactName;
  final String? item;
  final String? source;
  final String? message;

  bool get canSave =>
      (intent == 'income' || intent == 'expense' || intent == 'debt') &&
      amount != null &&
      amount! > 0;

  factory ParsedEntry.fromJson(Map<String, dynamic> json) {
    return ParsedEntry(
      intent: json['intent'] as String? ?? 'unknown',
      amount: (json['amount'] as num?)?.toDouble(),
      contactName: json['contact_name'] as String?,
      item: json['item'] as String?,
      source: json['source'] as String?,
      message: json['message'] as String?,
    );
  }

  Map<String, dynamic> toTransactionBody() {
    return {
      'intent': intent,
      'amount': amount,
      'item': item,
      'contact_name': contactName,
      'due_days': 7,
    };
  }
}

class LedgerApi {
  Future<ParsedEntry> parse(String text) async {
    final data = await _send('POST', '/parse', {'text': text});
    return ParsedEntry.fromJson(data);
  }

  Future<Map<String, dynamic>> save(ParsedEntry entry) async {
    return _send('POST', '/transactions', entry.toTransactionBody());
  }

  Future<Map<String, dynamic>> cashInHand() async {
    return _send('GET', '/cash-in-hand');
  }

  Future<Map<String, dynamic>> balance(String name) async {
    return _send('GET', '/balance/${Uri.encodeComponent(name)}');
  }

  Future<Map<String, dynamic>> markPaid(int receivableId) async {
    return _send('POST', '/debts/$receivableId/paid', {});
  }

  Future<Map<String, dynamic>> _send(
    String method,
    String path, [
    Map<String, dynamic>? body,
  ]) async {
    final uri = Uri.parse('${AppConfig.apiUrl}$path');
    try {
      final response = method == 'GET'
          ? await http.get(uri).timeout(const Duration(seconds: 20))
          : await http
              .post(
                uri,
                headers: const {'Content-Type': 'application/json'},
                body: jsonEncode(body),
              )
              .timeout(const Duration(seconds: 40));
      final decoded = response.body.isEmpty
          ? <String, dynamic>{}
          : jsonDecode(response.body);
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw ApiException(
          _detail(decoded) ?? 'API error (${response.statusCode})',
        );
      }
      if (decoded is Map<String, dynamic>) return decoded;
      throw ApiException('Unexpected response from the server.');
    } on ApiException {
      rethrow;
    } catch (_) {
      throw ApiException(
        "Can't reach the server at ${AppConfig.apiUrl}. "
        'On the PC, run: uvicorn main:app --host 0.0.0.0 --port 8000',
      );
    }
  }

  String? _detail(dynamic decoded) {
    if (decoded is! Map) return null;
    final detail = decoded['detail'];
    if (detail is String) return detail;
    if (detail is List && detail.isNotEmpty) {
      final first = detail.first;
      if (first is Map && first['msg'] is String) return first['msg'] as String;
      return detail.toString();
    }
    return null;
  }
}

String formatRupees(num value) {
  final negative = value < 0;
  final abs = value.abs();
  final fixed = abs == abs.roundToDouble() ? abs.toInt().toString() : abs.toStringAsFixed(2);
  final parts = fixed.split('.');
  final whole = parts[0].replaceAllMapped(
    RegExp(r'\B(?=(\d{3})+(?!\d))'),
    (match) => ',',
  );
  final text = parts.length == 2 ? '$whole.${parts[1]}' : whole;
  return negative ? '-$text' : text;
}

String? balanceName(String text) {
  var cleaned = text.toLowerCase().trim();
  cleaned = cleaned.replaceAll(RegExp(r'[?.!,]'), ' ');
  cleaned = cleaned.replaceAll(RegExp(r'\s+'), ' ').trim();
  cleaned = cleaned.replaceAll(RegExp(r"^(hey|hi|ok|so|please)\s+"), '');

  final patterns = [
    RegExp(r"^(?:how much|what|whats|what's)(?: money)? does (.+?) owe"),
    RegExp(r'^does (.+?) owe'),
    RegExp(r'^how much is (.+?) owing'),
    RegExp(r"^what(?:'s| is) (.+?)(?:'s)? balance"),
    RegExp(r"^(.+?)(?:'s)? balance$"),
    RegExp(r'^balance (?:of|for) (.+)$'),
  ];
  for (final pattern in patterns) {
    final match = pattern.firstMatch(cleaned);
    if (match == null) continue;
    var name = match.group(1)!.trim();
    name = name.replaceAll(RegExp(r'\s+(me|you|us|now|today|money)$'), '').trim();
    if (name.isEmpty || RegExp(r'\d').hasMatch(name)) continue;
    return name
        .split(' ')
        .where((part) => part.isNotEmpty)
        .map((part) => part[0].toUpperCase() + part.substring(1))
        .join(' ');
  }
  return null;
}
