import 'dart:io';

import 'package:bilisten/src/core/constants/app_info.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('AppInfo 版本号与 pubspec.yaml version 保持一致（x.y.z+n）', () {
    final pubspec = File('pubspec.yaml').readAsStringSync();
    final match = RegExp(
      r'^version:\s*([0-9]+\.[0-9]+\.[0-9]+)(?:\+([0-9]+))?\s*$',
      multiLine: true,
    ).firstMatch(pubspec);
    expect(match, isNotNull, reason: 'pubspec.yaml 缺少合法 version: x.y.z+n 字段');

    final versionName = match!.group(1)!;
    final buildNumber = match.group(2) ?? '';

    expect(AppInfo.appName, 'BiListen');
    expect(
      AppInfo.version,
      versionName,
      reason: 'AppInfo.version 与 pubspec.yaml versionName 不一致',
    );
    expect(
      AppInfo.buildNumber,
      buildNumber,
      reason: 'AppInfo.buildNumber 与 pubspec.yaml 构建号不一致',
    );
    expect(
      AppInfo.fullVersion,
      buildNumber.isEmpty ? versionName : '$versionName ($buildNumber)',
    );
  });
}
