import 'dart:async';
import 'package:universal_io/io.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:pkscope_core/pkscope_core.dart'
    show
        CloudSyncDao,
        DatabaseMigrator,
        DatabaseUpdateService,
        DbUpdatePrefs,
        EventDistribution,
        EventDistributionDao,
        EventInstance,
        EventInstanceDao,
        PokemonDao,
        PokemonStatusBatchItem,
        ScannerTemplateDao,
        ShinyHuntDao,
        UserDexDao;
import 'package:sqflite/sqflite.dart';
import '../models/pokemon.dart';
import '../models/user_dex.dart';
import '../utils/notification_helper.dart';
import '../i18n/strings.g.dart';
import 'package:sqflite_common_ffi_web/sqflite_ffi_web.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/special_dex_models.dart';
import '../models/ribbon.dart';
import '../models/shiny_hunt.dart';
import 'database_path_helper.dart';

/// Thrown when a selected `.sqlite` backup fails header, integrity, or schema checks.
class InvalidSqliteBackupException implements Exception {
  final String message;

  const InvalidSqliteBackupException(this.message);

  @override
  String toString() => 'InvalidSqliteBackupException: $message';
}

/// Central database service providing access to the application's SQLite databases.
///
/// Implements a dual-database architecture delegating to focused DAOs:
/// - [pokemonDao]: Read-only queries and in-memory caches on `pokedex.sqlite`.
/// - [userDexDao]: CRUD operations for user dexes, folders, and pokemon caught states on `user_data.sqlite`.
/// - [shinyHuntDao]: CRUD operations for shiny hunts and phases on `user_data.sqlite`.
/// - [cloudSyncDao]: Cloud sync export and schema-resilient transactional merge on `user_data.sqlite`.
/// - [DatabaseMigrator]: Schema definitions, idempotent migrations, and indexes.
class DatabaseService {
  /// The singleton instance of [DatabaseService].
  static final DatabaseService instance = DatabaseService._init();
  static Database? _appDatabase;
  static Future<Database>? _appDbInitFuture;
  static Future<Database>? _appDbTransitionFuture;
  static Future<void> _appDbLifecycleChain = Future<void>.value();
  static Database? _userDatabase;
  static Future<Database>? _userDbInitFuture;
  static Future<void>? _userDbTransitionFuture;
  static Future<void> _userDbLifecycleChain = Future<void>.value();
  static Future<void>? _migrationFuture;
  bool _lastPendingSwapDeferred = false;

  /// Incremented whenever local OTA DB update state changes (e.g. background staging).
  final ValueNotifier<int> dbUpdateStateRevision = ValueNotifier<int>(0);

  /// Notifies UI listeners (such as [UpdatesCard]) that OTA DB state changed on disk.
  void notifyDbUpdateStateChanged() {
    dbUpdateStateRevision.value++;
  }

  @visibleForTesting
  static Future<List<int>> Function()? bundledPokedexBytesLoaderOverride;

  @visibleForTesting
  static int? minSupportedSchemaVersionOverride;

  @visibleForTesting
  static Future<bool> Function(DatabaseUpdateService)? applyPendingOverride;

  /// DAO for Pokémon reference data and in-memory caches.
  late final PokemonDao pokemonDao;

  /// DAO for user-created Dexes, folder hierarchies, and Pokémon tracking statuses.
  late final UserDexDao userDexDao;

  /// DAO for Shiny Hunt tracking.
  late final ShinyHuntDao shinyHuntDao;

  /// DAO for OCR-Scanner Templates.
  late final ScannerTemplateDao scannerTemplateDao;

  /// DAO for Cloud Sync export and transactional merge.
  late final CloudSyncDao cloudSyncDao;

  /// Read-only DAO for official Event Dex distributions (with live overlay support).
  late final EventDistributionDao eventDistributionDao;

  /// DAO for collector Event Instances (multiple copies & proof media metadata).
  late final EventInstanceDao eventInstanceDao;

  DatabaseService._init() {
    DatabaseMigrator.onLog ??= (msg) => debugPrint(msg);
    DatabaseMigrator.onError ??= (msg) => NotificationHelper.showError(msg);
    pokemonDao = PokemonDao(() => appDatabase, onLog: (msg) => debugPrint(msg));
    userDexDao = UserDexDao(() => userDatabase);
    shinyHuntDao = ShinyHuntDao(() => userDatabase);
    scannerTemplateDao = ScannerTemplateDao(() => userDatabase);
    cloudSyncDao = CloudSyncDao(() => userDatabase);
    eventDistributionDao = EventDistributionDao(() => appDatabase);
    eventInstanceDao = EventInstanceDao(() => userDatabase);
  }

  /// Clears in-memory caches of static reference data in [pokemonDao] and [eventDistributionDao].
  void clearMemoryCache() {
    pokemonDao.clearMemoryCache();
    eventDistributionDao.clearMemoryCache();
  }

  static Future<void> _ensureMigration() {
    _migrationFuture ??= DatabasePathHelper.migrateLegacyDocumentsDatabasesIfNeeded();
    return _migrationFuture!;
  }

  @visibleForTesting
  static void resetMigrationForTesting() {
    _migrationFuture = null;
  }

