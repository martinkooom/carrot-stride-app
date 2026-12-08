import 'dart:math';

const statKeys = ['spd', 'sta', 'pwr', 'guts', 'wit'];

enum Rarity { r, sr, ssr }

class Uma {
  const Uma(
    this.id,
    this.name,
    this.rarity,
    this.base,
    this.bias, {
    this.retired = false,
    this.artAsset,
  });
  final String id, name;
  final Rarity rarity;
  final List<int> base;
  final int bias;
  final bool retired;
  final String? artAsset;

  int get statCap => 600 + 200 * rarity.index;

  Map<String, Object> initialRow() => {
    'id': id,
    for (var i = 0; i < statKeys.length; i++) statKeys[i]: base[i],
  };
}

const catalog = [
  Uma(
    'haru-urara',
    'Haru Urara',
    Rarity.r,
    [72, 58, 52, 48, 61],
    3,
    artAsset: 'assets/umas/haru-urara.png',
  ),
  Uma('king-halo', 'King Halo', Rarity.r, [52, 74, 57, 55, 51], 1),
  Uma('sakura-bakushin-o', 'Sakura Bakushin O', Rarity.r, [
    57,
    50,
    76,
    62,
    45,
  ], 2),
  Uma('rice-shower', 'Rice Shower', Rarity.r, [48, 59, 55, 52, 75], 4),
  Uma('mejiro-mcqueen', 'Mejiro McQueen', Rarity.sr, [84, 106, 75, 79, 83], 1),
  Uma('tokai-teio', 'Tokai Teio', Rarity.sr, [104, 76, 91, 83, 72], 0),
  Uma('oguri-cap', 'Oguri Cap', Rarity.sr, [78, 84, 108, 89, 73], 2),
  Uma('daiwa-scarlet', 'Daiwa Scarlet', Rarity.sr, [81, 87, 78, 110, 75], 3),
  Uma('vodka', 'Vodka', Rarity.sr, [78, 75, 82, 85, 112], 4),
  Uma('gold-ship', 'Gold Ship', Rarity.ssr, [149, 111, 121, 106, 117], 0),
  Uma('symboli-rudolf', 'Symboli Rudolf', Rarity.ssr, [
    112,
    121,
    150,
    125,
    101,
  ], 2),
  Uma(
    'deep-impact',
    'Deep Impact',
    Rarity.ssr,
    [114, 139, 107, 151, 110],
    3,
    retired: true,
  ),
  Uma('manhattan-cafe', 'Manhattan Cafe', Rarity.ssr, [
    106,
    157,
    111,
    121,
    119,
  ], 1),
  Uma('twin-turbo', 'Twin Turbo', Rarity.r, [88, 39, 61, 58, 46], 0),
  Uma('fine-motion', 'Fine Motion', Rarity.sr, [96, 70, 88, 73, 113], 4),
  Uma('agnes-tachyon', 'Agnes Tachyon', Rarity.ssr, [
    148,
    106,
    128,
    99,
    130,
  ], 0),
  Uma('pay-the-butler', 'Obey Your Master', Rarity.sr, [
    77,
    102,
    91,
    94,
    78,
  ], 1),
  Uma('still-in-love', 'Still in Love', Rarity.ssr, [
    137,
    124,
    112,
    142,
    106,
  ], 3),
  Uma('kitasan-black', 'Kitasan Black', Rarity.ssr, [
    118,
    149,
    115,
    137,
    103,
  ], 1),
  Uma('grass-wonder', 'Grass Wonder', Rarity.ssr, [121, 119, 147, 120, 104], 2),
  Uma('curren-chan', 'Curren Chan', Rarity.sr, [112, 62, 93, 82, 88], 0),
  Uma('fuji-kiseki', 'Fuji Kiseki', Rarity.sr, [102, 78, 99, 73, 91], 0),
  Uma('gold-city', 'Gold City', Rarity.r, [69, 54, 59, 54, 65], 0),
  Uma('ines-fujin', 'Ines Fujin', Rarity.sr, [95, 98, 79, 99, 69], 3),
  Uma('matikanetannhauser', 'Matikanetannhauser', Rarity.r, [
    52,
    74,
    54,
    70,
    57,
  ], 1),
];

Uma umaById(String id) => catalog.firstWhere((uma) => uma.id == id);
const gateInterval = 10000;
int power(Iterable<int> stats) => stats.fold(0, (a, b) => a + b);
String rank(int rating) =>
    'GFEDCBAS'[[
      350,
      450,
      550,
      650,
      750,
      900,
      1100,
    ].where((cutoff) => rating >= cutoff).length];

