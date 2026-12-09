import 'dart:convert';

import 'package:archive/archive.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../ai/secret_redactor.dart';

/// A problem with the submitted work that the user can fix. The message is
/// safe to show as is.
class SubmissionException implements Exception {
  final String message;
  const SubmissionException(this.message);
  @override
  String toString() => message;
}

/// A public GitHub repository, parsed from a URL the user typed.
class GitHubRepo {
  final String owner;
  final String name;
  const GitHubRepo(this.owner, this.name);

  String get fullName => '$owner/$name';
  String get url => 'https://github.com/$owner/$name';

  // Owner: GitHub's username rules (letters, digits, single hyphens, at most
  // 39 characters). Repo: letters, digits, '.', '_' and '-'. Anything else
  // (query strings, extra path segments, other hosts) is rejected.
  static final RegExp _pattern = RegExp(
    r'^https://github\.com/([A-Za-z0-9](?:[A-Za-z0-9]|-(?=[A-Za-z0-9])){0,38})'
    r'/([A-Za-z0-9._-]{1,100})/?$',
  );

  static GitHubRepo? parse(String input) {
    final match = _pattern.firstMatch(input.trim());
    if (match == null) return null;
    var name = match.group(2)!;
    if (name.toLowerCase().endsWith('.git')) {
      name = name.substring(0, name.length - 4);
    }
    if (name.isEmpty || name == '.' || name == '..') return null;
    return GitHubRepo(match.group(1)!, name);
  }
}

typedef SnapshotEntry = ({String path, int size});

/// What the AI reviewer gets to see of a submission: the file list and the
/// text of a few key files, within fixed size limits.
class SubmissionSnapshot {
  final String source; // 'github' or 'file'
  final String label; // owner/repo or the archive's file name
  final String? description;
  final List<String> languages;
  final List<String> paths; // at most SubmissionInspector.maxListedPaths
  final int totalFiles;
  final bool listingTruncated;
  final Map<String, String> files; // path -> text excerpt

  const SubmissionSnapshot({
    required this.source,
    required this.label,
    this.description,
    this.languages = const [],
    required this.paths,
    required this.totalFiles,
    this.listingTruncated = false,
    required this.files,
  });

  /// Plain-text rendering for the reviewer prompt.
  String toPromptText() {
    final b = StringBuffer()
      ..writeln(source == 'github'
          ? 'Source: public GitHub repository ${_clean(label, 120)}'
          : 'Source: uploaded archive ${_clean(label, 120)}');
    if (description != null && description!.trim().isNotEmpty) {
      b.writeln('Repository description: ${_clean(description!, 300)}');
    }
    if (languages.isNotEmpty) b.writeln('Languages: ${languages.join(', ')}');
    b.writeln();
    final more = totalFiles > paths.length || listingTruncated;
    b.writeln('File list ($totalFiles files${more ? ', partial listing' : ''}):');
    for (final p in paths) {
      b.writeln('- ${_clean(p, 200)}');
    }
    for (final entry in files.entries) {
      b
        ..writeln()
        ..writeln('----- FILE: ${_clean(entry.key, 200)} -----')
        ..writeln(entry.value);
    }
    return b.toString();
  }

  static String _clean(String s, int max) {
    final t = s.replaceAll(RegExp(r'[\x00-\x1F\x7F]'), ' ').trim();
    return t.length <= max ? t : '${t.substring(0, max)}…';
  }
}

/// Builds [SubmissionSnapshot]s from an uploaded ZIP or a public GitHub repo.
///
/// Security: everything here is untrusted input.
/// - Archives are inspected in memory only; nothing is extracted to disk, so
///   path traversal ("zip slip") entries can't overwrite files.
/// - Zip bombs: only entries whose declared size is small are decompressed,
///   and the archive library caps the output at that declared size.
/// - Only a fixed number of files and characters are read, so a huge
///   project can't exhaust memory or blow up the LLM request.
class SubmissionInspector {
  SubmissionInspector._();

  static const int maxArchiveBytes = 20 * 1024 * 1024;
  static const int maxEntries = 5000;
  // The prompt (listing + file contents + instructions) stays around 5k
  // tokens, so prompt plus reply also fit free tiers with small per-minute
  // limits, such as Groq's 8,000 tokens per minute. Plenty for a mini
  // project; a bigger one is judged from its most relevant files.
  static const int maxListedPaths = 100;
  static const int maxFilesRead = 10;
  static const int maxReadBytes = 64 * 1024;
  static const int maxNotebookBytes = 1024 * 1024;
  static const int maxFileChars = 6000;
  static const int maxTotalChars = 14000;
  static const Duration _timeout = Duration(seconds: 15);
  static const int _maxApiResponseBytes = 8 * 1024 * 1024;

