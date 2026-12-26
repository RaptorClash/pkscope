import 'package:args/command_runner.dart';
import '../render/cli_table.dart';
import 'cli_commands.dart';

/// CLI command group for PKScope's Event Dex (`events list|show|instances|add-instance|delete-instance|sync-feed`).
class EventsCommand extends Command<int> {
  @override
  final name = 'events';
  @override
  final description =
      'Inspect Event Dex distributions, collector instances, and live event feed.';

  EventsCommand(CliContext ctx) {
    addSubcommand(_EventsListCommand(ctx));
    addSubcommand(_EventsShowCommand(ctx));
    addSubcommand(_EventsInstancesCommand(ctx));
    addSubcommand(_EventsAddInstanceCommand(ctx));
    addSubcommand(_EventsDeleteInstanceCommand(ctx));
    addSubcommand(_EventsSyncFeedCommand(ctx));
  }
}

class _EventsListCommand extends BaseCliCommand {
  @override
  final name = 'list';
  @override
  final description = 'List official event distributions with optional filters.';

  _EventsListCommand(super.ctx) {
    argParser
      ..addOption('gen', help: 'Filter by generation (1–9).')
      ..addOption('region', help: 'Filter by region code (GLOBAL, EU, NA, JP, KR, TW_HK, IN_LIFE).')
      ..addOption('category', help: 'Filter by category (MAIN_GEN1..9, HOME, SPINOFF).')
      ..addOption('type', help: 'Filter by distribution type (WIFI, SERIAL_CODE, QR_CODE, etc.).')
      ..addOption('lifecycle', help: 'Filter by status (upcoming, active, permanent, expired).')
      ..addOption('pokemon', help: 'Filter by National Dex Pokémon ID.')
      ..addOption('q', help: 'Free-text search (title, OT, code).')
      ..addFlag('json', negatable: false, help: 'Output as JSON.');
  }

  @override
  Future<int> run() => withGateway((gw) async {
    final res = argResults!;
    final events = await gw.listEvents(
      generation: int.tryParse(res['gen']?.toString() ?? ''),
      region: res['region']?.toString(),
      category: res['category']?.toString(),
      type: res['type']?.toString(),
      lifecycle: res['lifecycle']?.toString(),
      pokemonId: int.tryParse(res['pokemon']?.toString() ?? ''),
      searchQuery: res['q']?.toString(),
    );
    if (ctx.isJson() || res['json'] == true) {
      ctx.writeJson({'events': events});
      return 0;
    }
    if (events.isEmpty) {
      ctx.out.writeln('No event distributions matched.');
      return 0;
    }
    ctx.out.writeln(
      CliTable.render(
        headers: const ['Event ID', 'Pokemon', 'Gen', 'Region', 'Status', 'Title'],
        rows: [
          for (final e in events)
            [
              '${e['event_id']}',
              '#${e['pokemon_id']}',
              '${e['generation']}',
              '${e['region_code']}',
              '${e['lifecycle_status']}',
              '${e['title_en']}',
            ],
        ],
        useColor: ctx.useColor,
      ),
    );
    return 0;
  });
}

class _EventsShowCommand extends BaseCliCommand {
  @override
  final name = 'show';
  @override
  final description = 'Show full metadata for one event distribution.';

  _EventsShowCommand(super.ctx) {
    argParser.addFlag('json', negatable: false, help: 'Output as JSON.');
  }

  @override
  Future<int> run() async {
    final rest = argResults?.rest ?? const [];
    if (rest.isEmpty) {
      ctx.err.writeln('Usage: events show <event_id>');
      return 64;
    }
    return withGateway((gw) async {
      final ev = await gw.getEventById(rest.first);
      if (ev == null) {
        ctx.err.writeln('Event "${rest.first}" not found.');
        return 1;
      }
      if (ctx.isJson() || (argResults?['json'] == true)) {
        ctx.writeJson(ev);
        return 0;
      }
      ctx.out.writeln('${ev['title_en']} (${ev['event_id']})');
      ctx.out.writeln('Pokémon: #${ev['pokemon_id']} | Gen ${ev['generation']} | ${ev['category']} | ${ev['region_code']}');
      ctx.out.writeln('OT: ${ev['ot_name']} | TID: ${ev['trainer_id']} | Level: ${ev['level']} | Ball: ${ev['pokeball']}');
      ctx.out.writeln('Status: ${ev['lifecycle_status']} (${ev['start_date']} -> ${ev['end_date']})');
      if ((ev['serial_code']?.toString() ?? '').isNotEmpty) {
        ctx.out.writeln('Code: ${ev['serial_code']}');
      }
      if ((ev['redeem_instructions_en']?.toString() ?? '').isNotEmpty) {
        ctx.out.writeln('Redeem: ${ev['redeem_instructions_en']}');
      }
      return 0;
    });
  }
}

class _EventsInstancesCommand extends BaseCliCommand {
  @override
  final name = 'instances';
  @override
  final description = 'List collector event copies for a Dex.';

