import json
import os
import sqlite3
import sys

database, folder = sys.argv[1:]


def pack(text):
    bits, width, left = "", 2, 2
    for letter in text:
        bits += "0" * width + format(ord(letter), "08b")[::-1]
        for _ in range(2):
            left -= 1
            if not left:
                left, width = 2 ** width, width + 1
    bits += format(2, f"0{width}b")[::-1]
    bits += "0" * (15 - len(bits) % 15)
    return "".join(chr(int(bits[at:at + 15], 2) + 32) for at in range(0, len(bits), 15)) + " "


with sqlite3.connect(database) as db:
    if not db.execute("PRAGMA user_version").fetchone()[0]:
        db.executescript("""
            CREATE TABLE storage_sync_data (ext_id TEXT NOT NULL PRIMARY KEY, data TEXT, sync_change_counter INTEGER NOT NULL DEFAULT 1);
            CREATE TABLE storage_sync_mirror (guid TEXT NOT NULL PRIMARY KEY, ext_id TEXT UNIQUE, data TEXT,
                CHECK((ext_id IS NULL AND data IS NULL) OR (ext_id IS NOT NULL AND data IS NOT NULL)));
            CREATE TABLE meta (key TEXT PRIMARY KEY, value NOT NULL) WITHOUT ROWID;
            PRAGMA user_version = 2;
        """)
    for name, config in ("addon@darkreader.org", "darkreader.json"), ("clipper@obsidian.md", "clipper.json"):
        row = db.execute("SELECT data FROM storage_sync_data WHERE ext_id = ?", (name,)).fetchone()
        old = json.loads(row and row[0] or "{}")
        with open(os.path.join(folder, config), encoding="utf-8") as file:
            new = json.load(file)
        if template := new.pop("template", None):
            key = template["id"]
            new[f"template_{key}"] = [pack(json.dumps(template))]
            new["template_list"] = [key] + [one for one in old.get("template_list", []) if one != key]
            new["general_settings"] = old.get("general_settings", {}) | new["general_settings"]
        db.execute("INSERT OR REPLACE INTO storage_sync_data (ext_id, data) VALUES (?, ?)", (name, json.dumps(old | new)))
