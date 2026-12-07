import 'dart:math' as math;

import 'question_bank.dart';

/// Score of one category in one assessment.
class CategoryScore {
  const CategoryScore({required this.slug, required this.correct, required this.total});

  final String slug;
  final int correct;
  final int total;

  String get name => categoryBySlug(slug)?.name ?? slug;

  /// 0-100.
  double get score => total == 0 ? 0 : correct * 100 / total;

  Map<String, dynamic> toMap() => {'slug': slug, 'correct': correct, 'total': total};

  static CategoryScore fromMap(Map map) => CategoryScore(
        slug: map['slug'] as String,
        correct: (map['correct'] as num).toInt(),
        total: (map['total'] as num).toInt(),
      );
}

/// One graded answer.
class AnswerRecord {
  const AnswerRecord({required this.questionId, required this.userAnswer, required this.isCorrect});

  final String questionId;
  final String userAnswer;
  final bool isCorrect;

  Map<String, dynamic> toMap() =>
      {'question_id': questionId, 'user_answer': userAnswer, 'is_correct': isCorrect};

  static AnswerRecord fromMap(Map map) => AnswerRecord(
        questionId: map['question_id'] as String,
        userAnswer: (map['user_answer'] as String?) ?? '',
        isCorrect: map['is_correct'] == true,
      );
}

/// A submitted assessment, as stored in `users/{uid}/assessments/{id}`.
class AssessmentRecord {
  const AssessmentRecord({
    required this.id,
    required this.completedAt,
    required this.role,
    required this.timeTakenSeconds,
    required this.categories,
    required this.answers,
  });

  final String id;
  final DateTime completedAt;
  final String role;
  final int timeTakenSeconds;
  final List<CategoryScore> categories;
  final List<AnswerRecord> answers;

  int get correctAnswers => answers.where((a) => a.isCorrect).length;
  int get totalQuestions => answers.length;

  /// 0-100, one decimal.
  double get scorePercentage =>
      totalQuestions == 0 ? 0 : _round1(correctAnswers * 100 / totalQuestions);

  /// Fields to store. `completed_at` is added by the caller as a server
  /// timestamp, so the date can't be faked from the device.
  Map<String, dynamic> toFirestore() => {
        'role': role,
        'time_taken_seconds': timeTakenSeconds,
        'score_percentage': scorePercentage,
        'correct_answers': correctAnswers,
        'total_questions': totalQuestions,
        'categories': [for (final c in categories) c.toMap()],
        'answers': [for (final a in answers) a.toMap()],
      };

  static AssessmentRecord fromFirestore(String id, DateTime completedAt, Map<String, dynamic> map) =>
      AssessmentRecord(
        id: id,
        completedAt: completedAt,
        role: (map['role'] as String?) ?? '',
        timeTakenSeconds: (map['time_taken_seconds'] as num?)?.toInt() ?? 0,
        categories: [for (final c in (map['categories'] as List? ?? const [])) CategoryScore.fromMap(c as Map)],
        answers: [for (final a in (map['answers'] as List? ?? const [])) AnswerRecord.fromMap(a as Map)],
      );
}

/// Readiness calculations over a user's assessments. Everything here is pure
/// (no Firebase), so it is unit-tested directly.
class ReadinessEngine {
  ReadinessEngine._();

  /// The questions for [role], without the answer key, in the shape the
  /// initial-test page expects:
  /// `[{id, slug, name, questions: [{id, question_type, question_text, options: [{id, text}]}]}]`.
  static List<Map<String, dynamic>> questionsFor(String? role) {
    final slugs = requirementsFor(role).keys.toSet();
    return [
      for (final category in questionBank)
        if (slugs.contains(category.slug))
          {
            'id': category.slug,
            'slug': category.slug,
            'name': category.name,
            'questions': [
              for (final q in category.questions)
                {
                  'id': q.id,
                  'question_type': 'multiple_choice',
                  'question_text': q.text,
                  'options': [
                    for (var i = 0; i < q.options.length; i++)
                      {'id': AssessmentQuestion.optionId(i), 'text': q.options[i]},
                  ],
                },
            ],
          },
    ];
  }

