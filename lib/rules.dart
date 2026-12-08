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
const xpNeeded = 1000;
const gateInterval = 25000;
const pointsPerLevel = 8;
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

typedef LevelEvent = ({String name, int level, int points});

({Map<String, Object> row, List<LevelEvent> events}) gainXp(
  Uma uma,
  Map<String, Object?> owned,
  int xpQuarters,
) {
  final oldLevel = owned['level'] as int;
  final xp = (owned['xp_quarters'] as int) + xpQuarters;
  final gained = xp ~/ (xpNeeded * 4);
  final level = oldLevel + gained;
  final points = gained * pointsPerLevel;
  return (
    row: {
      'level': level,
      'xp_quarters': xp % (xpNeeded * 4),
      'points': (owned['points'] as int) + points,
    },
    events: [if (gained > 0) (name: uma.name, level: level, points: points)],
  );
}

int gatesEarned(int before, int next) =>
    next ~/ gateInterval - before ~/ gateInterval;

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
