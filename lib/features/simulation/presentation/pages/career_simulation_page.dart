import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/providers/user_provider.dart';
import '../../../../core/providers/language_provider.dart';
import '../../../../core/models/chat_message_model.dart';
import '../../../../core/services/llm_service.dart';
import '../../../../core/readiness/question_bank.dart';
import '../../../../core/readiness/skill_area.dart';
import '../../../../core/simulation/simulation_coach.dart';
import '../../../../core/simulation/workplace_scenarios.dart';
import '../widgets/chat_bubble.dart';
import '../widgets/simulation_option_card.dart';
import '../widgets/company_scenario_card.dart';
import '../widgets/quick_reply_chips.dart';
import '../widgets/chat_input_field.dart';
import '../widgets/skill_breakdown_bar.dart';
import '../widgets/recommendation_card.dart';
import 'job_analysis_page.dart';
import '../../data/models/job_analysis_response.dart';
import '../../data/services/job_analysis_service.dart';

enum SimulationState {
  initial, // option cards
  careerScenarios, // workplace tasks for the user's weakest areas
  careerChat, // workplace task chat with the team lead
  salaryScenarios, // offer setup form
  salaryChat, // salary negotiation chat
  jobdeskAnalyzer, // role search
  jobdeskAnalyzerChat, // role analysis and coaching chat
  englishInterviewChat, // English-only interview chat
}

class CareerSimulationPage extends ConsumerStatefulWidget {
  const CareerSimulationPage({super.key});

  @override
  ConsumerState<CareerSimulationPage> createState() => _CareerSimulationPageState();
}

class _CareerSimulationPageState extends ConsumerState<CareerSimulationPage> {
  final _chatController = TextEditingController();
  final _searchController = TextEditingController();
  final _salaryRoleController = TextEditingController();
  final _salaryCompanyController = TextEditingController();
  final _salaryOfferController = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  SimulationState _currentState = SimulationState.initial;
  String _currentSessionId = "";
  bool _warnedAiUnavailable = false;
  bool _isResponding = false;

  // Open-ended interview/negotiation: a 30-minute countdown starts on the
  // candidate's first message; at zero the session auto-ends and is evaluated.
  // The user can also end early via the End button. Mirrors the web flow.
  static const int _interviewDurationSeconds = 30 * 60;
  Timer? _countdownTimer;
  int? _secondsLeft;
  bool _isEnding = false;

  bool get _isSimulationChat =>
      _currentState == SimulationState.careerChat ||
      _currentState == SimulationState.salaryChat ||
      _currentState == SimulationState.englishInterviewChat;

  String _formatTime(int s) {
    final m = (s ~/ 60).toString().padLeft(2, '0');
    final sec = (s % 60).toString().padLeft(2, '0');
    return '$m:$sec';
  }

  static String _clock(DateTime t) =>
      '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

  /// "Rp 8.000.000"
  static String _rupiah(int value) {
    final digits = value.toString();
    final out = StringBuffer();
    for (var i = 0; i < digits.length; i++) {
      if (i > 0 && (digits.length - i) % 3 == 0) out.write('.');
      out.write(digits[i]);
    }
    return 'Rp $out';
  }

  /// The user's target role from onboarding, or a general default.
  String get _targetRole {
    final role = ref.read(userProfileProvider).value?.role.trim() ?? '';
    if (role.isEmpty || role == 'user' || role == 'Other / Exploring') return 'Software Engineer';
    if (role == 'Freelance') return 'Freelance Developer';
    return role;
  }

  String? get _firstName {
    final name = ref.read(userProfileProvider).value?.displayName.trim() ?? '';
    return name.isEmpty ? null : name.split(RegExp(r'\s+')).first;
  }

  final _skillService = JobAnalysisService();
  bool _isAnalyzing = false;
  String? _errorMessage;
  JobAnalysisResponse? _analysisResult;

  /// The user's measured score (0-100) and the level their target role
  /// requires, per assessment area. Loaded before each analysis; empty
  /// before the first assessment.
  Map<String, ({double score, int required})> _areaScores = const {};

  Future<void> _loadAreaScores() async {
    try {
      final rows = await ref.read(skillGapProvider.future);
      _areaScores = {
        for (final raw in rows)
          if (raw is Map && raw['slug'] is String)
            raw['slug'] as String: (
              score: ((raw['current'] as num?) ?? 0).toDouble(),
              required: ((raw['required'] as num?) ?? defaultRequiredLevel).toInt(),
            ),
      };
    } catch (_) {
      _areaScores = const {};
    }
  }

  /// A job skill counts as met when the user's measured score in the
  /// assessment area that covers it reaches the level their role requires.
  bool _doesUserMeetSkill(String skillName) {
    final area = _areaScores[SkillArea.areaFor(skillName)];
    return area != null && area.score >= area.required;
  }

