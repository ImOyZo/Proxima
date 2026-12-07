import 'package:flutter/material.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_text_styles.dart';

class NotificationsPage extends StatefulWidget {
  const NotificationsPage({super.key});

  @override
  State<NotificationsPage> createState() => _NotificationsPageState();
}

class _NotificationsPageState extends State<NotificationsPage> {
  bool _projectUpdates = true;
  bool _skillProgress = true;
  bool _newSimulations = true;
  bool _codeReviewResults = true;
  bool _achievementUnlocked = true;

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
          'Notifications',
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
          // Subtitle
          Text(
            'Choose what notifications you receive',
            style: AppTextStyles.bodyMedium.copyWith(
              color: Theme.of(context).colorScheme.onSurface.withOpacity(0.4),
            ),
          ),
          const SizedBox(height: 8),

          // Notification items
          Expanded(
            child: ListView(
              padding:
                  const EdgeInsets.symmetric(horizontal: 24.0, vertical: 16.0),
              children: [
                _buildNotificationTile(
                  title: 'Project updates',
                  subtitle: 'Get notified when project have new content',
                  value: _projectUpdates,
                  onChanged: (val) =>
                      setState(() => _projectUpdates = val),
                ),
                Divider(height: 1, color: Theme.of(context).dividerColor),
                _buildNotificationTile(
                  title: 'Skill Progress',
                  subtitle: 'Weekly summary of your skill improvements',
                  value: _skillProgress,
                  onChanged: (val) =>
                      setState(() => _skillProgress = val),
                ),
                Divider(height: 1, color: Theme.of(context).dividerColor),
                _buildNotificationTile(
                  title: 'New Simulations',
                  subtitle: 'New career simulation scenarios available',
                  value: _newSimulations,
                  onChanged: (val) =>
                      setState(() => _newSimulations = val),
                ),
                Divider(height: 1, color: Theme.of(context).dividerColor),
                _buildNotificationTile(
                  title: 'Code Review Results',
                  subtitle: 'When AI completes your code review',
                  value: _codeReviewResults,
                  onChanged: (val) =>
                      setState(() => _codeReviewResults = val),
                ),
                Divider(height: 1, color: Theme.of(context).dividerColor),
                _buildNotificationTile(
                  title: 'Achievement Unlocked',
                  subtitle: 'When you earn a new badge',
                  value: _achievementUnlocked,
                  onChanged: (val) =>
                      setState(() => _achievementUnlocked = val),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildNotificationTile({
    required String title,
    required String subtitle,
    required bool value,
    required ValueChanged<bool> onChanged,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 14.0),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.onSurface,
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  subtitle,
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.onSurface.withOpacity(0.6),
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Switch(
            value: value,
            onChanged: onChanged,
            activeThumbColor: Colors.white,
            activeTrackColor: AppColors.primaryBlue,
            inactiveThumbColor: Colors.white,
            inactiveTrackColor: Theme.of(context).dividerColor,
            trackOutlineColor: WidgetStateProperty.resolveWith(
              (states) => Colors.transparent,
            ),
          ),
        ],
      ),
    );
  }
}
