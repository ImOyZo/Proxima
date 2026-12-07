/// App-wide identity shown in the UI.
class AppInfo {
  AppInfo._();

  static const String name = 'Proxima';

  /// Shown on the Help & Support and Terms pages. Placeholder on a reserved
  /// domain (RFC 2606) so mail can never reach a stranger: replace it with an
  /// address you own before publishing the app.
  static const String supportEmail = 'support@proxima.example';
}
