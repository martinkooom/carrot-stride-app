import 'dart:math';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as path;
import 'package:sqflite/sqflite.dart';
import 'garden.dart';
import 'aptitudes.dart';
import 'team_cup.dart';
import 'skills.dart';
import 'uma_needs.dart';
import 'missions.dart';
import 'career.dart';
import 'races.dart';
import 'rules.dart';

typedef GameRow = Map<String, Object?>;
const _previousGateInterval = 25000;

class GameStore {
  GameStore(this.db, this.rng);
  final Database db;
  final Random rng;

  static Future<GameStore> open(bool debug) async {
    final schema = await rootBundle.loadString('assets/schema.sql');
    final db = await openDatabase(
      path.join(
        await getDatabasesPath(),
        debug ? 'stride-debug.db' : 'stride.db',
      ),
      version: 16,
      onUpgrade: (db, oldVersion, newVersion) async {
        if (oldVersion < 2) await _migrateGateSave(db);
        if (oldVersion < 3) {
          final raceSchema = schema
              .split(';')
              .map((s) => s.trim())
              .singleWhere((s) => s.startsWith('CREATE TABLE RaceLog'));
          await db.execute(raceSchema);
        }
        if (oldVersion < 4) {
          for (final column in [
            'bond_steps',
            'carrot_quarters',
            'bonus_remainder',
          ]) {
            await db.execute(
              'ALTER TABLE Uma ADD COLUMN $column INTEGER NOT NULL DEFAULT 0',
            );
          }
          for (final table in ['GardenPlot', 'OnlineAppleUse']) {
            await db.execute(
              schema
                  .split(';')
                  .map((s) => s.trim())
                  .singleWhere((s) => s.startsWith('CREATE TABLE $table ')),
            );
          }
        }
        if (oldVersion < 5) {
          await db.execute(
            'ALTER TABLE Uma ADD COLUMN milestone_half_steps INTEGER NOT NULL DEFAULT 0',
          );
          await db.execute(
            schema
                .split(';')
                .map((s) => s.trim())
                .singleWhere((s) => s.startsWith('CREATE TABLE UmaTrophy ')),
          );
          await db.execute('''
            INSERT INTO UmaTrophy (uma_id, tier, won_day)
            SELECT uma_id, tier, MIN(day) FROM RaceLog
            WHERE (tier IN ('g3', 'g2', 'g1') AND places = '1')
              OR (tier = 'tripleCrown' AND places = '1,1,1')
            GROUP BY uma_id, tier
          ''');
        }
        if (oldVersion < 6) {
          await db.execute(
            schema
                .split(';')
                .map((s) => s.trim())
                .singleWhere((s) => s.startsWith('CREATE TABLE GardenSlot ')),
          );
          final growing = await db.query(
            'GardenPlot',
            where: 'ready_ms IS NOT NULL',
            orderBy: 'ready_ms, crop',
            limit: gardenSlotCount,
          );
          for (final (index, plant) in growing.indexed) {
            await db.insert('GardenSlot', {
              'slot': index + 1,
              'crop': plant['crop'],
              'ready_ms': plant['ready_ms'],
            });
            await db.update(
              'GardenPlot',
              {'ready_ms': null},
              where: 'crop = ?',
              whereArgs: [plant['crop']],
            );
          }
        }
        if (oldVersion < 7) {
          await db.execute(
            schema
                .split(';')
                .map((s) => s.trim())
                .singleWhere((s) => s.startsWith('CREATE TABLE MissionClaim ')),
          );
        }
        if (oldVersion < 8) {
          await db.execute(
            "ALTER TABLE Uma ADD COLUMN training_focus TEXT NOT NULL DEFAULT 'mile'",
          );
          await db.execute('ALTER TABLE Uma ADD COLUMN training_next TEXT');
          await db.execute(
            'ALTER TABLE Uma ADD COLUMN training_cursor INTEGER NOT NULL DEFAULT 0',
          );
          for (final row in await db.query('Uma', where: 'points > 0')) {
            final id = row['id'] as String;
            await db.update(
              'Uma',
              {
                ...applyTraining(
                  umaById(id),
                  row,
                  TrainingFocus.mile,
                  row['points'] as int,
                ),
                'points': 0,
              },
              where: 'id = ?',
              whereArgs: [id],
            );
          }
        }
        if (oldVersion < 9) {
          await db.execute('ALTER TABLE Uma ADD COLUMN aptitude_grades TEXT');
          await db.rawUpdate(
            'UPDATE Player SET gates = gates + lifetime / ? - lifetime / ?',
            [gateInterval, _previousGateInterval],
          );
        }
        if (oldVersion < 10) await _grantStarterTeam(db);
        if (oldVersion < 11) {
          await db.execute(
            schema
                .split(';')
                .map((s) => s.trim())
                .singleWhere(
                  (s) => s.startsWith('CREATE TABLE LeaderboardProfile '),
                ),
          );
        }
        if (oldVersion < 12) {
          for (final table in ['CupBest', 'CupLegRecord', 'CupBadge']) {
            await db.execute(
              schema
                  .split(';')
                  .map((s) => s.trim())
                  .singleWhere((s) => s.startsWith('CREATE TABLE $table ')),
            );
          }
        }
        if (oldVersion >= 3 && oldVersion < 13) {
          await db.execute('ALTER TABLE RaceLog ADD COLUMN distance TEXT');
        }
        if (oldVersion == 12) {
          await db.execute(
            'ALTER TABLE CupLegRecord RENAME TO OldCupLegRecord',
          );
          await db.execute(
            schema
                .split(';')
                .map((s) => s.trim())
                .singleWhere((s) => s.startsWith('CREATE TABLE CupLegRecord ')),
          );
          await db.execute(
            'INSERT INTO CupLegRecord SELECT * FROM OldCupLegRecord',
          );
          await db.execute('DROP TABLE OldCupLegRecord');
        }
        if (oldVersion < 14) {
          await db.execute(
            'ALTER TABLE Uma ADD COLUMN bond_half_remainder INTEGER NOT NULL DEFAULT 0 '
            'CHECK (bond_half_remainder IN (0, 1))',
          );
        }
        if (oldVersion < 15) {
          await db.execute(
            schema
                .split(';')
                .map((s) => s.trim())
                .singleWhere((s) => s.startsWith('CREATE TABLE UmaNeedLog ')),
          );
        }
        if (oldVersion < 16) {
          final columns = await db.rawQuery('PRAGMA table_info(CupBest)');
          if (!columns.any((column) => column['name'] == 'grand_score')) {
            await db.execute(
              'ALTER TABLE CupBest ADD COLUMN grand_score INTEGER NOT NULL DEFAULT 0',
            );
          }
        }
      },
      onConfigure: (db) => db.execute('PRAGMA foreign_keys = ON'),
      onCreate: (db, version) async {
        for (final statement in schema.split(';').map((s) => s.trim())) {
          if (statement.isNotEmpty) await db.execute(statement);
        }
        await db.insert('Uma', umaById(starterTeam.first).initialRow());
        await db.insert('Player', {
          'id': 1,
          'active': starterTeam.first,
          'created_day': dayKey(DateTime.now()),
        });
        await _grantStarterTeam(db);
      },
    );
    return GameStore(db, Random.secure());
  }

