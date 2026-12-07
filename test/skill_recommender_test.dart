import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:proxima/core/ml/skill_recommender.dart';
import 'package:proxima/features/simulation/data/services/job_analysis_service.dart';

/// Checks the on-device recommender against answers recorded from the
/// original TensorFlow / scikit-learn model by ml/export_model.py.
void main() {
  late SkillRecommender recommender;
  late List<Map<String, dynamic>> golden;

  setUpAll(() {
    final data = jsonDecode(File(SkillRecommender.assetPath).readAsStringSync());
    recommender = SkillRecommender.fromJson(data as Map<String, dynamic>);
    golden = (jsonDecode(
      File('test/fixtures/skill_recommender_golden.json').readAsStringSync(),
    ) as List)
        .cast<Map<String, dynamic>>();
  });

  test('matches the original model on every recorded query', () {
    expect(golden, isNotEmpty);
    for (final expected in golden) {
      final query = expected['job_title'] as String;
      final actual = recommender.recommend(query);
      final expectedSkills = (expected['skills'] as List).cast<Map<String, dynamic>>();
      final actualSkills = (actual['skills'] as List).cast<Map<String, dynamic>>();

      expect(
        actualSkills.map((s) => s['skill']).toList(),
        expectedSkills.map((s) => s['skill']).toList(),
        reason: 'skills for "$query"',
      );
      for (var i = 0; i < expectedSkills.length; i++) {
        expect(
          actualSkills[i]['confidence'] as double,
          closeTo(expectedSkills[i]['confidence'] as num, 1e-4),
          reason: 'confidence of ${expectedSkills[i]['skill']} for "$query"',
        );
      }
      expect(
        actual['matched_job_similarity'] as double,
        closeTo(expected['matched_job_similarity'] as num, 1e-4),
        reason: 'similarity for "$query"',
      );
    }
  });

  test('rejects an empty job title', () {
    expect(() => recommender.recommend('   '), throwsArgumentError);
  });

  test('caps very long input instead of failing', () {
    final result = recommender.recommend('developer ' * 1000);
    expect((result['job_title'] as String).length, SkillRecommender.maxQueryLength);
    expect(result['skills'], isNotEmpty);
  });

  test('the page service loads the bundled asset and predicts', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    final response = await JobAnalysisService().predictRequiredSkills('Flutter developer');
    expect(response.status, 'success');
    expect(response.skills, isNotEmpty);
    expect(response.skills.length, lessThanOrEqualTo(10));
    expect(response.matchedJobSimilarityPct, greaterThan(0));
  });
}
