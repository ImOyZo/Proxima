import 'package:flutter/material.dart';
import '../../../../core/theme/app_colors.dart';

/// A completed mini project on the profile: its skills, level, submission
/// date and AI review score (or that it hasn't been reviewed yet).
class CompetitionCard extends StatelessWidget {
  final String title;
  final String skills;
  final String level;
  final String date;
  final String statusText;
  final bool reviewed;

  const CompetitionCard({
    super.key,
    required this.title,
    required this.skills,
    required this.level,
    required this.date,
    required this.statusText,
    required this.reviewed,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bgColor = isDark ? const Color(0xFF2C2216) : const Color(0xFFFFF9D2);
    final iconBgColor = isDark ? const Color(0xFF4E3B1B) : const Color(0xFFFFE066);
    final muted = Theme.of(context).colorScheme.onSurface.withOpacity(0.4);

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: iconBgColor,
              shape: BoxShape.circle,
            ),
            child: Icon(
              Icons.emoji_events_outlined,
              color: Theme.of(context).colorScheme.onSurface,
              size: 20,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.onSurface,
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                if (skills.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    skills,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.onSurface.withOpacity(0.6),
                      fontSize: 10,
                    ),
                  ),
                ],
                const SizedBox(height: 4),
                Wrap(
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      level,
                      style: const TextStyle(
                        color: AppColors.primaryBlue,
                        fontSize: 10,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    Text(' • ', style: TextStyle(color: muted, fontSize: 10)),
                    Text(date, style: TextStyle(color: muted, fontSize: 10)),
                    Text(' • ', style: TextStyle(color: muted, fontSize: 10)),
                    Text(
                      statusText,
                      style: TextStyle(
                        color: reviewed ? AppColors.success : muted,
                        fontSize: 10,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
