/// Removes credentials from source code before it is sent to the LLM. Code
/// files often hold API keys, tokens or passwords, and those must not leave
/// the device.
///
/// Line breaks are kept (a multi-line private key becomes the mask followed
/// by the same number of newlines), so line numbers in the AI's review still
/// match the file the user sees. A false positive only hides a value from
/// the reviewer, so the patterns err on the side of masking.
class SecretRedactor {
  SecretRedactor._();

  static const String mask = '[REDACTED]';

  // Credentials recognisable by their own format.
  static final List<RegExp> _tokens = [
    RegExp(r'-----BEGIN [A-Z ]*PRIVATE KEY-----[\s\S]*?-----END [A-Z ]*PRIVATE KEY-----'),
    RegExp(r'\bAKIA[0-9A-Z]{16}\b'), // AWS access key ID
    RegExp(r'\bAIza[0-9A-Za-z_\-]{35}'), // Google API key
    RegExp(r'\bgh[pousr]_[A-Za-z0-9]{36,}'), // GitHub token
    RegExp(r'\bgithub_pat_[A-Za-z0-9_]{22,}'),
    RegExp(r'\bgsk_[A-Za-z0-9]{20,}'), // Groq
    RegExp(r'\bsk-(?:ant-|proj-)?[A-Za-z0-9_\-]{20,}'), // OpenAI, Anthropic
    RegExp(r'\bxox[abposr]-[A-Za-z0-9-]{10,}'), // Slack
    RegExp(r'\beyJ[A-Za-z0-9_-]{8,}\.eyJ[A-Za-z0-9_-]{8,}\.[A-Za-z0-9_-]{8,}'), // JWT
  ];

  // A quoted value assigned to a name that looks like a secret:
  // apiKey = "…", "password": '…', client_secret: `…`.
  static final RegExp _quotedAssignment = RegExp(
    r'''((?:api[_-]?key|apikey|secret|token|passw(?:or)?d|pwd|private[_-]?key|access[_-]?key)[A-Za-z0-9_\-]*["']?\s*[:=]\s*)(["'`])([^"'`\n]{4,})\2''',
    caseSensitive: false,
  );

  // An unquoted .env / shell assignment: API_KEY=…, export DB_PASSWORD=….
  static final RegExp _envAssignment = RegExp(
    r'''^(\s*(?:export\s+)?[A-Z0-9_]*(?:KEY|SECRET|TOKEN|PASSWORD|PASSWD|PWD)[A-Z0-9_]*\s*=\s*)([^\s#'"]{4,})''',
    multiLine: true,
  );

  // Credentials inside a URL: scheme://user:password@host.
  static final RegExp _urlCredentials =
      RegExp(r'([a-zA-Z][a-zA-Z0-9+.\-]*://[^/\s:@]+:)[^/\s@]+@');

  static String redact(String text) {
    var out = text;
    for (final pattern in _tokens) {
      out = out.replaceAllMapped(pattern, (m) => mask + '\n' * '\n'.allMatches(m[0]!).length);
    }
    out = out.replaceAllMapped(_quotedAssignment, (m) => '${m[1]}${m[2]}$mask${m[2]}');
    out = out.replaceAllMapped(_envAssignment, (m) => '${m[1]}$mask');
    out = out.replaceAllMapped(_urlCredentials, (m) => '${m[1]}$mask@');
    return out;
  }
}
