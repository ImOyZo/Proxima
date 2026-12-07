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
        // Radar chart from skill gap data
        skillGapAsync.when(
          data: (skills) => AspectRatio(
            aspectRatio: 1.1,
            child: Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: Theme.of(context).cardColor,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: Colors.black.withOpacity(0.05)),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withOpacity(0.02),
                    blurRadius: 10,
                    offset: const Offset(0, 5),
                  )
                ],
              ),
              child: CustomPaint(
                painter: RadarChartPainter(),
              ),
            ),
          ),
          loading: () => const SizedBox(
            height: 200,
            child: Center(child: CircularProgressIndicator()),
          ),
          error: (_, __) => AspectRatio(
            aspectRatio: 1.1,
            child: Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: Theme.of(context).cardColor,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: Colors.black.withOpacity(0.05)),
              ),
              child: CustomPaint(painter: RadarChartPainter()),
            ),
          ),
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
          error: (err, _) => _buildProjectsFallback(lang),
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

  Widget _buildProjectsFallback(AppLanguage lang) {
    // Fallback to static cards if API is unavailable
    return Column(
      children: [
        ProjectCard(
          title: "React Testing Fundamentals",
          description: "Build a complete checkout form using TDD approach with Jest & React Testing Library.",
          gap: "${appTranslate(lang, 'readiness.skill_gap')}: 78%",
          tags: const ["Intermediate", "6 hrs", "4 variants"],
          progress: 0.3,
          onTapStartProject: () => context.push('/devhub/project/react-testing-fundamentals'),
        ),
        const SizedBox(height: 15),
        ProjectCard(
          title: "CSS Responsive Mastery",
          description: "Build a fully accessible UI component library following WCAG 2.1 AA.",
          gap: "${appTranslate(lang, 'readiness.skill_gap')}: 15%",
          tags: const ["Intermediate", "4 hrs", "3 variants"],
          progress: 0.9,
          onTapStartProject: () => context.push('/devhub/project/css-responsive-mastery'),
        ),
      ],
    );
  }
}
