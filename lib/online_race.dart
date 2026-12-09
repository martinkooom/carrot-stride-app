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
  String? nickname,
  String? umaId,
  String style,
  bool apple,
  bool room,
  int meters,
});
typedef OnlineRunner = ({
  String name,
  String? nickname,
  String? umaId,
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
  bool cancelled,
});

class OnlineSave {
  OnlineSave(this.db);
  final Database db;

  static Future<OnlineSave> open() async => OnlineSave(
    await openDatabase(
      path.join(await getDatabasesPath(), 'stride-online.db'),
      version: 2,
      onCreate: (db, _) => db.execute(
        'CREATE TABLE OnlineSave (id INTEGER PRIMARY KEY, server TEXT, entry TEXT, nickname TEXT)',
      ),
      onUpgrade: (db, _, _) =>
          db.execute('ALTER TABLE OnlineSave ADD COLUMN nickname TEXT'),
    ),
  );

  Future<({String server, OnlineEntry? entry, String? nickname})> load() async {
    final rows = await db.query('OnlineSave');
    if (rows.isEmpty)
      return (server: configuredServer, entry: null, nickname: null);
    final row = rows.single;
    final entry = row['entry'] as String?;
    final data = entry == null
        ? null
        : jsonDecode(entry) as Map<String, dynamic>;
    return (
      server: row['server'] as String? ?? configuredServer,
      nickname: row['nickname'] as String?,
      entry: data == null
          ? null
          : (
              code: data['code'] as String,
              token: data['token'] as String,
              action: data['action'] as String,
              name: data['name'] as String,
              nickname: data['nickname'] as String?,
              umaId: data['umaId'] as String?,
              style: data['style'] as String,
              apple: data['apple'] as bool? ?? false,
              room: data['room'] == true,
              meters: data['meters'] as int? ?? 1600,
            ),
    );
  }

  Future<void> put(String server, OnlineEntry? entry, String nickname) =>
      db.insert('OnlineSave', {
        'id': 1,
        'server': server,
        'nickname': nickname,
        'entry': entry == null
            ? null
            : jsonEncode({
                'code': entry.code,
                'token': entry.token,
                'action': entry.action,
                'name': entry.name,
                'nickname': entry.nickname,
                'umaId': entry.umaId,
                'style': entry.style,
                'apple': entry.apple,
                'room': entry.room,
                'meters': entry.meters,
              }),
      }, conflictAlgorithm: ConflictAlgorithm.replace);
}

class OnlineRaceApi {
  Future<OnlineResult> send(
    Uri server,
    OnlineEntry entry, {
    String? action,
  }) async {
    final operation = action ?? entry.action;
    final endpoint = entry.room ? 'rooms' : 'races';
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 8);
    try {
      final request = await client.postUrl(
        server.replace(path: '/api/$endpoint/$operation'),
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
          if (operation == 'create' || operation == 'join') ...{
            'name': entry.name,
            'nickname': entry.nickname,
            'umaId': entry.umaId,
            'style': entry.style,
            'apple': entry.apple,
            if (operation == 'create') 'meters': entry.meters,
          },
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
          entry.room && data['error'] == 'Route not found.'
              ? 'Race rooms are unavailable on this server.'
              : data['error'] as String? ?? 'Request failed.',
          status: response.statusCode,
        );
      OnlineRunner runner(Map<String, dynamic> info) => (
        name: info['name'] as String,
        nickname: info['nickname'] as String?,
        umaId: info['umaId'] as String?,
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
        cancelled: data['cancelled'] == true,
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
