/// Reads the address of the server as a person types it. Null when it cannot be used.
///
/// Without encryption, anyone on the way can read the password. So `http` is only accepted for
/// addresses of the local network, where a server under test runs.
Uri? readServerAddress(String text) {
  final typed = text.trim().replaceFirst(RegExp(r'/+$'), '');
  if (typed.isEmpty || typed.contains(RegExp(r'\s'))) return null;
  final hasScheme = typed.contains('://');
  final parsed = Uri.tryParse(hasScheme ? typed : 'https://$typed');
  if (parsed == null || parsed.host.isEmpty || parsed.userInfo.isNotEmpty) return null;
  if (parsed.hasQuery || parsed.hasFragment) return null;
  final local = _isLocal(parsed.host);
  final scheme = hasScheme ? parsed.scheme : (local ? 'http' : 'https');
  if (scheme != 'https' && !(scheme == 'http' && local)) return null;
  // The port is only in the text that was typed, because each scheme hides its own default.
  return Uri.parse(hasScheme ? typed : '$scheme://$typed');
}

bool _isLocal(String host) {
  if (host == 'localhost') return true;
  final parts = host.split('.').map(int.tryParse).toList();
  if (parts.length != 4 || parts.any((part) => part == null || part < 0 || part > 255)) {
    return false;
  }
  final [first!, second!, _, _] = parts;
  return first == 127 ||
      first == 10 ||
      (first == 172 && second >= 16 && second <= 31) ||
      (first == 192 && second == 168);
}
