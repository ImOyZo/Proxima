import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../../core/providers/user_provider.dart';
import '../../../../core/providers/language_provider.dart';
import '../../../../core/models/mini_project_model.dart';
import '../widgets/project_card.dart';
import '../widgets/radar_chart.dart';

class DevhubPage extends ConsumerStatefulWidget {
  const DevhubPage({super.key});

  @override
  ConsumerState<DevhubPage> createState() => _DevhubPageState();
}

class _DevhubPageState extends ConsumerState<DevhubPage> {
  @override
  Widget build(BuildContext context) {
    final lang = ref.watch(languageProvider);

    return Scaffold(
      appBar: AppBar(
        backgroundColor: Theme.of(context).scaffoldBackgroundColor,
        elevation: 0,
        automaticallyImplyLeading: false,
        leading: IconButton(
          icon: Icon(Icons.arrow_back_ios_new, color: Theme.of(context).colorScheme.onSurface, size: 20),
          onPressed: () {
            if (context.canPop()) {
              context.pop();
            } else {
              context.go('/home');
            }
          },
        ),
        centerTitle: true,
        title: Column(
          children: [
            Text(
              appTranslate(lang, 'feature.devhub'),
              style: TextStyle(
                  color: Theme.of(context).colorScheme.onSurface, fontWeight: FontWeight.bold, fontSize: 18),
            ),
            Text(
              appTranslate(lang, 'devhub.subtitle'),
              style: TextStyle(color: Theme.of(context).colorScheme.onSurface.withOpacity(0.6), fontSize: 12),
            ),
          ],
        ),
        bottom: PreferredSize(
          preferredSize: Size.fromHeight(1),
          child: Divider(height: 1, color: Theme.of(context).dividerColor),
        ),
      ),
      body: ScrollConfiguration(
        behavior: const ScrollBehavior().copyWith(overscroll: false),
        child: SingleChildScrollView(
          physics: const ClampingScrollPhysics(),
          padding: const EdgeInsets.only(left: 20, right: 20, top: 20, bottom: 100),
          child: _buildMainContent(lang),
        ),
      ),
    );
  }

