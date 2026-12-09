// Keep compatibility with Flutter releases before Material moved packages.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'garden.dart';
import 'online_race.dart';
import 'skills.dart';
import 'store.dart';
import 'stride_ui.dart';

class OnlineRaceScreen extends StatefulWidget {
  const OnlineRaceScreen({
    super.key,
    required this.umaName,
    required this.store,
  });
  final String umaName;
  final GameStore store;

  @override
  State<OnlineRaceScreen> createState() => _OnlineRaceScreenState();
}

class _OnlineRaceScreenState extends State<OnlineRaceScreen> {
  final _server = TextEditingController();
  final _code = TextEditingController();
  final _api = OnlineRaceApi();
  OnlineSave? _save;
  OnlineEntry? _entry;
  OnlineResult? _result;
  String _style = 'steady';
  RaceDistance _distance = RaceDistance.mile;
  String? _error;
  bool _busy = false;
  bool _apple = false;
  bool _joining = false;
  int _apples = 0;

  @override
  void initState() {
    super.initState();
    _work(() async {
      final save = await OnlineSave.open();
      final saved = await save.load();
      if (!mounted) return;
      _save = save;
      _server.text = saved.server;
      _entry = saved.entry;
      await _refreshApples();
      if (_entry != null) await _send();
    });
  }

  @override
  void dispose() {
    _server.dispose();
    _code.dispose();
    super.dispose();
  }