  Future<void> close() => db.close();

  static Future<void> _grantStarterTeam(DatabaseExecutor db) async {
    final owned = {
      for (final row in await db.query('Uma', columns: ['id']))
        row['id'] as String,
    };
    final missing = starterTeam.where((id) => !owned.contains(id)).toList();
    if (missing.isEmpty) return;
    for (final id in missing) {
      await db.insert('Uma', umaById(id).initialRow());
    }
    final player = (await db.query('Player', where: 'id = 1')).single;
    final empty = teamSlots.skip(1).where((slot) => player[slot] == null);
    final bench = <String, String>{};
    for (final (index, slot) in empty.indexed) {
      if (index >= missing.length) break;
      bench[slot] = missing[index];
    }
    if (bench.isNotEmpty) await db.update('Player', bench, where: 'id = 1');
  }

  Future<Map<int, int>> stepsInMonth(DateTime month) async {
    final start = DateTime(month.year, month.month);
    final next = DateTime(month.year, month.month + 1);
    final rows = await db.query(
      'StepLog',
      columns: ['day', 'steps'],
      where: 'day >= ? AND day < ?',
      whereArgs: [dayKey(start), dayKey(next)],
    );
    return {
      for (final row in rows)
        DateTime.parse(row['day'] as String).day: row['steps'] as int,
    };
  }

