"""SQLite audit log — records create/delete/reset-password/login actions."""

import os
import sqlite3
from datetime import datetime

DB_PATH = os.getenv("AUDIT_DB", os.path.join(os.path.dirname(__file__), "audit.db"))


def init_db():
    conn = sqlite3.connect(DB_PATH)
    conn.execute("""
        CREATE TABLE IF NOT EXISTS audit_log (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            timestamp TEXT NOT NULL,
            actor TEXT NOT NULL,
            action TEXT NOT NULL,
            target TEXT,
            details TEXT
        )
    """)
    conn.commit()
    conn.close()


def log(actor, action, target="", details=""):
    try:
        init_db()
        conn = sqlite3.connect(DB_PATH)
        conn.execute(
            "INSERT INTO audit_log (timestamp, actor, action, target, details) VALUES (?,?,?,?,?)",
            (datetime.now().strftime("%Y-%m-%d %H:%M:%S"), str(actor), str(action), str(target), str(details)),
        )
        conn.commit()
        conn.close()
    except Exception:
        pass  # audit should never break the app


def entries(limit=200):
    init_db()
    conn = sqlite3.connect(DB_PATH)
    rows = conn.execute(
        "SELECT id, timestamp, actor, action, target, details FROM audit_log ORDER BY id DESC LIMIT ?",
        (limit,),
    ).fetchall()
    conn.close()
    return [
        {"id": r[0], "timestamp": r[1], "actor": r[2], "action": r[3], "target": r[4], "details": r[5]}
        for r in rows
    ]
