import '../../../../core/ml/skill_recommender.dart';
import '../models/job_analysis_response.dart';

/// Predicts the skills a job title requires with the on-device
/// [SkillRecommender] (previously a Hugging Face Space API).
class JobAnalysisService {
  /// Predicts the required skills for [jobTitle]; returns at most [topK].
  Future<JobAnalysisResponse> predictRequiredSkills(String jobTitle, {int topK = 10}) async {
    final recommender = await SkillRecommender.load();
    return JobAnalysisResponse.fromJson(recommender.recommend(jobTitle, topK: topK));
  }
}
