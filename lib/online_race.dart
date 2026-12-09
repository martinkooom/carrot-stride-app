import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:path/path.dart' as path;
import 'package:sqflite/sqflite.dart';

const onlineStyles = {
  'front': 'Front runner',
  'steady': 'Steady pace',
  'closer': 'Late closer',
};
const _alphabet = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
const configuredServer = String.fromEnvironment(
  'CARROT_SERVER',
  defaultValue: 'https://carrot-stride.carrot-stride-races-257b32.workers.dev',
);

String makeInviteCode() {
  final rng = Random.secure();
  return List.generate(
    10,
    (_) => _alphabet[rng.nextInt(_alphabet.length)],
  ).join();
}

String makeAccessToken() {
  final rng = Random.secure();
  return List.generate(
    32,
    (_) => rng.nextInt(256).toRadixString(16).padLeft(2, '0'),
  ).join();
}

Uri? onlineServer(String input) {
  final uri = Uri.tryParse(input.trim());
  if (uri == null ||
      uri.scheme != 'https' ||
      uri.host.isEmpty ||
      uri.userInfo.isNotEmpty ||
      uri.hasQuery ||
      uri.hasFragment ||
      (uri.path.isNotEmpty && uri.path != '/'))
    return null;
  return uri;
}

typedef OnlineEntry = ({
  String code,
  String token,
  String action,
  String name,
  String style,
  bool apple,
  int meters,
});
typedef OnlineRunner = ({
  String name,
  String style,
  int? milliseconds,
  bool apple,
});
typedef OnlineResult = ({
  String role,
  int meters,
  OnlineRunner host,
  OnlineRunner? guest,
  String? winner,
});

class OnlineSave {
  OnlineSave(this.db);
  final Database db;

  static Future<OnlineSave> open() async => OnlineSave(
    await openDatabase(
      path.join(await getDatabasesPath(), 'stride-online.db'),
      version: 1,
      onCreate: (db, _) => db.execute(
        'CREATE TABLE OnlineSave (id INTEGER PRIMARY KEY, server TEXT, entry TEXT)',
      ),
    ),
  );

  Future<({String server, OnlineEntry? entry})> load() async {
    final rows = await db.query('OnlineSave');
    if (rows.isEmpty) return (server: configuredServer, entry: null);
    final row = rows.single;
    final entry = row['entry'] as String?;
    final data = entry == null
        ? null
        : jsonDecode(entry) as Map<String, dynamic>;
    return (
      server: row['server'] as String? ?? configuredServer,
      entry: data == null
          ? null
          : (
              code: data['code'] as String,
              token: data['token'] as String,
              action: data['action'] as String,
              name: data['name'] as String,
              style: data['style'] as String,
              apple: data['apple'] as bool? ?? false,
              meters: data['meters'] as int? ?? 1600,
            ),
    );
  }

  Future<void> put(String server, OnlineEntry? entry) =>
      db.insert('OnlineSave', {
        'id': 1,
        'server': server,
        'entry': entry == null
            ? null
            : jsonEncode({
                'code': entry.code,
                'token': entry.token,
                'action': entry.action,
                'name': entry.name,
                'style': entry.style,
                'apple': entry.apple,
                'meters': entry.meters,
              }),
      }, conflictAlgorithm: ConflictAlgorithm.replace);
}

class OnlineRaceApi {
  Future<OnlineResult> send(Uri server, OnlineEntry entry) async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 8);
    try {
      final request = await client.postUrl(
        server.replace(path: '/api/races/${entry.action}'),
      );
      request.followRedirects = false;
      request.headers.contentType = ContentType.json;
      request.headers.set(
        HttpHeaders.authorizationHeader,
        'Bearer ${entry.token}',
      );
      request.write(
        jsonEncode({
          'code': entry.code,
          'name': entry.name,
          'style': entry.style,
          'apple': entry.apple,
          if (entry.action == 'create') 'meters': entry.meters,
        }),
      );
      final response = await request.close().timeout(
        const Duration(seconds: 12),
      );
      final body = await response
          .transform(utf8.decoder)
          .join()
          .timeout(const Duration(seconds: 8));
      final data = jsonDecode(body) as Map<String, dynamic>;
      if (response.statusCode != 200)
        throw OnlineRaceError(
          data['error'] as String? ?? 'Request failed.',
          status: response.statusCode,
        );
      OnlineRunner runner(Map<String, dynamic> info) => (
        name: info['name'] as String,
        style: info['style'] as String,
        milliseconds: info['milliseconds'] as int?,
        apple: info['apple'] as bool? ?? false,
      );
      return (
        role: data['role'] as String,
        meters: data['meters'] as int? ?? 1600,
        host: runner(data['host'] as Map<String, dynamic>),
        guest: data['guest'] == null
            ? null
            : runner(data['guest'] as Map<String, dynamic>),
        winner: data['winner'] as String?,
      );
    } on OnlineRaceError {
      rethrow;
    } catch (_) {
      throw const OnlineRaceError(
        'The race server couldn’t be reached. Check the address and try again.',
      );
    } finally {
      client.close(force: true);
    }
  }
}

class OnlineRaceError implements Exception {
  const OnlineRaceError(this.message, {this.status});
  final String message;
  final int? status;
  @override
  String toString() => message;
}
