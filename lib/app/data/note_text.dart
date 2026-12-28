/// Notes are plain text. Two things in them get special treatment: words
/// between `**` are bold, and web addresses are links.
library;

typedef NotePart = ({String text, bool bold, Uri? link});

final _special = RegExp(r'\*\*(.+?)\*\*|(https?://[^\s<>"]+)');

/// A sentence's own punctuation isn't part of the address before it.
final _afterLink = RegExp(r'[.,;:!?)\]*]+$');

/// Splits a line of notes into text that looks the same all the way through.
List<NotePart> noteParts(String line) {
  final parts = <NotePart>[];
  void add(String text, {bool bold = false, Uri? link}) {
    if (text.isNotEmpty) parts.add((text: text, bold: bold, link: link));
  }

  var end = 0;
  for (final match in _special.allMatches(line)) {
    add(line.substring(end, match.start));
    end = match.end;
    if (match[1] != null) {
      add(match[1]!, bold: true);
    } else {
      final address = match[2]!.replaceFirst(_afterLink, '');
      add(address, link: Uri.tryParse(address));
      end = match.start + address.length;
    }
  }
  add(line.substring(end));
  return parts;
}

/// A line of notes the way someone would say it. Empty if there is nothing to
/// say.
String spokenLine(String line) => noteParts(line)
    .map(
      (part) => part.link == null
          ? part.text
          : 'link to ${part.link!.host.replaceFirst('www.', '')}',
    )
    .join()
    .replaceFirst(RegExp(r'^\s*[-*•]\s+'), '')
    .trim();

final _html = RegExp(
  r'</?(b|strong|i|em|u|br|p|div|span|ul|ol|li|a|h[1-6]|html-blob)\b[^>]*>',
  caseSensitive: false,
);

/// Turns the HTML that calendars put in descriptions into notes. Text that
/// isn't HTML stays as it is.
String notesFrom(String? description) {
  var text = (description ?? '').replaceAll('\r\n', '\n');
  if (_html.hasMatch(text)) {
    text = text
        .replaceAllMapped(
          RegExp(
            r'<a\b[^>]*?href="([^"]*)"[^>]*>(.*?)</a>',
            caseSensitive: false,
            dotAll: true,
          ),
          (link) {
            final words = link[2]!.replaceAll(_html, '').trim();
            final address = link[1]!;
            return words.isEmpty || words.startsWith('http')
                ? address
                : '$words: $address';
          },
        )
        // Bold can't reach over the end of a line.
        .replaceAllMapped(
          RegExp(
            r'<(b|strong)\b[^>]*>(.*?)</\1>',
            caseSensitive: false,
            dotAll: true,
          ),
          (bold) {
            final words = bold[2]!;
            return words.trim().isEmpty || words.contains(RegExp(r'\n|<br|\*'))
                ? words
                : '**$words**';
          },
        )
        .replaceAll(RegExp(r'<li\b[^>]*>', caseSensitive: false), '\n- ')
        .replaceAll(
          RegExp(r'<br\b[^>]*>|</(p|div|h[1-6]|ul|ol)>', caseSensitive: false),
          '\n',
        )
        .replaceAll(_html, '');
  }
  return text
      .replaceAllMapped(RegExp(r'&(#x?[0-9a-fA-F]+|\w+);'), (match) {
        final name = match[1]!;
        if (name.startsWith('#')) {
          final code = name.toLowerCase().startsWith('#x')
              ? int.tryParse(name.substring(2), radix: 16)
              : int.tryParse(name.substring(1));
          return code == null || code > 0x10FFFF
              ? match[0]!
              : String.fromCharCode(code);
        }
        return const {
              'nbsp': ' ',
              'lt': '<',
              'gt': '>',
              'quot': '"',
              'apos': "'",
              'amp': '&',
            }[name] ??
            match[0]!;
      })
      .replaceAll(RegExp(r'\n{3,}'), '\n\n')
      .trim();
}
