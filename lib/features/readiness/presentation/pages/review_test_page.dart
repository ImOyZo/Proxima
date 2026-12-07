import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../../../core/providers/user_provider.dart';

class ReviewTestPage extends ConsumerWidget {
  final Map<String, dynamic>? extraResult;

  const ReviewTestPage({super.key, this.extraResult});

  String _formatDate(dynamic dateStr) {
    if (dateStr == null) {
      final now = DateTime.now();
      return "${_monthName(now.month)} ${now.day}, ${now.year}";
    }
    try {
      final dt = DateTime.parse(dateStr.toString());
      return "${_monthName(dt.month)} ${dt.day}, ${dt.year}";
    } catch (_) {
      return dateStr.toString();
    }
  }

  String _monthName(int month) {
    const months = [
      "January", "February", "March", "April", "May", "June",
      "July", "August", "September", "October", "November", "December"
    ];
    if (month >= 1 && month <= 12) return months[month - 1];
    return "";
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (extraResult != null) {
      return _buildContent(context, ref, extraResult!);
    }

    final analyticsAsync = ref.watch(assessmentAnalyticsProvider);
    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        backgroundColor: Theme.of(context).scaffoldBackgroundColor,
        elevation: 0,
        leading: IconButton(
          icon: Icon(Icons.arrow_back_ios_new, color: Theme.of(context).colorScheme.onSurface, size: 20),
          onPressed: () => context.go('/readiness-center', extra: {'initialTabIndex': 1}),
        ),
        title: Text(
          "Assessment Result",
          style: GoogleFonts.poppins(
            color: Theme.of(context).colorScheme.onSurface,
            fontWeight: FontWeight.bold,
            fontSize: 16,
          ),
        ),
      ),
      body: analyticsAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(
          child: Padding(
            padding: const EdgeInsets.all(24.0),
            child: Text("Error loading result: $e", style: GoogleFonts.poppins()),
          ),
        ),
        data: (data) {
          if (data['has_assessment'] == false) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24.0),
                child: Text("No assessment completed yet.", style: GoogleFonts.poppins()),
              ),
            );
          }
          return _buildContent(context, ref, data);
        },
      ),
    );
  }

  Widget _buildContent(BuildContext context, WidgetRef ref, Map<String, dynamic> data) {
    final double scorePercentage = (data['score_percentage'] ?? data['overall_score'] ?? 0.0).toDouble();
    final int correctCount = (data['correct_answers'] ?? 0).toInt();
    final int totalCount = (data['total_questions'] ?? 0).toInt();
    final completedAt = data['completed_at'];

    final isDark = Theme.of(context).brightness == Brightness.dark;
    
    // Theme-aware, status-based colors
    final Color scoreColor;
    final Color scoreBgColor;
    final String statusText;
    final Color statusColor;
    final Color statusBgColor;

    if (scorePercentage >= 75) {
      scoreColor = isDark ? const Color(0xFF4ADE80) : const Color(0xFF158031);
      scoreBgColor = isDark ? const Color(0xFF14532D) : const Color(0xFFDCFCE3);
      statusText = "Ready / Passed";
      statusColor = isDark ? const Color(0xFF4ADE80) : const Color(0xFF158031);
      statusBgColor = isDark ? const Color(0xFF14532D) : const Color(0xFFDCFCE3);
    } else if (scorePercentage >= 45) {
      scoreColor = isDark ? const Color(0xFFFBBF24) : const Color(0xFFD97706);
      scoreBgColor = isDark ? const Color(0xFF78350F) : const Color(0xFFFEF3C7);
      statusText = "Developing";
      statusColor = isDark ? const Color(0xFFFBBF24) : const Color(0xFFD97706);
      statusBgColor = isDark ? const Color(0xFF78350F) : const Color(0xFFFEF3C7);
    } else {
      scoreColor = isDark ? const Color(0xFFF87171) : const Color(0xFFB91C1C);
      scoreBgColor = isDark ? const Color(0xFF7F1D1D) : const Color(0xFFFEE2E2);
      statusText = "Needs Focus";
      statusColor = isDark ? const Color(0xFFF87171) : const Color(0xFFB91C1C);
      statusBgColor = isDark ? const Color(0xFF7F1D1D) : const Color(0xFFFEE2E2);
    }

    // Dynamic tailored feedback
    final String summary;
    final List<String> strengths;
    final List<String> weaknesses;
    final String recommendation;

    if (scorePercentage >= 75) {
      summary = "Excellent fundamental grasp across core competencies! Your knowledge aligns extremely well with target role expectations.";
      strengths = ["Strong problem solving accuracy", "Comprehensive framework awareness"];
      weaknesses = ["Edge-case documentation strategy", "Minor runtime environment performance quirks"];
      recommendation = "Dive into complex design patterns and architecture docs in our Development Hub.";
    } else if (scorePercentage >= 45) {
      summary = "Decent understanding, but core structures and system designs need minor refinements.";
      strengths = ["Good language capabilities", "Consistent software design workflow"];
      weaknesses = ["API response standardization", "Stateless auth flow edge cases"];
      recommendation = "Build the REST API mini project in our Development Hub to resolve these core skill gaps.";
    } else {
      summary = "Foundational concepts across design, logic, and standard patterns require structured learning.";
      strengths = ["Basic structural awareness", "Genuine drive for technical learning"];
      weaknesses = ["Algorithmic efficiency limits", "Practical syntax and debug strategies"];
      recommendation = "Take the foundational courses inside Development Hub to align with entry-level job demands.";
    }

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: extraResult != null
          ? AppBar(
              backgroundColor: Theme.of(context).scaffoldBackgroundColor,
              elevation: 0,
              leading: IconButton(
                icon: Icon(Icons.arrow_back_ios_new, color: Theme.of(context).colorScheme.onSurface, size: 20),
                onPressed: () => context.go('/readiness-center', extra: {'initialTabIndex': 1}),
              ),
              title: Text(
                "Assessment Complete",
                style: GoogleFonts.poppins(
                  color: Theme.of(context).colorScheme.onSurface,
                  fontWeight: FontWeight.bold,
                  fontSize: 16,
                ),
              ),
            )
          : null, // Scaffolding has its own appbar in GoRouter nested views if no extraResult
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              "Initial Assessment Results",
              style: GoogleFonts.poppins(
                color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.6),
                fontSize: 12,
              ),
            ),
            const SizedBox(height: 24),
            
            // Score Display Row
            Row(
              children: [
                Container(
                  width: 100,
                  height: 100,
                  decoration: BoxDecoration(
                    color: scoreBgColor,
                    shape: BoxShape.circle,
                  ),
                  child: Center(
                    child: RichText(
                      text: TextSpan(
                        children: [
                          TextSpan(
                            text: "${scorePercentage.round()}",
                            style: GoogleFonts.poppins(
                              color: scoreColor,
                              fontWeight: FontWeight.bold,
                              fontSize: 36,
                            ),
                          ),
                          TextSpan(
                            text: "%",
                            style: GoogleFonts.poppins(
                              color: scoreColor.withValues(alpha: 0.7),
                              fontWeight: FontWeight.bold,
                              fontSize: 16,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 24),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        "Test Graded",
                        style: GoogleFonts.poppins(
                          color: Theme.of(context).colorScheme.onSurface,
                          fontWeight: FontWeight.bold,
                          fontSize: 18,
                        ),
                      ),
                      Text(
                        "Submitted ${_formatDate(completedAt)}",
                        style: GoogleFonts.poppins(
                          color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.6),
                          fontSize: 13,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                        decoration: BoxDecoration(
                          color: statusBgColor,
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text(
                          statusText,
                          style: GoogleFonts.poppins(
                            color: statusColor,
                            fontWeight: FontWeight.w600,
                            fontSize: 12,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            
            const SizedBox(height: 32),
            Text(
              "Score Breakdown: $correctCount out of $totalCount questions answered correctly.",
              style: GoogleFonts.poppins(
                color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.7),
                fontSize: 13,
              ),
            ),

            // Per-question answer review (only available right after submitting).
            if (data['results'] is List && (data['results'] as List).isNotEmpty) ...[
              const SizedBox(height: 32),
              _buildSectionHeader(
                context: context,
                icon: Icons.fact_check_rounded,
                title: "Review Your Answers",
              ),
              const SizedBox(height: 12),
              ...List<Widget>.from(
                (data['results'] as List).asMap().entries.map(
                      (e) => _buildAnswerReviewCard(
                        context,
                        isDark,
                        e.key,
                        Map<String, dynamic>.from(e.value as Map),
                      ),
                    ),
              ),
            ],

            const SizedBox(height: 32),

            // Tailored Overview
            _buildSectionHeader(
              context: context,
              icon: Icons.star_rounded,
              title: "AI Review Summary",
            ),
            const SizedBox(height: 12),
            Text(
              summary,
              style: GoogleFonts.poppins(
                color: Theme.of(context).colorScheme.onSurface,
                fontSize: 14,
                height: 1.5,
              ),
            ),
            
            const SizedBox(height: 24),
            
            // Strengths and Weaknesses side by side / stacked
            Column(
              children: [
                // Strengths
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: isDark ? const Color(0xFF14532D).withValues(alpha: 0.3) : const Color(0xFFECFDF5),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: isDark ? const Color(0xFF065F46).withValues(alpha: 0.5) : const Color(0xFFA7F3D0)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(Icons.check_circle, color: isDark ? const Color(0xFF4ADE80) : const Color(0xFF059669), size: 18),
                          const SizedBox(width: 8),
                          Text(
                            "STRENGTHS",
                            style: GoogleFonts.poppins(
                              color: isDark ? const Color(0xFF4ADE80) : const Color(0xFF047857),
                              fontWeight: FontWeight.bold,
                              fontSize: 11,
                              letterSpacing: 1,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      ...strengths.map((str) => Padding(
                            padding: const EdgeInsets.only(bottom: 6.0),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text("• ", style: TextStyle(color: isDark ? const Color(0xFF4ADE80) : const Color(0xFF059669))),
                                Expanded(
                                  child: Text(
                                    str,
                                    style: GoogleFonts.poppins(
                                      color: Theme.of(context).colorScheme.onSurface,
                                      fontSize: 13,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          )),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                // Weaknesses
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: isDark ? const Color(0xFF7F1D1D).withValues(alpha: 0.2) : const Color(0xFFFEF2F2),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: isDark ? const Color(0xFF991B1B).withValues(alpha: 0.5) : const Color(0xFFFCA5A5)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(Icons.warning, color: isDark ? const Color(0xFFF87171) : const Color(0xFFDC2626), size: 18),
                          const SizedBox(width: 8),
                          Text(
                            "WEAKNESSES",
                            style: GoogleFonts.poppins(
                              color: isDark ? const Color(0xFFF87171) : const Color(0xFFB91C1C),
                              fontWeight: FontWeight.bold,
                              fontSize: 11,
                              letterSpacing: 1,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      ...weaknesses.map((weak) => Padding(
                            padding: const EdgeInsets.only(bottom: 6.0),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text("• ", style: TextStyle(color: isDark ? const Color(0xFFF87171) : const Color(0xFFDC2626))),
                                Expanded(
                                  child: Text(
                                    weak,
                                    style: GoogleFonts.poppins(
                                      color: Theme.of(context).colorScheme.onSurface,
                                      fontSize: 13,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          )),
                    ],
                  ),
                ),
              ],
            ),
            
            const SizedBox(height: 24),
            
            // Recommendation
            _buildSectionHeader(
              context: context,
              icon: Icons.track_changes_rounded,
              title: "Recommendation",
            ),
            const SizedBox(height: 12),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: isDark ? const Color(0xFF1E3A8A).withValues(alpha: 0.3) : const Color(0xFFEFF6FF),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: isDark ? const Color(0xFF1E40AF).withValues(alpha: 0.5) : const Color(0xFFBFDBFE)),
              ),
              child: Text(
                recommendation,
                style: GoogleFonts.poppins(
                  color: Theme.of(context).colorScheme.onSurface,
                  fontSize: 13,
                  height: 1.5,
                ),
              ),
            ),
            
            const SizedBox(height: 40),
            
            // Buttons
            Row(
              children: [
                Expanded(
                  child: SizedBox(
                    height: 52,
                    child: OutlinedButton(
                      onPressed: () {
                        // Invalidate first to make sure we fetch fresh questions
                        ref.invalidate(assessmentQuestionsProvider);
                        context.go('/readiness-center/initial-test');
                      },
                      style: OutlinedButton.styleFrom(
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                        side: BorderSide(color: Theme.of(context).dividerColor),
                      ),
                      child: Text(
                        "Retake Test",
                        style: GoogleFonts.poppins(
                          fontWeight: FontWeight.bold,
                          fontSize: 14,
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: SizedBox(
                    height: 52,
                    child: ElevatedButton(
                      onPressed: () {
                        context.go('/readiness-center', extra: {'initialTabIndex': 1});
                      },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF066EFF),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      child: Text(
                        "Close",
                        style: GoogleFonts.poppins(
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                          fontSize: 14,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 120),
          ],
        ),
      ),
    );
  }

  /// Resolve a stored answer id (e.g. "A", "yes") to its readable label.
  String _labelFor(Map<String, dynamic> review, String? value) {
    if (value == null || value.isEmpty) return "—";
    final type = (review['question_type'] ?? '').toString();
    if (type == 'yes_no') {
      if (value.toLowerCase() == 'yes') return 'Yes';
      if (value.toLowerCase() == 'no') return 'No';
    }
    final options = (review['options'] as List?) ?? const [];
    for (final o in options) {
      if (o is Map && (o['id']?.toString() == value)) {
        return (o['text'] ?? value).toString();
      }
    }
    return value;
  }

  Widget _buildAnswerReviewCard(
      BuildContext context, bool isDark, int index, Map<String, dynamic> review) {
    final onSurface = Theme.of(context).colorScheme.onSurface;
    final isCorrect = review['is_correct'] == true;
    final userLabel = _labelFor(review, review['user_answer']?.toString());
    final correctLabel = _labelFor(review, review['correct_answer']?.toString());
    final category = (review['category_name'] ?? '').toString();
    final explanation = (review['explanation'] ?? '').toString();

    final Color accent = isCorrect
        ? (isDark ? const Color(0xFF4ADE80) : const Color(0xFF059669))
        : (isDark ? const Color(0xFFF87171) : const Color(0xFFDC2626));
    final Color bg = isCorrect
        ? (isDark ? const Color(0xFF14532D).withValues(alpha: 0.25) : const Color(0xFFECFDF5))
        : (isDark ? const Color(0xFF7F1D1D).withValues(alpha: 0.2) : const Color(0xFFFEF2F2));
    final Color border = isCorrect
        ? (isDark ? const Color(0xFF065F46).withValues(alpha: 0.5) : const Color(0xFFA7F3D0))
        : (isDark ? const Color(0xFF991B1B).withValues(alpha: 0.5) : const Color(0xFFFCA5A5));

    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(isCorrect ? Icons.check_circle : Icons.cancel,
                  color: accent, size: 18),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (category.isNotEmpty)
                      Text(
                        category.toUpperCase(),
                        style: GoogleFonts.poppins(
                          color: onSurface.withValues(alpha: 0.45),
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 0.6,
                        ),
                      ),
                    Text(
                      "${index + 1}. ${review['question_text'] ?? ''}",
                      style: GoogleFonts.poppins(
                        color: onSurface,
                        fontWeight: FontWeight.w600,
                        fontSize: 13,
                        height: 1.4,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          RichText(
            text: TextSpan(
              style: GoogleFonts.poppins(fontSize: 12, color: onSurface.withValues(alpha: 0.6)),
              children: [
                const TextSpan(text: "Your answer: "),
                TextSpan(
                  text: userLabel,
                  style: GoogleFonts.poppins(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: accent,
                  ),
                ),
              ],
            ),
          ),
          if (!isCorrect) ...[
            const SizedBox(height: 2),
            RichText(
              text: TextSpan(
                style: GoogleFonts.poppins(fontSize: 12, color: onSurface.withValues(alpha: 0.6)),
                children: [
                  const TextSpan(text: "Correct answer: "),
                  TextSpan(
                    text: correctLabel,
                    style: GoogleFonts.poppins(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: isDark ? const Color(0xFF4ADE80) : const Color(0xFF059669),
                    ),
                  ),
                ],
              ),
            ),
          ],
          if (explanation.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              explanation,
              style: GoogleFonts.poppins(
                color: onSurface.withValues(alpha: 0.6),
                fontSize: 11,
                height: 1.5,
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildSectionHeader({required BuildContext context, required IconData icon, required String title}) {
    return Row(
      children: [
        Container(
          padding: const EdgeInsets.all(6),
          decoration: BoxDecoration(
            color: const Color(0xFF0844C5),
            borderRadius: BorderRadius.circular(6),
          ),
          child: Icon(icon, color: Colors.white, size: 20),
        ),
        const SizedBox(width: 12),
        Text(
          title,
          style: GoogleFonts.poppins(
            color: Theme.of(context).colorScheme.onSurface,
            fontWeight: FontWeight.bold,
            fontSize: 16,
          ),
        ),
      ],
    );
  }
}
