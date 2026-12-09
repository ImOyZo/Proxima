import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../../core/theme/app_text_styles.dart';

class HelpSupportPage extends StatelessWidget {
  const HelpSupportPage({super.key});

  /// Answers describe how the app actually works; keep them in step with it.
  static const List<(String, String)> _faq = [
    (
      'How is my readiness score calculated?',
      'It is the average of your latest score in each skill category of the '
          'initial test. Retake the test from the Readiness Center at any time '
          'to update it.',
    ),
    (
      'What does the AI see when I upload a file?',
      'Files are read on your device. Contact details, API keys, passwords '
          'and other secrets are masked before the text is sent to the AI '
          'service (Groq). The file itself is never uploaded or stored: only '
          'its name and the review result are saved to your account.',
    ),
    (
      'Who can see my data?',
      'Your profile, test results, project reviews and simulation chats are '
          'stored under your own account. The database rules let only your '
          'signed-in account read or change them.',
    ),
    (
      'How does Code Review work?',
      'Open Development Hub, switch to the Code Review tab, choose a source '
          'file and tap Review My Code. The AI lists critical issues, warnings, '
          'insights and good practices with line numbers and suggested fixes. '
          'Nothing from a code review is stored.',
    ),
    (
      'Why did an AI feature fail?',
      'AI features share a daily request limit. If a review or simulation '
          'reply fails, wait a moment and try again. The app never shows a '
          'made-up result in its place.',
    ),
    (
      'I forgot my password. What do I do?',
      'On the sign-in screen tap Forgot Password to get a reset link by email. '
          'When signed in, you can change it in Profile > Password & Security.',
    ),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        backgroundColor: Theme.of(context).scaffoldBackgroundColor,
        elevation: 0,
        leading: IconButton(
          icon: Icon(
            Icons.arrow_back_ios,
            color: Theme.of(context).colorScheme.onSurface,
            size: 20,
          ),
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: Text(
          'Help & Support',
          style: TextStyle(
            color: Theme.of(context).colorScheme.onSurface,
            fontSize: 20,
            fontWeight: FontWeight.bold,
          ),
        ),
        centerTitle: true,
      ),
      body: Column(
        children: [
          Text(
            'Get help with using Proxima',
            style: AppTextStyles.bodyMedium.copyWith(color: Theme.of(context).colorScheme.onSurface.withOpacity(0.4)),
          ),
          const SizedBox(height: 16),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.symmetric(
                horizontal: 24.0,
                vertical: 8.0,
              ),
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 8, bottom: 4),
                  child: Text(
                    'Frequently Asked Questions',
                    style: AppTextStyles.bodyLarge.copyWith(
                      fontWeight: FontWeight.bold,
                      color: Theme.of(context).colorScheme.onSurface,
                    ),
                  ),
                ),
                for (final (question, answer) in _faq) ...[
                  _ExpandableSupportTile(title: question, content: answer),
                  Divider(height: 1, color: Theme.of(context).dividerColor),
                ],
                const SizedBox(height: 16),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(
                    Icons.description_outlined,
                    color: Theme.of(context).colorScheme.onSurface.withOpacity(0.7),
                  ),
                  title: Text(
                    'Terms & Conditions',
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.onSurface,
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  subtitle: Text(
                    'How Proxima handles your account and data',
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.onSurface.withOpacity(0.6),
                      fontSize: 12,
                    ),
                  ),
                  trailing: Icon(
                    Icons.arrow_forward_ios,
                    color: Theme.of(context).colorScheme.onSurface.withOpacity(0.4),
                    size: 16,
                  ),
                  onTap: () => context.push('/terms'),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ExpandableSupportTile extends StatefulWidget {
  final String title;
  final String content;

  const _ExpandableSupportTile({
    required this.title,
    required this.content,
  });

  @override
  State<_ExpandableSupportTile> createState() => _ExpandableSupportTileState();
}

class _ExpandableSupportTileState extends State<_ExpandableSupportTile>
    with SingleTickerProviderStateMixin {
  bool _isExpanded = false;
  late final AnimationController _controller;
  late final Animation<double> _expandAnimation;
  late final Animation<double> _rotationAnimation;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      duration: const Duration(milliseconds: 250),
      vsync: this,
    );
    _expandAnimation = CurvedAnimation(
      parent: _controller,
      curve: Curves.easeInOut,
    );
    _rotationAnimation = Tween<double>(
      begin: 0.0,
      end: 0.25,
    ).animate(CurvedAnimation(parent: _controller, curve: Curves.easeInOut));
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _toggle() {
    setState(() {
      _isExpanded = !_isExpanded;
      if (_isExpanded) {
        _controller.forward();
      } else {
        _controller.reverse();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: _toggle,
      splashColor: Colors.transparent,
      highlightColor: Colors.transparent,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 18.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    widget.title,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.onSurface,
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                RotationTransition(
                  turns: _rotationAnimation,
                  child: Icon(
                    Icons.arrow_forward_ios,
                    color: Theme.of(context).colorScheme.onSurface.withOpacity(0.4),
                    size: 16,
                  ),
                ),
              ],
            ),
            SizeTransition(
              sizeFactor: _expandAnimation,
              child: Padding(
                padding: const EdgeInsets.only(top: 14.0),
                child: Text(
                  widget.content,
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.onSurface.withOpacity(0.6),
                    fontSize: 13,
                    height: 1.5,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
