// Purpose: Regression tests for launcher icons + web icons use pink pig on green app-icon background.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('launcher icons + web icons use pink pig on green app-icon background', () {
    const green = '#2E7D32';
    const oldPinkBackground = '#F48FB1';
    final root = Directory.current;
    final pubspec = File('${root.path}/pubspec.yaml').readAsStringSync();
    final launcherIcons = pubspec.substring(
      pubspec.indexOf('flutter_launcher_icons:'),
    );

    expect(launcherIcons, contains('adaptive_icon_background: "$green"'));
    expect(launcherIcons, contains('background_color: "$green"'));
    expect(launcherIcons, contains('theme_color: "$green"'));
    expect(launcherIcons, contains('image_path: "assets/icon/app_icon.png"'));
    expect(
      launcherIcons,
      contains(
        'adaptive_icon_foreground: "assets/icon/app_icon_foreground.png"',
      ),
    );
    expect(
      launcherIcons,
      isNot(contains('adaptive_icon_background: "$oldPinkBackground"')),
    );

    final webManifest = File('${root.path}/web/manifest.json')
        .readAsStringSync();
    expect(webManifest, contains('"background_color": "$green"'));
    expect(webManifest, contains('"theme_color": "$green"'));
    expect(webManifest, contains('"name": "Agri Planner"'));
    expect(
      webManifest,
      isNot(contains('"background_color": "$oldPinkBackground"')),
    );

    final indexHtml = File('${root.path}/web/index.html').readAsStringSync();
    expect(indexHtml, contains('name="theme-color" content="$green"'));
    expect(
      indexHtml,
      isNot(contains('name="theme-color" content="$oldPinkBackground"')),
    );

    final androidBackground = File(
      '${root.path}/android/app/src/main/res/values/colors.xml',
    ).readAsStringSync();
    expect(
      androidBackground,
      contains('<color name="ic_launcher_background">$green</color>'),
    );
    expect(androidBackground, isNot(contains(oldPinkBackground)));

    // Source + generated launcher artifacts are checked pixel-wise in the
    // shipping verification; source `HogIcon` pig pink is not background pink.
    expect(File('${root.path}/assets/icon/app_icon.png').existsSync(), isTrue);
    expect(
      File('${root.path}/assets/icon/app_icon_foreground.png').existsSync(),
      isTrue,
    );
    expect(File('${root.path}/web/icons/Icon-192.png').existsSync(), isTrue);
    expect(File('${root.path}/web/icons/Icon-512.png').existsSync(), isTrue);
    expect(
      File('${root.path}/web/icons/Icon-maskable-192.png').existsSync(),
      isTrue,
    );
    expect(
      File('${root.path}/web/icons/Icon-maskable-512.png').existsSync(),
      isTrue,
    );
  });
}
