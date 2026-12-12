enum ActionLinkKind { web, phone, email }

class ParsedActionLink {
  const ParsedActionLink({
    required this.kind,
    required this.uri,
    required this.displayLabel,
  });

  final ActionLinkKind kind;
  final Uri uri;
  final String displayLabel;
}

/// Kampanya ve Rehberler'deki `link` / `resmiLink` değerini ayrıştırır:
/// `http(s)://`, `mailto:` ve düz telefon numaralarını (`0312...`, `444 0 123`,
/// `153`, `+90...`, `tel:...`) güvenli biçimde tanır.
abstract final class ActionLinkParser {
  static final _plainPhoneAllowed = RegExp(r'^[\d\s\+\-\(\)\.\/]+$');
  static final _emailCheck = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');

  static ParsedActionLink? parse(String? raw) {
    final trimmed = raw?.trim() ?? '';
    if (trimmed.isEmpty) return null;

    final lower = trimmed.toLowerCase();

    if (lower.startsWith('tel:')) {
      final afterScheme = trimmed.substring(4).trim();
      final dial = _extractDialNumber(afterScheme);
      if (dial == null) return null;
      return ParsedActionLink(
        kind: ActionLinkKind.phone,
        uri: Uri(scheme: 'tel', path: dial),
        displayLabel: afterScheme.isEmpty ? dial : afterScheme,
      );
    }

    if (lower.startsWith('mailto:')) {
      final email = trimmed.substring(7).trim();
      if (!_emailCheck.hasMatch(email)) return null;
      return ParsedActionLink(
        kind: ActionLinkKind.email,
        uri: Uri(scheme: 'mailto', path: email),
        displayLabel: email,
      );
    }

    if (lower.startsWith('http://') || lower.startsWith('https://')) {
      final uri = Uri.tryParse(trimmed);
      if (uri == null || uri.host.isEmpty) return null;
      return ParsedActionLink(
        kind: ActionLinkKind.web,
        uri: uri,
        displayLabel: trimmed,
      );
    }

    if (!_plainPhoneAllowed.hasMatch(trimmed)) return null;
    final dial = _extractDialNumber(trimmed);
    if (dial == null) return null;
    return ParsedActionLink(
      kind: ActionLinkKind.phone,
      uri: Uri(scheme: 'tel', path: dial),
      displayLabel: trimmed,
    );
  }

  static String sanitize(String? raw) {
    final parsed = parse(raw);
    if (parsed == null) return '';
    return switch (parsed.kind) {
      ActionLinkKind.phone => parsed.displayLabel,
      ActionLinkKind.web || ActionLinkKind.email => parsed.uri.toString(),
    };
  }

  static String? _extractDialNumber(String input) {
    final clean = input.trim();
    if (clean.isEmpty) return null;
    final hasLeadingPlus = clean.startsWith('+');
    final digits = clean.replaceAll(RegExp(r'\D'), '');
    if (digits.length < 3 || digits.length > 15) return null;
    return hasLeadingPlus ? '+$digits' : digits;
  }
}