  Future<void> _analyzeJob(String jobTitle, {String? level}) async {
    setState(() {
      _isAnalyzing = true;
      _errorMessage = null;
      _analysisResult = null;
    });

    try {
      await _loadAreaScores();
      final result = await _skillService.predictRequiredSkills(jobTitle);
      setState(() {
        _analysisResult = result;
      });

      final gaps = result.skills.where((s) => !_doesUserMeetSkill(s.skill)).map((s) => s.skill).toList();
      final total = result.skills.length;
      var botMsg = 'I analyzed the $jobTitle role. ';
      if (_areaScores.isEmpty) {
        botMsg += 'Take the initial assessment so I can compare its $total key skills with yours. ';
      } else {
        botMsg += 'Based on your assessment results, you meet **${total - gaps.length} of $total** key skills. ';
      }
      if (gaps.isNotEmpty) {
        botMsg += 'Let\'s focus on ${gaps.take(2).join(" and ")}. Are you ready for a mock technical interview?';
      } else {
        botMsg += 'You meet all the key skills! Are you ready for a mock technical interview?';
      }

      await _startNewSession(
        type: 'jobdesk',
        companyName: 'Role analysis',
        role: jobTitle,
        level: level ?? 'General',
        initialBotMessage: botMsg,
        targetState: SimulationState.jobdeskAnalyzerChat,
      );

      setState(() {
        _isAnalyzing = false;
      });
    } catch (e) {
      setState(() {
        _errorMessage = appTranslate(ref.read(languageProvider), 'jobdesk.error_invalid');
        _isAnalyzing = false;
      });
    }
  }

  /// The user's measured score (0-100) in the area that covers [skillName],
  /// or null when that area hasn't been assessed.
  int? _userProficiencyPct(String skillName) =>
      _areaScores[SkillArea.areaFor(skillName)]?.score.round();

