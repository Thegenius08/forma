import json
import os
import sqlite3
import uuid
from datetime import date as date_cls, datetime, time as time_cls, timezone
from pathlib import Path


def data_dir() -> Path:
    override = os.environ.get("FORMAWEB_DATA_DIR")
    if override:
        base = Path(override)
    else:
        appdata = os.environ.get("APPDATA")
        base = Path(appdata) / "FormaWeb" if appdata else Path.home() / ".formaweb"
    base.mkdir(parents=True, exist_ok=True)
    return base


def db_path() -> Path:
    return data_dir() / "forma_web.db"


def new_id() -> str:
    return str(uuid.uuid4())


def get_conn() -> sqlite3.Connection:
    conn = sqlite3.connect(str(db_path()), timeout=20)
    conn.row_factory = sqlite3.Row
    conn.execute("PRAGMA foreign_keys = ON")
    return conn


SCHEMA = """
CREATE TABLE IF NOT EXISTS settings (
    id INTEGER PRIMARY KEY CHECK (id = 1),
    daily_calorie_goal REAL NOT NULL DEFAULT 0,
    daily_protein_goal REAL NOT NULL DEFAULT 0,
    daily_carb_goal REAL NOT NULL DEFAULT 0,
    daily_fat_goal REAL NOT NULL DEFAULT 0,
    dashboard_json TEXT NOT NULL DEFAULT '{"showNutrition":true,"showHealth":true,"showUpcoming":true,"showProgress":true}',
    updated_at TEXT NOT NULL
);

CREATE TABLE IF NOT EXISTS workout_plans (
    id TEXT PRIMARY KEY,
    name TEXT NOT NULL,
    plan_description TEXT NOT NULL DEFAULT '',
    notes TEXT NOT NULL DEFAULT '',
    created_at TEXT NOT NULL,
    updated_at TEXT NOT NULL
);

CREATE TABLE IF NOT EXISTS workout_exercises (
    id TEXT PRIMARY KEY,
    plan_id TEXT NOT NULL REFERENCES workout_plans(id) ON DELETE CASCADE,
    name TEXT NOT NULL,
    exercise_description TEXT NOT NULL DEFAULT '',
    muscle_group_raw TEXT NOT NULL DEFAULT 'Altro',
    target_sets INTEGER NOT NULL DEFAULT 3,
    target_reps INTEGER NOT NULL DEFAULT 10,
    target_weight REAL NOT NULL DEFAULT 0,
    rest_seconds INTEGER NOT NULL DEFAULT 60,
    notes TEXT NOT NULL DEFAULT '',
    order_index INTEGER NOT NULL DEFAULT 0
);

CREATE TABLE IF NOT EXISTS calendar_events (
    id TEXT PRIMARY KEY,
    date TEXT NOT NULL,
    time TEXT,
    kind_raw TEXT NOT NULL DEFAULT 'scheduled',
    plan_id TEXT,
    plan_name_snapshot TEXT NOT NULL DEFAULT '',
    session_id TEXT,
    notes TEXT NOT NULL DEFAULT '',
    created_at TEXT NOT NULL,
    updated_at TEXT NOT NULL
);

CREATE TABLE IF NOT EXISTS workout_sessions (
    id TEXT PRIMARY KEY,
    plan_id TEXT,
    plan_name_snapshot TEXT NOT NULL DEFAULT '',
    event_id TEXT,
    start_at TEXT NOT NULL,
    completed_at TEXT,
    notes TEXT NOT NULL DEFAULT ''
);

CREATE TABLE IF NOT EXISTS performed_exercises (
    id TEXT PRIMARY KEY,
    session_id TEXT NOT NULL REFERENCES workout_sessions(id) ON DELETE CASCADE,
    name TEXT NOT NULL,
    muscle_group_raw TEXT NOT NULL DEFAULT 'Altro',
    exercise_description TEXT NOT NULL DEFAULT '',
    notes TEXT NOT NULL DEFAULT '',
    rest_seconds INTEGER NOT NULL DEFAULT 60,
    target_sets INTEGER NOT NULL DEFAULT 3,
    target_reps INTEGER NOT NULL DEFAULT 10,
    target_weight REAL NOT NULL DEFAULT 0,
    order_index INTEGER NOT NULL DEFAULT 0,
    is_completed INTEGER NOT NULL DEFAULT 0
);

CREATE TABLE IF NOT EXISTS performed_sets (
    id TEXT PRIMARY KEY,
    exercise_id TEXT NOT NULL REFERENCES performed_exercises(id) ON DELETE CASCADE,
    set_number INTEGER NOT NULL,
    reps INTEGER NOT NULL DEFAULT 0,
    weight REAL NOT NULL DEFAULT 0,
    is_completed INTEGER NOT NULL DEFAULT 0
);

CREATE TABLE IF NOT EXISTS nutrition_plans (
    id TEXT PRIMARY KEY,
    name TEXT NOT NULL,
    plan_description TEXT NOT NULL DEFAULT '',
    notes TEXT NOT NULL DEFAULT '',
    created_at TEXT NOT NULL,
    updated_at TEXT NOT NULL
);

CREATE TABLE IF NOT EXISTS meal_templates (
    id TEXT PRIMARY KEY,
    plan_id TEXT NOT NULL REFERENCES nutrition_plans(id) ON DELETE CASCADE,
    name TEXT NOT NULL,
    notes TEXT NOT NULL DEFAULT '',
    order_index INTEGER NOT NULL DEFAULT 0
);

CREATE TABLE IF NOT EXISTS food_items (
    id TEXT PRIMARY KEY,
    meal_id TEXT NOT NULL REFERENCES meal_templates(id) ON DELETE CASCADE,
    name TEXT NOT NULL,
    quantity REAL NOT NULL DEFAULT 0,
    unit TEXT NOT NULL DEFAULT 'g',
    calories REAL NOT NULL DEFAULT 0,
    protein REAL NOT NULL DEFAULT 0,
    carbs REAL NOT NULL DEFAULT 0,
    fat REAL NOT NULL DEFAULT 0,
    notes TEXT NOT NULL DEFAULT '',
    order_index INTEGER NOT NULL DEFAULT 0
);

CREATE TABLE IF NOT EXISTS nutrition_days (
    day_key TEXT PRIMARY KEY,
    date TEXT NOT NULL,
    plan_id TEXT,
    plan_name_snapshot TEXT NOT NULL DEFAULT '',
    created_at TEXT NOT NULL,
    updated_at TEXT NOT NULL
);

CREATE TABLE IF NOT EXISTS planned_meals (
    id TEXT PRIMARY KEY,
    day_key TEXT NOT NULL REFERENCES nutrition_days(day_key) ON DELETE CASCADE,
    name TEXT NOT NULL,
    notes TEXT NOT NULL DEFAULT '',
    order_index INTEGER NOT NULL DEFAULT 0
);

CREATE TABLE IF NOT EXISTS planned_foods (
    id TEXT PRIMARY KEY,
    meal_id TEXT NOT NULL REFERENCES planned_meals(id) ON DELETE CASCADE,
    name TEXT NOT NULL,
    quantity REAL NOT NULL DEFAULT 0,
    unit TEXT NOT NULL DEFAULT 'g',
    calories REAL NOT NULL DEFAULT 0,
    protein REAL NOT NULL DEFAULT 0,
    carbs REAL NOT NULL DEFAULT 0,
    fat REAL NOT NULL DEFAULT 0,
    notes TEXT NOT NULL DEFAULT '',
    order_index INTEGER NOT NULL DEFAULT 0
);

CREATE TABLE IF NOT EXISTS consumed_meals (
    id TEXT PRIMARY KEY,
    day_key TEXT NOT NULL REFERENCES nutrition_days(day_key) ON DELETE CASCADE,
    name TEXT NOT NULL,
    notes TEXT NOT NULL DEFAULT '',
    order_index INTEGER NOT NULL DEFAULT 0,
    planned_meal_id TEXT,
    consumed_at TEXT NOT NULL
);

CREATE TABLE IF NOT EXISTS consumed_foods (
    id TEXT PRIMARY KEY,
    meal_id TEXT NOT NULL REFERENCES consumed_meals(id) ON DELETE CASCADE,
    name TEXT NOT NULL,
    quantity REAL NOT NULL DEFAULT 0,
    unit TEXT NOT NULL DEFAULT 'g',
    calories REAL NOT NULL DEFAULT 0,
    protein REAL NOT NULL DEFAULT 0,
    carbs REAL NOT NULL DEFAULT 0,
    fat REAL NOT NULL DEFAULT 0,
    notes TEXT NOT NULL DEFAULT '',
    order_index INTEGER NOT NULL DEFAULT 0
);

CREATE TABLE IF NOT EXISTS health_workouts (
    healthkit_uuid TEXT PRIMARY KEY,
    activity_type_raw INTEGER NOT NULL DEFAULT 0,
    activity_name TEXT NOT NULL DEFAULT '',
    symbol_name TEXT NOT NULL DEFAULT 'figure.mixed.cardio',
    start_at TEXT NOT NULL,
    end_at TEXT NOT NULL,
    duration_seconds REAL NOT NULL DEFAULT 0,
    active_energy_kcal REAL,
    distance_meters REAL,
    distance_type_name TEXT,
    average_heart_rate REAL,
    max_heart_rate REAL,
    source_name TEXT NOT NULL DEFAULT '',
    source_bundle_id TEXT NOT NULL DEFAULT '',
    device_name TEXT,
    imported_at TEXT NOT NULL
);

CREATE TABLE IF NOT EXISTS heart_rate_samples (
    id TEXT PRIMARY KEY,
    workout_uuid TEXT NOT NULL REFERENCES health_workouts(healthkit_uuid) ON DELETE CASCADE,
    timestamp TEXT NOT NULL,
    bpm REAL NOT NULL
);
"""

