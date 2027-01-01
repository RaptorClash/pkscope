import 'dart:async';
import 'package:meta/meta.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:universal_io/io.dart';
import '../dao/cloud_sync_dao.dart';
import '../dao/database_migrator.dart';
import '../dao/event_distribution_dao.dart';
import '../dao/event_instance_dao.dart';
import '../dao/pokemon_dao.dart';
import '../dao/scanner_template_dao.dart';
import '../dao/shiny_hunt_dao.dart';
import '../dao/user_dex_dao.dart';
import '../identity/app_identity.dart';
import '../models/pokemon.dart';
import 'core_database_path_helper.dart';
import 'database_update_service.dart';

/// Pure-Dart SQLite database service for CLI, TUI, and headless operations.
///
/// Opens `user_data.sqlite` in WAL mode with a 5-second busy timeout so concurrent
/// readers/writers stay safe, and exposes `PRAGMA data_version` for offline live watching.
class CoreDatabaseService {
  final String databaseDirectory;
  final DatabaseFactory _factory;
  final void Function(String message)? onLog;

  Database? _appDatabase;
  Future<Database>? _appDbInitFuture;
  Future<Database>? _appDbTransitionFuture;
  Future<void> _appDbLifecycleChain = Future<void>.value();
  Database? _userDatabase;
  bool _lastPendingSwapDeferred = false;

  @visibleForTesting
  static Future<bool> Function(DatabaseUpdateService)? applyPendingOverride;

  late final PokemonDao pokemonDao;
  late final UserDexDao userDexDao;
  late final ShinyHuntDao shinyHuntDao;
  late final ScannerTemplateDao scannerTemplateDao;
  late final CloudSyncDao cloudSyncDao;
  late final EventDistributionDao eventDistributionDao;
  late final EventInstanceDao eventInstanceDao;

  CoreDatabaseService({
    String? databaseDirectory,
    DatabaseFactory? databaseFactory,
    this.onLog,
  }) : databaseDirectory = CoreDatabasePathHelper.resolveDatabaseDirectory(
         overrideDirectory: databaseDirectory,
       ),
       _factory = databaseFactory ?? _initFfiFactory() {
    pokemonDao = PokemonDao(() => appDatabase, onLog: onLog);
    userDexDao = UserDexDao(() => userDatabase);
    shinyHuntDao = ShinyHuntDao(() => userDatabase);
    scannerTemplateDao = ScannerTemplateDao(() => userDatabase);
    cloudSyncDao = CloudSyncDao(() => userDatabase);
    eventDistributionDao = EventDistributionDao(() => appDatabase);
    eventInstanceDao = EventInstanceDao(() => userDatabase);
  }

  static DatabaseFactory _initFfiFactory() {
    sqfliteFfiInit();
    return databaseFactoryFfi;
  }

  String get userDatabasePath => p.join(databaseDirectory, 'user_data.sqlite');

  String get appDatabasePath {
    final resolved = CoreDatabasePathHelper.resolveReferencePokedexPath(
      databaseDirectory,
    );
    return resolved ?? p.join(databaseDirectory, 'pokedex.sqlite');
  }

  /// Creates a [DatabaseUpdateService] bound to [databaseDirectory].
  DatabaseUpdateService createUpdateService({
    String manifestUrl = DatabaseUpdateService.defaultManifestUrl,
  }) {
    return DatabaseUpdateService(
      databaseDirectory: databaseDirectory,
      databaseFactory: _factory,
      manifestUrl: manifestUrl,
      onLog: onLog,
    );
  }

  Future<T> _runAppDbLifecycle<T>(Future<T> Function() action) {
    final next = _appDbLifecycleChain.then((_) => action());
    _appDbLifecycleChain = next.then((_) {}, onError: (_) {});
    return next;
  }

  /// Closes the active reference database handle, clears DAO caches, and
  /// reopens `pokedex.sqlite` (applying any staged `.pending` OTA update).
  ///
  /// Returns `true` if reopening completed without a deferred `.pending` swap,
  /// or `false` if a staged update could not be applied (e.g. due to a lock).
  Future<bool> reloadAppDatabase() {
    final completer = Completer<Database>();
    completer.future.ignore();
    _appDbTransitionFuture = completer.future;

    return _runAppDbLifecycle(() async {
      final inFlight = _appDbInitFuture;
      if (inFlight != null) {
        try {
          await inFlight;
        } catch (_) {}
      }

      _appDbInitFuture = completer.future;
      try {
        if (_appDatabase != null && _appDatabase!.isOpen) {
          await _appDatabase!.close();
          _appDatabase = null;
        }
        pokemonDao.clearMemoryCache();
        eventDistributionDao.clearMemoryCache();
        final db = await _openAppDatabase();
        _appDatabase = db;
        completer.complete(db);
        return !_lastPendingSwapDeferred;
      } catch (e, st) {
        if (!completer.isCompleted) {
          completer.completeError(e, st);
        }
        rethrow;
      } finally {
        if (identical(_appDbInitFuture, completer.future)) {
          _appDbInitFuture = null;
        }
        if (identical(_appDbTransitionFuture, completer.future)) {
          _appDbTransitionFuture = null;
        }
      }
    });
  }