  /// Grades [answers] (`[{question_id, user_answer}]`). Unknown question ids
  /// are ignored; an answer that isn't one of the question's options counts
  /// as wrong. Throws [ArgumentError] if nothing gradable remains.
  static AssessmentRecord grade(
    List<Map<String, String>> answers, {
    required String? role,
    int timeTakenSeconds = 0,
    String id = '',
    DateTime? completedAt,
  }) {
    final byId = <String, (AssessmentCategory, AssessmentQuestion)>{
      for (final c in questionBank)
        for (final q in c.questions) q.id: (c, q),
    };
    final given = <String, String>{};
    for (final a in answers) {
      final questionId = a['question_id'];
      if (questionId != null && byId.containsKey(questionId)) {
        given[questionId] = a['user_answer'] ?? '';
      }
    }
    if (given.isEmpty) {
      throw ArgumentError('There are no answers to grade.');
    }

    final records = <AnswerRecord>[];
    final perCategory = <String, ({int correct, int total})>{};
    // Bank order, so results are stable regardless of answer order.
    for (final c in questionBank) {
      for (final q in c.questions) {
        final answer = given[q.id];
        if (answer == null) continue;
        final validOption = List.generate(q.options.length, AssessmentQuestion.optionId).contains(answer);
        final isCorrect = answer == q.correctOptionId;
        records.add(AnswerRecord(questionId: q.id, userAnswer: validOption ? answer : '', isCorrect: isCorrect));
        final s = perCategory[c.slug] ?? (correct: 0, total: 0);
        perCategory[c.slug] = (correct: s.correct + (isCorrect ? 1 : 0), total: s.total + 1);
      }
    }

    return AssessmentRecord(
      id: id,
      completedAt: completedAt ?? DateTime.now(),
      role: (role ?? '').trim(),
      timeTakenSeconds: math.max(0, timeTakenSeconds),
      categories: [
        for (final e in perCategory.entries)
          CategoryScore(slug: e.key, correct: e.value.correct, total: e.value.total),
      ],
      answers: records,
    );
  }

  /// The result shown right after submitting (and on the review page).
  static Map<String, dynamic> result(AssessmentRecord record) => {
        'has_assessment': true,
        'assessment_id': record.id,
        'score_percentage': record.scorePercentage,
        'overall_score': record.scorePercentage,
        'correct_answers': record.correctAnswers,
        'total_questions': record.totalQuestions,
        'time_taken_seconds': record.timeTakenSeconds,
        'completed_at': record.completedAt.toUtc().toIso8601String(),
        'results': review(record),
      };

  /// Per-question review: question, options, the user's and correct answer.
  static List<Map<String, dynamic>> review(AssessmentRecord record) {
    final out = <Map<String, dynamic>>[];
    for (final answer in record.answers) {
      for (final c in questionBank) {
        for (final q in c.questions) {
          if (q.id != answer.questionId) continue;
          out.add({
            'question_id': q.id,
            'question_text': q.text,
            'question_type': 'multiple_choice',
            'options': [
              for (var i = 0; i < q.options.length; i++)
                {'id': AssessmentQuestion.optionId(i), 'text': q.options[i]},
            ],
            'user_answer': answer.userAnswer,
            'correct_answer': q.correctOptionId,
            'is_correct': answer.isCorrect,
            'category_name': c.name,
            'explanation': q.explanation,
          });
        }
      }
    }
    return out;
  }

  /// The newest score of every category the user has been assessed on.
  /// [newestFirst] must be sorted by completion date, newest first.
  static Map<String, CategoryScore> currentScores(List<AssessmentRecord> newestFirst) {
    final current = <String, CategoryScore>{};
    for (final record in newestFirst) {
      for (final c in record.categories) {
        current.putIfAbsent(c.slug, () => c);
      }
    }
    return current;
  }

  /// Per-category scores against the role's required levels, in question-bank order.
  static List<Map<String, dynamic>> categoryMap(List<AssessmentRecord> newestFirst, String? role) {
    final current = currentScores(newestFirst);
    final assessedAt = <String, DateTime>{};
    for (final record in newestFirst) {
      for (final c in record.categories) {
        assessedAt.putIfAbsent(c.slug, () => record.completedAt);
      }
    }
    final requirements = requirementsFor(role);
    return [
      for (final category in questionBank)
        if (current[category.slug] case final score?)
          _categoryEntry(
            score,
            requirements[category.slug] ?? defaultRequiredLevel,
            assessedAt[category.slug]!,
          ),
    ];
  }

