import 'dart:io';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Android notification small icon regression checks', () {
    test('main.dart configures drawable/ic_stat_sonora', () {
      final mainFile = File('lib/main.dart');
      expect(mainFile.existsSync(), isTrue);

      final content = mainFile.readAsStringSync();
      expect(
        content,
        contains("androidNotificationIcon: 'drawable/ic_stat_sonora'"),
      );
    });

    test('ic_stat_sonora.xml exists and is a monochrome 24dp vector icon', () {
      final iconFile = File(
        'android/app/src/main/res/drawable/ic_stat_sonora.xml',
      );
      expect(iconFile.existsSync(), isTrue);

      final xml = iconFile.readAsStringSync();
      expect(xml, contains('<vector'));
      expect(xml, contains('android:width="24dp"'));
      expect(xml, contains('android:height="24dp"'));
      expect(xml, contains('android:viewportWidth="24"'));
      expect(xml, contains('android:viewportHeight="24"'));
      expect(
        xml.contains('android:tint="#FFFFFF"') ||
            xml.contains('android:fillColor="#FFFFFFFF"'),
        isTrue,
      );
    });

    test(
      'keep.xml preserves ic_stat_sonora when resource shrinking is enabled',
      () {
        final gradleFile = File('android/app/build.gradle.kts');
        expect(gradleFile.existsSync(), isTrue);

        final gradleContent = gradleFile.readAsStringSync();
        final shrinksResources = RegExp(
          r'isShrinkResources\s*=\s*true',
        ).hasMatch(gradleContent);

        if (shrinksResources) {
          final keepFile = File('android/app/src/main/res/raw/keep.xml');
          expect(
            keepFile.existsSync(),
            isTrue,
            reason:
                'res/raw/keep.xml is required when isShrinkResources = true so dynamically-resolved notification icons are not stripped.',
          );

          final keepXml = keepFile.readAsStringSync();
          expect(keepXml, contains('tools:keep='));
          expect(keepXml, contains('@drawable/ic_stat_sonora'));
          expect(keepXml, contains('@drawable/audio_service_*'));
        }
      },
    );
  });
}