  Future<Database> get userDatabase async {
    if (_userDatabase != null && _userDatabase!.isOpen) return _userDatabase!;
    _userDatabase = await _factory.openDatabase(
      userDatabasePath,
      options: OpenDatabaseOptions(
        version: 21,
        onCreate: DatabaseMigrator.createUserDataTables,
        onUpgrade: DatabaseMigrator.upgradeUserDataTables,
        onDowngrade: DatabaseMigrator.downgradeUserDataTables,
        onOpen: (db) async {
          await db.rawQuery('PRAGMA busy_timeout = 5000;');
          await db.rawQuery('PRAGMA journal_mode = WAL;');
          await db.rawQuery('PRAGMA synchronous = NORMAL;');
          await DatabaseMigrator.cleanOrphanedUserDataBeforeFk(db);
          await db.rawQuery('PRAGMA foreign_keys = ON;');
          await DatabaseMigrator.ensureUserDataIndexes(db);
        },
      ),
    );
    return _userDatabase!;
  }

  Future<Database> get appDatabase async {
    final transition = _appDbTransitionFuture;
    if (transition != null) return transition;
    if (_appDatabase != null && _appDatabase!.isOpen) return _appDatabase!;
    final pending = _appDbInitFuture;
    if (pending != null) return pending;

    final future = _openAppDatabase();
    _appDbInitFuture = future;
    try {
      _appDatabase = await future;
      return _appDatabase!;
    } finally {
      if (identical(_appDbInitFuture, future)) {
        _appDbInitFuture = null;
      }
    }
  }

  Future<Database> _openAppDatabase() async {
    _lastPendingSwapDeferred = false;
    final updateService = createUpdateService();
    try {
      try {
        if (applyPendingOverride != null) {
          await applyPendingOverride!(updateService);
        } else {
          await updateService.applyPendingUpdateIfPresent();
        }
      } catch (e) {
        _lastPendingSwapDeferred = true;
        onLog?.call('Deferred pending DB update swap due to lock/error: $e');
      }
      final path = appDatabasePath;
      if (!File(path).existsSync()) {
        throw StateError(
          'Reference pokedex.sqlite not found at "$path". '
          'Run the Flutter app once or point ${AppIdentity.dbDirEnvVar} to a valid database directory.',
        );
      }
      try {
        return await _factory.openDatabase(
          path,
          options: OpenDatabaseOptions(
            readOnly: true,
            onOpen: (db) async {
              await db.rawQuery('PRAGMA busy_timeout = 5000;');
            },
          ),
        );
      } catch (_) {
        final rolledBack = await updateService.rollbackFromBackupIfNeeded();
        if (!rolledBack) rethrow;
        return await _factory.openDatabase(
          path,
          options: OpenDatabaseOptions(
            readOnly: true,
            onOpen: (db) async {
              await db.rawQuery('PRAGMA busy_timeout = 5000;');
            },
          ),
        );
      }
    } finally {
      updateService.dispose();
    }
  }

  /// Returns SQLite's `PRAGMA data_version` counter for `user_data.sqlite`,
  /// which increments whenever *another* database connection commits a change.
  Future<int> readUserDataVersion() async {
    final db = await userDatabase;
    final rows = await db.rawQuery('PRAGMA data_version;');
    if (rows.isEmpty) return 0;
    final val = rows.first.values.first;
    return (val as num?)?.toInt() ?? 0;
  }

  /// Searches Pokémon across National Dex ID (`#6`, `6`) and all 9 franchise language columns.
  Future<List<Pokemon>> searchPokemon(String rawQuery, {int limit = 30}) async {
    final q = rawQuery.trim();
    if (q.isEmpty) return const [];

    final db = await appDatabase;
    final numericCandidate = q.startsWith('#') ? q.substring(1).trim() : q;
    final parsedId = int.tryParse(numericCandidate);

    List<Map<String, Object?>> pokeMaps;
    if (parsedId != null) {
      pokeMaps = await db.query(
        'pokemon',
        where: 'id = ?',
        whereArgs: [parsedId],
        limit: limit,
      );
    } else {
      final like = '%$q%';
      pokeMaps = await db.query(
        'pokemon',
        where: '''
          LOWER(name_de) LIKE LOWER(?) OR
          LOWER(name_en) LIKE LOWER(?) OR
          LOWER(name_fr) LIKE LOWER(?) OR
          LOWER(name_es) LIKE LOWER(?) OR
          LOWER(name_it) LIKE LOWER(?) OR
          name_ja LIKE ? OR
          name_ko LIKE ? OR
          name_zh_hans LIKE ? OR
          name_zh_hant LIKE ?
        ''',
        whereArgs: [like, like, like, like, like, like, like, like, like],
        orderBy: 'id ASC',
        limit: limit,
      );
    }

    if (pokeMaps.isEmpty) return const [];

    final ids = pokeMaps.map((m) => (m['id'] as num).toInt()).toList();
    final placeholders = List.filled(ids.length, '?').join(', ');
    final formMaps = await db.query(
      'forms',
      where: 'pokemon_id IN ($placeholders)',
      whereArgs: ids,
    );

    final formsByPoke = <int, List<PokemonForm>>{};
    for (final f in formMaps) {
      final pId = (f['pokemon_id'] as num?)?.toInt() ?? 0;
      formsByPoke.putIfAbsent(pId, () => []).add(PokemonForm.fromMap(f));
    }

    return pokeMaps
        .map(
          (p) => Pokemon.fromMap(
            p,
            formsByPoke[(p['id'] as num?)?.toInt() ?? 0] ?? const [],
          ),
        )
        .toList();
  }

  Future<void> close() async {
    if (_userDatabase != null && _userDatabase!.isOpen) {
      await _userDatabase!.close();
      _userDatabase = null;
    }
    if (_appDatabase != null && _appDatabase!.isOpen) {
      await _appDatabase!.close();
      _appDatabase = null;
    }
  }
}