enum TrainingFocus {
  sprint('Sprint', 600, 5, [38, 8, 26, 14, 14]),
  mile('Mile', 1000, 8, [30, 18, 24, 13, 15]),
  medium('Medium', 1400, 11, [22, 27, 21, 15, 15]),
  long('Long', 2000, 16, [15, 38, 15, 17, 15]);

  const TrainingFocus(this.label, this.xp, this.points, this.weights);

  final String label;
  final int xp, points;
  final List<int> weights;

  static TrainingFocus fromRow(Map<String, Object?> row) =>
      TrainingFocus.values.byName(row['training_focus'] as String? ?? 'mile');
}

final _trainingSchedules = {
  for (final focus in TrainingFocus.values)
    focus: _trainingSchedule(focus.weights),
};

List<int> _trainingSchedule(List<int> weights) {
  final total = power(weights);
  final credits = List.filled(weights.length, 0);
  return List.generate(total, (_) {
    var best = 0;
    for (var i = 0; i < weights.length; i++) {
      credits[i] += weights[i];
      if (credits[i] > credits[best]) best = i;
    }
    credits[best] -= total;
    return best;
  });
}

Map<String, int> applyTraining(
  Uma uma,
  Map<String, Object?> owned,
  TrainingFocus focus,
  int points,
) {
  final schedule = _trainingSchedules[focus]!;
  var cursor = owned['training_cursor'] as int? ?? 0;
  final stats = [
    for (var i = 0; i < statKeys.length; i++)
      owned[statKeys[i]] as int? ?? uma.base[i],
  ];
  final capacity = stats.fold(
    0,
    (total, stat) => total + max(0, uma.statCap - stat),
  );
  for (var left = min(points, capacity); left > 0; left--) {
    while (stats[schedule[cursor]] >= uma.statCap) {
      cursor = (cursor + 1) % schedule.length;
    }
    stats[schedule[cursor]]++;
    cursor = (cursor + 1) % schedule.length;
  }
  return {
    for (var i = 0; i < statKeys.length; i++) statKeys[i]: stats[i],
    'training_cursor': cursor,
  };
}

typedef LevelEvent = ({String name, int level, Map<String, int> gains});

({Map<String, Object?> row, List<LevelEvent> events}) gainXp(
  Uma uma,
  Map<String, Object?> owned,
  int xpQuarters,
) {
  final oldLevel = owned['level'] as int;
  var xp = (owned['xp_quarters'] as int) + xpQuarters;
  var level = oldLevel;
  var focus = TrainingFocus.fromRow(owned);
  var queued = owned['training_next'] as String?;
  var trained = applyTraining(uma, owned, focus, 0);
  if (queued != null && xp >= focus.xp * 4) {
    xp -= focus.xp * 4;
    level++;
    trained = applyTraining(uma, trained, focus, focus.points);
    focus = TrainingFocus.values.byName(queued);
    queued = null;
    trained['training_cursor'] = 0;
  }
  final gained = xp ~/ (focus.xp * 4);
  level += gained;
  trained = applyTraining(uma, trained, focus, gained * focus.points);
  final gains = {
    for (var i = 0; i < statKeys.length; i++)
      if (trained[statKeys[i]]! > (owned[statKeys[i]] as int? ?? uma.base[i]))
        statKeys[i]:
            trained[statKeys[i]]! - (owned[statKeys[i]] as int? ?? uma.base[i]),
  };
  return (
    row: {
      ...trained,
      'level': level,
      'xp_quarters': xp % (focus.xp * 4),
      'training_focus': focus.name,
      'training_next': queued,
    },
    events: [
      if (level > oldLevel) (name: uma.name, level: level, gains: gains),
    ],
  );
}

int gatesEarned(int before, int next) =>
    next ~/ gateInterval - before ~/ gateInterval;

const starterTeam = ['haru-urara', 'tokai-teio', 'mejiro-mcqueen'];
const teamSlots = ['active', 'bench1', 'bench2'];

List<String> equippedUmaIds(Map<String, Object?> player) => [
  for (final slot in teamSlots)
    if (player[slot] case final String id) id,
];

Uma chooseUnlock(List<Uma> locked, Random rng) {
  final pools = [
    for (final rarity in Rarity.values)
      locked.where((uma) => uma.rarity == rarity).toList(),
  ];
  final weights = [
    for (var i = 0; i < pools.length; i++)
      pools[i].isEmpty ? 0 : [79, 18, 3][i],
  ];
  var draw = rng.nextInt(power(weights));
  for (var i = 0; i < pools.length; i++) {
    draw -= weights[i];
    if (draw < 0) return pools[i][rng.nextInt(pools[i].length)];
  }
  throw StateError('No Uma is available to unlock.');
}

String dayKey(DateTime day) => day.toIso8601String().substring(0, 10);
DateTime calendarDay(DateTime day, [int offset = 0]) =>
    DateTime(day.year, day.month, day.day + offset);