  static Map<String, dynamic> _categoryEntry(CategoryScore score, int required, DateTime assessedAt) {
    final value = _round1(score.score);
    final gap = math.max(0.0, required - value);
    // Level shown on the profile: L1 below 40, L2 below 70, L3 from 70.
    final level = value >= 70 ? 3 : (value >= 40 ? 2 : 1);
    return {
      'slug': score.slug,
      'name': score.name,
      'code': '${categoryCodes[score.slug] ?? score.slug.toUpperCase()} L$level',
      'score': value,
      'required': required,
      'gap': _round1(gap),
      'status': gap == 0 ? 'strong' : (gap <= 20 ? 'developing' : 'critical'),
      'assessed_at': assessedAt.toUtc().toIso8601String(),
    };
  }

  /// Overall readiness (0-100): the average of the current category scores.
  static double overallScore(List<AssessmentRecord> newestFirst) {
    final scores = currentScores(newestFirst).values.map((c) => c.score).toList();
    if (scores.isEmpty) return 0;
    return _round1(scores.reduce((a, b) => a + b) / scores.length);
  }

  /// `getAssessmentAnalytics` shape used by Readiness, Profile and Review.
  static Map<String, dynamic> analytics(List<AssessmentRecord> newestFirst, String? role) {
    if (newestFirst.isEmpty) return {'has_assessment': false};
    final categories = categoryMap(newestFirst, role);
    return {
      ...result(newestFirst.first),
      'overall_score': overallScore(newestFirst),
      'assessment_count': newestFirst.length,
      'skills_mapped': categories.length,
      'critical_gaps_count': categories.where((c) => c['status'] == 'critical').length,
      'strengths_count': categories.where((c) => c['status'] == 'strong').length,
      'categories': categories,
    };
  }

  /// `getSkillGap` shape used by Home: assessed categories, biggest gap first.
  static List<Map<String, dynamic>> skillGap(List<AssessmentRecord> newestFirst, String? role) {
    final rows = [
      for (final c in categoryMap(newestFirst, role))
        {
          'skill': c['name'],
          'slug': c['slug'],
          'current': c['score'],
          'required': c['required'],
          'gap': c['gap'],
          'status': c['status'],
        },
    ];
    rows.sort((a, b) => (b['gap'] as double).compareTo(a['gap'] as double));
    return rows;
  }

  /// `getDashboardSummary` shape used by Home.
  static Map<String, dynamic> dashboard(
    List<AssessmentRecord> newestFirst,
    String? role, {
    DateTime? now,
    int projectsDone = 0,
    int totalProjects = 0,
  }) {
    final requirements = requirementsFor(role);
    final assessedForRole =
        currentScores(newestFirst).keys.where(requirements.containsKey).length;
    final trimmedRole = role?.trim() ?? '';

    var trend = '0%';
    if (newestFirst.length >= 2) {
      final delta = (newestFirst[0].scorePercentage - newestFirst[1].scorePercentage).round();
      trend = '${delta > 0 ? '+' : ''}$delta%';
    }

    return {
      'readinessScore': overallScore(newestFirst).round(),
      'role': trimmedRole.isEmpty || trimmedRole == 'user' ? null : trimmedRole,
      'readinessTrend': trend,
      'streak': streak([for (final r in newestFirst) r.completedAt], now ?? DateTime.now()),
      'growthProgress': {
        'skillsMapped': assessedForRole,
        'totalSkills': requirements.length,
        'projectsDone': projectsDone,
        'totalProjects': totalProjects,
        // Simulations aren't tracked in Firebase yet.
        'simulationsDone': 0,
        'totalSimulations': 5,
      },
      'activities': const <Map<String, dynamic>>[],
    };
  }

  /// Consecutive days with activity, ending today (or yesterday, so a streak
  /// isn't lost before the user has had a chance to practise today).
  static int streak(Iterable<DateTime> activity, DateTime now) {
    DateTime day(DateTime t) {
      final local = t.toLocal();
      return DateTime(local.year, local.month, local.day);
    }

    final days = activity.map(day).toSet();
    var cursor = day(now);
    if (!days.contains(cursor)) {
      cursor = DateTime(cursor.year, cursor.month, cursor.day - 1);
    }
    var count = 0;
    while (days.contains(cursor)) {
      count++;
      cursor = DateTime(cursor.year, cursor.month, cursor.day - 1);
    }
    return count;
  }


}

double _round1(double value) => (value * 10).round() / 10;