  Future<GameRow> player(DatabaseExecutor sql) async =>
      (await sql.query('Player')).single;
  Future<GameRow> log(DatabaseExecutor sql, String day) async {
    final rows = await sql.query('StepLog', where: 'day = ?', whereArgs: [day]);
    return rows.isEmpty ? {'steps': 0, 'levels': 0} : rows.single;
  }

  Future<int> streak(DatabaseExecutor sql, DateTime day) async {
    final current = await log(sql, dayKey(day));
    var offset = (current['steps'] as int) >= 10000 ? 0 : -1;
    var count = 0;
    while (((await log(sql, dayKey(calendarDay(day, offset))))['steps']
            as int) >=
        10000) {
      count++;
      offset--;
    }
    return count;
  }

  Future<({List<LevelEvent> events, bool rejected, Map<Crop, int> finds})>
  credit(
    DateTime day,
    int total,
    DateTime sample, {
    bool debug = false,
  }) => db.transaction((tx) async {
    final key = dayKey(day);
    final old = await log(tx, key);
    final steps = old['steps'] as int;
    final delta = total - steps;
    if (delta <= 0)
      return (events: <LevelEvent>[], rejected: false, finds: <Crop, int>{});
    final nowMs = sample.millisecondsSinceEpoch;
    final last =
        old['last_sample_ms'] as int? ??
        calendarDay(day).millisecondsSinceEpoch;
    final minutes = max(0, (nowMs - last) ~/ 60000);
    final dayMinutes = max(0, sample.difference(calendarDay(day)).inMinutes);
    // Allow delayed device syncs while rejecting implausible day totals and bursts.
    if (!debug &&
        (total > 1000 + dayMinutes * 240 || delta > 12000 + minutes * 240)) {
      return (events: <LevelEvent>[], rejected: true, finds: <Crop, int>{});
    }

    final playerRow = await player(tx);
    final before = playerRow['lifetime'] as int;
    final gates =
        (playerRow['gates'] as int) + gatesEarned(before, before + delta);
    final eligible = min<int>(total, 30000) - min<int>(steps, 30000);
    final events = <LevelEvent>[];
    var levels = 0;
    for (final slot in teamSlots) {
      final id = playerRow[slot] as String?;
      if (id == null) continue;
      final active = slot == 'active';
      await tx.rawUpdate(
        'UPDATE Uma SET milestone_half_steps = milestone_half_steps + ? WHERE id = ?',
        [milestoneHalfSteps(delta, active: active), id],
      );
      await _recordUmaNeed(tx, id, day, UmaNeed.walk, delta);
      if (eligible == 0) continue;
      final owned = (await tx.query(
        'Uma',
        where: 'id = ?',
        whereArgs: [id],
      )).single;
      final bonus = walkingBonus(
        steps: eligible,
        active: active,
        bondSteps: owned['bond_steps'] as int,
        bondHalfRemainder: owned['bond_half_remainder'] as int,
        carrotQuarters: owned['carrot_quarters'] as int,
        remainder: owned['bonus_remainder'] as int,
      );
      final result = gainXp(umaById(id), owned, bonus.xpQuarters);
      await tx.update(
        'Uma',
        {
          ...result.row,
          'bond_steps': bonus.bondSteps,
          'bond_half_remainder': bonus.bondHalfRemainder,
          'carrot_quarters': bonus.carrotQuarters,
          'bonus_remainder': bonus.remainder,
        },
        where: 'id = ?',
        whereArgs: [id],
      );
      events.addAll(result.events);
      final gained = (result.row['level'] as int) - (owned['level'] as int);
      levels += gained;
      await _recordUmaNeed(tx, id, day, UmaNeed.train, gained);
    }

    await tx.insert('StepLog', {
      ...old,
      'day': key,
      'steps': total,
      'last_sample_ms': nowMs,
      'levels': (old['levels'] as int) + levels,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
    await tx.update('Player', {'lifetime': before + delta, 'gates': gates});
    final activeUma = umaById(playerRow['active'] as String);
    final finds = walkingFinds(before, before + delta, activeUma.bias, rng);
    for (final entry in finds.entries) {
      await _addGardenStock(tx, entry.key, entry.value);
    }
    return (events: events, rejected: false, finds: finds);
  });

  Future<void> assign(String slot, String? id) => db.transaction((tx) async {
    final row = await player(tx);
    final team = {
      for (final key in ['active', 'bench1', 'bench2'])
        key: row[key] as String?,
    };
    final prior = team[slot];
    for (final key in team.keys.toList()) {
      if (key != slot && id != null && team[key] == id) team[key] = prior;
    }
    team[slot] = id;
    if (team['active'] == null) throw StateError('Choose an active Uma first.');
    await tx.update('Player', team);
  });

  Future<void> setTrainingFocus(String id, TrainingFocus focus) =>
      db.transaction((tx) async {
        final rows = await tx.query('Uma', where: 'id = ?', whereArgs: [id]);
        if (rows.isEmpty) return;
        final row = rows.single;
        final current = TrainingFocus.fromRow(row);
        await tx.update(
          'Uma',
          focus == current
              ? {'training_next': null}
              : row['xp_quarters'] == 0
              ? {
                  'training_focus': focus.name,
                  'training_next': null,
                  'training_cursor': 0,
                }
              : {'training_next': focus.name},
          where: 'id = ?',
          whereArgs: [id],
        );
      });

  Future<void> upgradeAptitude(String id, Aptitude aptitude) =>
      db.transaction((tx) async {
        final rows = await tx.query('Uma', where: 'id = ?', whereArgs: [id]);
        if (rows.isEmpty) return;
        final row = rows.single;
        final grades = aptitudeGrades(id, row['aptitude_grades'] as String?);
        if (aptitudeMarksAvailable(id, row) <= 0 ||
            !canRaiseAptitude(grades, aptitude)) {
          return;
        }
        final index = aptitude.index;
        grades[index] = AptitudeGrade.values[grades[index].index + 1];
        await tx.update(
          'Uma',
          {'aptitude_grades': grades.map((grade) => grade.name).join()},
          where: 'id = ?',
          whereArgs: [id],
        );
      });

  Future<Uma> openGate(DateTime now) => db.transaction((tx) async {
    final row = await player(tx);
    final gates = row['gates'] as int;
    if (gates < 1) throw StateError('Walk 10,000 steps to earn a gate.');
    final owned = (await tx.query(
      'Uma',
      columns: ['id'],
    )).map((row) => row['id'] as String).toSet();
    final locked = catalog
        .where((uma) => !uma.retired && !owned.contains(uma.id))
        .toList();
    if (locked.isEmpty) throw StateError('Your stable is complete.');
    final uma = chooseUnlock(locked, rng);
    await tx.insert('Uma', uma.initialRow());
    await tx.update('Player', {'gates': gates - 1});
    await tx.insert('GachaHistory', {
      'pulled_at': now.toUtc().toIso8601String(),
      'banner': 'gate',
      'uma_id': uma.id,
      'rarity': uma.rarity.name,
      'result': 'Unlocked',
    });
    return uma;
  });

  Future<int?> cupBestScore({
    CupDivision division = CupDivision.classic,
    DatabaseExecutor? executor,
  }) async {
    final rows = await (executor ?? db).query('CupBest');
    if (rows.isEmpty) return null;
    final score =
        rows.single[division == CupDivision.classic ? 'score' : 'grand_score']
            as int;
    return score == 0 ? null : score;
  }

  Future<bool> hasCupBadge(String id) async => (await db.query(
    'CupBadge',
    where: 'uma_id = ?',
    whereArgs: [id],
  )).isNotEmpty;

  Future<CupResult> enterStarterCup(
    List<String> lineup, {
    CupDivision division = CupDivision.classic,
    RaceDistance excluded = RaceDistance.medium,
  }) => db.transaction((tx) async {
    final today = DateTime.now();
    final equipped = equippedUmaIds(await player(tx)).toSet();
    final courses = division.courses(excluded);
    if (!division.accepts(lineup, equipped)) {
      throw StateError('Assign all three equipped Umas to your cup lineup.');
    }
    final legs = <CupLeg>[];
    for (final (index, id) in lineup.indexed) {
      final course = courses[index];
      final courseKey = cupCourseRecordKey(course);
      final raceCourse = division == CupDivision.classic
          ? course
          : RaceCourse(
              course.name,
              course.meters,
              course.rivalRating + 35,
              course.weights,
            );
      final owned = (await tx.query(
        'Uma',
        where: 'id = ?',
        whereArgs: [id],
      )).single;
      final heat = runRaceHeat(
        raceCourse,
        umaById(id),
        [for (final stat in statKeys) owned[stat] as int],
        rng,
        rivalNames: starterCupRivals,
        bond: bondLevel(owned['bond_steps'] as int),
        aptitudes: aptitudeGrades(id, owned['aptitude_grades'] as String?),
      );
      final timeMs =
          (heat.finish.singleWhere((lane) => lane.player).time * 1000).round();
      final records = await tx.query(
        'CupLegRecord',
        where: 'uma_id = ? AND leg = ?',
        whereArgs: [id, courseKey],
      );
      final record = records.isEmpty ? null : records.single;
      final bestMs = min(timeMs, record?['best_ms'] as int? ?? timeMs);
      await tx.insert('CupLegRecord', {
        'uma_id': id,
        'leg': courseKey,
        'best_ms': bestMs,
        'last_ms': timeMs,
      }, conflictAlgorithm: ConflictAlgorithm.replace);
      legs.add((
        umaId: id,
        heat: heat,
        previousMs: record?['last_ms'] as int?,
        bestMs: bestMs,
      ));
      await _recordUmaNeed(tx, id, today, UmaNeed.race, 1);
    }
    final summary = scoreCup([for (final leg in legs) leg.heat]);
    final bestScore = max(
      summary.score,
      await cupBestScore(division: division, executor: tx) ?? 0,
    );
    await tx.insert('CupBest', {
      'id': 1,
      'score': 0,
    }, conflictAlgorithm: ConflictAlgorithm.ignore);
    await tx.update(
      'CupBest',
      {division == CupDivision.classic ? 'score' : 'grand_score': bestScore},
      where: 'id = ?',
      whereArgs: [1],
    );
    if (summary.won) {
      for (final id in lineup.toSet()) {
        await tx.insert('CupBadge', {
          'uma_id': id,
        }, conflictAlgorithm: ConflictAlgorithm.ignore);
      }
    }
    return (legs: legs, summary: summary, bestScore: bestScore);
  });

  Future<List<GameRow>> racesOn(DatabaseExecutor sql, DateTime day) =>
      sql.query(
        'RaceLog',
        where: 'day = ?',
        whereArgs: [dayKey(day)],
        orderBy: 'slot DESC',
      );

  Future<Set<RaceTier>> careerTrophies(String id) async => {
    for (final row in await db.query(
      'UmaTrophy',
      columns: ['tier'],
      where: 'uma_id = ?',
      whereArgs: [id],
    ))
      RaceTier.values.byName(row['tier'] as String),
  };

  Future<RaceResult> enterRace(RaceTier tier, DateTime now, {Crop? food}) =>
      db.transaction((tx) async {
        final attempts = await racesOn(tx, now);
        if (attempts.length >= dailyRaceLimit) {
          throw StateError('All three races have been used today.');
        }
        final row = await player(tx);
        final id = row['active'] as String;
        final uma = umaById(id);
        final owned = (await tx.query(
          'Uma',
          where: 'id = ?',
          whereArgs: [id],
        )).single;
        if (food != null) {
          if (food.isTrainingFood) throw ArgumentError.value(food);
          await _spendCrop(tx, food);
        }
        final result = runRace(
          tier,
          uma,
          [for (final stat in statKeys) owned[stat] as int],
          rng,
          foodPercent: food?.racePercent ?? 0,
          bond: bondLevel(owned['bond_steps'] as int),
          day: now,
          aptitudes: aptitudeGrades(
            uma.id,
            owned['aptitude_grades'] as String?,
          ),
        );
        if (result.rewards.isNotEmpty) {
          await tx.update(
            'Uma',
            {
              for (final reward in result.rewards.entries)
                reward.key: (owned[reward.key] as int) + reward.value,
            },
            where: 'id = ?',
            whereArgs: [id],
          );
        }
        await tx.insert('RaceLog', {
          'day': dayKey(now),
          'slot': attempts.length + 1,
          'tier': tier.name,
          'uma_id': id,
          'places': result.heats.map((heat) => heat.place).join(','),
          'distance': result.heats
              .map((heat) => RaceDistance.forMeters(heat.course.meters).name)
              .join(','),
        });
        await _recordUmaNeed(tx, id, now, UmaNeed.race, 1);
        if (earnsCareerTrophy(tier, result.heats.map((heat) => heat.place))) {
          await tx.insert('UmaTrophy', {
            'uma_id': id,
            'tier': tier.name,
            'won_day': dayKey(now),
          }, conflictAlgorithm: ConflictAlgorithm.ignore);
        }
        return result;
      });

  Future<Map<String, UmaNeedProgress>> umaNeedsOn(DateTime date) async => {
    for (final row in await db.query(
      'UmaNeedLog',
      where: 'day = ?',
      whereArgs: [dayKey(date)],
    ))
      row['uma_id'] as String: (
        progress: row['progress'] as int,
        claimed: row['claimed'] == 1,
      ),
  };

  static Future<void> _recordUmaNeed(
    DatabaseExecutor tx,
    String id,
    DateTime date,
    UmaNeed activity,
    int amount,
  ) async {
    if (amount <= 0 || dailyUmaNeed(id, date) != activity) return;
    final day = dayKey(date);
    await tx.rawInsert(
      'INSERT OR IGNORE INTO UmaNeedLog (day, uma_id) VALUES (?, ?)',
      [day, id],
    );
    await tx.rawUpdate(
      'UPDATE UmaNeedLog SET progress = MIN(?, progress + ?) WHERE day = ? AND uma_id = ? AND claimed = 0',
      [activity.goal, amount, day, id],
    );
  }

  Future<void> claimUmaNeed(String id, DateTime date) => db.transaction((
    tx,
  ) async {
    final need = dailyUmaNeed(id, date);
    final changed = await tx.rawUpdate(
      'UPDATE UmaNeedLog SET claimed = 1 WHERE day = ? AND uma_id = ? AND progress >= ? AND claimed = 0',
      [dayKey(date), id, need.goal],
    );
    if (changed == 1) {
      final cap = bondTargets.last;
      await tx.rawUpdate(
        '''UPDATE Uma SET
          bond_half_remainder = CASE WHEN bond_steps + ? >= ? THEN 0 ELSE bond_half_remainder END,
          bond_steps = MIN(?, bond_steps + ?)
          WHERE id = ?''',
        [umaNeedBondReward, cap, cap, umaNeedBondReward, id],
      );
    }
  });

  Future<Set<String>> claimedMissions(DatabaseExecutor sql, String day) async =>
      {
        for (final row in await sql.query(
          'MissionClaim',
          columns: ['mission'],
          where: 'day = ?',
          whereArgs: [day],
        ))
          row['mission'] as String,
      };

  Future<void> claimMission(DailyMission mission, DateTime now) =>
      db.transaction((tx) async {
        final day = dayKey(now);
        final steps = await log(tx, day);
        final races = await racesOn(tx, now);
        if (mission.progress(steps, races.length) < mission.goal ||
            (await claimedMissions(tx, day)).contains(mission.name)) {
          return;
        }
        await tx.insert('MissionClaim', {'day': day, 'mission': mission.name});
        if (mission.ingredient case final Crop crop) {
          await _addGardenStock(tx, crop, 1);
        }
        if (mission.points > 0) {
          final id = (await player(tx))['active'] as String;
          final owned = (await tx.query(
            'Uma',
            where: 'id = ?',
            whereArgs: [id],
          )).single;
          await tx.update(
            'Uma',
            applyTraining(
              umaById(id),
              owned,
              TrainingFocus.fromRow(owned),
              mission.points,
            ),
            where: 'id = ?',
            whereArgs: [id],
          );
        }
      });

  static Future<void> _addGardenStock(
    DatabaseExecutor tx,
    Crop crop,
    int count,
  ) async {
    await tx.insert('GardenPlot', {
      'crop': crop.name,
    }, conflictAlgorithm: ConflictAlgorithm.ignore);
    await tx.rawUpdate(
      'UPDATE GardenPlot SET stock = stock + ? WHERE crop = ?',
      [count, crop.name],
    );
  }

  Future<({Map<Crop, int> stock, List<GardenPlant> plants})> garden() =>
      db.transaction((tx) async {
        final inventory = await tx.query('GardenPlot');
        return (
          stock: {
            for (final row in inventory)
              Crop.values.byName(row['crop'] as String): row['stock'] as int,
          },
          plants: [
            for (final row in await tx.query('GardenSlot'))
              (
                crop: Crop.values.byName(row['crop'] as String),
                readyMs: row['ready_ms'] as int,
                slot: row['slot'] as int?,
              ),
            for (final row in inventory)
              if (row['ready_ms'] case final int readyMs)
                (
                  crop: Crop.values.byName(row['crop'] as String),
                  readyMs: readyMs,
                  slot: null,
                ),
          ],
        );
      });

  Future<void> plant(int slot, Crop crop, DateTime now) =>
      db.transaction((tx) async {
        if (crop == Crop.ogurisLightSnack) {
          for (final ingredient in lightSnackIngredients) {
            await _spendCrop(tx, ingredient);
          }
        }
        await tx.insert('GardenPlot', {
          'crop': crop.name,
        }, conflictAlgorithm: ConflictAlgorithm.ignore);
        await tx.insert('GardenSlot', {
          'slot': slot,
          'crop': crop.name,
          'ready_ms': now.add(crop.growTime).millisecondsSinceEpoch,
        });
      });

  Future<void> harvest(GardenPlant plant, DateTime now) =>
      db.transaction((tx) async {
        final nowMs = now.millisecondsSinceEpoch;
        if (plant.slot == null) {
          await tx.rawUpdate(
            'UPDATE GardenPlot SET stock = stock + 1, ready_ms = NULL '
            'WHERE crop = ? AND ready_ms = ? AND ready_ms <= ?',
            [plant.crop.name, plant.readyMs, nowMs],
          );
          return;
        }
        final removed = await tx.delete(
          'GardenSlot',
          where: 'slot = ? AND crop = ? AND ready_ms = ? AND ready_ms <= ?',
          whereArgs: [plant.slot, plant.crop.name, plant.readyMs, nowMs],
        );
        if (removed == 1) {
          await tx.rawUpdate(
            'UPDATE GardenPlot SET stock = stock + 1 WHERE crop = ?',
            [plant.crop.name],
          );
        }
      });

  Future<void> feedTrainingFood(Crop crop) => db.transaction((tx) async {
    if (!crop.isTrainingFood) throw ArgumentError.value(crop);
    final today = DateTime.now();
    final ids = equippedUmaIds(await player(tx));
    var improved = false;
    for (final id in ids) {
      final owned = (await tx.query(
        'Uma',
        where: 'id = ?',
        whereArgs: [id],
      )).single;
      final current = owned['carrot_quarters'] as int;
      final boost = crop.sharedBoostQuarters(id, current);
      if (boost == current) continue;
      improved = true;
      await tx.update(
        'Uma',
        {'carrot_quarters': boost},
        where: 'id = ?',
        whereArgs: [id],
      );
    }
    if (improved) {
      await _spendCrop(tx, crop);
      for (final id in ids) {
        await _recordUmaNeed(tx, id, today, UmaNeed.meal, 1);
      }
    }
  });

  Future<void> reserveOnlineApple(String reservation) =>
      db.transaction((tx) async {
        final existing = await tx.query(
          'OnlineAppleUse',
          where: 'reservation = ?',
          whereArgs: [reservation],
        );
        if (existing.isNotEmpty) return;
        await _spendCrop(tx, Crop.apple);
        await tx.insert('OnlineAppleUse', {'reservation': reservation});
      });

  Future<void> refundOnlineApple(String reservation) =>
      db.transaction((tx) async {
        if (await tx.delete(
              'OnlineAppleUse',
              where: 'reservation = ?',
              whereArgs: [reservation],
            ) ==
            1) {
          await tx.rawUpdate(
            'UPDATE GardenPlot SET stock = stock + 1 WHERE crop = ?',
            [Crop.apple.name],
          );
        }
      });

  static Future<void> _spendCrop(DatabaseExecutor tx, Crop crop) async {
    final changed = await tx.rawUpdate(
      'UPDATE GardenPlot SET stock = stock - 1 WHERE crop = ? AND stock > 0',
      [crop.name],
    );
    if (changed != 1)
      throw StateError(
        'Harvest ${crop.label.toLowerCase()} before using this boost.',
      );
  }

  static Future<void> _migrateGateSave(Database db) async {
    await db.execute(
      'ALTER TABLE Player ADD COLUMN gates INTEGER NOT NULL DEFAULT 0',
    );
    await db.execute(
      'ALTER TABLE Uma ADD COLUMN points INTEGER NOT NULL DEFAULT 0',
    );
    await db.rawUpdate('UPDATE Player SET gates = lifetime / ?', [
      _previousGateInterval,
    ]);
    await db.rawUpdate('UPDATE Uma SET points = (level - 1) * ?', [5]);
    await db.execute('PRAGMA defer_foreign_keys = ON');
    const oldIds = [
      'dawn',
      'clover',
      'pepper',
      'linen',
      'fern',
      'cinder',
      'cobalt',
      'saffron',
      'silver',
      'aurora',
      'opal',
      'velvet',
    ];
    for (var i = 0; i < oldIds.length; i++) {
      final old = oldIds[i], id = catalog[i].id;
      await db.update('Uma', {'id': id}, where: 'id = ?', whereArgs: [old]);
      for (final slot in ['active', 'bench1', 'bench2']) {
        await db.update(
          'Player',
          {slot: id},
          where: '$slot = ?',
          whereArgs: [old],
        );
      }
      await db.update(
        'GachaHistory',
        {'uma_id': id},
        where: 'uma_id = ?',
        whereArgs: [old],
      );
    }
  }
}