DOMAIN_TABLES = [
    "performed_sets",
    "performed_exercises",
    "workout_sessions",
    "calendar_events",
    "workout_exercises",
    "workout_plans",
    "food_items",
    "meal_templates",
    "nutrition_plans",
    "planned_foods",
    "planned_meals",
    "consumed_foods",
    "consumed_meals",
    "nutrition_days",
    "heart_rate_samples",
    "health_workouts",
]


def default_dashboard() -> dict:
    return {"showNutrition": True, "showHealth": True, "showUpcoming": True, "showProgress": True}


def init_db() -> None:
    conn = get_conn()
    try:
        conn.executescript(SCHEMA)
        row = conn.execute("SELECT id FROM settings WHERE id = 1").fetchone()
        if row is None:
            conn.execute(
                "INSERT INTO settings (id, updated_at, dashboard_json) VALUES (1, ?, ?)",
                (now_utc_iso(), json.dumps(default_dashboard())),
            )
        conn.commit()
    finally:
        conn.close()


# MARK: Tempo


def now_utc_iso() -> str:
    return datetime.now(timezone.utc).replace(microsecond=0).isoformat().replace("+00:00", "Z")


def parse_iso(value: str | None) -> datetime | None:
    if not value:
        return None
    text = value.strip()
    if text.endswith("Z"):
        text = text[:-1] + "+00:00"
    dt = datetime.fromisoformat(text)
    if dt.tzinfo is None:
        dt = dt.replace(tzinfo=timezone.utc)
    return dt


