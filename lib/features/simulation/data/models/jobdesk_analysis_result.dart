/// Result of the Jobdesk Analyzer (core/career/jobdesk_analyzer.dart): a
/// pasted job description matched against the user's measured skills by the
/// LLM. Separate from the on-device skill predictor ([JobAnalysisResponse]).
class JobdeskAnalysisResult {
  final double matchScore;
  final List<String> matchingSkills;
  final List<String> missingSkills;
  final List<String> recommendations;
  final String summary;

  JobdeskAnalysisResult({
    required this.matchScore,
    required this.matchingSkills,
    required this.missingSkills,
    required this.recommendations,
    required this.summary,
  });

  factory JobdeskAnalysisResult.fromJson(Map<String, dynamic> json) {
    List<String> toStringList(dynamic v) =>
        (v as List?)?.map((e) => e.toString()).toList() ?? <String>[];

    return JobdeskAnalysisResult(
      matchScore: (json['match_score'] as num?)?.toDouble() ?? 0.0,
      matchingSkills: toStringList(json['matching_skills']),
      missingSkills: toStringList(json['missing_skills']),
      recommendations: toStringList(json['recommendations']),
      summary: json['summary'] as String? ?? '',
    );
  }
}