  Future<void> _work(Future<void> Function() action) async {
    if (_busy || !mounted) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await action();
    } catch (error) {
      _error = error.toString();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Uri _address() =>
      onlineServer(_server.text) ??
      (throw const OnlineRaceError(
        'Enter the HTTPS address of the race server.',
      ));

  Future<void> _begin(String action) async {
    final uri = _address();
    final code = action == 'create'
        ? makeInviteCode()
        : _code.text.trim().toUpperCase();
    if (!RegExp(r'^[A-HJ-NP-Z2-9]{10}$').hasMatch(code)) {
      throw const OnlineRaceError('Enter the 10-character invite code.');
    }
    final entry = (
      code: code,
      token: makeAccessToken(),
      action: action,
      name: widget.umaName,
      style: _style,
      apple: _apple,
      meters: _distance.standardMeters,
    );
    await _save!.put(uri.origin, entry);
    _entry = entry;
    await _send();
  }

  Future<void> _send() async {
    final entry = _entry!;
    final server = _address();
    final reservation = entry.token.substring(0, 32);
    final spending = entry.apple && entry.action != 'status';
    if (spending) await widget.store.reserveOnlineApple(reservation);
    late final OnlineResult result;
    try {
      result = await _api.send(server, entry);
    } on OnlineRaceError catch (error) {
      if (spending && const {400, 401, 403, 404, 409}.contains(error.status)) {
        await widget.store.refundOnlineApple(reservation);
      }
      rethrow;
    } finally {
      await _refreshApples();
    }
    final sent = (
      code: entry.code,
      token: entry.token,
      action: 'status',
      name: entry.name,
      style: entry.style,
      apple: entry.apple,
      meters: result.meters,
    );
    await _save!.put(server.origin, sent);
    _entry = sent;
    _result = result;
  }

  Future<void> _refreshApples() async {
    final garden = await widget.store.garden();
    _apples = garden.stock[Crop.apple] ?? 0;
    if (_apples == 0) _apple = false;
  }

  Future<void> _clear() async {
    await _save!.put(_server.text.trim(), null);
    _entry = null;
    _result = null;
    if (mounted) _code.clear();
  }

  Widget _runner(
    BuildContext context,
    OnlineRunner runner,
    String role,
    OnlineResult result,
  ) => ListTile(
    contentPadding: EdgeInsets.zero,
    leading: Icon(
      result.winner == role
          ? Icons.emoji_events_outlined
          : Icons.directions_run,
    ),
    title: Text(runner.name),
    subtitle: Text(
      '${onlineStyles[runner.style] ?? runner.style}${runner.apple ? ' · Apple +10%' : ''}',
    ),
    trailing: Text(
      runner.milliseconds == null
          ? 'Ready'
          : '${(runner.milliseconds! / 1000).toStringAsFixed(3)} s',
    ),
  );

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final entry = _entry;
    final result = _result;
    return Scaffold(
      appBar: AppBar(title: const Text('Race a friend')),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          if (_busy) const LinearProgressIndicator(),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Text(
                _error!,
                style: TextStyle(color: theme.colorScheme.error),
              ),
            ),
          if (_save != null && entry == null) ...[
            Text(widget.umaName, style: theme.textTheme.titleLarge),
            const Text(
              'Choose a race style. Both runners use balanced preset stats.',
            ),
            const SizedBox(height: 12),
            StrideTabs(
              options: const {false: 'Create', true: 'Join'},
              selected: _joining,
              onChanged: (value) => setState(() => _joining = value),
            ),
            const SizedBox(height: 12),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: _apple,
              title: const Text('Use one apple'),
              subtitle: Text('+10% race stats · $_apples stored'),
              onChanged: _busy || _apples == 0
                  ? null
                  : (value) => setState(() => _apple = value),
            ),
            const SizedBox(height: 16),
            if (!_joining) ...[
              DropdownButtonFormField<RaceDistance>(
                initialValue: _distance,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Race distance'),
                items: [
                  for (final option in RaceDistance.values)
                    DropdownMenuItem(
                      value: option,
                      child: Text(
                        '${option.title} · ${strideNumber(option.standardMeters)} m',
                      ),
                    ),
                ],
                onChanged: _busy
                    ? null
                    : (value) {
                        if (value != null) setState(() => _distance = value);
                      },
              ),
              const SizedBox(height: 12),
            ] else ...[
              const Text('The host chooses the distance.'),
              const SizedBox(height: 12),
            ],
            DropdownButtonFormField<String>(
              isExpanded: true,
              initialValue: _style,
              decoration: const InputDecoration(labelText: 'Race style'),
              items: [
                for (final item in onlineStyles.entries)
                  DropdownMenuItem(value: item.key, child: Text(item.value)),
              ],
              onChanged: _busy
                  ? null
                  : (value) => setState(() => _style = value!),
            ),
            const SizedBox(height: 12),
            if (_joining)
              TextField(
                controller: _code,
                enabled: !_busy,
                maxLength: 10,
                textCapitalization: TextCapitalization.characters,
                autocorrect: false,
                decoration: const InputDecoration(
                  labelText: 'Friend’s invite code',
                ),
              ),
            FilledButton(
              onPressed: _busy
                  ? null
                  : () => _work(() => _begin(_joining ? 'join' : 'create')),
              child: Text(_joining ? 'Join race' : 'Create invite'),
            ),
            const SizedBox(height: 12),
            ExpansionTile(
              tilePadding: EdgeInsets.zero,
              title: const Text('Server settings'),
              children: [
                TextField(
                  controller: _server,
                  enabled: !_busy,
                  keyboardType: TextInputType.url,
                  decoration: const InputDecoration(
                    labelText: 'Race server address',
                    hintText: 'https://…workers.dev',
                  ),
                ),
              ],
            ),
          ],
          if (entry != null) ...[
            const SizedBox(height: 12),
            Text('Invite code', style: theme.textTheme.titleMedium),
            SelectableText(entry.code, style: theme.textTheme.headlineMedium),
            if (result != null)
              Text(
                '${RaceDistance.forMeters(result.meters).title} · ${strideNumber(result.meters)} m',
              ),
            if (result?.role == 'host' && result?.guest == null) ...[
              const Text(
                'Send this code to your friend. The invite is available for seven days.',
              ),
              TextButton.icon(
                onPressed: () async {
                  await Clipboard.setData(ClipboardData(text: entry.code));
                  if (context.mounted)
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Invite code copied')),
                    );
                },
                icon: const Icon(Icons.copy),
                label: const Text('Copy invite code'),
              ),
            ],
            if (result != null) ...[
              _runner(context, result.host, 'host', result),
              if (result.guest case final guest?)
                _runner(context, guest, 'guest', result),
              Text(switch (result.winner) {
                null => 'Waiting for your friend',
                'tie' => 'Tie!',
                final winner =>
                  winner == result.role ? 'You won!' : 'Your friend won!',
              }, style: theme.textTheme.titleLarge),
            ],
            const SizedBox(height: 16),
            FilledButton(
              onPressed: _busy ? null : () => _work(_send),
              child: Text(result == null ? 'Retry' : 'Refresh result'),
            ),
            TextButton(
              onPressed: _busy ? null : () => _work(_clear),
              child: const Text('Leave this race'),
            ),
          ],
        ],
      ),
    );
  }
}