  static const _ignoredDirs = {
    'node_modules', '.git', 'build', 'dist', 'vendor', '.dart_tool',
    '__pycache__', '.venv', 'venv', '.idea', '.vscode', '.gradle', 'Pods',
    '.next', '.nuxt', 'coverage', 'target', '__MACOSX', '.pytest_cache',
    '.ipynb_checkpoints',
  };
  static const _ignoredFiles = {
    '.DS_Store', 'Thumbs.db', 'package-lock.json', 'yarn.lock',
    'pnpm-lock.yaml', 'pubspec.lock', 'poetry.lock', 'Pipfile.lock',
    'composer.lock', 'Cargo.lock', 'Gemfile.lock',
  };
  static const _manifests = {
    'package.json', 'pubspec.yaml', 'requirements.txt', 'pyproject.toml',
    'pom.xml', 'build.gradle', 'build.gradle.kts', 'go.mod', 'Cargo.toml',
    'composer.json', 'Gemfile', 'setup.py', 'environment.yml', 'Dockerfile',
    'docker-compose.yml', 'openapi.yaml', 'openapi.yml', 'openapi.json',
    'tokens.json',
  };
  static const _codeExt = {
    'js', 'jsx', 'ts', 'tsx', 'mjs', 'cjs', 'py', 'ipynb', 'dart', 'java',
    'kt', 'kts', 'go', 'rs', 'php', 'rb', 'cs', 'swift', 'c', 'cc', 'cpp',
    'h', 'hpp', 'vue', 'svelte', 'html', 'htm', 'css', 'scss', 'sass',
    'less', 'sql', 'sh', 'r', 'scala',
  };
  static const _docExt = {'md', 'markdown', 'txt', 'rst'};
  static const _entryPoints = {'main', 'index', 'app', 'server', 'manage'};

  // ── ZIP ────────────────────────────────────────────────────────────────

  static Future<SubmissionSnapshot> fromZip(Uint8List bytes, String fileName) async {
    if (bytes.length > maxArchiveBytes) {
      throw const SubmissionException(
          'The file is larger than 20 MB. Remove build output and dependencies '
          '(node_modules, build, .venv) or submit a GitHub link instead.');
    }
    // Local file header "PK\x03\x04", or an empty archive "PK\x05\x06".
    final isZip = bytes.length >= 4 &&
        bytes[0] == 0x50 &&
        bytes[1] == 0x4B &&
        ((bytes[2] == 3 && bytes[3] == 4) || (bytes[2] == 5 && bytes[3] == 6));
    if (!isZip) {
      throw const SubmissionException('Only ZIP archives are supported.');
    }
    // Parsing and inflating can take a moment on a big archive: keep it off
    // the UI thread.
    return compute(_inspectZip, (bytes: bytes, fileName: fileName));
  }

  static SubmissionSnapshot _inspectZip(({Uint8List bytes, String fileName}) input) {
    final Archive archive;
    try {
      archive = ZipDecoder().decodeBytes(input.bytes);
    } catch (_) {
      throw const SubmissionException('This file is not a valid ZIP archive.');
    }

    final entries = <SnapshotEntry>[];
    final byPath = <String, ArchiveFile>{};
    var total = 0;
    for (final file in archive.files) {
      if (!file.isFile || file.isSymbolicLink) continue;
      final path = normalizePath(file.name);
      if (path == null || isIgnored(path)) continue;
      total++;
      if (entries.length < maxEntries) {
        entries.add((path: path, size: file.size));
        byPath[path] = file;
      }
    }
    if (total == 0) {
      throw const SubmissionException('The archive has no project files in it.');
    }

    final files = _collect(pickFilesToRead(entries), (entry) {
      try {
        final data = byPath[entry.path]!.readBytes();
        return data == null ? null : decodeText(data, entry.path);
      } catch (_) {
        return null; // encrypted or corrupt entry: skip it
      }
    });

    return SubmissionSnapshot(
      source: 'file',
      label: input.fileName,
      paths: _listing(entries),
      totalFiles: total,
      listingTruncated: total > entries.length,
      files: files,
    );
  }

  // ── GitHub ─────────────────────────────────────────────────────────────

