import 'dart:convert';
import 'bundled_menu.dart';
import 'local_menu_host.dart';
import 'dart:io';
import 'dart:math';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

typedef Json = Map<String, dynamic>;

class ApiException implements Exception {
  final int status;
  final String message;
  ApiException(this.status, this.message);
  @override
  String toString() => message;
}

class RestaurantApi {
  static const customAI = bool.fromEnvironment('FRIENDS_CUSTOM_AI');

  static bool useRestaurantModel(String message) {
    // Leave package creation and follow-up actions on the device.
    return !RegExp(
      r'\b(people|guests?|persons?|budget|package|under|another option|no side|new meal|logon|afrad)\b',
      caseSensitive: false,
    ).hasMatch(message);
  }
  static const base = String.fromEnvironment(
    'API_BASE',
    defaultValue: 'http://10.0.2.2:8787',
  );
  final HttpClient client = HttpClient()
    ..connectionTimeout = const Duration(seconds: 15);
  final storage = FlutterSecureStorage();
  String randomToken() => List.generate(
    32,
    (_) => Random.secure().nextInt(256).toRadixString(16).padLeft(2, '0'),
  ).join();

  Future<dynamic> call(
    String path, {
    String method = 'GET',
    Json? data,
    Map<String, String> headers = const {},
  }) async {
    if (method == 'GET' && path == '/menu') return BundledMenu.load();
    if (method == 'POST' && path == '/chat' && data != null) {
      if (!customAI || data['restaurantQuestion'] != true ||
          !useRestaurantModel(data['message'] as String)) {
        return LocalMenuHost.answer(data);
      }
      path = '/custom/chat';
      data = {'message': data['message']};
    } else if (customAI && path == '/food-photo') {
      path = '/custom/food-photo';
    }
    final uri = Uri.parse('$base/api$path');
    if (uri.scheme != 'https' &&
        !(kDebugMode && const bool.fromEnvironment('ALLOW_LOCAL_HTTP'))) {
      throw Exception(
        'HTTP is disabled. Use HTTPS or the documented local demo build flag.',
      );
    }
    final request = await client.openUrl(method, uri);
    request.headers.contentType = ContentType.json;
    headers.forEach(request.headers.set);
    if (data != null) request.write(jsonEncode(data));
    final response = await request.close().timeout(
      Duration(seconds: path == '/chat' ? 35 : 20),
    );
    final result = jsonDecode(
      await utf8.decoder
          .bind(response)
          .join()
          .timeout(const Duration(seconds: 20)),
    );
    if (response.statusCode >= 400) {
      throw ApiException(
        response.statusCode,
        result['error'] ?? 'Request failed.',
      );
    }
    return result;
  }

  Future<List<Json>> receipts() async =>
      ((jsonDecode(await storage.read(key: 'receipts') ?? '[]')) as List)
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
  Future<void> saveReceipt(String id, String token) async {
    final entries = await receipts();
    entries.removeWhere((e) => e['id'] == id);
    entries.insert(0, {'id': id, 'token': token});
    await storage.write(key: 'receipts', value: jsonEncode(entries));
  }
}
