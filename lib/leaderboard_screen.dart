import 'dart:convert';
import 'dart:io';

// Keep compatibility with Flutter releases before Material moved packages.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:sqflite/sqflite.dart';

import 'online_race.dart';
import 'rules.dart';
import 'store.dart';
import 'stride_ui.dart';

class LeaderboardScreen extends StatefulWidget {
  const LeaderboardScreen({
    super.key,
    required this.store,
    required this.steps,
    required this.bestUma,
  });

  final GameStore store;
  final int steps;
  final ({String name, int level, int power, Map<String, int> stats}) bestUma;

  @override
  State<LeaderboardScreen> createState() => _LeaderboardScreenState();
}

class _LeaderboardScreenState extends State<LeaderboardScreen> {
  final _name = TextEditingController();
  List<Map<String, Object?>> _entries = [];
  String? _token, _error, _notice;
  bool _power = false, _busy = false;

  @override
  void initState() {
    super.initState();
    _work(() async {
      final profiles = await widget.store.db.query('LeaderboardProfile');
      if (!mounted) return;
      if (profiles.isNotEmpty) {
        _token = profiles.single['token'] as String;
        _name.text = profiles.single['nickname'] as String;
      }
      await _refresh();
    });
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<Map<String, Object?>> _request(
    String method, {
    Map<String, Object>? entry,
  }) async {
    final server = onlineServer(configuredServer);
    if (server == null)
      throw StateError('The leaderboard server is unavailable.');
    final uri = server.replace(
      path: '/api/leaderboard',
      queryParameters: method == 'GET'
          ? {'sort': _power ? 'power' : 'steps'}
          : null,
    );
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 6);
    try {
      final request = await client.openUrl(method, uri);
      request.followRedirects = false;
      if (method != 'GET') {
        request.headers.set(HttpHeaders.authorizationHeader, 'Bearer $_token');
      }
      if (entry != null) {
        request.headers.contentType = ContentType.json;
        request.write(jsonEncode(entry));
      }
      final response = await request.close().timeout(
        const Duration(seconds: 10),
      );
      if (response.statusCode == 404 || response.statusCode >= 500) {
        throw StateError('The leaderboard is temporarily unavailable.');
      }
      final raw = await response
          .transform(utf8.decoder)
          .join()
          .timeout(const Duration(seconds: 8));
      final data = jsonDecode(raw) as Map<String, Object?>;
      if (response.statusCode != 200) {
        throw StateError(
          data['error'] as String? ?? 'Leaderboard request failed.',
        );
      }
      return data;
    } finally {
      client.close(force: true);
    }
  }

  Future<void> _work(Future<void> Function() action) async {
    if (_busy || !mounted) return;
    setState(() {
      _busy = true;
      _error = null;
      _notice = null;
    });
    try {
      await action();
    } catch (error) {
      _error = error is StateError
          ? error.message.toString()
          : 'Could not reach the leaderboard. Try again.';
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _refresh() async {
    final data = await _request('GET');
    _entries = (data['entries'] as List).cast<Map<String, Object?>>();
  }

  Future<void> _publish() async {
    final name = _name.text.trim();
    if (name.isEmpty) throw StateError('Enter a public nickname first.');
    final token = _token ?? makeAccessToken();
    await widget.store.db.insert('LeaderboardProfile', {
      'id': 1,
      'token': token,
      'nickname': name,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
    _token = token;
    await _request(
      'PUT',
      entry: {
        'nickname': name,
        'lifetime_steps': widget.steps,
        'uma_name': widget.bestUma.name,
        'uma_level': widget.bestUma.level,
        'uma_power': widget.bestUma.power,
        'uma_stats': widget.bestUma.stats,
      },
    );
    await _refresh();
    _notice = 'Score published.';
  }

  Future<void> _remove() async {
    await _request('DELETE');
    await widget.store.db.delete('LeaderboardProfile');
    _token = null;
    if (mounted) _name.clear();
    await _refresh();
    _notice = 'Your public score was removed.';
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Leaderboard'),
      actions: [
        IconButton(
          tooltip: 'Refresh rankings',
          onPressed: _busy ? null : () => _work(_refresh),
          icon: const Icon(Icons.refresh),
        ),
      ],
    ),
    body: ListView(
      padding: const EdgeInsets.all(16),
      children: [
        StrideTabs(
          options: const {false: 'Lifetime steps', true: 'Best Uma'},
          icons: const {
            false: Icons.directions_walk,
            true: Icons.emoji_events_outlined,
          },
          selected: _power,
          onChanged: (value) => _work(() async {
            _power = value;
            _entries = [];
            await _refresh();
          }),
        ),
        const SizedBox(height: 12),
        if (_busy) const LinearProgressIndicator(),
        if (_error != null) ListTile(title: Text(_error!)),
        if (_notice != null) ListTile(title: Text(_notice!)),
        Card(
          child: ExpansionTile(
            title: const Text('Share your score'),
            subtitle: Text(
              '${strideNumber(widget.steps)} steps · ${widget.bestUma.name} · ${strideNumber(widget.bestUma.power)} power',
            ),
            childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
            children: [
              const Text(
                'Publishing shares your nickname, lifetime steps, and your best Uma’s level, power, and stats. Rankings use player-reported totals.',
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _name,
                enabled: !_busy,
                maxLength: 32,
                decoration: const InputDecoration(
                  labelText: 'Public nickname',
                  prefixIcon: Icon(Icons.person_outline),
                ),
              ),
              Wrap(
                spacing: 8,
                children: [
                  FilledButton.icon(
                    icon: const Icon(Icons.cloud_upload_outlined, size: 18),
                    onPressed: _busy ? null : () => _work(_publish),
                    label: Text(
                      _token == null ? 'Publish score' : 'Update score',
                    ),
                  ),
                  if (_token != null)
                    TextButton.icon(
                      icon: const Icon(Icons.delete_outline, size: 18),
                      onPressed: _busy ? null : () => _work(_remove),
                      label: const Text('Remove score'),
                    ),
                ],
              ),
            ],
          ),
        ),
        if (_entries.isEmpty && !_busy && _error == null)
          const Padding(
            padding: EdgeInsets.all(12),
            child: Text('No scores yet.'),
          ),
        if (_entries.isNotEmpty)
          Card(
            child: Column(
              children: [
                for (final (index, row) in _entries.indexed) ...[
                  if (index > 0)
                    const Divider(height: 1, indent: 16, endIndent: 16),
                  ListTile(
                    leading: StridePill('#${index + 1}'),
                    title: Text(row['nickname'] as String),
                    subtitle: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('${row['uma_name']} · Level ${row['uma_level']}'),
                        if (_power)
                          if (row['uma_stats'] case final Map stats)
                            Wrap(
                              spacing: 8,
                              children: [
                                for (final stat in statKeys)
                                  Text('${stat.toUpperCase()} ${stats[stat]}'),
                              ],
                            )
                          else
                            const Text(
                              'Stats appear after the player updates their score.',
                            ),
                      ],
                    ),
                    trailing: Text(
                      strideNumber(
                        row[_power ? 'uma_power' : 'lifetime_steps'] as int,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
      ],
    ),
  );
}