  static Future<SubmissionSnapshot> fromGitHub(GitHubRepo repo, {http.Client? client}) async {
    final c = client ?? http.Client();
    try {
      final base = '/repos/${repo.owner}/${repo.name}';
      final meta = await _getJson(c, Uri.https('api.github.com', base));
      if (meta is! Map || meta['private'] == true) {
        throw const SubmissionException(
            'Repository not found. Make sure it exists and is public.');
      }
      final branch = meta['default_branch'] is String ? meta['default_branch'] as String : 'main';
      final branchPath = branch.split('/').map(Uri.encodeComponent).join('/');

      final tree = await _getJson(
          c, Uri.https('api.github.com', '$base/git/trees/$branchPath', {'recursive': '1'}));
      final languagesJson = await _getJson(c, Uri.https('api.github.com', '$base/languages'));

      final entries = <SnapshotEntry>[];
      var total = 0;
      final rawTree = tree is Map ? tree['tree'] : null;
      if (rawTree is List) {
        for (final item in rawTree) {
          if (item is! Map || item['type'] != 'blob' || item['path'] is! String) continue;
          final path = normalizePath(item['path'] as String);
          if (path == null || isIgnored(path)) continue;
          total++;
          if (entries.length < maxEntries) {
            entries.add((path: path, size: (item['size'] as num?)?.toInt() ?? 0));
          }
        }
      }
      if (total == 0) {
        throw const SubmissionException('The repository has no project files in it.');
      }

      final languages = <String>[];
      if (languagesJson is Map) {
        final sorted = languagesJson.entries
            .where((e) => e.key is String && e.value is num)
            .toList()
          ..sort((a, b) => (b.value as num).compareTo(a.value as num));
        languages.addAll(sorted.take(6).map((e) => e.key as String));
      }

      // Fetch the chosen files in parallel from raw.githubusercontent.com,
      // which doesn't count against the API rate limit.
      final picked = pickFilesToRead(entries);
      final texts = await Future.wait(picked.map((entry) async {
        final uri = Uri(
          scheme: 'https',
          host: 'raw.githubusercontent.com',
          pathSegments: [repo.owner, repo.name, ...branch.split('/'), ...entry.path.split('/')],
        );
        try {
          final res = await c.get(uri).timeout(_timeout);
          if (res.statusCode != 200 || res.bodyBytes.length > _readLimit(entry.path)) return null;
          return decodeText(res.bodyBytes, entry.path);
        } catch (_) {
          return null;
        }
      }));
      final contents = {
        for (var i = 0; i < picked.length; i++)
          if (texts[i] != null) picked[i].path: texts[i]!,
      };

      return SubmissionSnapshot(
        source: 'github',
        label: meta['full_name'] is String ? meta['full_name'] as String : repo.fullName,
        description: meta['description'] is String ? meta['description'] as String : null,
        languages: languages,
        paths: _listing(entries),
        totalFiles: total,
        listingTruncated: (tree is Map && tree['truncated'] == true) || total > entries.length,
        files: _collect(picked, (e) => contents[e.path]),
      );
    } finally {
      if (client == null) c.close();
    }
  }

  static Future<Object?> _getJson(http.Client c, Uri uri) async {
    final http.Response res;
    try {
      res = await c.get(uri, headers: const {
        'Accept': 'application/vnd.github+json',
        'X-GitHub-Api-Version': '2022-11-28',
      }).timeout(_timeout);
    } catch (_) {
      throw const SubmissionException(
          'GitHub did not respond. Check your connection and try again.');
    }
    switch (res.statusCode) {
      case 200:
        break;
      case 404:
        throw const SubmissionException(
            'Repository not found. Make sure it exists and is public.');
      case 409:
        throw const SubmissionException('The repository is empty.');
      case 403:
      case 429:
        if (res.headers['x-ratelimit-remaining'] == '0' || res.statusCode == 429) {
          throw const SubmissionException(
              "GitHub's hourly limit for this network was reached. Try again "
              'later, or upload a ZIP instead.');
        }
        throw const SubmissionException('GitHub refused access to this repository.');
      default:
        throw SubmissionException(
            'Could not read the repository from GitHub (HTTP ${res.statusCode}).');
    }
    if (res.bodyBytes.length > _maxApiResponseBytes) {
      throw const SubmissionException(
          'The repository is too large to review. Submit a smaller project.');
    }
    try {
      return jsonDecode(utf8.decode(res.bodyBytes));
    } catch (_) {
      throw const SubmissionException('GitHub sent an unexpected response.');
    }
  }

  // ── Shared helpers (public for tests) ───────────────────────────────────

  /// Forward slashes, no leading "./" or "/", no "." or ".." segments.
  /// Returns null for directories and empty names.
  static String? normalizePath(String raw) {
    final parts = raw
        .replaceAll('\\', '/')
        .split('/')
        .where((p) => p.isNotEmpty && p != '.' && p != '..')
        .toList();
    if (parts.isEmpty || raw.endsWith('/')) return null;
    return parts.join('/');
  }