def to_utc_iso(dt: datetime) -> str:
    if dt.tzinfo is None:
        dt = dt.astimezone()
    return dt.astimezone(timezone.utc).replace(microsecond=0).isoformat().replace("+00:00", "Z")


def normalize_utc(value: str | None, fallback: str | None = None) -> str:
    dt = parse_iso(value)
    if dt is None:
        return fallback or now_utc_iso()
    return to_utc_iso(dt)


def today_local() -> str:
    return datetime.now().astimezone().strftime("%Y-%m-%d")


def local_date_from_iso(value: str | None) -> str:
    dt = parse_iso(value)
    if dt is None:
        return today_local()
    return dt.astimezone().strftime("%Y-%m-%d")


def local_time_from_iso(value: str | None) -> str | None:
    dt = parse_iso(value)
    if dt is None:
        return None
    return dt.astimezone().strftime("%H:%M")


def local_midnight_utc_iso(date_str: str) -> str:
    day = date_cls.fromisoformat(date_str)
    dt = datetime(day.year, day.month, day.day)
    return to_utc_iso(dt.astimezone())


def local_datetime_utc_iso(date_str: str, time_str: str) -> str:
    day = date_cls.fromisoformat(date_str)
    hour, minute = (time_str.split(":") + ["0"])[:2]
    dt = datetime(day.year, day.month, day.day, int(hour), int(minute))
    return to_utc_iso(dt.astimezone())


def local_now_datetime_utc_iso() -> str:
    return now_utc_iso()


def valid_date_str(value: str) -> bool:
    try:
        date_cls.fromisoformat(value)
        return len(value) == 10
    except Exception:
        return False


def valid_time_str(value: str | None) -> bool:
    if value is None:
        return True
    try:
        h, m = value.split(":")
        return 0 <= int(h) <= 23 and 0 <= int(m) <= 59
    except Exception:
        return False
