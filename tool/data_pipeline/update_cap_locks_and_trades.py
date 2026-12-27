import sqlite3
from pathlib import Path

BASE_DIR = Path(__file__).resolve().parent
REPO_ROOT = BASE_DIR.parent.parent

CAPS = [
    'original-cap',
    'hoenn-cap',
    'sinnoh-cap',
    'unova-cap',
    'kalos-cap',
    'alola-cap',
    'world-cap',
]
COSPLAY_FORMS = ['cosplay', 'rock-star', 'belle', 'pop-star', 'phd', 'libre']


def update_db(db_path: Path, *, vacuum: bool = True) -> None:
    """Idempotently deduplicates shiny_locks, enforces uniqueness, and updates cap/cosplay/starter/trade entries."""
    conn = sqlite3.connect(str(db_path))
    try:
        c = conn.cursor()

        # Normalize NULL key columns so uniqueness and deduplication treat them consistently
        c.execute("UPDATE shiny_locks SET form_name = 'normal' WHERE form_name IS NULL")
        c.execute("UPDATE shiny_locks SET game_version = 'all' WHERE game_version IS NULL")

        # Remove any existing duplicate (pokemon_id, form_name, game_version) rows, keeping the latest id
        c.execute(
            """
            DELETE FROM shiny_locks
            WHERE id NOT IN (
                SELECT MAX(id)
                FROM shiny_locks
                GROUP BY pokemon_id, form_name, game_version
            )
            """
        )

        # Enforce uniqueness even on legacy databases lacking a table-level UNIQUE constraint
        c.execute(
            """
            CREATE UNIQUE INDEX IF NOT EXISTS idx_shiny_locks_unique
            ON shiny_locks (pokemon_id, form_name, game_version)
            """
        )

        c.execute(
            "UPDATE special_obtainable SET form = 'alola' "
            "WHERE obtain_type = 'trade' AND (game_version LIKE '%let%go%' OR notes LIKE '%let%go%')"
        )
        for cap in CAPS:
            c.execute(
                "INSERT OR REPLACE INTO shiny_locks (pokemon_id, form_name, game_version, lock_type, notes) "
                "VALUES (25, ?, 'all', 'global', ?)",
                (cap, f"Pikachu mit Kappe ({cap}) ist niemals schillernd."),
            )
        c.execute(
            "INSERT OR REPLACE INTO shiny_locks (pokemon_id, form_name, game_version, lock_type, notes) "
            "VALUES (25, 'partner-cap', 'Schwert / Schild', 'edition', 'In Schwert/Schild schillernd gesperrt.')"
        )

        for cform in COSPLAY_FORMS:
            c.execute(
                "INSERT OR REPLACE INTO shiny_locks (pokemon_id, form_name, game_version, lock_type, notes) "
                "VALUES (25, ?, 'all', 'global', ?)",
                (cform, f"Globaler Shiny-Lock: Cosplay-Pikachu ({cform}) ist niemals schillernd erhältlich."),
            )

        c.execute(
            "INSERT OR REPLACE INTO shiny_locks (pokemon_id, form_name, game_version, lock_type, notes) "
            "VALUES (25, 'starter', 'all', 'global', ?)",
            ("Globaler Shiny-Lock: Starter-Pikachu (Let's Go) ist niemals schillernd erhältlich.",),
        )
        c.execute(
            "INSERT OR REPLACE INTO shiny_locks (pokemon_id, form_name, game_version, lock_type, notes) "
            "VALUES (133, 'starter', 'all', 'global', ?)",
            ("Globaler Shiny-Lock: Starter-Evoli (Let's Go) ist niemals schillernd erhältlich.",),
        )

        conn.commit()
        c.execute("PRAGMA journal_mode=DELETE;")
        if vacuum:
            c.execute("VACUUM;")
    finally:
        conn.close()


def main():
    for db_path in [REPO_ROOT / 'database' / 'pokedex.sqlite', REPO_ROOT / 'assets' / 'db' / 'pokedex.sqlite']:
        if not db_path.exists():
            continue
        update_db(db_path)
        print(f"Updated {db_path}")


if __name__ == '__main__':
    main()