  Widget _buildMainContent(AppLanguage lang) {
    final skillGapAsync = ref.watch(skillGapProvider);
    final miniProjectsAsync = ref.watch(miniProjectsProvider);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          appTranslate(lang, 'devhub.skill_map'),
          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 15),
        // Radar chart from the skill gap data (current vs. required level).
        skillGapAsync.when(
          data: (skills) => _buildSkillMap(skills, lang),
          loading: () => const SizedBox(
            height: 200,
            child: Center(child: CircularProgressIndicator()),
          ),
          error: (_, __) => _buildSkillMap(const [], lang),
        ),
        const SizedBox(height: 30),
        Text(
          appTranslate(lang, 'devhub.projects_for_you'),
          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 15),
        // Dynamic project list
        miniProjectsAsync.when(
          data: (projects) {
            if (projects.isEmpty) {
              return _buildEmptyProjects(lang);
            }
            return Column(
              children: projects
                  .map((p) => _buildProjectCard(p, lang))
                  .toList(),
            );
          },
          loading: () => const Center(
            child: Padding(
              padding: EdgeInsets.symmetric(vertical: 40),
              child: CircularProgressIndicator(),
            ),
          ),
          error: (err, _) => _buildProjectsError(lang),
        ),
        const SizedBox(height: 20),
      ],
    );
  }

  Widget _buildProjectCard(MiniProject project, AppLanguage lang) {
    // Calculate skill gap percentage to display (use overallScore or default)
    final gapPercent = project.overallScore != null
        ? '${(100 - project.overallScore!).round()}%'
        : '—';
    final gapLabel = project.overallScore != null
        ? '${appTranslate(lang, 'readiness.skill_gap')}: $gapPercent'
        : appTranslate(lang, 'devhub.not_submitted');

    // Progress based on submission status
    double progress = 0.0;
    if (project.submissionStatus == 'reviewed' && project.overallScore != null) {
      progress = project.overallScore! / 100;
    } else if (project.submissionStatus == 'submitted') {
      progress = 0.6;
    } else if (project.submissionStatus == 'in_progress') {
      progress = 0.2;
    }

    final tags = [
      project.level,
      project.duration,
      if (project.tag.isNotEmpty) project.tag,
    ];

    return Padding(
      padding: const EdgeInsets.only(bottom: 15),
      child: ProjectCard(
        title: project.title,
        description: project.description,
        gap: gapLabel,
        tags: tags,
        progress: progress,
        onTapStartProject: () {
          context.push('/devhub/project/${project.id}', extra: project);
        },
      ),
    );
  }

  Widget _buildEmptyProjects(AppLanguage lang) {
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Theme.of(context).dividerColor),
      ),
      child: Center(
        child: Column(
          children: [
            Icon(Icons.folder_open_outlined, size: 48, color: Theme.of(context).colorScheme.onSurface.withOpacity(0.3)),
            const SizedBox(height: 12),
            Text(
              appTranslate(lang, 'devhub.no_projects'),
              style: TextStyle(color: Theme.of(context).colorScheme.onSurface.withOpacity(0.5), fontSize: 14),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSkillMap(List<dynamic> skills, AppLanguage lang) {
    final theme = Theme.of(context);
    final points = <RadarPoint>[
      for (final raw in skills)
        if (raw is Map)
          RadarPoint(
            label: raw['skill']?.toString() ?? '',
            value: ((raw['current'] as num?) ?? 0) / 100,
            target: ((raw['required'] as num?) ?? 0) / 100,
            color: switch (raw['status']) {
              'strong' => const Color(0xFF388E3C),
              'developing' => const Color(0xFFF57F17),
              _ => const Color(0xFFD32F2F),
            },
          ),
    ];
    final decoration = BoxDecoration(
      color: theme.cardColor,
      borderRadius: BorderRadius.circular(20),
      border: Border.all(color: Colors.black.withOpacity(0.05)),
      boxShadow: [
        BoxShadow(
          color: Colors.black.withOpacity(0.02),
          blurRadius: 10,
          offset: const Offset(0, 5),
        )
      ],
    );

    // A radar needs three axes; before the first assessment there are none.
    if (points.length < 3) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.all(24),
        decoration: decoration,
        child: Column(
          children: [
            Icon(Icons.radar, size: 48, color: theme.colorScheme.onSurface.withOpacity(0.3)),
            const SizedBox(height: 12),
            Text(
              appTranslate(lang, 'devhub.skill_map_empty'),
              textAlign: TextAlign.center,
              style: TextStyle(color: theme.colorScheme.onSurface.withOpacity(0.6), fontSize: 14),
            ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: () => context.push('/readiness-center/initial-test'),
              icon: const Icon(Icons.play_arrow_rounded),
              label: Text(appTranslate(lang, 'home.take_initial')),
            ),
          ],
        ),
      );
    }

    Widget legend(Color color, String label, {bool outline = false}) => Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 14,
              height: 10,
              decoration: BoxDecoration(
                color: outline ? null : color.withOpacity(0.35),
                border: Border.all(color: color, width: 1.5),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(width: 6),
            Text(label, style: TextStyle(fontSize: 11, color: theme.colorScheme.onSurface.withOpacity(0.6))),
          ],
        );

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: decoration,
      child: Column(
        children: [
          AspectRatio(
            aspectRatio: 1.1,
            child: CustomPaint(painter: RadarChartPainter(points: points)),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 16,
            runSpacing: 4,
            alignment: WrapAlignment.center,
            children: [
              legend(Colors.blue, appTranslate(lang, 'devhub.legend_current')),
              legend(const Color(0xFFF59E0B), appTranslate(lang, 'devhub.legend_required'), outline: true),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildProjectsError(AppLanguage lang) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Theme.of(context).dividerColor),
      ),
      child: Column(
        children: [
          Icon(Icons.cloud_off_outlined, size: 40, color: Theme.of(context).colorScheme.onSurface.withOpacity(0.4)),
          const SizedBox(height: 10),
          Text(
            appTranslate(lang, 'devhub.load_failed'),
            style: TextStyle(color: Theme.of(context).colorScheme.onSurface.withOpacity(0.6), fontSize: 14),
          ),
          const SizedBox(height: 10),
          TextButton(
            onPressed: () => ref.invalidate(miniProjectsProvider),
            child: Text(appTranslate(lang, 'common.retry')),
          ),
        ],
      ),
    );
  }
}
