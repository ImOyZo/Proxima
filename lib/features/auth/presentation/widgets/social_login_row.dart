import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:go_router/go_router.dart';
import '../../../../core/models/user_model.dart';
import '../../../../core/providers/user_provider.dart';
import '../../../../core/theme/app_colors.dart';

/// "Or continue with" row of social sign-in buttons.
///
/// Google and GitHub sign in through Firebase Auth inside the app. There is no
/// web page or deep link involved, so no session token ever passes through a
/// URL. The same buttons work for sign-in and sign-up: a first sign-in creates
/// the account.
class SocialLoginRow extends ConsumerStatefulWidget {
  /// Whether this row is shown on the sign-up screen (only changes the wording
  /// of the success message).
  final bool isSignUp;

  const SocialLoginRow({super.key, this.isSignUp = false});

  @override
  ConsumerState<SocialLoginRow> createState() => _SocialLoginRowState();
}

class _SocialLoginRowState extends ConsumerState<SocialLoginRow> {
  bool _busy = false;

  void _showComingSoon(String provider) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Text('$provider sign-in is coming soon')),
      );
  }

  Future<void> _signIn(
    Future<Map<String, dynamic>> Function() signInMethod,
  ) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final res = await signInMethod();
      final userData = Map<String, dynamic>.from(res['result']['user'] as Map);
      final user = UserModel.fromMap(userData, userData['id'].toString());
      ref.read(userProfileProvider.notifier).setUser(user);

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(widget.isSignUp
              ? 'Account ready! Welcome to Proxima.'
              : 'Signed in successfully! Welcome back.'),
          backgroundColor: AppColors.success,
        ),
      );
      context.go(user.hasCompletedAssessment ? '/home' : '/assessment');
    } catch (e) {
      if (!mounted) return;
      final message = e.toString().replaceFirst('Exception: ', '');
      if (message == 'Sign-in was cancelled.') return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(content: Text(message), backgroundColor: AppColors.error),
        );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final api = ref.read(apiServiceProvider);
    return Column(
      children: [
        // Divider with "Or Continue With"
        Row(
          children: [
            Expanded(child: Divider(color: Theme.of(context).dividerColor)),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Text(
                'Or Continue With',
                style: TextStyle(
                  fontSize: 13,
                  color: Theme.of(context).colorScheme.onSurface.withOpacity(0.4),
                  fontWeight: FontWeight.w400,
                ),
              ),
            ),
            Expanded(child: Divider(color: Theme.of(context).dividerColor)),
          ],
        ),
        const SizedBox(height: 24),
        // Social Icons Row
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            _SocialButton(
              icon: Icons.facebook,
              color: AppColors.facebook,
              onTap: _busy ? null : () => _showComingSoon('Facebook'),
            ),
            const SizedBox(width: 20),
            _SocialButton(
              svgAsset: 'assets/icons/google.svg',
              onTap: _busy ? null : () => _signIn(api.signInWithGoogle),
              iconSize: 24,
            ),
            const SizedBox(width: 20),
            _SocialButton(
              svgAsset: 'assets/icons/github.svg',
              onTap: _busy ? null : () => _signIn(api.signInWithGithub),
              iconSize: 24,
            ),
            const SizedBox(width: 20),
            _SocialButton(
              icon: Icons.apple,
              color: AppColors.apple,
              onTap: _busy ? null : () => _showComingSoon('Apple'),
            ),
          ],
        ),
        if (_busy) ...[
          const SizedBox(height: 16),
          const SizedBox(
            width: 20,
            height: 20,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
        ],
      ],
    );
  }
}

class _SocialButton extends StatelessWidget {
  final IconData? icon;
  final String? svgAsset;
  final Color? color;
  final VoidCallback? onTap;
  final double iconSize;

  const _SocialButton({
    this.icon,
    this.svgAsset,
    this.color,
    required this.onTap,
    this.iconSize = 28,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        width: 56,
        height: 56,
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Center(
          child: svgAsset != null
              ? SvgPicture.asset(
                  svgAsset!,
                  width: iconSize,
                  height: iconSize,
                  colorFilter: svgAsset!.contains('github')
                      ? ColorFilter.mode(
                          Theme.of(context).colorScheme.onSurface,
                          BlendMode.srcIn,
                        )
                      : null,
                )
              : Icon(
                  icon,
                  color: color,
                  size: iconSize,
                ),
        ),
      ),
    );
  }
}
