import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';

const _channel = MethodChannel('carrot_stride/updates');
const _repo = 'martinkooom/carrot-stride-app';
typedef ApkUpdate = ({String version, Uri download});

List<int>? _versionParts(String version) {
  final match = RegExp(r'^v?(\d+)\.(\d+)\.(\d+)$').firstMatch(version);
  return match == null
      ? null
      : [for (var index = 1; index <= 3; index++) int.parse(match[index]!)];
}

ApkUpdate? parseApkUpdate(Map<String, Object?> release, String installed) {
  final tag = release['tag_name'];
  if (tag is! String ||
      release['draft'] == true ||
      release['prerelease'] == true)
    return null;
  final old = _versionParts(installed);
  final current = _versionParts(tag);
  if (old == null || current == null) return null;
  var comparison = 0;
  for (var index = 0; index < current.length && comparison == 0; index++) {
    comparison = current[index].compareTo(old[index]);
  }
  if (comparison <= 0) return null;
  final version = current.join('.');
  final name = 'Carrot-Stride-$version.apk';
  final url = Uri.https('github.com', '/$_repo/releases/download/$tag/$name');
  final assets = release['assets'];
  if (assets is! List ||
      !assets.any(
        (asset) =>
            asset is Map &&
            asset['name'] == name &&
            asset['state'] == 'uploaded' &&
            asset['browser_download_url'] == url.toString(),
      ))
    return null;
  return (version: version, download: url);
}

Future<ApkUpdate?> checkForApkUpdate() async {
  if (!Platform.isAndroid) return null;
  final installed = await _channel.invokeMethod<String>('version');
  if (installed == null) return null;
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 6);
  try {
    final request = await client.getUrl(
      Uri.https('api.github.com', '/repos/$_repo/releases/latest'),
    );
    request.followRedirects = false;
    request.headers.set(
      HttpHeaders.acceptHeader,
      'application/vnd.github+json',
    );
    final response = await request.close().timeout(const Duration(seconds: 8));
    if (response.statusCode != 200)
      throw StateError('GitHub update check is unavailable.');
    final body = await response
        .transform(utf8.decoder)
        .join()
        .timeout(const Duration(seconds: 8));
    return parseApkUpdate(jsonDecode(body) as Map<String, Object?>, installed);
  } finally {
    client.close(force: true);
  }
}

Future<void> openApkUpdate(ApkUpdate update) =>
    _channel.invokeMethod<void>('open', update.download.toString());
