/// Application-wide constants for SONORA.
abstract final class AppConstants {
  static const String appName = 'SONORA';
  static const String appVersion = '1.0.2';
  static const int appBuildNumber = 3;
  static const String appTagline = 'High-Resolution Offline Audio';
  static const String githubOwner = 'MrhRafi3';
  static const String githubRepo = 'SONORA';
  static const String githubRepoUrl = 'https://github.com/MrhRafi3/SONORA';

  // Supported Audio Extensions
  static const List<String> supportedAudioExtensions = [
    'mp3',
    'flac',
    'wav',
    'm4a',
    'aac',
    'ogg',
    'opus',
  ];

  // Database
  static const String databaseName = 'sonora.db';
  static const int databaseSchemaVersion = 1;
}
