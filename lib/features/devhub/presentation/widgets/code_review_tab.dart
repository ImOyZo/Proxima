import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/devhub/code_reviewer.dart';
import '../../../../core/providers/language_provider.dart';
import '../../../../core/providers/user_provider.dart';
import '../../../../core/theme/app_colors.dart';

/// Development Hub > Code Review: pick one source file, read it with line
/// numbers, and get an AI review (CodeReviewer, through ApiService).
class CodeReviewTab extends ConsumerStatefulWidget {
  const CodeReviewTab({super.key});

  @override
  ConsumerState<CodeReviewTab> createState() => _CodeReviewTabState();
}

class _CodeReviewTabState extends ConsumerState<CodeReviewTab> {
  String? _fileName;
  String? _code;
  CodeReview? _review;
  bool _reviewing = false;
  String? _error;

  static const _codeBg = Color(0xFF0F172A);
  static const _gutterColor = Color(0xFF64748B);
  static const _codeColor = Color(0xFFE2E8F0);
  static const _mono = TextStyle(
    fontFamily: 'monospace',
    fontFamilyFallback: ['Roboto Mono', 'Courier New', 'Courier'],
    fontSize: 12,
    height: 1.5,
  );

  static Color _color(CodeIssueSeverity s) => switch (s) {
        CodeIssueSeverity.critical => const Color(0xFFF97316),
        CodeIssueSeverity.warning => const Color(0xFFEF4444),
        CodeIssueSeverity.insight => AppColors.primaryBlue,
        CodeIssueSeverity.good => const Color(0xFF10B981),
      };

  static IconData _icon(CodeIssueSeverity s) => switch (s) {
        CodeIssueSeverity.critical => Icons.error_outline_rounded,
        CodeIssueSeverity.warning => Icons.warning_amber_rounded,
        CodeIssueSeverity.insight => Icons.lightbulb_outline_rounded,
        CodeIssueSeverity.good => Icons.check_circle_outline_rounded,
      };