  /// Returns the read-only application database (`pokedex.sqlite`).
  Future<Database> get appDatabase async {
    final transition = _appDbTransitionFuture;
    if (transition != null) return transition;
    if (_appDatabase != null && _appDatabase!.isOpen) return _appDatabase!;
    final pendingInit = _appDbInitFuture;
    if (pendingInit != null) return pendingInit;
    final future = _initAppDB('pokedex.sqlite');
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

  @visibleForTesting
  static void setAppDatabaseForTesting(Database? db) {
    _appDbTransitionFuture = null;
    _appDbInitFuture = null;
    _appDatabase = db;
  }

  @visibleForTesting
  static void setUserDatabaseForTesting(Database? db) {
    _userDbTransitionFuture = null;
    _userDbInitFuture = null;
    _userDatabase = db;
  }

  @visibleForTesting
  Future<void> closeAppDatabaseForTesting() async {
    _appDbTransitionFuture = null;
    _appDbInitFuture = null;
    if (_appDatabase != null && _appDatabase!.isOpen) {
      await _appDatabase!.close();
    }
    _appDatabase = null;
    clearMemoryCache();
  }

  /// Creates a [DatabaseUpdateService] bound to the resolved portable database directory.
  Future<DatabaseUpdateService?> createDatabaseUpdateService() async {
    if (kIsWeb) return null;
    final dir = await DatabasePathHelper.resolveDatabaseDirectory();
    if (dir.isEmpty) return null;
    DatabaseFactory? activeFactory;
    try {
      activeFactory = databaseFactory;
    } catch (_) {
      activeFactory = null;
    }
    return DatabaseUpdateService(
      databaseDirectory: dir,
      databaseFactory: activeFactory,
      onLog: (msg) => debugPrint(msg),
    );
  }

  static Future<T> _runAppDbLifecycle<T>(Future<T> Function() action) {
    final next = _appDbLifecycleChain.then((_) => action());
    _appDbLifecycleChain = next.then((_) {}, onError: (_) {});
    return next;
  }

  static Future<T> _runUserDbLifecycle<T>(Future<T> Function() action) {
    final next = _userDbLifecycleChain.then((_) => action());
    _userDbLifecycleChain = next.then((_) {}, onError: (_) {});
    return next;
  }

  /// Closes the reference database handle, clears in-memory caches, and reopens
  /// `pokedex.sqlite` (applying any staged `.pending` update or bundled reset).
  ///
  /// Returns `true` if the database reopened cleanly with no deferred pending
  /// swap, or `false` if a staged `.pending` file remained unapplied (e.g. due
  /// to a file lock held by another process).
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
        clearMemoryCache();
        final db = await _initAppDB('pokedex.sqlite');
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

  /// Resets `pokedex.sqlite` back to the app-bundled asset database and clears pending OTA state.
  Future<void> resetAppDatabaseToBundled({
    bool pinBundled = true,
    Future<List<int>> Function()? loadAssetBytesOverride,
  }) {
    if (kIsWeb) return Future<void>.value();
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
      DatabaseUpdateService? updateService;
      try {
        if (_appDatabase != null && _appDatabase!.isOpen) {
          await _appDatabase!.close();
          _appDatabase = null;
        }
        clearMemoryCache();

        updateService = await createDatabaseUpdateService();
        if (updateService != null) {
          await updateService.stageResetToBundled(pinBundled: pinBundled);
        }

        final path = await DatabasePathHelper.resolveDatabasePath('pokedex.sqlite');
        await _deleteWalFiles(path);
        final bytes = loadAssetBytesOverride != null
            ? Uint8List.fromList(await loadAssetBytesOverride())
            : await _loadBundledPokedexBytes('pokedex.sqlite');

        await databaseFactory.writeDatabaseBytes(path, bytes);
        if (updateService != null) {
          final bakFile = File(updateService.backupDbPath);
          if (await bakFile.exists()) {
            try {
              await bakFile.delete();
            } catch (_) {}
          }
        }
        final prefs = await SharedPreferences.getInstance();
        await prefs.setInt('app_db_version', _currentAppDbVersion);

        if (updateService != null) {
          await updateService.markBundledActive(clearPending: true);
        }

        final db = await _initAppDB('pokedex.sqlite');
        _appDatabase = db;
        completer.complete(db);
      } catch (e, st) {
        if (!completer.isCompleted) {
          completer.completeError(e, st);
        }
        rethrow;
      } finally {
        updateService?.dispose();
        if (identical(_appDbInitFuture, completer.future)) {
          _appDbInitFuture = null;
        }
        if (identical(_appDbTransitionFuture, completer.future)) {
          _appDbTransitionFuture = null;
        }
      }
    });
  }

  Future<Uint8List> _loadBundledPokedexBytes(String fileName) async {
    if (bundledPokedexBytesLoaderOverride != null) {
      return Uint8List.fromList(await bundledPokedexBytesLoaderOverride!());
    }
    final data = await rootBundle.load('assets/db/$fileName');
    return data.buffer.asUint8List(
      data.offsetInBytes,
      data.lengthInBytes,
    );
  }

  Future<void> _deleteWalFiles(String path) async {
    if (kIsWeb) return;
    for (final ext in const ['-wal', '-shm']) {
      final aux = File('$path$ext');
      if (aux.existsSync()) {
        try {
          aux.deleteSync();
        } catch (_) {}
      }
    }
  }

  static const int currentAppDbVersion = 33;
  static const int _currentAppDbVersion = currentAppDbVersion;

  Future<Database> _initAppDB(String fileName) async {
    _lastPendingSwapDeferred = false;
    await _ensureMigration();

    String path = fileName;
    DatabaseFactory factory = kIsWeb ? databaseFactoryFfiWeb : databaseFactory;
    DatabaseUpdateService? updateService;

    if (!kIsWeb) {
      path = await DatabasePathHelper.resolveDatabasePath(fileName);
      updateService = await createDatabaseUpdateService();
    }

    try {
      final bool canUseReadOnlyTestAsset =
          !kIsWeb &&
          fileName == 'pokedex.sqlite' &&
          DatabasePathHelper.isRunningInTestEnvironment &&
          !DatabasePathHelper.hasDirectoryOverride &&
          bundledPokedexBytesLoaderOverride == null &&
          applyPendingOverride == null &&
          minSupportedSchemaVersionOverride == null &&
          !File(path).existsSync();

      if (canUseReadOnlyTestAsset) {
        final bundledAssetPath =
            DatabasePathHelper.resolveBundledAssetDatabasePath(fileName);
        if (bundledAssetPath != null) {
          return await factory.openDatabase(
            bundledAssetPath,
            options: OpenDatabaseOptions(
              readOnly: true,
              onOpen: (db) async {
                await db.rawQuery('PRAGMA busy_timeout = 30000;');
                await db.rawQuery('PRAGMA temp_store = MEMORY;');
              },
            ),
          );
        }
      }

      final prefs = await SharedPreferences.getInstance();
      final int storedDbVersion = prefs.getInt('app_db_version') ?? 0;
      final bool dbExists = await factory.databaseExists(path);
      final localState = updateService != null
          ? await updateService.loadLocalState()
          : null;

      final int minSchema =
          minSupportedSchemaVersionOverride ??
          DatabaseUpdateService.minSupportedSchemaVersion;
      final bool hasIncompatibleActiveSchema =
          localState != null &&
          !localState.isBundled &&
          (localState.activeSchemaVersion < minSchema ||
              localState.activeSchemaVersion >
                  DatabaseUpdateService.effectiveSupportedSchemaVersion);
      final bool isAppUpgrade =
          storedDbVersion > 0 && storedDbVersion < _currentAppDbVersion;
      final bool allowBundledOnAppUpgrade =
          localState == null ||
          (localState.autoUpdateEnabled && !localState.isPinned);
      final bool needsBundledExtract =
          !dbExists ||
          (localState?.pendingResetToBundled ?? false) ||
          hasIncompatibleActiveSchema ||
          (storedDbVersion == 0 && (localState == null || localState.isBundled)) ||
          (isAppUpgrade && allowBundledOnAppUpgrade);

      if (needsBundledExtract) {
        try {
          if (_appDatabase != null && _appDatabase!.isOpen) {
            await _appDatabase!.close();
            _appDatabase = null;
          }
          await _deleteWalFiles(path);
          final bytes = await _loadBundledPokedexBytes(fileName);
          await factory.writeDatabaseBytes(path, bytes);
          if (updateService != null) {
            final pendingFile = File(updateService.pendingDbPath);
            if (await pendingFile.exists()) {
              try {
                await pendingFile.delete();
              } catch (_) {}
            }
            final bakFile = File(updateService.backupDbPath);
            if (await bakFile.exists()) {
              try {
                await bakFile.delete();
              } catch (_) {}
            }
          }
          await prefs.setInt('app_db_version', _currentAppDbVersion);
          if (updateService != null) {
            await updateService.markBundledActive(
              clearPending: true,
              clearIncompatiblePin: hasIncompatibleActiveSchema,
            );
          }
          debugPrint(
            "App-Datenbank erfolgreich auf Version $_currentAppDbVersion aktualisiert.",
          );
        } catch (e) {
          if (localState?.pendingResetToBundled ?? false) {
            _lastPendingSwapDeferred = true;
          }
          NotificationHelper.showError('${t.error_db_init} $e');
          if (!dbExists) rethrow;
        }
      } else {
        if (storedDbVersion < _currentAppDbVersion) {
          await prefs.setInt('app_db_version', _currentAppDbVersion);
        }
        if (updateService != null) {
          try {
            if (applyPendingOverride != null) {
              await applyPendingOverride!(updateService);
            } else {
              await updateService.applyPendingUpdateIfPresent();
            }
          } catch (e) {
            _lastPendingSwapDeferred = true;
            debugPrint('Pending DB update swap deferred due to lock/error: $e');
          }
        }
      }

      Future<Database> openRefDb() {
        return factory.openDatabase(
          path,
          options: OpenDatabaseOptions(
            version: 1,
            onDowngrade: (db, oldVersion, newVersion) async {},
            onOpen: (db) async {
              // Use rawQuery for PRAGMA statements to avoid Android SQLiteDatabase execSQL query checks
              await db.rawQuery('PRAGMA busy_timeout = 30000;');
              await db.rawQuery('PRAGMA synchronous = NORMAL;');
              await db.rawQuery('PRAGMA temp_store = MEMORY;');
              await DatabaseMigrator.ensureAppDatabaseIndexes(db);
            },
          ),
        );
      }

      try {
        return await openRefDb();
      } catch (e) {
        if (updateService != null) {
          final rolledBack = await updateService.rollbackFromBackupIfNeeded();
          if (rolledBack) {
            try {
              return await openRefDb();
            } catch (_) {}
          }
          // Final fallback: extract bundled DB from assets
          try {
            await _deleteWalFiles(path);
            final bytes = await _loadBundledPokedexBytes(fileName);
            await factory.writeDatabaseBytes(path, bytes);
            await updateService.markBundledActive(clearPending: true);
            return await openRefDb();
          } catch (_) {}
        }
        rethrow;
      }
    } finally {
      updateService?.dispose();
    }
  }

  /// Returns the read-write user database (`user_data.sqlite`).
  Future<Database> get userDatabase async {
    while (true) {
      final transition = _userDbTransitionFuture;
      if (transition == null) break;
      try {
        await transition;
      } catch (_) {}
    }
    if (_userDatabase != null && _userDatabase!.isOpen) return _userDatabase!;
    final pendingInit = _userDbInitFuture;
    if (pendingInit != null) return pendingInit;
    final future = _initUserDB('user_data.sqlite');
    _userDbInitFuture = future;
    try {
      _userDatabase = await future;
      return _userDatabase!;
    } finally {
      if (identical(_userDbInitFuture, future)) {
        _userDbInitFuture = null;
      }
    }
  }

  /// Runs VACUUM on the user database to reclaim storage space from deleted entries.
  /// Also checkpoints and truncates the WAL file on non-web platforms.
  Future<void> vacuumUserDatabase() async {
    final db = await userDatabase;
    await db.execute('VACUUM;');
    if (!kIsWeb) {
      try {
        await db.rawQuery('PRAGMA wal_checkpoint(TRUNCATE);');
      } catch (_) {}
    }
  }

  Future<Database> _initUserDB(String fileName) async {
    await _ensureMigration();

    String path = fileName;
    DatabaseFactory factory = kIsWeb ? databaseFactoryFfiWeb : databaseFactory;

    if (!kIsWeb) {
      path = await DatabasePathHelper.resolveDatabasePath(fileName);
    }

    return await factory.openDatabase(
      path,
      options: OpenDatabaseOptions(
        version: 22,
        onCreate: DatabaseMigrator.createUserDataTables,
        onUpgrade: DatabaseMigrator.upgradeUserDataTables,
        onDowngrade: DatabaseMigrator.downgradeUserDataTables,
        onOpen: (db) async {
          // Use rawQuery for PRAGMA statements to avoid Android SQLiteDatabase execSQL query checks
          await db.rawQuery('PRAGMA busy_timeout = 30000;');
          if (!kIsWeb) {
            await db.rawQuery('PRAGMA journal_mode = WAL;');
          }
          await db.rawQuery('PRAGMA synchronous = NORMAL;');
          await DatabaseMigrator.cleanOrphanedUserDataBeforeFk(db);
          await db.rawQuery('PRAGMA foreign_keys = ON;');
          await DatabaseMigrator.ensureUserDataIndexes(db);
        },
      ),
    );
  }

  // --- Static Migrator Forwarders for Backwards Compatibility ---

  /// Creates all core user data tables (`user_dexes`, `folders`, `folder_structure`, `user_pokemon`, `shiny_hunts`).
  static Future<void> createUserDataTables(Database db, int version) =>
      DatabaseMigrator.createUserDataTables(db, version);

  /// Adds a new column to [table] if it does not already exist.
  static Future<void> addColumnIfNotExists(
    DatabaseExecutor db,
    String table,
    String column,
    String definition,
  ) =>
      DatabaseMigrator.addColumnIfNotExists(db, table, column, definition);

  /// Handles database downgrade scenarios non-destructively.
  static Future<void> downgradeUserDataTables(
    Database db,
    int oldVersion,
    int newVersion,
  ) =>
      DatabaseMigrator.downgradeUserDataTables(db, oldVersion, newVersion);

  /// Ensures high-performance B-tree indexes are present on user data tables.
  static Future<void> ensureUserDataIndexes(DatabaseExecutor db) =>
      DatabaseMigrator.ensureUserDataIndexes(db);

  /// Ensures composite and lookup indexes are created on large static app database tables.
  static Future<void> ensureAppDatabaseIndexes(DatabaseExecutor db) =>
      DatabaseMigrator.ensureAppDatabaseIndexes(db);

  /// Upgrades user database schema sequentially across versions using idempotent alter table statements.
  static Future<void> upgradeUserDataTables(
    Database db,
    int oldVersion,
    int newVersion,
  ) =>
      DatabaseMigrator.upgradeUserDataTables(db, oldVersion, newVersion);

  Future<List<EventDistribution>> getAllEventDistributions({
    bool forceRefresh = false,
  }) =>
      eventDistributionDao.getAllEvents(forceRefresh: forceRefresh);

  Future<List<EventInstance>> getAllEventInstances({
    bool includeDeleted = false,
  }) =>
      eventInstanceDao.getAllInstances(includeDeleted: includeDeleted);

  Future<List<EventInstance>> getEventInstancesForDex(String dexId) =>
      eventInstanceDao.getInstancesForDex(dexId);

  Future<List<EventInstance>> getEventInstancesForEvent(
    String dexId,
    String eventId,
  ) =>
      eventInstanceDao.getInstancesForEvent(dexId, eventId);

  Future<void> saveEventInstance(EventInstance instance) =>
      eventInstanceDao.saveInstance(instance);

  Future<void> deleteEventInstance(String instanceId) =>
      eventInstanceDao.deleteInstance(instanceId);

  // --- PokemonDao Forwarders ---

  Future<List<Map<String, dynamic>>> getShinyLocks(int pokemonId) =>
      pokemonDao.getShinyLocks(pokemonId);

  Future<List<Map<String, dynamic>>> getAllShinyLocks() =>
      pokemonDao.getAllShinyLocks();

  Future<List<Pokemon>> getAllPokemon() => pokemonDao.getAllPokemon();

  Future<Map<String, List<int>>> getAllDexOrders() => pokemonDao.getAllDexOrders();

  Future<Map<String, String>> getBallUrls() => pokemonDao.getBallUrls();

  Future<Map<String, Map<String, List<String>>>?> getEncounters(int pokemonId) =>
      pokemonDao.getEncounters(pokemonId);

  Future<Map<String, Map<String, String>>> getAllLocationNames({
    List<String>? languages,
  }) => pokemonDao.getAllLocationNames(languages: languages);

  Future<List<Map<String, dynamic>>> getEncountersForLocation(
    String canonicalLocation, {
    List<String>? versions,
  }) => pokemonDao.getEncountersForLocation(
    canonicalLocation,
    versions: versions,
  );

  Future<Set<String>> getAvailableLocationsForVersions(List<String> versions) =>
      pokemonDao.getAvailableLocationsForVersions(versions);

  Future<Map<String, dynamic>?> getEvolutionChain(int chainId) =>
      pokemonDao.getEvolutionChain(chainId);

  Future<Map<String, dynamic>?> getMatchingBalls(String uniqueId) =>
      pokemonDao.getMatchingBalls(uniqueId);

  Future<List<int>?> getGen1BaseStats(int pokemonId) =>
      pokemonDao.getGen1BaseStats(pokemonId);

  Future<Map<int, Map<String, dynamic>>> getGen12PreEvolutions() =>
      pokemonDao.getGen12PreEvolutions();

  Future<int> getDefaultLevel(int pokemonId) =>
      pokemonDao.getDefaultLevel(pokemonId);

  Future<List<String>> getShinyCategories(int pokemonId) =>
      pokemonDao.getShinyCategories(pokemonId);

  Future<int> getMovesCount() => pokemonDao.getMovesCount();

  Future<int> getAbilitiesCount() => pokemonDao.getAbilitiesCount();

  Future<List<PokeAbility>> getAllAbilities() => pokemonDao.getAllAbilities();

  Future<List<PokeMove>> getAllMoves() => pokemonDao.getAllMoves();

  Future<List<PokemonLearnset>> getPokemonForMove(int moveId) =>
      pokemonDao.getPokemonForMove(moveId);

  Future<List<PokemonLearnset>> getPokemonForAbility(int abilityId) =>
      pokemonDao.getPokemonForAbility(abilityId);

  Future<List<Ribbon>> getAllRibbons() => pokemonDao.getAllRibbons();

  Future<List<String>> getAvailableVersionGroups(int pokemonId) =>
      pokemonDao.getAvailableVersionGroups(pokemonId);

  Future<int> getBasePokemonId(int chainId) =>
      pokemonDao.getBasePokemonId(chainId);

  Future<List<Map<String, dynamic>>> getSpecialObtainables() =>
      pokemonDao.getSpecialObtainables();

  Future<Map<String, String>?> getGenderDifference(int pokemonId) =>
      pokemonDao.getGenderDifference(pokemonId);

  // --- UserDexDao Forwarders ---

  Future<List<UserDex>> getAllUserDexes() => userDexDao.getAllUserDexes();

  Future<void> saveUserDex(UserDex dex) => userDexDao.saveUserDex(dex);

  Future<void> saveUserDexWithPokemon(UserDex dex) =>
      userDexDao.saveUserDexWithPokemon(dex);

  Future<void> deleteUserDex(String dexId) => userDexDao.deleteUserDex(dexId);

  Future<void> savePokemonStatus(
    String dexId,
    String uniqueId, {
    bool? isCaught,
    bool? isShiny,
    bool? isIgnored,
    bool? isAlpha,
    List<String>? ribbons,
    List<String>? teraTypes,
    List<String>? languages,
    PokemonEntryMetadata? metadata,
  }) =>
      userDexDao.savePokemonStatus(
        dexId,
        uniqueId,
        isCaught: isCaught,
        isShiny: isShiny,
        isIgnored: isIgnored,
        isAlpha: isAlpha,
        ribbons: ribbons,
        teraTypes: teraTypes,
        languages: languages,
        metadata: metadata,
      );

  Future<void> saveMultiplePokemonStatuses(
    String dexId,
    List<PokemonStatusBatchItem> items,
  ) =>
      userDexDao.saveMultiplePokemonStatuses(dexId, items);

  Future<int> cleanupOrphanedPokemon(
    String dexId,
    Set<String> activeUniqueIds,
  ) =>
      userDexDao.cleanupOrphanedPokemon(dexId, activeUniqueIds);

  Future<List<DexFolder>> getAllFolders() => userDexDao.getAllFolders();

  Future<void> saveFolder(DexFolder folder) => userDexDao.saveFolder(folder);

  Future<void> deleteFolder(String folderId, {bool recursive = false}) =>
      userDexDao.deleteFolder(folderId, recursive: recursive);

  Future<Map<String, List<String>>> getStructure() => userDexDao.getStructure();

  Future<void> saveStructure(Map<String, List<String>> structure) =>
      userDexDao.saveStructure(structure);

  Future<void> clearUserData() => userDexDao.clearUserData();

  /// Replaces local user data inside a single atomic SQLite transaction using
  /// soft-delete tombstones (and `user_pokemon` soft-resets) so subsequent
  /// Google Drive patch-merges propagate removals instead of resurrecting them.
  Future<void> restoreFullBackupTransactionally({
    required List<DexFolder> folders,
    required List<UserDex> dexes,
    required Map<String, List<String>> structure,
    List<ShinyHunt> shinyHunts = const [],
    List<Map<String, dynamic>> scannerTemplates = const [],
    List<EventInstance> eventInstances = const [],
  }) async {
    final db = await userDatabase;
    await db.transaction((txn) async {
      await txn.rawQuery('PRAGMA defer_foreign_keys = ON;');

      var maxExistingUpdatedAt = 0;
      const tablesToCheck = [
        'user_dexes',
        'folders',
        'folder_structure',
        'user_pokemon',
        'shiny_hunts',
        'event_instances',
        'scanner_templates',
      ];
      for (final table in tablesToCheck) {
        final info = await txn.rawQuery("PRAGMA table_info('$table')");
        if (info.isEmpty) continue;
        final hasUpdatedAt =
            info.any((r) => r['name'].toString().toLowerCase() == 'updated_at');
        if (!hasUpdatedAt) continue;
        final rows = await txn.rawQuery(
          'SELECT COALESCE(MAX(updated_at), 0) AS max_ts FROM $table',
        );
        final ts = (rows.first['max_ts'] as num?)?.toInt() ?? 0;
        if (ts > maxExistingUpdatedAt) {
          maxExistingUpdatedAt = ts;
        }
      }

      final now = DateTime.now().toUtc().millisecondsSinceEpoch;
      final baseTs = now > maxExistingUpdatedAt ? now : maxExistingUpdatedAt;
      final tombstoneNow = baseTs + 1;
      final restoreNow = tombstoneNow + 1;

      await userDexDao.softResetUserDataForRestore(
        executor: txn,
        tombstoneTimestampMs: tombstoneNow,
      );

      for (final folder in folders) {
        await userDexDao.saveFolder(
          folder,
          executor: txn,
          updatedAtOverride: restoreNow,
        );
      }

      for (final dex in dexes) {
        await userDexDao.saveUserDexWithPokemon(
          dex,
          executor: txn,
          updatedAtOverride: restoreNow,
        );
      }

      await userDexDao.saveStructure(
        structure,
        executor: txn,
        updatedAtOverride: restoreNow,
      );

      for (final hunt in shinyHunts) {
        await shinyHuntDao.saveShinyHunt(
          hunt,
          executor: txn,
          updatedAtOverride: restoreNow,
        );
      }

      if (scannerTemplates.isNotEmpty) {
        final tplInfo =
            await txn.rawQuery("PRAGMA table_info('scanner_templates')");
        if (tplInfo.isNotEmpty) {
          await scannerTemplateDao.mergeImportedTemplates(
            scannerTemplates,
            executor: txn,
            updatedAtOverride: restoreNow,
          );
        }
      }

      if (eventInstances.isNotEmpty) {
        final evInfo =
            await txn.rawQuery("PRAGMA table_info('event_instances')");
        if (evInfo.isNotEmpty) {
          for (final inst in eventInstances) {
            await eventInstanceDao.saveInstance(
              inst,
              executor: txn,
              updatedAtOverride: restoreNow,
            );
          }
        }
      }
    });
  }

  // --- ShinyHuntDao Forwarders ---

  Future<List<ShinyHunt>> getAllShinyHunts({bool includeDeleted = false}) =>
      shinyHuntDao.getAllShinyHunts(includeDeleted: includeDeleted);

  Future<ShinyHunt?> getShinyHunt(String id) => shinyHuntDao.getShinyHunt(id);

  Future<void> saveShinyHunt(ShinyHunt hunt) => shinyHuntDao.saveShinyHunt(hunt);

  Future<void> deleteShinyHunt(String id, {bool softDelete = true}) =>
      shinyHuntDao.deleteShinyHunt(id, softDelete: softDelete);

  // --- ScannerTemplateDao Forwarders ---

  Future<List<Map<String, dynamic>>> getScannerTemplates({
    String? kind,
    bool includeDeleted = false,
  }) =>
      scannerTemplateDao.getTemplates(
        kind: kind,
        includeDeleted: includeDeleted,
      );

  Future<void> upsertScannerTemplate(Map<String, dynamic> row) =>
      scannerTemplateDao.upsertTemplate(row);

  Future<void> softDeleteScannerTemplate(String id, {int? timestampMs}) =>
      scannerTemplateDao.softDeleteTemplate(id, timestampMs: timestampMs);

  /// Flushes WAL pages into `user_data.sqlite` before a raw file backup
  /// without closing an active database handle.
  Future<void> checkpointUserDatabaseForExport() async {
    try {
      final db = _userDatabase;
      if (db != null && db.isOpen) {
        await db.rawQuery('PRAGMA wal_checkpoint(TRUNCATE)');
      }
    } catch (e) {
      debugPrint('WAL checkpoint skipped during export: $e');
    }
  }

  /// Closes the active `user_data.sqlite` connection after checkpointing WAL pages.
  Future<void> closeUserDatabase() async {
    final db = _userDatabase;
    _userDatabase = null;
    if (db != null && db.isOpen) {
      try {
        if (!kIsWeb) {
          await db.rawQuery('PRAGMA wal_checkpoint(TRUNCATE);');
        }
      } catch (e) {
        debugPrint('WAL checkpoint skipped on closeUserDatabase: $e');
      }
      try {
        await db.close();
      } catch (e) {
        debugPrint('Error closing userDatabase: $e');
      }
    }
  }

  /// Creates a consistent, self-contained SQLite snapshot at [targetSnapshotPath]
  /// using `VACUUM INTO`, folding any uncommitted `-wal` pages without running
  /// schema migrations.
  ///
  /// Returns `false` when snapshot creation fails (e.g. corrupted DB file) so
  /// callers can fall back to a raw 1:1 file copy.
  Future<bool> exportUserDatabaseSnapshot(
    String sourceDbPath,
    String targetSnapshotPath,
  ) async {
    if (kIsWeb) return false;
    final targetFile = File(targetSnapshotPath);
    if (await targetFile.exists()) {
      await targetFile.delete();
    }
    final escapedTarget = targetSnapshotPath.replaceAll("'", "''");
    Database? tempDb;
    try {
      final activeDb = _userDatabase;
      final bool useActiveDb =
          activeDb != null &&
          activeDb.isOpen &&
          _areSameFilePaths(activeDb.path, sourceDbPath);

      if (useActiveDb) {
        await activeDb.execute("VACUUM INTO '$escapedTarget'");
        return await targetFile.exists();
      }

      tempDb = await databaseFactory.openDatabase(
        sourceDbPath,
        options: OpenDatabaseOptions(singleInstance: false),
      );
      await tempDb.execute("VACUUM INTO '$escapedTarget'");
      return await targetFile.exists();
    } catch (e) {
      debugPrint('VACUUM INTO snapshot failed, falling back to raw copy: $e');
      try {
        if (await targetFile.exists()) {
          await targetFile.delete();
        }
      } catch (_) {}
      return false;
    } finally {
      if (tempDb != null && tempDb.isOpen) {
        try {
          await tempDb.close();
        } catch (_) {}
      }
    }
  }

  /// Validates that [filePath] is a non-corrupt PKScope user SQLite database.
  Future<void> validateUserDatabaseFile(String filePath) async {
    final file = File(filePath);
    if (!await file.exists()) {
      throw const InvalidSqliteBackupException('Selected file does not exist.');
    }

    const sqliteMagic = <int>[
      0x53, 0x51, 0x4c, 0x69, 0x74, 0x65, 0x20, 0x66,
      0x6f, 0x72, 0x6d, 0x61, 0x74, 0x20, 0x33, 0x00,
    ];
    final raf = await file.open();
    try {
      final header = await raf.read(sqliteMagic.length);
      if (header.length < sqliteMagic.length) {
        throw const InvalidSqliteBackupException('File is not a SQLite database.');
      }
      for (var i = 0; i < sqliteMagic.length; i++) {
        if (header[i] != sqliteMagic[i]) {
          throw const InvalidSqliteBackupException('Invalid SQLite file header.');
        }
      }
    } finally {
      await raf.close();
    }

    Database? db;
    try {
      db = await databaseFactory.openDatabase(
        filePath,
        options: OpenDatabaseOptions(readOnly: true, singleInstance: false),
      );
      final quickCheck = await db.rawQuery('PRAGMA quick_check;');
      final checkResult = quickCheck.isNotEmpty
          ? quickCheck.first.values.first?.toString().toLowerCase()
          : null;
      if (checkResult != 'ok') {
        throw InvalidSqliteBackupException(
          'SQLite integrity check failed: ${checkResult ?? 'unknown'}',
        );
      }

      final tables = await db.rawQuery(
        "SELECT name FROM sqlite_master WHERE type = 'table' AND name IN ('user_dexes', 'folders');",
      );
      if (tables.length < 2) {
        throw const InvalidSqliteBackupException(
          'Missing PKScope user database tables (user_dexes / folders).',
        );
      }
    } on InvalidSqliteBackupException {
      rethrow;
    } catch (e) {
      throw InvalidSqliteBackupException('Failed to inspect SQLite backup: $e');
    } finally {
      if (db != null && db.isOpen) {
        try {
          await db.close();
        } catch (_) {}
      }
    }
  }

  static bool _areSameFilePaths(String pathA, String pathB) {
    final normA = p.normalize(File(pathA).absolute.path);
    final normB = p.normalize(File(pathB).absolute.path);
    if (!kIsWeb && Platform.isWindows) {
      return normA.toLowerCase() == normB.toLowerCase();
    }
    return normA == normB;
  }

  /// Replaces the local `user_data.sqlite` with [sourcePath] after validation,
  /// keeping a single rotating `<targetPath>.pre_restore.bak` safety backup of
  /// the previous database after success and rolling back if reopening fails.
  Future<void> replaceUserDatabaseFromFile(
    String sourcePath, {
    String? targetDbPathOverride,
    Future<void> Function()? reopenOverride,
  }) async {
    if (kIsWeb && targetDbPathOverride == null) {
      throw UnsupportedError('Raw SQLite restore is not supported on Web.');
    }

    await validateUserDatabaseFile(sourcePath);

    final String targetPath =
        targetDbPathOverride ??
        await DatabasePathHelper.resolveDatabasePath('user_data.sqlite');

    if (_areSameFilePaths(sourcePath, targetPath)) {
      await checkpointUserDatabaseForExport();
      return;
    }

    final transitionCompleter = Completer<void>();
    transitionCompleter.future.ignore();
    _userDbTransitionFuture = transitionCompleter.future;

    return _runUserDbLifecycle(() async {
      try {
        final inFlightInit = _userDbInitFuture;
        if (inFlightInit != null) {
          try {
            await inFlightInit;
          } catch (_) {}
        }

        final targetFile = File(targetPath);
        await targetFile.parent.create(recursive: true);

        final bool hadTarget = await targetFile.exists();
        final String rotatingBackupPath = '$targetPath.pre_restore.bak';
        final String stagedPreRestorePath =
            '$targetPath.pre_restore_${DateTime.now().microsecondsSinceEpoch}.tmp';
        bool hasStagedPreRestore = false;

        if (hadTarget) {
          hasStagedPreRestore = await exportUserDatabaseSnapshot(
            targetPath,
            stagedPreRestorePath,
          );
        }

        await closeUserDatabase();

        if (hadTarget && !hasStagedPreRestore) {
          try {
            await targetFile.copy(stagedPreRestorePath);
            hasStagedPreRestore = await File(stagedPreRestorePath).exists();
          } catch (_) {
            hasStagedPreRestore = false;
          }
        }

        final String backupPrefix =
            '$targetPath.pre_restore_${DateTime.now().microsecondsSinceEpoch}.bak';
        final List<({File original, File backup})> safetyBackups = [];

        Future<void> stageBackup(File original, String suffix) async {
          if (await original.exists()) {
            final backup = File('$backupPrefix$suffix');
            await original.copy(backup.path);
            safetyBackups.add((original: original, backup: backup));
          }
        }

        if (hadTarget) {
          await stageBackup(targetFile, '');
          await stageBackup(File('$targetPath-wal'), '-wal');
          await stageBackup(File('$targetPath-shm'), '-shm');
        }

        Future<void> cleanupBackups() async {
          for (final entry in safetyBackups) {
            try {
              if (await entry.backup.exists()) {
                await entry.backup.delete();
              }
            } catch (_) {}
          }
        }

        Future<void> cleanupStagedPreRestore() async {
          try {
            final stagedFile = File(stagedPreRestorePath);
            if (await stagedFile.exists()) {
              await stagedFile.delete();
            }
          } catch (_) {}
        }

        Future<void> promoteStagedPreRestore() async {
          if (!hasStagedPreRestore) return;
          final stagedFile = File(stagedPreRestorePath);
          if (!await stagedFile.exists()) return;
          final rotatingFile = File(rotatingBackupPath);
          try {
            if (await rotatingFile.exists()) {
              await rotatingFile.delete();
            }
            try {
              await stagedFile.rename(rotatingBackupPath);
            } catch (_) {
              await stagedFile.copy(rotatingBackupPath);
              await cleanupStagedPreRestore();
            }
          } catch (e) {
            debugPrint('Failed to rotate pre-restore SQLite backup: $e');
          }
        }

        try {
          await _deleteWalFiles(targetPath);
          await File(sourcePath).copy(targetPath);

          if (reopenOverride != null) {
            await reopenOverride();
          } else {
            _userDatabase = await _initUserDB('user_data.sqlite');
          }
          await promoteStagedPreRestore();
          await cleanupBackups();
          await cleanupStagedPreRestore();
        } catch (e) {
          await closeUserDatabase();
          await _deleteWalFiles(targetPath);
          try {
            if (await targetFile.exists()) {
              await targetFile.delete();
            }
          } catch (_) {}

          for (final entry in safetyBackups) {
            try {
              if (await entry.backup.exists()) {
                await entry.backup.copy(entry.original.path);
              }
            } catch (_) {}
          }
          await cleanupBackups();
          await cleanupStagedPreRestore();
          rethrow;
        }
      } finally {
        if (identical(_userDbTransitionFuture, transitionCompleter.future)) {
          _userDbTransitionFuture = null;
        }
        if (!transitionCompleter.isCompleted) {
          transitionCompleter.complete();
        }
      }
    });
  }

  // --- CloudSyncDao Forwarders ---

  Future<Map<String, dynamic>> exportCloudSyncData() async {
    DbUpdatePrefs? prefs;
    if (!kIsWeb) {
      final updateService = await createDatabaseUpdateService();
      if (updateService != null) {
        try {
          final state = await updateService.loadLocalState();
          prefs = state.toPrefs();
        } catch (e) {
          debugPrint('Failed to load db_update_prefs for export: $e');
        } finally {
          updateService.dispose();
        }
      }
    }
    return cloudSyncDao.exportCloudSyncData(dbUpdatePrefs: prefs);
  }

  Future<void> mergeCloudSyncData(Map<String, dynamic> cloudData) =>
      cloudSyncDao.mergeCloudSyncData(cloudData);
}
