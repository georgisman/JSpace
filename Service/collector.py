"""Private WSGI collector. Deploy behind a rate-limiting HTTPS proxy, with request logs off."""
import json
import os
import sqlite3
from contextlib import closing

FAMILIES = {"firefox", "chrome", "vscode", "vlc", "blender", "other"}
KINDS = {"application", "cache", "logs", "savedState", "preferences", "support",
         "container", "webKit", "cookies", "httpStorage", "scripts"}


def parse(body):
    event = json.loads(body.decode("utf-8"))
    if type(event) is not dict or set(event) != {"version", "family", "categories"}:
        raise ValueError
    family, kinds = event["family"], event["categories"]
    if type(event["version"]) is not int or event["version"] != 1 or family not in FAMILIES:
        raise ValueError
    if type(kinds) is not list or not 1 <= len(kinds) <= len(KINDS) or len(set(kinds)) != len(kinds):
        raise ValueError
    if not set(kinds) <= KINDS:
        raise ValueError
    return [(family, kind) for kind in kinds]


def application(env, start_response):
    def finish(status):
        start_response(status, [("Cache-Control", "no-store")])
        return [b""]

    if env.get("PATH_INFO") != "/v1/cleanup" or env.get("REQUEST_METHOD") != "POST":
        return finish("404 Not Found")
    try:
        length = int(env.get("CONTENT_LENGTH", ""))
        if not 0 < length <= 512 or env.get("CONTENT_TYPE") != "application/json":
            raise ValueError
        rows = parse(env["wsgi.input"].read(length))
    except (ValueError, TypeError):
        return finish("400 Bad Request")

    with closing(sqlite3.connect(os.environ["JSPACE_COUNTER_DB"])) as db, db:
        db.execute("""CREATE TABLE IF NOT EXISTS totals (
                    family TEXT, category TEXT, count INTEGER, PRIMARY KEY(family, category))""")
        db.executemany("""INSERT INTO totals VALUES (?, ?, 1)
                       ON CONFLICT(family, category) DO UPDATE SET count = count + 1""", rows)
    return finish("204 No Content")