  Future<void> _pickFile() async {
    final lang = ref.read(languageProvider);
    try {
      final result = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: CodeReviewer.languages.keys.toList(),
        allowMultiple: false,
        // Read in memory: the file is never uploaded.
        withData: true,
      );
      if (result == null || result.files.isEmpty) return;
      final file = result.files.first;
      if (file.size > CodeReviewer.maxFileBytes) {
        throw const CodeFileException('The file is larger than 200 KB. Review one module at a time.');
      }
      final bytes = file.bytes;
      if (bytes == null) throw CodeFileException(appTranslate(lang, 'profile.cannot_read_file'));
      final code = CodeReviewer.decode(bytes, file.name);
      setState(() {
        _fileName = file.name;
        _code = code;
        _review = null;
        _error = null;
      });
    } on CodeFileException catch (e) {
      setState(() => _error = e.message);
    } catch (e) {
      setState(() => _error = e.toString().replaceFirst('Exception: ', ''));
    }
  }

  Future<void> _runReview() async {
    final code = _code;
    final name = _fileName;
    if (code == null || name == null || _reviewing) return;
    setState(() {
      _reviewing = true;
      _error = null;
    });
    try {
      final review = await ref.read(apiServiceProvider).reviewCode(fileName: name, code: code);
      if (!mounted) return;
      setState(() => _review = review);
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = e.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _reviewing = false);
    }
  }

  String _lineLabel(AppLanguage lang, CodeIssue issue) {
    if (issue.lineStart == null) return appTranslate(lang, 'codereview.overall');
    final line = appTranslate(lang, 'codereview.line');
    return issue.lineEnd == null || issue.lineEnd == issue.lineStart
        ? '$line ${issue.lineStart}'
        : '$line ${issue.lineStart} - ${issue.lineEnd}';
  }

  @override
  Widget build(BuildContext context) {
    final lang = ref.watch(languageProvider);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_code == null) _buildEmpty(lang) else _buildCodeCard(lang),
        if (_error != null) ...[
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppColors.error.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: AppColors.error.withValues(alpha: 0.3)),
            ),
            child: Text(_error!, style: const TextStyle(color: AppColors.error, fontSize: 13)),
          ),
        ],
        if (_code != null) ...[
          const SizedBox(height: 16),
          SizedBox(
            height: 48,
            child: ElevatedButton(
              onPressed: _reviewing ? null : _runReview,
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primaryBlue,
                foregroundColor: Colors.white,
                disabledBackgroundColor: AppColors.primaryBlue.withValues(alpha: 0.5),
                disabledForegroundColor: Colors.white,
                elevation: 0,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
              child: _reviewing
                  ? Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                        ),
                        const SizedBox(width: 10),
                        Text(appTranslate(lang, 'codereview.reviewing')),
                      ],
                    )
                  : Text(
                      appTranslate(lang, 'codereview.review_btn'),
                      style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
                    ),
            ),
          ),
        ],
        if (_review != null) ..._buildResults(lang, _review!),
      ],
    );
  }

  Widget _buildEmpty(AppLanguage lang) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: theme.cardColor,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: theme.dividerColor),
      ),
      child: Column(
        children: [
          Container(
            width: 56,
            height: 56,
            decoration: BoxDecoration(
              color: AppColors.primaryBlue.withValues(alpha: 0.1),
              shape: BoxShape.circle,
            ),
            child: const Icon(Icons.code_rounded, color: AppColors.primaryBlue, size: 28),
          ),
          const SizedBox(height: 14),
          Text(
            appTranslate(lang, 'codereview.empty_title'),
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 6),
          Text(
            appTranslate(lang, 'codereview.empty_desc'),
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 13, color: theme.colorScheme.onSurface.withValues(alpha: 0.6)),
          ),
          const SizedBox(height: 16),
          OutlinedButton.icon(
            onPressed: _pickFile,
            icon: const Icon(Icons.attach_file_rounded),
            label: Text(appTranslate(lang, 'codereview.choose_file')),
          ),
          const SizedBox(height: 16),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Icons.lock_outline_rounded, size: 16, color: theme.colorScheme.onSurface.withValues(alpha: 0.5)),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  appTranslate(lang, 'codereview.privacy'),
                  style: TextStyle(fontSize: 11, height: 1.4, color: theme.colorScheme.onSurface.withValues(alpha: 0.5)),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildCodeCard(AppLanguage lang) {
    final theme = Theme.of(context);
    final lines = _code!.split('\n');
    if (lines.length > 1 && lines.last.isEmpty) lines.removeLast();
    // Gutter numbers take the colour of the most severe finding on the line.
    final flagged = <int, CodeIssueSeverity>{};
    for (final issue in _review?.issues ?? const <CodeIssue>[]) {
      final start = issue.lineStart;
      if (start == null || issue.severity == CodeIssueSeverity.good) continue;
      for (var l = start; l <= (issue.lineEnd ?? start); l++) {
        final current = flagged[l];
        if (current == null || issue.severity.index < current.index) flagged[l] = issue.severity;
      }
    }
    final width = lines.length.toString().length;

    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: theme.cardColor,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: theme.dividerColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 8, 6, 8),
            child: Row(
              children: [
                const Icon(Icons.attach_file_rounded, size: 18, color: AppColors.primaryBlue),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    _fileName!,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  decoration: BoxDecoration(
                    color: AppColors.primaryBlue.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    CodeReviewer.extensionOf(_fileName!).toUpperCase(),
                    style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: AppColors.primaryBlue),
                  ),
                ),
                const Spacer(),
                TextButton(
                  onPressed: _reviewing ? null : _pickFile,
                  child: Text(appTranslate(lang, 'codereview.change_file')),
                ),
              ],
            ),
          ),
          Container(
            color: _codeBg,
            constraints: const BoxConstraints(maxHeight: 340),
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(left: 12, right: 10),
                    child: Text.rich(
                      TextSpan(children: [
                        for (var i = 1; i <= lines.length; i++)
                          TextSpan(
                            text: '${i.toString().padLeft(width)}${i < lines.length ? '\n' : ''}',
                            style: TextStyle(
                              color: flagged[i] == null ? _gutterColor : _color(flagged[i]!),
                              fontWeight: flagged[i] == null ? FontWeight.normal : FontWeight.bold,
                            ),
                          ),
                      ]),
                      style: _mono,
                      textAlign: TextAlign.right,
                    ),
                  ),
                  Expanded(
                    child: SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      padding: const EdgeInsets.only(right: 16),
                      child: SelectableText(
                        lines.join('\n'),
                        style: _mono.copyWith(color: _codeColor),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  List<Widget> _buildResults(AppLanguage lang, CodeReview review) {
    final theme = Theme.of(context);
    return [
      const SizedBox(height: 28),
      Text(appTranslate(lang, 'codereview.results'), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
      if (review.reviewedLines < review.totalLines) ...[
        const SizedBox(height: 6),
        Text(
          appTranslate(lang, 'codereview.partial')
              .replaceAll('{n}', '${review.reviewedLines}')
              .replaceAll('{total}', '${review.totalLines}'),
          style: TextStyle(fontSize: 12, color: theme.colorScheme.onSurface.withValues(alpha: 0.6)),
        ),
      ],
      const SizedBox(height: 12),
      for (final issue in review.issues) _buildIssueCard(lang, issue),
      if (review.skillImpact.isNotEmpty) ...[
        const SizedBox(height: 16),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: theme.cardColor,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: theme.dividerColor),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                appTranslate(lang, 'codereview.impact_title'),
                style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 12),
              for (final s in review.skillImpact)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Row(
                    children: [
                      const Icon(Icons.trending_up_rounded, size: 18, color: Color(0xFF10B981)),
                      const SizedBox(width: 10),
                      Expanded(child: Text(s.skill, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500))),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: const Color(0xFF10B981).withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          '+${s.points} ${appTranslate(lang, 'codereview.pts')}',
                          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Color(0xFF059669)),
                        ),
                      ),
                    ],
                  ),
                ),
              Text(
                appTranslate(lang, 'codereview.impact_note'),
                style: TextStyle(fontSize: 11, fontStyle: FontStyle.italic, color: theme.colorScheme.onSurface.withValues(alpha: 0.5)),
              ),
            ],
          ),
        ),
      ],
    ];
  }

  Widget _buildIssueCard(AppLanguage lang, CodeIssue issue) {
    final theme = Theme.of(context);
    final color = _color(issue.severity);
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(_icon(issue.severity), size: 18, color: color),
              const SizedBox(width: 8),
              Text(
                appTranslate(lang, 'codereview.${issue.severity.name}'),
                style: TextStyle(fontWeight: FontWeight.bold, color: color, fontSize: 13),
              ),
              const Spacer(),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: theme.colorScheme.onSurface.withValues(alpha: 0.06),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  _lineLabel(lang, issue),
                  style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: theme.colorScheme.onSurface.withValues(alpha: 0.7)),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(issue.message, style: const TextStyle(fontSize: 13, height: 1.45)),
          if (issue.suggestion.isNotEmpty) ...[
            const SizedBox(height: 10),
            Text(
              appTranslate(lang, 'codereview.suggested_fix'),
              style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: theme.colorScheme.onSurface.withValues(alpha: 0.6)),
            ),
            const SizedBox(height: 4),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: _codeBg,
                borderRadius: BorderRadius.circular(8),
              ),
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: SelectableText(issue.suggestion, style: _mono.copyWith(color: _codeColor)),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
