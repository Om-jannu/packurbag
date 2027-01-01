/// Finds the best-matching installed tag for [languageCode] (a bare code
/// like "fr") among [available] tags: an exact match first, then any
/// regional variant (e.g. "fr-FR" or "fr_FR"). Returns null if this device
/// has nothing for that language at all.
String? resolveTtsLocale(String languageCode, List<String> available) {
  final lower = languageCode.toLowerCase();
  for (final tag in available) {
    if (tag.toLowerCase() == lower) return tag;
  }
  for (final tag in available) {
    final tagLower = tag.toLowerCase();
    if (tagLower.startsWith('$lower-') || tagLower.startsWith('${lower}_')) return tag;
  }
  return null;
}