  static bool isIgnored(String path) {
    final parts = path.split('/');
    if (parts.take(parts.length - 1).any(_ignoredDirs.contains)) return true;
    final base = parts.last;
    return _ignoredFiles.contains(base) ||
        base.endsWith('.min.js') ||
        base.endsWith('.min.css') ||
        base.endsWith('.map');
  }

  /// Which files to show the reviewer, in priority order: the README,
  /// build manifests, other docs, tests, entry points, then other source.
  static List<SnapshotEntry> pickFilesToRead(List<SnapshotEntry> entries) {
    int depth(String p) => '/'.allMatches(p).length;
    final candidates = entries
        .where((e) => e.size > 0 && e.size <= _readLimit(e.path))
        .toList()
      ..sort((a, b) {
        final d = depth(a.path) - depth(b.path);
        return d != 0 ? d : a.path.compareTo(b.path);
      });

    final picked = <SnapshotEntry>[];
    void take(bool Function(SnapshotEntry e) test, int max) {
      var taken = 0;
      for (final e in candidates) {
        if (taken >= max || picked.length >= maxFilesRead) return;
        if (!picked.contains(e) && test(e)) {
          picked.add(e);
          taken++;
        }
      }
    }

    bool isCode(SnapshotEntry e) => _codeExt.contains(_ext(e.path));
    take((e) => _base(e.path).toLowerCase().startsWith('readme'), 1);
    take((e) => _manifests.contains(_base(e.path)), 2);
    take((e) => _docExt.contains(_ext(e.path)), 2);
    take((e) => isCode(e) && _isTest(e.path), 2);
    take((e) => isCode(e) && _entryPoints.contains(_stem(e.path).toLowerCase()), 2);
    take(isCode, maxFilesRead);
    return picked;
  }

  /// Decodes a text file, or returns null for binary content. Notebooks are
  /// reduced to their markdown and code cells (outputs can be megabytes of
  /// base64 images). Credentials are masked (SecretRedactor), since the text
  /// is sent to the LLM. The result is cut to [maxFileChars].
  static String? decodeText(Uint8List bytes, String path) {
    if (bytes.contains(0)) return null;
    var text = utf8.decode(bytes, allowMalformed: true);
    if (_ext(path) == 'ipynb') {
      text = _notebookText(text) ?? '';
    }
    text = SecretRedactor.redact(text).trim();
    if (text.isEmpty) return null;
    return text.length <= maxFileChars ? text : '${text.substring(0, maxFileChars)}\n… (truncated)';
  }

  static String? _notebookText(String json) {
    try {
      final nb = jsonDecode(json);
      final cells = nb is Map ? nb['cells'] : null;
      if (cells is! List) return null;
      final b = StringBuffer();
      for (final cell in cells) {
        if (cell is! Map) continue;
        final type = cell['cell_type'];
        if (type != 'code' && type != 'markdown') continue;
        final src = cell['source'];
        final text = src is List ? src.whereType<String>().join() : (src is String ? src : '');
        if (text.trim().isEmpty) continue;
        b
          ..writeln(type == 'code' ? '# [code cell]' : '# [markdown cell]')
          ..writeln(text.trim())
          ..writeln();
      }
      return b.toString();
    } catch (_) {
      return null;
    }
  }

  static Map<String, String> _collect(
    List<SnapshotEntry> picked,
    String? Function(SnapshotEntry e) read,
  ) {
    final out = <String, String>{};
    var budget = maxTotalChars;
    for (final e in picked) {
      if (budget <= 0) break;
      final text = read(e);
      if (text == null) continue;
      out[e.path] = text.length <= budget ? text : '${text.substring(0, budget)}\n… (truncated)';
      budget -= text.length;
    }
    return out;
  }

  static List<String> _listing(List<SnapshotEntry> entries) {
    final paths = entries.map((e) => e.path).toList()..sort();
    return paths.take(maxListedPaths).toList();
  }

  static int _readLimit(String path) =>
      _ext(path) == 'ipynb' ? maxNotebookBytes : maxReadBytes;

  static String _base(String path) => path.split('/').last;

  static String _ext(String path) {
    final base = _base(path);
    final dot = base.lastIndexOf('.');
    return dot <= 0 ? '' : base.substring(dot + 1).toLowerCase();
  }

  static String _stem(String path) {
    final base = _base(path);
    final dot = base.lastIndexOf('.');
    return dot <= 0 ? base : base.substring(0, dot);
  }

  static bool _isTest(String path) {
    final p = path.toLowerCase();
    final base = _base(p);
    return p.startsWith('test/') ||
        p.startsWith('tests/') ||
        p.contains('/test/') ||
        p.contains('/tests/') ||
        p.contains('__tests__/') ||
        base.contains('.test.') ||
        base.contains('.spec.') ||
        base.contains('_test.') ||
        base.startsWith('test_');
  }
}