  /// Builds a role analysis and opens the analysis page:
  ///   1. the on-device skill model (`predictRequiredSkills`) gives the
  ///      role's key skills, compared with the user's assessment results;
  ///   2. the LLM (`analyzeJobMeta`) adds a short description, an estimated
  ///      salary range and learning recommendations for the missing skills.
  Future<void> _buildAndOpenJobAnalysis({required String jobTitle}) async {
    setState(() {
      _isAnalyzing = true;
      _errorMessage = null;
    });

    try {
      await _loadAreaScores();
      // 1. Required skills from the on-device model.
      final prediction = await _skillService.predictRequiredSkills(jobTitle);
      final predicted = prediction.skills;

      final requiredSkills = <SkillTag>[];
      final breakdown = <SkillProficiency>[];
      final missingNames = <String>[];
      var matchedCount = 0;

      for (final s in predicted) {
        final matched = _doesUserMeetSkill(s.skill);
        requiredSkills.add(SkillTag(name: s.skill, isMatched: matched));

        breakdown.add(SkillProficiency(
          name: s.skill,
          percentage: (_userProficiencyPct(s.skill) ?? 0).clamp(0, 100).toInt(),
          isMatched: matched,
        ));

        if (matched) {
          matchedCount++;
        } else {
          missingNames.add(s.skill);
        }
      }

      final total = predicted.length;
      final matchPercent = total > 0
          ? ((matchedCount / total) * 100).round()
          : prediction.matchedJobSimilarityPct.round();

      // 2. LLM enrichment (provider set in env.json).
      final meta = await LlmService.instance.analyzeJobMeta(
        jobTitle: jobTitle,
        requiredSkills: predicted.map((e) => e.skill).toList(),
        missingSkills: missingNames,
      );

      var jobDescription = meta?['description']?.toString().trim() ?? '';
      if (jobDescription.isEmpty) {
        final top = requiredSkills.take(3).map((e) => e.name).join(', ');
        jobDescription =
            'A $jobTitle role${top.isNotEmpty ? ' focused on $top.' : '.'}';
      }
      final salary = meta?['salary']?.toString().trim();
      final experienceLevel = meta?['experienceLevel']?.toString().trim();

      final recommendations = <LearningRecommendation>[];
      final recsRaw = meta?['recommendations'];
      if (recsRaw is List) {
        for (final r in recsRaw) {
          if (r is Map) {
            final name = r['skillName']?.toString().trim() ?? '';
            if (name.isEmpty) continue;
            recommendations.add(LearningRecommendation(
              skillName: name,
              description: r['description']?.toString().trim() ?? '',
              estimatedTime: r['estimatedTime']?.toString().trim() ?? '',
              difficulty: r['difficulty']?.toString().trim() ?? '',
            ));
          }
        }
      }
      if (recommendations.isEmpty) {
        for (final name in missingNames.take(3)) {
          recommendations.add(LearningRecommendation(
            skillName: name,
            description:
                'Not met yet by your assessment results. Practise it with a mini project in Development Hub.',
            estimatedTime: '',
            difficulty: '',
          ));
        }
      }

      if (!mounted) return;
      setState(() => _isAnalyzing = false);

      final data = JobAnalysisData(
        jobTitle: jobTitle,
        matchPercent: matchPercent,
        assessed: _areaScores.isNotEmpty,
        salary: (salary == null || salary.isEmpty) ? null : salary,
        experienceLevel: (experienceLevel == null || experienceLevel.isEmpty)
            ? null
            : experienceLevel,
        jobDescription: jobDescription,
        requiredSkills: requiredSkills,
        skillBreakdown: breakdown,
        recommendations: recommendations,
      );

      final result = await Navigator.of(context).push<String>(
        MaterialPageRoute(builder: (_) => JobAnalysisPage(jobData: data)),
      );
      if (result == 'startInterview') {
        _analyzeJob(jobTitle, level: experienceLevel);
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _errorMessage = appTranslate(ref.read(languageProvider), 'jobdesk.error_invalid');
        _isAnalyzing = false;
      });
    }
  }

  @override
  void dispose() {
    _countdownTimer?.cancel();
    _chatController.dispose();
    _searchController.dispose();
    _salaryRoleController.dispose();
    _salaryCompanyController.dispose();
    _salaryOfferController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _goToState(SimulationState state) {
    _countdownTimer?.cancel();
    setState(() {
      _currentState = state;
      _secondsLeft = null;
      _isEnding = false;
    });
  }

  // Begin the 30-minute interview countdown (called on the first message).
  void _startCountdown() {
    _countdownTimer?.cancel();
    setState(() => _secondsLeft = _interviewDurationSeconds);
    _countdownTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      final remaining = (_secondsLeft ?? 0) - 1;
      if (remaining <= 0) {
        timer.cancel();
        setState(() => _secondsLeft = 0);
        _endSimulation(auto: true);
      } else {
        setState(() => _secondsLeft = remaining);
      }
    });
  }

  // End the interview/negotiation (button or timer expiry) and fetch the AI
  // evaluation report from the backend.
  Future<void> _endSimulation({bool auto = false}) async {
    if (_isEnding || _currentSessionId.isEmpty || !_isSimulationChat) return;
    _countdownTimer?.cancel();
    setState(() => _isEnding = true);
    try {
      final api = ref.read(apiServiceProvider);
      final res = await api.endSimulation(_currentSessionId);
      final report = (res['result'] as Map?)?.cast<String, dynamic>() ??
          res.cast<String, dynamic>();
      if (!mounted) return;
      _showResultSheet(report);
    } catch (e) {
      // No made-up report: the session stays open so the user can retry.
      debugPrint('End simulation error: $e');
      if (!mounted) return;
      final message = e.toString().replaceFirst('Exception: ', '');
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(message.contains('AI') || message.contains('question')
              ? message
              : appTranslate(ref.read(languageProvider), 'simulation.failed_eval')),
        ),
      );
    } finally {
      if (mounted) setState(() => _isEnding = false);
    }
  }

  Color _scoreColor(int score) {
    if (score >= 75) return AppColors.success;
    if (score >= 60) return const Color(0xFFEAB308); // yellow
    if (score >= 40) return const Color(0xFFF97316); // orange
    return AppColors.error;
  }

  Widget _badge(String text, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: color.withOpacity(0.12),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.withOpacity(0.3)),
      ),
      child: Text(
        text,
        style: TextStyle(
            fontSize: 11, fontWeight: FontWeight.bold, color: color),
      ),
    );
  }

  // Render the AI feedback markdown (### headers, - bullets) into widgets.
  List<Widget> _renderFeedback(String feedback) {
    final widgets = <Widget>[];
    for (final raw in feedback.split('\n')) {
      final line = raw.trim();
      if (line.isEmpty) continue;
      if (line.startsWith('###')) {
        widgets.add(Padding(
          padding: const EdgeInsets.only(top: 12, bottom: 4),
          child: Text(line.replaceAll('#', '').trim(),
              style: const TextStyle(
                  fontSize: 14, fontWeight: FontWeight.bold)),
        ));
      } else if (line.startsWith('-') || line.startsWith('•')) {
        widgets.add(Padding(
          padding: const EdgeInsets.only(bottom: 4, left: 4),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('•  ', style: TextStyle(color: AppColors.primaryBlue)),
              Expanded(
                child: Text(line.replaceFirst(RegExp(r'^[-•]\s*'), ''),
                    style: const TextStyle(fontSize: 13, height: 1.5)),
              ),
            ],
          ),
        ));
      } else {
        widgets.add(Padding(
          padding: const EdgeInsets.only(bottom: 4),
          child: Text(line, style: const TextStyle(fontSize: 13, height: 1.5)),
        ));
      }
    }
    return widgets;
  }

  void _showResultSheet(Map<String, dynamic> report) {
    final lang = ref.read(languageProvider);
    final isSalary = _currentState == SimulationState.salaryChat;
    final score = (report['score'] as num?)?.toInt() ?? 0;
    final isPassed = report['is_passed'] == true;
    final feedback = (report['feedback'] ?? '').toString();
    final salary = report['negotiated_salary']?.toString();
    final color = _scoreColor(score);

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Theme.of(context).cardColor,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.72,
        minChildSize: 0.45,
        maxChildSize: 0.94,
        builder: (ctx, controller) => SingleChildScrollView(
          controller: controller,
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Theme.of(context).dividerColor,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  if (!isSalary)
                    _badge(isPassed ? appTranslate(lang, 'simulation.lulus') : appTranslate(lang, 'simulation.belum_lulus'),
                        isPassed ? AppColors.success : AppColors.error)
                  else
                    _badge(appTranslate(lang, 'simulation.negotiation_completed'), AppColors.primaryBlue),
                  if (salary != null && salary.isNotEmpty)
                    _badge(salary, const Color(0xFFF59E0B)),
                ],
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  SizedBox(
                    width: 72,
                    height: 72,
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        SizedBox(
                          width: 72,
                          height: 72,
                          child: CircularProgressIndicator(
                            value: score / 100,
                            strokeWidth: 6,
                            backgroundColor: Theme.of(context).colorScheme.surfaceContainerHighest,
                            valueColor: AlwaysStoppedAnimation(color),
                          ),
                        ),
                        Text('$score',
                            style: const TextStyle(
                                fontSize: 20, fontWeight: FontWeight.bold)),
                      ],
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          isSalary
                              ? appTranslate(lang, 'simulation.salary_performance')
                              : appTranslate(lang, 'simulation.interview_report'),
                          style: const TextStyle(
                              fontSize: 15, fontWeight: FontWeight.bold),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          appTranslate(lang, 'simulation.evaluation_desc'),
                          style: TextStyle(
                              fontSize: 12, color: Theme.of(context).colorScheme.onSurface.withOpacity(0.6)),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              if (report['rubric'] is Map) ...[
                const SizedBox(height: 16),
                for (final e in (report['rubric'] as Map).entries)
                  _rubricRow(
                    e.key.toString(),
                    (e.value as num?)?.toInt() ?? 0,
                    (isSalary ? SimulationCoach.salaryRubric : SimulationCoach.interviewRubric)[e.key] ?? 100,
                  ),
              ],
              const SizedBox(height: 16),
              const Divider(),
              const SizedBox(height: 4),
              ..._renderFeedback(feedback),
              const SizedBox(height: 20),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: () {
                    Navigator.of(ctx).pop();
                    _goToState(SimulationState.initial);
                  },
                  child: Text(appTranslate(lang, 'simulation.try_another')),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _rubricRow(String key, int points, int max) {
    final label = key.isEmpty ? key : '${key[0].toUpperCase()}${key.substring(1)}';
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: [
          Expanded(flex: 3, child: Text(label, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600))),
          Expanded(
            flex: 4,
            child: LinearProgressIndicator(
              value: max == 0 ? 0 : (points / max).clamp(0.0, 1.0),
              minHeight: 6,
              borderRadius: BorderRadius.circular(3),
              backgroundColor: Theme.of(context).colorScheme.surfaceContainerHighest,
            ),
          ),
          const SizedBox(width: 10),
          Text('$points/$max', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
        ],
      ),
    );
  }

  // Helper to scroll the list to the bottom when new messages arrive
  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOut,
        );
      }
    });
  }

  // Starts a session (saved in Firestore with its opening message).
  Future<void> _startNewSession({
    required String type,
    required String companyName,
    required String role,
    required String level,
    required String initialBotMessage,
    required SimulationState targetState,
  }) async {
    try {
      final result = await ref.read(apiServiceProvider).startSimulation(
            type,
            companyName: companyName,
            role: role,
            level: level,
            scenario: initialBotMessage,
            englishOnly: targetState == SimulationState.englishInterviewChat,
          );
      final sessionId = (result['simulation'] as Map)['id'].toString();

      _countdownTimer?.cancel();
      setState(() {
        _currentSessionId = sessionId;
        _currentState = targetState;
        _secondsLeft = null;
        _isEnding = false;
      });
    } catch (e) {
      debugPrint('Error starting simulation session: $e');
      _showError(e);
    }
  }

  // Sends the candidate's message; the reply is generated and saved by
  // ApiService, and both appear through the Firestore message stream.
  Future<void> _sendMessage(String text) async {
    if (text.trim().isEmpty || _currentSessionId.isEmpty || _isResponding) return;
    if (_isEnding) return;

    // Start the 30-minute interview countdown on the first message.
    if (_isSimulationChat && _secondsLeft == null) {
      _startCountdown();
    }

    _chatController.clear();
    setState(() => _isResponding = true);
    _scrollToBottom();
    try {
      final result = await ref.read(apiServiceProvider).sendSimulationMessage(_currentSessionId, text);
      if (result['from_ai'] == false && !_warnedAiUnavailable && mounted) {
        _warnedAiUnavailable = true;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(appTranslate(ref.read(languageProvider), 'simulation.ai_unavailable'))),
        );
      }
    } catch (e) {
      debugPrint('Error sending message: $e');
      _showError(e);
    } finally {
      if (mounted) {
        setState(() => _isResponding = false);
        _scrollToBottom();
      }
    }
  }

  void _showError(Object e) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(e.toString().replaceFirst('Exception: ', ''))),
    );
  }

  // One Firestore listener per session: StreamBuilder must get the same
  // stream on every rebuild (the countdown rebuilds every second).
  Stream<List<ChatMessage>>? _chatStream;
  String _chatStreamSessionId = '';

  Stream<List<ChatMessage>> _chatMessages() {
    if (_chatStream == null || _chatStreamSessionId != _currentSessionId) {
      _chatStreamSessionId = _currentSessionId;
      _chatStream = ref.read(apiServiceProvider).simulationMessages(_currentSessionId);
    }
    return _chatStream!;
  }

  // Show past sessions in bottom sheet
  void _showSessionHistory() {
    final sessionsAsync = ref.read(userSimulationSessionsProvider);
    final lang = ref.read(languageProvider);

    showModalBottomSheet(
      context: context,
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) => Container(
        padding: const EdgeInsets.symmetric(vertical: 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: Text(
                appTranslate(lang, 'simulation.history'),
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: Theme.of(context).colorScheme.onSurface,
                ),
              ),
            ),
            const SizedBox(height: 12),
            Expanded(
              child: sessionsAsync.when(
                data: (sessions) {
                  if (sessions.isEmpty) {
                    return Center(
                      child: Text(appTranslate(lang, 'simulation.no_history')),
                    );
                  }
                  return ListView.builder(
                    itemCount: sessions.length,
                    itemBuilder: (context, idx) {
                      final s = sessions[idx];
                      IconData icon = Icons.work_outline;
                      if (s.type == 'salary') icon = Icons.account_balance_wallet_outlined;
                      if (s.type == 'jobdesk') icon = Icons.search_rounded;
                      if (s.type == 'recruiter') icon = Icons.record_voice_over_outlined;

                      return ListTile(
                        leading: Icon(icon, color: AppColors.primaryBlue),
                        title: Text(
                          "${s.role} - ${s.companyName}",
                          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500),
                        ),
                        subtitle: Text(
                          "Status: ${s.status} · Level: ${s.level}",
                          style: TextStyle(fontSize: 11, color: Theme.of(context).colorScheme.onSurface.withOpacity(0.4)),
                        ),
                        onTap: () {
                          Navigator.pop(context);
                          setState(() {
                            _currentSessionId = s.id;
                            if (s.type == 'career') {
                              _currentState = SimulationState.careerChat;
                            } else if (s.type == 'salary') {
                              _currentState = SimulationState.salaryChat;
                            } else if (s.type == 'recruiter') {
                              _currentState = SimulationState.englishInterviewChat;
                            } else {
                              _currentState = SimulationState.jobdeskAnalyzerChat;
                            }
                          });
                          _scrollToBottom();
                        },
                      );
                    },
                  );
                },
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (e, __) => Center(child: Text("Error: $e")),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(userProfileProvider);
    final lang = ref.watch(languageProvider);
    final gapSkill = _analysisResult?.skills
        .map((s) => s.skill)
        .where((skill) => !_doesUserMeetSkill(skill))
        .firstOrNull;

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        backgroundColor: Theme.of(context).scaffoldBackgroundColor,
        elevation: 0,
        automaticallyImplyLeading: false,
        leading: IconButton(
          icon: Icon(
            Icons.arrow_back_ios_new,
            color: Theme.of(context).colorScheme.onSurface,
            size: 20,
          ),
          onPressed: () {
            switch (_currentState) {
              case SimulationState.careerScenarios:
              case SimulationState.salaryScenarios:
              case SimulationState.jobdeskAnalyzer:
                _goToState(SimulationState.initial);
                break;
              case SimulationState.careerChat:
                _goToState(SimulationState.careerScenarios);
                break;
              case SimulationState.salaryChat:
                _goToState(SimulationState.salaryScenarios);
                break;
              case SimulationState.jobdeskAnalyzerChat:
                _goToState(SimulationState.jobdeskAnalyzer);
                break;
              case SimulationState.englishInterviewChat:
                _goToState(SimulationState.initial);
                break;
              case SimulationState.initial:
                if (context.canPop()) {
                  context.pop();
                } else {
                  context.go('/home');
                }
                break;
            }
          },
        ),
        title: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              appTranslate(lang, 'feature.simulation'),
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
                color: Theme.of(context).colorScheme.onSurface,
              ),
            ),
            Text(
              appTranslate(lang, 'simulation.subtitle'),
              style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.onSurface.withOpacity(0.6)),
            ),
          ],
        ),
        centerTitle: true,
        actions: [
          // End & evaluate — shown once the interview/negotiation has started.
          if (_isSimulationChat && _secondsLeft != null)
            _isEnding
                ? const Padding(
                    padding: EdgeInsets.all(14),
                    child: SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                  )
                : IconButton(
                    icon: const Icon(Icons.flag_rounded, color: AppColors.error),
                    tooltip: _currentState == SimulationState.salaryChat
                        ? appTranslate(lang, 'simulation.end_negotiation')
                        : appTranslate(lang, 'simulation.end_interview'),
                    onPressed: _endSimulation,
                  ),
          IconButton(
            icon: Icon(Icons.add, color: Theme.of(context).colorScheme.onSurface),
            onPressed: () => _goToState(SimulationState.initial),
          ),
          IconButton(
            icon: Icon(Icons.history, color: Theme.of(context).colorScheme.onSurface),
            onPressed: _showSessionHistory,
          ),
        ],
        bottom: PreferredSize(
          preferredSize: Size.fromHeight(1),
          child: Divider(height: 1, color: Theme.of(context).dividerColor),
        ),
      ),
      body: Column(
        children: [
          // Chat area
          Expanded(child: _buildChatContent(lang)),

          // Quick reply chips (shown in active chat states)
          if (_currentState == SimulationState.careerChat)
            QuickReplyChips(
              replies: const [
                "What's the right approach?",
                "I'm not sure where to start",
              ],
              onTap: _sendMessage,
            ),
          if (_currentState == SimulationState.salaryChat)
            QuickReplyChips(
              replies: const [
                'Is the salary negotiable?',
                'What benefits come with this offer?',
              ],
              onTap: _sendMessage,
            ),
          if (_currentState == SimulationState.jobdeskAnalyzerChat)
            QuickReplyChips(
              replies: [
                if (gapSkill != null) 'How to improve $gapSkill?',
                'Start mock interview',
              ],
              onTap: (reply) {
                if (reply.startsWith('How to improve')) {
                  final skill = reply.replaceAll('How to improve ', '').replaceAll('?', '');
                  _sendMessage('I want to focus on learning and improving my $skill skill. What resources or steps do you suggest?');
                } else if (reply == 'Start mock interview') {
                  _sendMessage('I am ready to start the mock technical interview for the ${(_analysisResult?.jobTitle ?? '').isNotEmpty ? _analysisResult!.jobTitle : _targetRole} position.');
                } else {
                  _sendMessage(reply);
                }
              },
            ),

          // Chat input field
          ChatInputField(
            controller: _chatController,
            showTimer: _isSimulationChat && _secondsLeft != null,
            timerText:
                _secondsLeft != null ? _formatTime(_secondsLeft!) : null,
            hintText: _currentState == SimulationState.englishInterviewChat
                ? appTranslate(lang, 'simulation.english_hint')
                : null,
            onSend: () => _sendMessage(_chatController.text),
            onAskTap: () => _showAskOptions(context, lang),
            onRepositoriesTap: _showSessionHistory,
          ),
          const SizedBox(height: 90),
        ],
      ),
    );
  }

  void _showAskOptions(BuildContext context, AppLanguage lang) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Text(
                appTranslate(lang, 'simulation.interesting_questions'),
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: Theme.of(context).colorScheme.onSurface,
                ),
              ),
            ),
            const SizedBox(height: 10),
            _buildOptionTile('How should I negotiate for a higher salary?'),
            _buildOptionTile('What are the red flags to look for in a startup?'),
            _buildOptionTile('Can you explain state management simply?'),
            _buildOptionTile('How to transition from Junior to Mid level?'),
          ],
        ),
      ),
    );
  }

  Widget _buildOptionTile(String text) {
    return InkWell(
      onTap: () {
        Navigator.pop(context);
        _sendMessage(text);
      },
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
        child: Text(
          text,
          style: TextStyle(
            fontSize: 14,
            color: Theme.of(context).colorScheme.onSurface.withOpacity(0.6),
          ),
        ),
      ),
    );
  }

  Widget _buildChatContent(AppLanguage lang) => _buildActiveChatStreamWidget(lang);

  Widget _buildActiveChatStreamWidget(AppLanguage lang) {
    switch (_currentState) {
      case SimulationState.initial:
        return _buildInitialState(lang);
      case SimulationState.careerScenarios:
        return _buildCareerScenarios(lang);
      case SimulationState.careerChat:
        return _buildActiveChatStream(lang);
      case SimulationState.salaryScenarios:
        return _buildSalaryScenarios(lang);
      case SimulationState.salaryChat:
        return _buildActiveChatStream(lang);
      case SimulationState.jobdeskAnalyzer:
        return _buildJobdeskAnalyzer(lang);
      case SimulationState.jobdeskAnalyzerChat:
        return _buildActiveChatStream(lang);
      case SimulationState.englishInterviewChat:
        return _buildActiveChatStream(lang);
    }
  }

  /// State 1: Initial - 4 simulation options
  Widget _buildInitialState(AppLanguage lang) {
    return ListView(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      children: [
        ChatBubble(
          message: appTranslate(lang, 'simulation.mentor_intro'),
          time: _clock(DateTime.now()),
        ),
        const SizedBox(height: 20),
        Padding(
          padding: const EdgeInsets.only(left: 46),
          child: Column(
            children: [
              SimulationOptionCard(
                icon: Icons.work_outline_rounded,
                label: appTranslate(lang, 'feature.simulation'),
                onTap: () => _goToState(SimulationState.careerScenarios),
              ),
              SimulationOptionCard(
                icon: Icons.account_balance_wallet_outlined,
                label: appTranslate(lang, 'simulation.salary_negotiation'),
                onTap: () {
                  if (_salaryRoleController.text.trim().isEmpty) {
                    _salaryRoleController.text = _targetRole;
                  }
                  _goToState(SimulationState.salaryScenarios);
                },
              ),
              SimulationOptionCard(
                icon: Icons.video_call_rounded,
                label: appTranslate(lang, 'simulation.english_interview'),
                onTap: () => _startEnglishInterview(),
              ),
              SimulationOptionCard(
                icon: Icons.search_rounded,
                label: appTranslate(lang, 'feature.jobdesk'),
                onTap: () => _goToState(SimulationState.jobdeskAnalyzer),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Future<void> _startEnglishInterview() async {
    final role = _targetRole;
    final name = _firstName;
    await _startNewSession(
      type: 'recruiter',
      companyName: '',
      role: role,
      level: 'English',
      initialBotMessage: "Hello${name == null ? '' : ' $name'}! I'm Maya, and I'll be interviewing you "
          'today for the $role position. This interview is conducted entirely in English. '
          "Let's start with a brief introduction: can you tell me about your background and "
          "why you're interested in this role?",
      targetState: SimulationState.englishInterviewChat,
    );
  }

  /// State 2: workplace tasks for the user's weakest assessed areas, or,
  /// before the first assessment, the areas their target role needs most.
  Widget _buildCareerScenarios(AppLanguage lang) {
    final gapRows = ref.watch(skillGapProvider).value ?? const [];
    final role = _targetRole;
    final areas = <({String slug, String name, String level})>[];
    for (final raw in gapRows) {
      if (raw is! Map || raw['slug'] is! String) continue;
      areas.add((
        slug: raw['slug'] as String,
        name: raw['skill']?.toString() ?? raw['slug'] as String,
        level: appTranslate(lang, switch (raw['status']) {
          'critical' => 'simulation.level_critical',
          'developing' => 'simulation.level_developing',
          _ => 'simulation.level_strong',
        }),
      ));
    }
    if (areas.isEmpty) {
      final required = requirementsFor(ref.read(userProfileProvider).value?.role).entries.toList()
        ..sort((a, b) => b.value.compareTo(a.value));
      for (final e in required) {
        final category = categoryBySlug(e.key);
        if (category != null) {
          areas.add((slug: category.slug, name: category.name, level: appTranslate(lang, 'simulation.level_required')));
        }
      }
    }
    final shown = areas.where((a) => WorkplaceScenarios.briefs.containsKey(a.slug)).take(4);

    return ListView(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      children: [
        ChatBubble(
          message: appTranslate(lang, 'simulation.select_scenario'),
          time: _clock(DateTime.now()),
        ),
        const SizedBox(height: 16),
        Padding(
          padding: const EdgeInsets.only(left: 46),
          child: Column(
            children: [
              for (final a in shown)
                CompanyScenarioCard(
                  companyName: a.name,
                  role: role,
                  focus: appTranslate(lang, 'simulation.workplace_task'),
                  level: a.level,
                  onTap: () => _startNewSession(
                    type: 'career',
                    companyName: a.name,
                    role: role,
                    level: a.level,
                    initialBotMessage: WorkplaceScenarios.opening(a.slug, role: role, firstName: _firstName),
                    targetState: SimulationState.careerChat,
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }

  /// State 3: the user describes the offer they want to practise negotiating.
  Widget _buildSalaryScenarios(AppLanguage lang) {
    return ListView(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      children: [
        ChatBubble(
          message: appTranslate(lang, 'simulation.salary_setup_intro'),
          time: _clock(DateTime.now()),
        ),
        const SizedBox(height: 16),
        Padding(
          padding: const EdgeInsets.only(left: 46),
          child: Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Theme.of(context).cardColor,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Theme.of(context).dividerColor),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _salaryField(_salaryRoleController, appTranslate(lang, 'simulation.salary_role')),
                const SizedBox(height: 12),
                _salaryField(_salaryCompanyController, appTranslate(lang, 'simulation.salary_company')),
                const SizedBox(height: 12),
                _salaryField(_salaryOfferController, appTranslate(lang, 'simulation.salary_offer'), numeric: true),
                const SizedBox(height: 16),
                ElevatedButton(
                  onPressed: _startSalaryNegotiation,
                  child: Text(appTranslate(lang, 'simulation.salary_start')),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _salaryField(TextEditingController controller, String label, {bool numeric = false}) {
    return TextField(
      controller: controller,
      keyboardType: numeric ? TextInputType.number : TextInputType.text,
      inputFormatters: numeric
          ? [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(12)]
          : [LengthLimitingTextInputFormatter(80)],
      decoration: InputDecoration(
        labelText: label,
        prefixText: numeric ? 'Rp ' : null,
        isDense: true,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
      ),
      style: const TextStyle(fontSize: 13),
    );
  }

  void _startSalaryNegotiation() {
    final lang = ref.read(languageProvider);
    final role = _salaryRoleController.text.trim();
    final company = _salaryCompanyController.text.trim();
    final offer = int.tryParse(_salaryOfferController.text.trim());
    if (role.isEmpty || offer == null || offer < 100000) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(appTranslate(lang, 'simulation.salary_invalid'))),
      );
      return;
    }
    final name = _firstName;
    _startNewSession(
      type: 'salary',
      companyName: company,
      role: role,
      level: 'Offer ${_rupiah(offer)}',
      initialBotMessage: "Hello${name == null ? '' : ' $name'}! I'm Maya from the HR team"
          "${company.isEmpty ? '' : ' at $company'}. We'd like to offer you the $role position "
          'with a monthly salary of ${_rupiah(offer)}. How do you feel about this offer?',
      targetState: SimulationState.salaryChat,
    );
  }

  /// State 5: Jobdesk Analyzer - Job listing cards
  Widget _buildJobdeskAnalyzer(AppLanguage lang) {
    if (_isAnalyzing) {
      return _buildLoadingState(lang);
    }

    return ListView(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      children: [
        ChatBubble(
          message:
              appTranslate(lang, 'simulation.jobdesk_intro'),
          time: _clock(DateTime.now()),
        ),
        const SizedBox(height: 16),
        
        // Error banner if any
        _buildErrorBanner(),

        // Search Bar for custom jobs
        Container(
          margin: const EdgeInsets.only(left: 46, bottom: 16),
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.surfaceContainerHighest,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: Theme.of(context).dividerColor),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
          child: Row(
            children: [
              Icon(Icons.search, color: Theme.of(context).colorScheme.onSurface.withOpacity(0.6), size: 20),
              const SizedBox(width: 8),
              Expanded(
                child: TextField(
                  controller: _searchController,
                  decoration: InputDecoration(
                    hintText: appTranslate(lang, 'simulation.enter_custom_job'),
                    hintStyle: TextStyle(color: Theme.of(context).colorScheme.onSurface.withOpacity(0.4), fontSize: 13),
                    border: InputBorder.none,
                  ),
                  style: TextStyle(
                    fontSize: 13,
                    color: Theme.of(context).colorScheme.onSurface,
                  ),
                  onChanged: (val) => setState(() {}),
                  onSubmitted: (value) {
                    if (value.trim().isNotEmpty) {
                      _buildAndOpenJobAnalysis(jobTitle: value.trim());
                    }
                  },
                ),
              ),
              if (_searchController.text.isNotEmpty)
                IconButton(
                  icon: Icon(Icons.clear, size: 16, color: Theme.of(context).colorScheme.onSurface.withOpacity(0.6)),
                  onPressed: () {
                    setState(() {
                      _searchController.clear();
                    });
                  },
                ),
              ElevatedButton(
                onPressed: _searchController.text.trim().isEmpty
                    ? null
                    : () {
                        final query = _searchController.text.trim();
                        _buildAndOpenJobAnalysis(jobTitle: query);
                      },
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primaryBlue,
                  foregroundColor: Colors.white,
                  disabledBackgroundColor: Theme.of(context).dividerColor,
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                  elevation: 0,
                ),
                child: Text(
                  appTranslate(lang, 'simulation.analyze_btn'),
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ),

        Padding(
          padding: const EdgeInsets.only(left: 46),
          child: Align(
            alignment: Alignment.centerLeft,
            child: ActionChip(
              avatar: const Icon(Icons.flag_outlined, size: 16, color: AppColors.primaryBlue),
              label: Text('${appTranslate(lang, 'simulation.analyze_target')}: $_targetRole'),
              onPressed: () => _buildAndOpenJobAnalysis(jobTitle: _targetRole),
            ),
          ),
        ),
      ],
    );
  }

  /// Real-time chat message stream builder from Firestore
  Widget _buildActiveChatStream(AppLanguage lang) {
    if (_currentSessionId.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }

    return StreamBuilder<List<ChatMessage>>(
      stream: _chatMessages(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }

        final messages = snapshot.data ?? [];
        if (messages.isEmpty && _currentState != SimulationState.jobdeskAnalyzerChat) {
          return Center(child: Text(appTranslate(lang, 'simulation.initializing_chat')));
        }

        _scrollToBottom();

        final showAnalysisCard = _currentState == SimulationState.jobdeskAnalyzerChat && _analysisResult != null;

        final listItems = <Widget>[];

        if (showAnalysisCard) {
          listItems.add(_buildAnalysisResultsCard(lang));
        }

        for (int i = 0; i < messages.length; i++) {
          final msg = messages[i];
          listItems.add(ChatBubble(
            message: msg.text,
            time: _clock(msg.timestamp),
            isUser: msg.sender != 'ai',
          ));
        }

        if (_isResponding) {
          listItems.add(
            Padding(
              padding: const EdgeInsets.only(left: 12, top: 12, bottom: 8),
              child: Row(
                children: [
                  const SizedBox(
                    width: 14,
                    height: 14,
                    child: CircularProgressIndicator(strokeWidth: 2, valueColor: AlwaysStoppedAnimation(AppColors.primaryBlue)),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    appTranslate(lang, 'simulation.ai_responding'),
                    style: TextStyle(
                      fontSize: 11,
                      color: Theme.of(context).colorScheme.onSurface.withOpacity(0.4),
                    ),
                  ),
                ],
              ),
            ),
          );
        }

        return ListView.builder(
          controller: _scrollController,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
          itemCount: listItems.length,
          itemBuilder: (context, idx) => listItems[idx],
        );
      },
    );
  }

  Widget _buildAnalysisResultsCard(AppLanguage lang) {
    final result = _analysisResult;
    if (result == null) return const SizedBox.shrink();

    final skills = result.skills;

    return Padding(
      padding: const EdgeInsets.only(left: 46, bottom: 20),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Theme.of(context).cardColor,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: Theme.of(context).dividerColor),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.04),
              blurRadius: 10,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: const BoxDecoration(
                    color: Color(0xFFE1F0FF),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.analytics_outlined,
                    color: AppColors.primaryBlue,
                    size: 20,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        appTranslate(lang, 'simulation.market_skill_demand'),
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.bold,
                          color: Theme.of(context).colorScheme.onSurface,
                        ),
                      ),
                      Text(
                        '${appTranslate(lang, 'simulation.confidence_threshold')}${result.thresholdApplied}',
                        style: TextStyle(
                          fontSize: 11,
                          color: Theme.of(context).colorScheme.onSurface.withOpacity(0.4),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            const Divider(height: 1),
            const SizedBox(height: 16),
            
            ...skills.map((skill) {
              final isMatched = _doesUserMeetSkill(skill.skill);
              final matchColor = isMatched ? AppColors.success : const Color(0xFFF59E0B);
              final progressVal = skill.confidence;

              return Padding(
                padding: const EdgeInsets.only(bottom: 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Row(
                          children: [
                            Icon(
                              isMatched ? Icons.check_circle_outline : Icons.warning_amber_rounded,
                              color: matchColor,
                              size: 16,
                            ),
                            const SizedBox(width: 8),
                            Text(
                              skill.skill,
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                color: Theme.of(context).colorScheme.onSurface,
                              ),
                            ),
                          ],
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                          decoration: BoxDecoration(
                            color: isMatched 
                                ? AppColors.success.withOpacity(0.08)
                                : const Color(0xFFFEF3C7),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            isMatched ? appTranslate(lang, 'simulation.matched') : appTranslate(lang, 'simulation.gap'),
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.bold,
                              color: isMatched ? AppColors.success : const Color(0xFFD97706),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        Expanded(
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(4),
                            child: LinearProgressIndicator(
                              value: progressVal,
                              backgroundColor: Theme.of(context).dividerColor,
                              valueColor: AlwaysStoppedAnimation<Color>(
                                isMatched ? AppColors.success : AppColors.primaryBlue,
                              ),
                              minHeight: 6,
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Text(
                          '${skill.confidencePct.toStringAsFixed(1)}%',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                            color: Theme.of(context).colorScheme.onSurface.withOpacity(0.6),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              );
            }),
          ],
        ),
      ),
    );
  }

  Widget _buildLoadingState(AppLanguage lang) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 64),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const SizedBox(
              width: 48,
              height: 48,
              child: CircularProgressIndicator(
                strokeWidth: 4,
                valueColor: AlwaysStoppedAnimation<Color>(AppColors.primaryBlue),
              ),
            ),
            const SizedBox(height: 24),
            Text(
              appTranslate(lang, 'simulation.analyzing_job_reqs'),
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w600,
                color: Theme.of(context).colorScheme.onSurface,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              appTranslate(lang, 'simulation.fetching_db'),
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 12,
                color: Theme.of(context).colorScheme.onSurface.withOpacity(0.6),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildErrorBanner() {
    if (_errorMessage == null) return const SizedBox.shrink();
    return Container(
      margin: const EdgeInsets.only(left: 46, bottom: 16),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFFFEE2E2),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: const Color(0xFFFCA5A5)),
      ),
      child: Row(
        children: [
          const Icon(Icons.error_outline, color: Color(0xFFEF4444), size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              _errorMessage!,
              style: const TextStyle(
                fontSize: 12,
                color: Color(0xFF991B1B),
              ),
            ),
          ),
          IconButton(
            icon: const Icon(Icons.close, color: Color(0xFF991B1B), size: 16),
            onPressed: () {
              setState(() {
                _errorMessage = null;
              });
            },
          ),
        ],
      ),
    );
  }
}
