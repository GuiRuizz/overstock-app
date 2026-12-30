import 'dart:math';

import 'package:dio/dio.dart';

import 'problem.dart';

/// Sends a command that got no answer again with the same key, so the server applies it only once.
class Attempt {
  ({String what, String key})? _unanswered;

  /// The screen now shows what the server did, so the same command would be a new one.
  void forget() => _unanswered = null;

  Future<T> send<T>(String what, Future<T> Function(String key) call) async {
    final attempt = _unanswered?.what == what ? _unanswered! : (what: what, key: _newKey());
    _unanswered = attempt;
    try {
      final answer = await call(attempt.key);
      forget();
      return answer;
    } on DioException catch (error) {
      if (Problem.of(error) != null) forget();
      rethrow;
    }
  }
}

/// A random UUID, version 4.
String _newKey() {
  final random = Random.secure();
  final bytes = [for (var i = 0; i < 16; i++) random.nextInt(256)];
  bytes[6] = bytes[6] & 0x0f | 0x40;
  bytes[8] = bytes[8] & 0x3f | 0x80;
  final hex = [for (final byte in bytes) byte.toRadixString(16).padLeft(2, '0')].join();
  return [
    hex.substring(0, 8),
    hex.substring(8, 12),
    hex.substring(12, 16),
    hex.substring(16, 20),
    hex.substring(20),
  ].join('-');
}
