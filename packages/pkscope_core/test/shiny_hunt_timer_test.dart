import 'package:pkscope_core/pkscope_core.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:test/test.dart';

void main() {
  setUpAll(() {
    sqfliteFfiInit();
  });

  ShinyHunt makeHunt({
    String id = 'h1',
    String status = 'active',
    int totalTimeSeconds = 0,
    DateTime? createdAt,
    DateTime? updatedAt,
    DateTime? timerStartedAt,
    DateTime? lastInteractionAt,
    List<ShinyPauseInterval>? pauseHistory,
  }) {
    final base = createdAt ?? DateTime.utc(2026, 12, 27, 10, 0, 0);
    return ShinyHunt(
      id: id,
      title: 'Pikachu Hunt',
      pokemonId: 25,
      pokemonName: 'Pikachu',
      game: 'Scarlet',
      generation: 9.0,
      method: 'Wild',
      baseOdds: 4096.0,
      status: status,
      totalTimeSeconds: totalTimeSeconds,
      createdAt: base,
      updatedAt: updatedAt ?? base,
      timerStartedAt: timerStartedAt,
      lastInteractionAt: lastInteractionAt,
      pauseHistory: pauseHistory,
    );
  }

  group('ShinyHunt persistent timestamp timer', () {
    test('effectiveTotalTimeSeconds computes live elapsed while active, frozen while paused/completed', () {
      final t0 = DateTime.utc(2026, 12, 27, 10, 0, 0);
      final hunt = makeHunt(
        totalTimeSeconds: 120,
        timerStartedAt: t0,
        lastInteractionAt: t0,
      );

      expect(hunt.effectiveTotalTimeSeconds(now: t0.add(const Duration(seconds: 45))), 165);
      expect(hunt.effectiveTotalTimeSeconds(now: t0.add(const Duration(hours: 2))), 7320);

      // Clock skew backwards must never subtract time
      expect(hunt.effectiveTotalTimeSeconds(now: t0.subtract(const Duration(minutes: 5))), 120);

      // Paused hunt ignores timerStartedAt even if stale
      final paused = makeHunt(
        status: 'paused',
        totalTimeSeconds: 120,
        timerStartedAt: t0,
      );
      expect(paused.effectiveTotalTimeSeconds(now: t0.add(const Duration(hours: 3))), 120);

      // Completed hunt ignores elapsed delta
      final completed = makeHunt(
        status: 'completed',
        totalTimeSeconds: 300,
        timerStartedAt: t0,
      );
      expect(completed.effectiveTotalTimeSeconds(now: t0.add(const Duration(hours: 3))), 300);

      // Legacy active hunt with null timerStartedAt returns stored totalTimeSeconds
      final legacy = makeHunt(
        status: 'active',
        totalTimeSeconds: 1234,
        timerStartedAt: null,
      );
      expect(legacy.effectiveTotalTimeSeconds(now: t0.add(const Duration(days: 5))), 1234);
    });

    test('applyPause, applyResume, applyComplete, applyReopen maintain timer and pauseHistory invariants', () {
      final t0 = DateTime.utc(2026, 12, 27, 10, 0, 0);
      final hunt = makeHunt(timerStartedAt: t0, lastInteractionAt: t0);

      // Pause after 10 minutes
      final tPause1 = t0.add(const Duration(minutes: 10));
      hunt.applyPause(now: tPause1);
      expect(hunt.isPaused, isTrue);
      expect(hunt.totalTimeSeconds, 600);
      expect(hunt.timerStartedAt, isNull);
      expect(hunt.pauseHistory, hasLength(1));
      expect(hunt.pauseHistory.last.pausedAt, tPause1);
      expect(hunt.pauseHistory.last.resumedAt, isNull);

      // Calling applyPause twice is idempotent and does not duplicate pause intervals
      hunt.applyPause(now: tPause1.add(const Duration(minutes: 5)));
      expect(hunt.pauseHistory, hasLength(1));
      expect(hunt.totalTimeSeconds, 600);

      // Resume after 30 minutes of pause
      final tResume1 = tPause1.add(const Duration(minutes: 30));
      hunt.applyResume(now: tResume1);
      expect(hunt.isActive, isTrue);
      expect(hunt.totalTimeSeconds, 600);
      expect(hunt.timerStartedAt, tResume1);
      expect(hunt.lastInteractionAt, tResume1);
      expect(hunt.pauseHistory.last.resumedAt, tResume1);

      // Complete after 5 more minutes of hunting
      final tComplete = tResume1.add(const Duration(minutes: 5));
      hunt.applyComplete(now: tComplete, ballUsed: 'ultra-ball');
      expect(hunt.isCompleted, isTrue);
      expect(hunt.totalTimeSeconds, 900);
      expect(hunt.timerStartedAt, isNull);
      expect(hunt.completedAt, tComplete);
      expect(hunt.ballUsed, 'ultra-ball');

      // Reopen resumes cleanly without adding completed time
      final tReopen = tComplete.add(const Duration(hours: 2));
      hunt.applyReopen(now: tReopen);
      expect(hunt.isActive, isTrue);
      expect(hunt.totalTimeSeconds, 900);
      expect(hunt.completedAt, isNull);
      expect(hunt.ballUsed, isNull);
      expect(hunt.timerStartedAt, tReopen);
      expect(hunt.lastInteractionAt, tReopen);
    });

    test('applyComplete while paused closes open pause interval without adding pause time', () {
      final t0 = DateTime.utc(2026, 12, 27, 10, 0, 0);
      final hunt = makeHunt(timerStartedAt: t0, lastInteractionAt: t0);
      final tPause = t0.add(const Duration(minutes: 4));
      hunt.applyPause(now: tPause);

      final tDone = tPause.add(const Duration(hours: 1));
      hunt.applyComplete(now: tDone);
      expect(hunt.isCompleted, isTrue);
      expect(hunt.totalTimeSeconds, 240);
      expect(hunt.pauseHistory.last.resumedAt, tDone);
      expect(hunt.timerStartedAt, isNull);
    });

    test('applyAfkAutoPauseIfExceeded pauses strictly at deadline and records pause interval', () {
      final t0 = DateTime.utc(2026, 12, 27, 10, 0, 0);
      final hunt = makeHunt(
        totalTimeSeconds: 60,
        timerStartedAt: t0,
        lastInteractionAt: t0,
      );

      // Not exceeded yet at +9m59s with 10m timeout
      expect(
        hunt.applyAfkAutoPauseIfExceeded(
          timeout: const Duration(minutes: 10),
          now: t0.add(const Duration(minutes: 9, seconds: 59)),
        ),
        isFalse,
      );
      expect(hunt.isActive, isTrue);

      // Exceeded at +25m -> folds time strictly up to +10m (60 + 600 = 660)
      final tLate = t0.add(const Duration(minutes: 25));
      expect(
        hunt.applyAfkAutoPauseIfExceeded(
          timeout: const Duration(minutes: 10),
          now: tLate,
        ),
        isTrue,
      );
      final expectedDeadline = t0.add(const Duration(minutes: 10));
      expect(hunt.isPaused, isTrue);
      expect(hunt.totalTimeSeconds, 660);
      expect(hunt.timerStartedAt, isNull);
      expect(hunt.pauseHistory, hasLength(1));
      expect(hunt.pauseHistory.last.pausedAt, expectedDeadline);
    });

    test('toMap and fromMap round-trip timer_started_at and last_interaction_at (including null)', () {
      final t0 = DateTime.utc(2026, 12, 27, 10, 0, 0);
      final t1 = DateTime.utc(2026, 12, 27, 10, 5, 0);
      final hunt = makeHunt(timerStartedAt: t0, lastInteractionAt: t1);

      final map = hunt.toMap();
      expect(map['timer_started_at'], t0.millisecondsSinceEpoch);
      expect(map['last_interaction_at'], t1.millisecondsSinceEpoch);

      final restored = ShinyHunt.fromMap(map);
      expect(restored.timerStartedAt?.millisecondsSinceEpoch, t0.millisecondsSinceEpoch);
      expect(restored.lastInteractionAt?.millisecondsSinceEpoch, t1.millisecondsSinceEpoch);

      // Legacy row without timer fields
      final legacyMap = Map<String, dynamic>.from(map)
        ..remove('timer_started_at')
        ..remove('last_interaction_at');
      final legacy = ShinyHunt.fromMap(legacyMap);
      expect(legacy.timerStartedAt, isNull);
      expect(legacy.lastInteractionAt, isNull);
    });

    test('formatElapsedDuration formats HH:MM:SS cleanly including >99 hours and negative clamp', () {
      expect(ShinyHunt.formatElapsedDuration(-5), '00:00:00');
      expect(ShinyHunt.formatElapsedDuration(0), '00:00:00');
      expect(ShinyHunt.formatElapsedDuration(65), '00:01:05');
      expect(ShinyHunt.formatElapsedDuration(3661), '01:01:01');
      expect(ShinyHunt.formatElapsedDuration(360000), '100:00:00');
    });

    test('DatabaseMigrator upgrades v16 shiny_hunts to v17 and preserves data on downgrade', () async {
      final db = await databaseFactoryFfi.openDatabase(
        inMemoryDatabasePath,
        options: OpenDatabaseOptions(singleInstance: false),
      );
      try {
        await db.execute('''
          CREATE TABLE shiny_hunts (
            id TEXT PRIMARY KEY,
            title TEXT,
            pokemon_id INTEGER,
            pokemon_name TEXT,
            pokemon_form_id INTEGER,
            target_dex_id TEXT,
            target_unique_id TEXT,
            game TEXT,
            generation REAL,
            method TEXT,
            has_shiny_charm INTEGER DEFAULT 0,
            base_odds REAL,
            spawns_per_encounter INTEGER DEFAULT 1,
            current_encounters INTEGER DEFAULT 0,
            prior_phase_encounters INTEGER DEFAULT 0,
            increment_step INTEGER DEFAULT 1,
            status TEXT DEFAULT 'active',
            phase INTEGER DEFAULT 1,
            phase_history TEXT DEFAULT '[]',
            pause_history TEXT DEFAULT '[]',
            total_time_seconds INTEGER DEFAULT 0,
            ball_used TEXT,
            notes TEXT,
            hunting_type TEXT,
            created_at INTEGER,
            updated_at INTEGER,
            completed_at INTEGER,
            deleted_at INTEGER DEFAULT 0
          )
        ''');
        await db.insert('shiny_hunts', {
          'id': 'legacy-1',
          'title': 'Legacy Hunt',
          'pokemon_id': 1,
          'pokemon_name': 'Bulbasaur',
          'game': 'FireRed',
          'generation': 3.0,
          'method': 'Soft Reset',
          'base_odds': 8192.0,
          'total_time_seconds': 500,
          'status': 'active',
          'created_at': 1000,
          'updated_at': 2000,
          'deleted_at': 0,
        });

        // Upgrade v16 -> v17
        await DatabaseMigrator.upgradeUserDataTables(db, 16, 17);
        final cols = (await db.rawQuery('PRAGMA table_info(shiny_hunts)'))
            .map((r) => r['name']?.toString())
            .toSet();
        expect(cols, contains('timer_started_at'));
        expect(cols, contains('last_interaction_at'));

        // Downgrade v17 -> v16 preserves data and columns
        await DatabaseMigrator.downgradeUserDataTables(db, 17, 16);
        final rows = await db.query('shiny_hunts', where: 'id = ?', whereArgs: ['legacy-1']);
        expect(rows, hasLength(1));
        expect(rows.first['total_time_seconds'], 500);

        // Re-upgrade v16 -> v17 is idempotent
        await DatabaseMigrator.upgradeUserDataTables(db, 16, 17);
        final rowsAfter = await db.query('shiny_hunts', where: 'id = ?', whereArgs: ['legacy-1']);
        expect(rowsAfter, hasLength(1));
      } finally {
        await db.close();
      }
    });
  });
}
