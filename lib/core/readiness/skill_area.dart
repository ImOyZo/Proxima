/// Maps a specific skill name (as the job-skill model predicts it, e.g.
/// "ReactJS", "PostgreSQL", "Jest") to the assessment area that covers it
/// (question_bank.dart slugs), so a job's required skills can be compared
/// with the user's measured scores.
///
/// The first area with a matching keyword wins, so the more specific areas
/// (testing, security) are checked before the broad ones. Returns null for a
/// skill no area covers; callers treat it as not measured.
class SkillArea {
  SkillArea._();

  static const List<(String, List<String>)> _keywords = [
    ('testing', [
      'test', 'jest', 'cypress', 'selenium', 'playwright', 'junit', 'pytest',
      'mocha', 'tdd', 'qa', 'quality assurance',
    ]),
    ('security', [
      'security', 'owasp', 'oauth', 'auth', 'encryption', 'penetration',
      'vulnerab', 'cyber', 'jwt', 'ssl', 'tls',
    ]),
    ('ui_ux', [
      'figma', 'ux', 'ui', 'user research', 'usability', 'wireframe',
      'prototyp', 'adobe xd', 'sketch', 'interaction design', 'design system',
    ]),
    ('data_science', [
      'pandas', 'numpy', 'machine learning', 'ml', 'deep learning',
      'tensorflow', 'pytorch', 'scikit', 'statistic', 'data analy',
      'data science', 'tableau', 'power bi', 'excel', 'analytics', 'nlp',
      'computer vision', 'python',
    ]),
    ('databases', [
      'sql', 'mysql', 'postgres', 'mongodb', 'database', 'nosql', 'oracle',
      'sqlite', 'firestore', 'firebase', 'data model', 'redis',
    ]),
    ('frontend', [
      'react', 'vue', 'angular', 'svelte', 'next.js', 'nextjs', 'html', 'css',
      'tailwind', 'sass', 'scss', 'javascript', 'typescript', 'frontend',
      'front-end', 'front end', 'redux', 'web performance', 'accessibility',
      'responsive', 'webpack', 'vite', 'jquery', 'bootstrap',
    ]),
    ('backend', [
      'node', 'express', 'nestjs', 'django', 'flask', 'fastapi', 'laravel',
      'spring', 'rails', 'api', 'rest', 'graphql', 'backend', 'back-end',
      'back end', 'microservice', 'docker', 'kubernetes', 'golang', 'go',
      'php', 'ruby', '.net', 'c#', 'kafka', 'rabbitmq', 'server', 'aws',
      'gcp', 'azure', 'cloud', 'linux', 'ci/cd', 'devops',
    ]),
    ('programming', [
      'java', 'kotlin', 'swift', 'dart', 'flutter', 'c++', 'algorithm',
      'data structure', 'oop', 'git', 'github', 'programming',
      'problem solving', 'android', 'ios', 'mobile', 'clean code',
    ]),
  ];

  // Short keywords ("ui", "go", "api", "ml") only count as whole words, so
  // "build" isn't UI/UX and "mongodb" isn't Go.
  static final Map<String, RegExp> _wordPatterns = {
    for (final (_, words) in _keywords)
      for (final w in words)
        if (w.length <= 3)
          w: RegExp('(^|[^a-z0-9])${RegExp.escape(w)}(\$|[^a-z0-9])'),
  };

  /// The assessment area slug for [skill], or null.
  static String? areaFor(String skill) {
    final s = skill.toLowerCase().trim();
    if (s.isEmpty) return null;
    for (final (slug, words) in _keywords) {
      for (final w in words) {
        final pattern = _wordPatterns[w];
        if (pattern != null ? pattern.hasMatch(s) : s.contains(w)) return slug;
      }
    }
    return null;
  }
}
