import '../models/user.dart';

/// What text meant for other people calls the user when no usable account name
/// exists. On screen the user is "You"; in a summary, image, export or request
/// that someone else reads, "You" would point at the reader, so it is "Me".
const shareFallbackName = 'Me';

/// The name for the user in text that other people read: the account username
/// shown in Profile, or [shareFallbackName]. The username is already what other
/// travelers see. It is never an email or a raw account id: a name that
/// contains `@`, or is only a long run of digits or hex characters (an id), is
/// replaced by [shareFallbackName].
String shareNameFor(User? user) {
  final name = user?.username.trim() ?? '';
  if (name.isEmpty) return shareFallbackName;
  if (name.contains('@')) return shareFallbackName;
  if (RegExp(r'^[0-9a-fA-F]{16,}$').hasMatch(name) || RegExp(r'^\d{8,}$').hasMatch(name)) {
    return shareFallbackName;
  }
  return name.runes.length > 40 ? String.fromCharCodes(name.runes.take(40)) : name;
}
