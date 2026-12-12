import 'dart:async';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'friend_race_lobby.dart';
import 'garden.dart';
import 'online_race.dart';
import 'rules.dart';
import 'skills.dart';
import 'store.dart';
import 'stride_ui.dart';

class OnlineRaceScreen extends StatefulWidget {
  const OnlineRaceScreen({super.key, required this.uma, required this.store});

  final Uma uma;
  final GameStore store;

  @override
  State<OnlineRaceScreen> createState() => _OnlineRaceScreenState();
}

class _OnlineRaceScreenState extends State<OnlineRaceScreen> {
  final _server = TextEditingController();
  final _code = TextEditingController();
  final _nickname = TextEditingController();
  final _api = OnlineRaceApi();
  OnlineSave? _save;
  OnlineEntry? _entry;
  OnlineResult? _result;
  Timer? _timer;
  String _style = 'steady';
  RaceDistance _distance = RaceDistance.mile;
  String? _error;
  bool _busy = false;
  bool _polling = false;
  bool _reconnecting = false;
  bool _unavailable = false;
  bool _playOnFinish = false;
  bool _apple = false;
  bool _joining = false;
  int _apples = 0;
  int _requestVersion = 0;

  @override
  void initState() {
    super.initState();
    _work(() async {
      final save = await OnlineSave.open();
      final saved = await save.load();
      final profile = await widget.store.db.query(
        'LeaderboardProfile',
        columns: ['nickname'],
        limit: 1,
      );
      if (!mounted) return;
      _save = save;
      _server.text = saved.server;
      _nickname.text =
          saved.nickname ?? (profile.firstOrNull?['nickname'] as String?) ?? '';
      _entry = saved.entry;
      await _refreshApples();
      if (mounted && _entry != null) await _send();
    });
    _timer = Timer.periodic(
      const Duration(seconds: 3),
      (_) => unawaited(_poll()),
    );
  }

  @override
  void dispose() {
    _timer?.cancel();
    _server.dispose();
    _code.dispose();
    _nickname.dispose();
    super.dispose();
  }

