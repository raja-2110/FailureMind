import os
import sqlite3
from datetime import datetime, timezone
from time import perf_counter
from fastapi import FastAPI, HTTPException

app = FastAPI(title="FailureMind", version="0.1.0")


def connect():
    if url := os.getenv("DATABASE_URL"):
        import psycopg
        return psycopg.connect(url, connect_timeout=3, options="-c statement_timeout=2500")
    return sqlite3.connect(os.getenv("LOCAL_DB", "checks.db"), timeout=2)


@app.get("/health")
def health():
    return {"status": "ok", "service": "FailureMind"}


@app.post("/api/v1/check")
def check():
    start = perf_counter()
    try:
        db = connect()
        try:
            with db:
                db.execute("CREATE TABLE IF NOT EXISTS checks (stamp TEXT PRIMARY KEY, ms REAL)")
                db.execute("SELECT 1").fetchone()
                elapsed = round((perf_counter() - start) * 1000, 2)
                stamp = datetime.now(timezone.utc).isoformat()
                args = "%s,%s" if os.getenv("DATABASE_URL") else "?,?"
                db.execute(f"INSERT INTO checks VALUES ({args})", (stamp, elapsed))
                db.execute("DELETE FROM checks WHERE stamp NOT IN (SELECT stamp FROM checks ORDER BY stamp DESC LIMIT 100)")
                rows = db.execute("SELECT stamp, ms FROM checks ORDER BY stamp DESC LIMIT 10").fetchall()
        finally:
            db.close()
    except Exception as exc:
        raise HTTPException(503, "Database check failed") from exc
    return {"status": "ok", "engine": "PostgreSQL" if os.getenv("DATABASE_URL") else "SQLite",
            "history": [{"time": t, "ms": ms} for t, ms in rows]}
