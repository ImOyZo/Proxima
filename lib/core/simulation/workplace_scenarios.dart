/// Career Simulation workplace tasks, one per assessment area
/// (question_bank.dart slugs). The screen offers the user's weakest areas
/// first (from their assessment), or the areas their target role needs most
/// when they haven't taken one yet.
class WorkplaceScenarios {
  WorkplaceScenarios._();

  static const Map<String, String> briefs = {
    'programming':
        "A teammate's function that merges two sorted lists of customer records "
            'returns duplicates and gets very slow on large inputs. How would you '
            'find the bug, and how would you make it faster?',
    'frontend':
        'Our sign-up page breaks on small phones and loads slowly on mobile '
            'networks. Walk me through how you would make it responsive and '
            'faster to load.',
    'backend':
        'Our orders API sometimes times out under load. Clients retry, and we '
            'end up with duplicate orders. How would you investigate and fix it?',
    'databases':
        'A monthly report query on our transactions table, which has millions '
            'of rows, now takes almost a minute. How would you find out why and '
            'speed it up?',
    'data_science':
        'Monthly active users dropped noticeably last quarter and product wants '
            'to know why. How would you approach the analysis, and what data '
            'would you need?',
    'ui_ux':
        'Many users abandon our checkout at the address step. How would you '
            'find out why, and how would you redesign that step?',
    'testing':
        'A bug in the discount calculation reached production twice this month. '
            "How would you set up tests so it can't happen again?",
    'security':
        'A security review found that our login endpoint allows unlimited '
            'password attempts and returns a different error for unknown emails. '
            'How would you fix both issues?',
  };

  /// The opening message for [slug]'s task, addressed to the user.
  static String opening(String slug, {required String role, String? firstName}) {
    final greeting = (firstName ?? '').trim().isEmpty ? 'Hi!' : 'Hi ${firstName!.trim()}!';
    final brief = briefs[slug] ?? briefs['programming']!;
    return "$greeting I'm Maya, your team lead. Here is today's task for you as "
        'our $role:\n\n"$brief"\n\nTake me through your approach.';
  }
}
