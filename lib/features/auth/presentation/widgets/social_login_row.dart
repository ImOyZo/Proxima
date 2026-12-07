import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../../core/services/api_service.dart';
import '../../../../core/theme/app_colors.dart';

class SocialLoginRow extends StatelessWidget {
  /// Whether this row is shown on the sign-up screen. Controls whether a
  /// first-time GitHub login is allowed to create a new account.
  final bool isSignUp;

  const SocialLoginRow({super.key, this.isSignUp = false});

  /// Providers without backend support (only Google + GitHub are wired) show a
  /// lightweight "coming soon" notice instead of a dead tap.
  void _showComingSoon(BuildContext context, String provider) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Text('$provider sign-in is coming soon')),
      );
  }

  @override
  Widget build(BuildContext context) {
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
              onTap: () => _showComingSoon(context, 'Facebook'),
            ),
            const SizedBox(width: 20),
            _SocialButton(
              svgAsset: 'assets/icons/google.svg',
              onTap: () async {
                final String redirectUri = kIsWeb
                    ? '${Uri.base.origin}/#/oauth-callback'
                    : 'wirapath://oauth-callback';
                final String queryParams = redirectUri.isNotEmpty
                    ? '?redirect_uri=${Uri.encodeComponent(redirectUri)}'
                    : '';
                final url = Uri.parse('${ApiService.frontendUrl}/google-login$queryParams');
                try {
                  await launchUrl(
                    url,
                    mode: kIsWeb ? LaunchMode.platformDefault : LaunchMode.externalApplication,
                  );
                } catch (e) {
                  debugPrint('Failed to launch Google OAuth: $e');
                }
              },
              iconSize: 24,
            ),
            const SizedBox(width: 20),
            _SocialButton(
              svgAsset: 'assets/icons/github.svg',
              onTap: () async {
                // Open the web GitHub-login entry point in the system browser.
                // After authenticating, /oauth-callback hands the session tokens
                // back to the app via the wirapath:// deep link (native) or the
                // hash-route callback (web).
                final String redirectUri = kIsWeb
                    ? '${Uri.base.origin}/#/oauth-callback'
                    : 'wirapath://oauth-callback';
                final url = Uri.parse(
                  '${ApiService.frontendUrl}/github-login'
                  '?is_signup=$isSignUp'
                  '&redirect_uri=${Uri.encodeComponent(redirectUri)}',
                );
                try {
                  await launchUrl(
                    url,
                    mode: kIsWeb ? LaunchMode.platformDefault : LaunchMode.externalApplication,
                  );
                } catch (e) {
                  debugPrint('Failed to launch GitHub OAuth: $e');
                }
              },
              iconSize: 24,
            ),
            const SizedBox(width: 20),
            _SocialButton(
              icon: Icons.apple,
              color: AppColors.apple,
              onTap: () => _showComingSoon(context, 'Apple'),
            ),
          ],
        ),
      ],
    );
  }
}

class _SocialButton extends StatelessWidget {
  final IconData? icon;
  final String? svgAsset;
  final Color? color;
  final VoidCallback onTap;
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
