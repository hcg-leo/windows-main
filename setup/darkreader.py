import json
import sqlite3
import sys

database, config = sys.argv[1:]
name = "addon@darkreader.org"

with sqlite3.connect(database) as db:
    if not db.execute("PRAGMA user_version").fetchone()[0]:
        db.executescript("""
            CREATE TABLE storage_sync_data (ext_id TEXT NOT NULL PRIMARY KEY, data TEXT, sync_change_counter INTEGER NOT NULL DEFAULT 1);
            CREATE TABLE storage_sync_mirror (guid TEXT NOT NULL PRIMARY KEY, ext_id TEXT UNIQUE, data TEXT,
                CHECK((ext_id IS NULL AND data IS NULL) OR (ext_id IS NOT NULL AND data IS NOT NULL)));
            CREATE TABLE meta (key TEXT PRIMARY KEY, value NOT NULL) WITHOUT ROWID;
            PRAGMA user_version = 2;
        """)
    row = db.execute("SELECT data FROM storage_sync_data WHERE ext_id = ?", (name,)).fetchone()
    with open(config, encoding="utf-8") as file:
        settings = json.loads(row and row[0] or "{}") | json.load(file)
    db.execute("INSERT OR REPLACE INTO storage_sync_data (ext_id, data) VALUES (?, ?)", (name, json.dumps(settings)))
