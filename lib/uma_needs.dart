const umaNeedBondReward = 500;

enum UmaNeed {
  walk('Walk together', 'Walk 2,000 steps with this Uma equipped.', 2000),
  train('Training time', 'Gain one level with this Uma.', 1),
  meal('Share a meal', 'Serve training food while this Uma is equipped.', 1),
  race(
    'Race outing',
    'Enter this Uma in a daily race or a Starter Cup leg.',
    1,
  );

  const UmaNeed(this.title, this.instruction, this.goal);
  final String title, instruction;
  final int goal;
}

typedef UmaNeedProgress = ({int progress, bool claimed});

UmaNeed dailyUmaNeed(String id, DateTime date) {
  final day =
      DateTime.utc(date.year, date.month, date.day).millisecondsSinceEpoch ~/
      Duration.millisecondsPerDay;
  final offset = id.codeUnits.fold(0, (hash, unit) => (hash * 31 + unit) % 97);
  return UmaNeed.values[(day + offset) % UmaNeed.values.length];
}