  _EventsInstancesCommand(super.ctx) {
    argParser
      ..addOption('event', help: 'Optional event_id filter.')
      ..addFlag('json', negatable: false, help: 'Output as JSON.');
  }

  @override
  Future<int> run() async {
    final rest = argResults?.rest ?? const [];
    if (rest.isEmpty) {
      ctx.err.writeln('Usage: events instances <dex_id> [--event <event_id>]');
      return 64;
    }
    return withGateway((gw) async {
      final list = await gw.listEventInstances(
        rest.first,
        eventId: argResults?['event']?.toString(),
      );
      if (ctx.isJson() || (argResults?['json'] == true)) {
        ctx.writeJson({'instances': list});
        return 0;
      }
      if (list.isEmpty) {
        ctx.out.writeln('No collector copies logged.');
        return 0;
      }
      ctx.out.writeln(
        CliTable.render(
          headers: const ['ID', 'Event ID', 'Lang', 'Date', 'Nature', 'Notes'],
          rows: [
            for (final i in list)
              [
                '${i['id']}',
                '${i['eventId'] ?? i['event_id']}',
                '${i['language'] ?? ''}',
                '${i['redeemDate'] ?? i['redeem_date'] ?? ''}',
                '${i['nature'] ?? ''}',
                '${i['notes'] ?? ''}',
              ],
          ],
          useColor: ctx.useColor,
        ),
      );
      return 0;
    });
  }
}

class _EventsAddInstanceCommand extends BaseCliCommand {
  @override
  final name = 'add-instance';
  @override
  final description = 'Add a collector copy for an event distribution.';

  _EventsAddInstanceCommand(super.ctx) {
    argParser
      ..addOption('lang', defaultsTo: 'GER', help: 'Language tag (GER/ENG/JPN/...).')
      ..addOption('date', help: 'Redeem date (YYYY-MM-DD).')
      ..addOption('nature', help: 'Nature name.')
      ..addOption('proofs', help: 'Comma-separated proof tags.')
      ..addOption('notes', help: 'Free-text notes.')
      ..addFlag('json', negatable: false, help: 'Output as JSON.');
  }

  @override
  Future<int> run() async {
    final rest = argResults?.rest ?? const [];
    if (rest.length < 2) {
      ctx.err.writeln('Usage: events add-instance <dex_id> <event_id> [options]');
      return 64;
    }
    return withGateway((gw) async {
      final res = argResults!;
      final proofsRaw = res['proofs']?.toString() ?? '';
      final proofTypes = proofsRaw
          .split(',')
          .map((s) => s.trim())
          .where((s) => s.isNotEmpty)
          .toList();
      final created = await gw.createEventInstance(rest[0], {
        'event_id': rest[1],
        'language': res['lang']?.toString() ?? '',
        'redeem_date': res['date']?.toString() ??
            DateTime.now().toIso8601String().split('T').first,
        'nature': res['nature']?.toString() ?? '',
        'proof_types': proofTypes,
        'notes': res['notes']?.toString() ?? '',
      });
      if (ctx.isJson() || res['json'] == true) {
        ctx.writeJson(created);
      } else {
        ctx.out.writeln('Added event copy ${created['id']} for ${rest[1]}.');
      }
      return 0;
    });
  }
}

class _EventsDeleteInstanceCommand extends BaseCliCommand {
  @override
  final name = 'delete-instance';
  @override
  final description = 'Delete a collector event copy by ID.';

  _EventsDeleteInstanceCommand(super.ctx) {
    argParser.addFlag('json', negatable: false, help: 'Output as JSON.');
  }

  @override
  Future<int> run() async {
    final rest = argResults?.rest ?? const [];
    if (rest.length < 2) {
      ctx.err.writeln('Usage: events delete-instance <dex_id> <instance_id>');
      return 64;
    }
    return withGateway((gw) async {
      await gw.deleteEventInstance(rest[0], rest[1]);
      if (ctx.isJson() || (argResults?['json'] == true)) {
        ctx.writeJson({'deleted': true, 'id': rest[1]});
      } else {
        ctx.out.writeln('Deleted event copy ${rest[1]}.');
      }
      return 0;
    });
  }
}

class _EventsSyncFeedCommand extends BaseCliCommand {
  @override
  final name = 'sync-feed';
  @override
  final description = 'Refresh or reset the optional events_updates.json live overlay.';

  _EventsSyncFeedCommand(super.ctx) {
    argParser
      ..addFlag('reset', negatable: false, help: 'Clear cached live overlay and revert to base DB.')
      ..addFlag('json', negatable: false, help: 'Output as JSON.');
  }

  @override
  Future<int> run() => withGateway((gw) async {
    final reset = argResults?['reset'] == true;
    final res = await gw.syncEventFeed(reset: reset);
    if (ctx.isJson() || (argResults?['json'] == true)) {
      ctx.writeJson(res);
    } else {
      ctx.out.writeln(
        reset
            ? 'Cleared event feed live overlay.'
            : 'Synced ${res['count']} live event records.',
      );
    }
    return 0;
  });
}
