final _upiIdPattern = RegExp(
  r'^[A-Za-z0-9._-]{2,64}@[A-Za-z][A-Za-z0-9.]{1,63}$',
);

/// The UPI id trimmed, or null when it is not shaped like `name@bank`.
String? normalizeUpiId(String raw) {
  final id = raw.trim();
  return _upiIdPattern.hasMatch(id) ? id : null;
}