  Future<void> _work(Future<void> Function() action) async {
    if (_busy || !mounted) return;
    _requestVersion++;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await action();
    } on OnlineRaceError catch (error) {
      _error = error.message;
    } catch (error) {
      _error = error is StateError
          ? error.message.toString()
          : 'Could not open friend races. Try again.';
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Uri _address() =>
      onlineServer(_server.text) ??
      (throw const OnlineRaceError(
        'Enter the HTTPS address of the race server.',
      ));

  Future<void> _begin() async {
    final server = _address();
    final nickname = _nickname.text.trim();
    if (nickname.isEmpty)
      throw const OnlineRaceError('Enter your player name.');
    final code = _joining ? _code.text.trim().toUpperCase() : makeInviteCode();
    if (!RegExp(r'^[A-HJ-NP-Z2-9]{10}$').hasMatch(code)) {
      throw const OnlineRaceError('Enter the 10-character invite code.');
    }
    final entry = (
      code: code,
      token: makeAccessToken(),
      action: _joining ? 'join' : 'create',
      name: widget.uma.name,
      nickname: nickname,
      umaId: widget.uma.id,
      style: _style,
      apple: _apple,
      meters: _distance.standardMeters,
      room: true,
    );
    await _save!.put(server.origin, entry, nickname);
    _entry = entry;
    if (mounted) await _send();
  }

  Future<void> _send({String? action}) async {
    final entry = _entry!;
    final server = _address();
    final nickname = _nickname.text.trim();
    final enrolling = entry.action != 'status';
    final reservation = entry.token.substring(0, 32);
    if (enrolling && entry.apple)
      await widget.store.reserveOnlineApple(reservation);
    late final OnlineResult result;
    try {
      result = await _api.send(server, entry, action: action);
    } on OnlineRaceError catch (error) {
      if (enrolling && const {400, 401, 403, 404, 409}.contains(error.status)) {
        if (entry.apple) await widget.store.refundOnlineApple(reservation);
        await _save!.put(server.origin, null, nickname);
        _entry = null;
      } else if (error.status == 404 || error.status == 403 && action == null) {
        _unavailable = true;
      }
      rethrow;
    } finally {
      await _refreshApples();
    }
    if (enrolling) {
      final joined = (
        code: entry.code,
        token: entry.token,
        action: 'status',
        name: entry.name,
        nickname: entry.nickname,
        umaId: entry.umaId,
        style: entry.style,
        apple: entry.apple,
        meters: result.meters,
        room: entry.room,
      );
      await _save!.put(server.origin, joined, nickname);
      _entry = joined;
    }
    _accept(result, animate: enrolling || action == 'start' || _result != null);
  }

  void _accept(OnlineResult result, {required bool animate}) {
    if (_result?.winner == null && result.winner != null)
      _playOnFinish = animate;
    _result = result;
    _unavailable = false;
    _reconnecting = false;
  }

  Future<void> _poll() async {
    final entry = _entry;
    if (!mounted ||
        _busy ||
        _polling ||
        _unavailable ||
        entry?.action != 'status' ||
        _result?.winner != null ||
        _result?.cancelled == true ||
        ModalRoute.isCurrentOf(context) == false ||
        WidgetsBinding.instance.lifecycleState == AppLifecycleState.paused) {
      return;
    }
    final version = _requestVersion;
    _polling = true;
    try {
      final result = await _api.send(_address(), entry!);
      if (mounted &&
          version == _requestVersion &&
          (_result != result || _reconnecting)) {
        setState(() => _accept(result, animate: true));
      }
    } on OnlineRaceError catch (error) {
      if (mounted && version == _requestVersion) {
        setState(() {
          _unavailable = error.status == 404 || error.status == 403;
          _reconnecting = !_unavailable;
          if (_unavailable) _error = error.message;
        });
      }
    } finally {
      _polling = false;
    }
  }

  Future<void> _refreshApples() async {
    final garden = await widget.store.garden();
    _apples = garden.stock[Crop.apple] ?? 0;
    if (_apples == 0) _apple = false;
  }

  Future<void> _closeRoom() async {
    await _send(action: 'leave');
    if (_result?.cancelled == true && mounted) await _clear();
  }

  Future<void> _clear() async {
    final entry = _entry;
    final address = _server.text.trim();
    final nickname = _nickname.text.trim();
    if (_result?.cancelled == true && entry?.apple == true) {
      await widget.store.refundOnlineApple(entry!.token.substring(0, 32));
      await _refreshApples();
    }
    await _save!.put(address, null, nickname);
    _entry = null;
    _result = null;
    _unavailable = false;
    _reconnecting = false;
    _playOnFinish = false;
    if (mounted) _code.clear();
  }

  Future<void> _copyCode(String code) async {
    await Clipboard.setData(ClipboardData(text: code));
    if (mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Room code copied')));
    }
  }

  Widget _setup() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      StrideBanner(
        title: widget.uma.name,
        caption: 'Your runner',
        icon: Icons.directions_run,
        characterArt: widget.uma.artAsset,
      ),
      const SizedBox(height: 16),
      StrideTabs(
        options: const {false: 'Host a room', true: 'Join a room'},
        icons: const {false: Icons.add_circle_outline, true: Icons.login},
        selected: _joining,
        onChanged: (value) {
          if (!_busy) setState(() => _joining = value);
        },
      ),
      const SizedBox(height: 16),
      TextField(
        controller: _nickname,
        enabled: !_busy,
        maxLength: 32,
        textCapitalization: TextCapitalization.words,
        decoration: const InputDecoration(
          labelText: 'Your player name',
          prefixIcon: Icon(Icons.person_outline),
          counterText: '',
        ),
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
            labelText: 'Room code',
            prefixIcon: Icon(Icons.key_outlined),
            counterText: '',
          ),
        )
      else
        DropdownButtonFormField<RaceDistance>(
          initialValue: _distance,
          isExpanded: true,
          decoration: const InputDecoration(
            labelText: 'Race distance',
            prefixIcon: Icon(Icons.route_outlined),
          ),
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
      DropdownButtonFormField<String>(
        isExpanded: true,
        initialValue: _style,
        decoration: const InputDecoration(
          labelText: 'Race style',
          prefixIcon: Icon(Icons.speed),
        ),
        items: [
          for (final item in onlineStyles.entries)
            DropdownMenuItem(value: item.key, child: Text(item.value)),
        ],
        onChanged: _busy ? null : (value) => setState(() => _style = value!),
      ),
      const SizedBox(height: 8),
      Card(
        child: SwitchListTile(
          value: _apple,
          title: const Text('Use one apple'),
          subtitle: Text('+10% race stats · $_apples stored'),
          onChanged: _busy || _apples == 0
              ? null
              : (value) => setState(() => _apple = value),
        ),
      ),
      const SizedBox(height: 12),
      const Text('Friend races use balanced preset stats.'),
      const SizedBox(height: 8),
      FilledButton.icon(
        onPressed: _busy ? null : () => _work(_begin),
        icon: Icon(_joining ? Icons.login : Icons.add),
        label: Text(_joining ? 'Join room' : 'Create room'),
      ),
      const SizedBox(height: 8),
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
              prefixIcon: Icon(Icons.dns_outlined),
            ),
          ),
        ],
      ),
    ],
  );

  @override
  Widget build(BuildContext context) {
    final result = _result;
    final entry = _entry;
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Text(
          entry != null && entry.room ? 'Friend race room' : 'Race a friend',
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (_busy) const LinearProgressIndicator(),
          if (_error case final String error)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Text(
                error,
                style: TextStyle(color: theme.colorScheme.error),
              ),
            ),
          if (_save != null && entry == null) _setup(),
          if (entry != null && result != null)
            FriendRaceLobby(
              code: entry.code,
              result: result,
              room: entry.room,
              reconnecting: _reconnecting,
              unavailable: _unavailable,
              playOnFinish: _playOnFinish,
              onCopy: () => _copyCode(entry.code),
              onStart: _busy || _unavailable
                  ? null
                  : () => _work(() => _send(action: 'start')),
              onLeave: _busy
                  ? null
                  : result.cancelled ||
                        result.winner != null ||
                        !entry.room ||
                        _unavailable
                  ? () => _work(_clear)
                  : () => _work(_closeRoom),
            ),
          if (entry != null && result == null) ...[
            const SizedBox(height: 12),
            FilledButton.tonalIcon(
              icon: const Icon(Icons.refresh, size: 18),
              onPressed: _busy ? null : () => _work(_send),
              label: const Text('Retry connection'),
            ),
            TextButton.icon(
              icon: const Icon(Icons.arrow_back, size: 18),
              onPressed: _busy ? null : () => _work(_clear),
              label: const Text('Back to friend races'),
            ),
          ],
        ],
      ),
    );
  }
}
