/// Formats a user's full name to show only their first and last name on
/// posts, events, and workshops.
///
/// Examples:
/// - "Rohit Chandraprakash Gawai" -> "Rohit Gawai"
/// - "Nilesh Patil" -> "Nilesh Patil"
/// - "Dr. Nilesh Patil (Director & Principal)" -> "Nilesh Patil"
/// - "StudentHub" -> "StudentHub"
String formatFirstLastName(String rawName) {
  var cleaned = rawName.trim();
  if (cleaned.isEmpty) return '';

  // Strip trailing parenthetical role/title descriptions if present.
  cleaned = cleaned.replaceAll(RegExp(r'\s*\([^)]*\)\s*$'), '').trim();
  if (cleaned.isEmpty) return rawName.trim();

  var parts = cleaned
      .split(RegExp(r'\s+'))
      .where((part) => part.isNotEmpty)
      .toList();

  if (parts.isEmpty) return rawName.trim();

  const prefixes = {
    'dr.',
    'dr',
    'prof.',
    'prof',
    'mr.',
    'mr',
    'mrs.',
    'mrs',
    'ms.',
    'ms',
  };
  if (parts.length > 2 && prefixes.contains(parts.first.toLowerCase())) {
    parts = parts.sublist(1);
  }

  if (parts.length == 1) return parts.first;
  return '${parts.first} ${parts.last}';
}
