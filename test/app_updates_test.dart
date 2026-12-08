import 'package:carrot_stride/app_updates.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const url =
      'https://github.com/martinkooom/carrot-stride-app/releases/download/v1.10.0/Carrot-Stride-1.10.0.apk';
  final release = {
    'tag_name': 'v1.10.0',
    'assets': [
      {
        'name': 'Carrot-Stride-1.10.0.apk',
        'state': 'uploaded',
        'browser_download_url': url,
      },
    ],
  };
  test('update check uses numeric versions and ignores current releases', () {
    expect(parseApkUpdate(release, '1.9.9')?.download.toString(), url);
    expect(parseApkUpdate(release, '1.10.0'), isNull);
    expect(parseApkUpdate(release, '1.11.0'), isNull);
  });
  test('update check ignores prereleases and unexpected download hosts', () {
    expect(parseApkUpdate({...release, 'prerelease': true}, '1.9.9'), isNull);
    expect(
      parseApkUpdate({
        ...release,
        'assets': [
          {
            'name': 'Carrot-Stride-1.10.0.apk',
            'state': 'uploaded',
            'browser_download_url': url.replaceFirst(
              'github.com',
              'example.com',
            ),
          },
        ],
      }, '1.9.9'),
      isNull,
    );
  });
}
