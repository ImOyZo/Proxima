import 'package:flutter_test/flutter_test.dart';
import 'package:proxima/core/readiness/question_bank.dart';
import 'package:proxima/core/readiness/readiness_engine.dart';

/// Answers every question of [slugs], getting [wrong] of them (by id) wrong.
List<Map<String, String>> answersFor(Iterable<String> slugs, {Set<String> wrong = const {}}) => [
      for (final slug in slugs)
        for (final q in categoryBySlug(slug)!.questions)
          {
            'question_id': q.id,
            'user_answer': wrong.contains(q.id)
                ? AssessmentQuestion.optionId((q.correctIndex + 1) % q.options.length)
                : q.correctOptionId,
          },
    ];

AssessmentRecord record(String id, DateTime at, List<Map<String, String>> answers,
        {String role = 'Backend Developer'}) =>
    ReadinessEngine.grade(answers, role: role, id: id, completedAt: at);

void main() {
  test('every question bank entry is well-formed and ids are unique', () {
    final ids = <String>{};
    for (final c in questionBank) {
      expect(c.questions, isNotEmpty, reason: c.slug);
      for (final q in c.questions) {
        expect(ids.add(q.id), isTrue, reason: 'duplicate id ${q.id}');
        expect(q.correctIndex, inInclusiveRange(0, q.options.length - 1), reason: q.id);
        expect(q.explanation, isNotEmpty, reason: q.id);
      }
    }
    for (final entry in roleRequirements.entries) {
      for (final slug in entry.value.keys) {
        expect(categoryBySlug(slug), isNotNull, reason: '${entry.key} -> $slug');
      }
    }
  });

  test('questions for a role contain its categories and no answer key', () {
    final cats = ReadinessEngine.questionsFor('Data Scientist');
    expect(cats.map((c) => c['slug']).toSet(), roleRequirements['Data Scientist']!.keys.toSet());
    for (final c in cats) {
      for (final q in c['questions'] as List) {
        expect((q as Map).keys.toSet(), {'id', 'question_type', 'question_text', 'options'});
      }
    }
    // Unknown or exploring roles get every category.
    expect(ReadinessEngine.questionsFor('Other / Exploring').length, questionBank.length);
    expect(ReadinessEngine.questionsFor(null).length, questionBank.length);
  });

  test('grading scores per category and overall', () {
    final r = record('a', DateTime(2026, 12, 1), answersFor(['backend', 'databases'], wrong: {'be-1', 'db-2', 'db-3'}));
    expect(r.totalQuestions, 10);
    expect(r.correctAnswers, 7);
    expect(r.scorePercentage, 70.0);
    final byslug = {for (final c in r.categories) c.slug: c};
    expect(byslug['backend']!.score, 80);
    expect(byslug['databases']!.score, 60);
  });

  test('grading ignores unknown questions and treats invalid answers as wrong', () {
    final r = ReadinessEngine.grade([
      {'question_id': 'not-a-question', 'user_answer': 'a'},
      {'question_id': 'sec-1', 'user_answer': 'a'}, // correct
      {'question_id': 'sec-2', 'user_answer': '<script>'}, // invalid option
    ], role: null);
    expect(r.totalQuestions, 2);
    expect(r.correctAnswers, 1);
    expect(r.answers.firstWhere((a) => a.questionId == 'sec-2').userAnswer, '');
    expect(() => ReadinessEngine.grade([{'question_id': 'nope', 'user_answer': 'a'}], role: null),
        throwsArgumentError);
  });

  test('the result reviews every answer with the correct option', () {
    final r = record('a', DateTime(2026, 12, 1), answersFor(['security'], wrong: {'sec-3'}));
    final result = ReadinessEngine.result(r);
    final review = result['results'] as List;
    expect(review.length, 5);
    final wrong = review.firstWhere((x) => x['question_id'] == 'sec-3') as Map;
    expect(wrong['is_correct'], isFalse);
    expect(wrong['correct_answer'], 'a');
    expect(wrong['category_name'], 'Security Fundamentals');
  });

  test('analytics use the newest score of each category against the role', () {
    final older = record('old', DateTime(2026, 11, 1), answersFor(['programming', 'backend'], wrong: {'prog-1', 'prog-2', 'prog-3', 'prog-4', 'prog-5'}));
    final newer = record('new', DateTime(2026, 12, 1), answersFor(['programming']));
    final a = ReadinessEngine.analytics([newer, older], 'Backend Developer');

    expect(a['has_assessment'], isTrue);
    expect(a['assessment_id'], 'new');
    final cats = {for (final c in a['categories'] as List) c['slug']: c};
    expect(cats['programming']['score'], 100.0); // newer result wins
    expect(cats['backend']['score'], 100.0); // only in the older one
    expect(cats['programming']['status'], 'strong');
    expect(a['overall_score'], 100.0);
    expect(a['skills_mapped'], 2);
    expect(ReadinessEngine.analytics([], 'Backend Developer'), {'has_assessment': false});
  });

  test('skill gap lists the biggest gap first with Home\'s keys', () {
    final r = record('a', DateTime(2026, 12, 1),
        answersFor(['programming', 'security'], wrong: {'sec-1', 'sec-2', 'sec-3', 'sec-4', 'prog-1'}));
    final gaps = ReadinessEngine.skillGap([r], 'Backend Developer');
    expect(gaps.first['skill'], 'Security Fundamentals');
    expect(gaps.first['current'], 20.0);
    expect(gaps.first['gap'], 45.0); // required 65
    expect(gaps.first['status'], 'critical');
    expect(gaps.last['skill'], 'Programming Fundamentals');
    expect(gaps.last['gap'], 0.0); // 80 >= 75
  });

  test('dashboard reports score, trend, streak and role', () {
    final now = DateTime(2026, 12, 7, 10);
    final first = record('1', DateTime(2026, 12, 6, 9), answersFor(['programming'], wrong: {'prog-1', 'prog-2'}));
    final second = record('2', DateTime(2026, 12, 7, 9), answersFor(['programming']));
    final d = ReadinessEngine.dashboard([second, first], 'Backend Developer', now: now);
    expect(d['readinessScore'], 100);
    expect(d['readinessTrend'], '+40%');
    expect(d['streak'], 2);
    expect(d['role'], 'Backend Developer');
    expect((d['growthProgress'] as Map)['skillsMapped'], 1);
    expect((d['growthProgress'] as Map)['totalSkills'], 5);
    expect(ReadinessEngine.dashboard([], 'user', now: now)['role'], isNull);
  });

  test('streak counts consecutive days ending today or yesterday', () {
    final now = DateTime(2026, 12, 7, 20);
    expect(ReadinessEngine.streak([], now), 0);
    expect(ReadinessEngine.streak([DateTime(2026, 12, 7, 8)], now), 1);
    expect(ReadinessEngine.streak([DateTime(2026, 12, 6), DateTime(2026, 12, 5)], now), 2);
    expect(ReadinessEngine.streak([DateTime(2026, 12, 7), DateTime(2026, 12, 5)], now), 1);
    expect(ReadinessEngine.streak([DateTime(2026, 12, 4)], now), 0);
  });
}
