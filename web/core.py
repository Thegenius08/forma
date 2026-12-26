import json
import math
import sqlite3
from datetime import datetime, timezone

import db

MUSCLE_GROUPS = [
    "Petto", "Schiena", "Spalle", "Bicipiti", "Tricipiti", "Gambe",
    "Glutei", "Core", "Cardio", "Corpo libero", "Altro",
]


class ActionError(Exception):
    pass


# MARK: Utility


def _clean(value, default=""):
    if value is None:
        return default
    return str(value).strip()


def _num(value, default=0.0, minimum=None, maximum=None):
    try:
        number = float(value)
    except (TypeError, ValueError):
        number = float(default)
    if not math.isfinite(number):
        number = float(default)
    if minimum is not None and number < minimum:
        number = float(minimum)
    if maximum is not None and number > maximum:
        number = float(maximum)
    return number


def _int(value, default=0, minimum=None, maximum=None):
    try:
        number = int(round(float(value)))
    except (TypeError, ValueError):
        number = int(default)
    if minimum is not None and number < minimum:
        number = int(minimum)
    if maximum is not None and number > maximum:
        number = int(maximum)
    return number


def _new_id(value=None):
    text = _clean(value)
    return text if text else db.new_id()


def _muscle(value):
    text = _clean(value, "Altro")
    return text if text in MUSCLE_GROUPS else "Altro"


def _bool(value):
    if isinstance(value, bool):
        return value
    if isinstance(value, (int, float)):
        return bool(value)
    return str(value).lower() in ("1", "true", "yes", "si", "sì")


# MARK: Bootstrap / snapshot


def _exercise_dto(row):
    return {
        "id": row["id"],
        "name": row["name"],
        "exerciseDescription": row["exercise_description"],
        "muscleGroupRaw": row["muscle_group_raw"],
        "targetSets": row["target_sets"],
        "targetReps": row["target_reps"],
        "targetWeight": row["target_weight"],
        "restSeconds": row["rest_seconds"],
        "notes": row["notes"],
        "orderIndex": row["order_index"],
    }


def _food_dto(row):
    return {
        "id": row["id"],
        "name": row["name"],
        "quantity": row["quantity"],
        "unit": row["unit"],
        "calories": row["calories"],
        "protein": row["protein"],
        "carbs": row["carbs"],
        "fat": row["fat"],
        "notes": row["notes"],
        "orderIndex": row["order_index"],
    }


def _planned_meal_dto(conn, row):
    items = conn.execute(
        "SELECT * FROM planned_foods WHERE meal_id = ? ORDER BY order_index, rowid", (row["id"],)
    ).fetchall()
    return {
        "id": row["id"],
        "name": row["name"],
        "notes": row["notes"],
        "orderIndex": row["order_index"],
        "items": [_food_dto(item) for item in items],
    }


def _consumed_meal_dto(conn, row):
    items = conn.execute(
        "SELECT * FROM consumed_foods WHERE meal_id = ? ORDER BY order_index, rowid", (row["id"],)
    ).fetchall()
    return {
        "id": row["id"],
        "name": row["name"],
        "notes": row["notes"],
        "orderIndex": row["order_index"],
        "plannedMealID": row["planned_meal_id"],
        "consumedAt": row["consumed_at"],
        "items": [_food_dto(item) for item in items],
    }


def snapshot(conn) -> dict:
    """Stato completo per l'interfaccia web (date locali per calendario e giornate)."""
    settings_row = conn.execute("SELECT * FROM settings WHERE id = 1").fetchone()
    try:
        dashboard = json.loads(settings_row["dashboard_json"])
    except Exception:
        dashboard = db.default_dashboard()
    dashboard = {**db.default_dashboard(), **dashboard}

    workout_plans = []
    for plan in conn.execute("SELECT * FROM workout_plans ORDER BY name COLLATE NOCASE").fetchall():
        exercises = conn.execute(
            "SELECT * FROM workout_exercises WHERE plan_id = ? ORDER BY order_index, rowid", (plan["id"],)
        ).fetchall()
        workout_plans.append({
            "id": plan["id"], "name": plan["name"],
            "planDescription": plan["plan_description"], "notes": plan["notes"],
            "createdAt": plan["created_at"], "updatedAt": plan["updated_at"],
            "exercises": [_exercise_dto(e) for e in exercises],
        })

    events = []
    for event in conn.execute("SELECT * FROM calendar_events ORDER BY date, time, created_at").fetchall():
        events.append({
            "id": event["id"], "date": event["date"], "time": event["time"],
            "kindRaw": event["kind_raw"], "planID": event["plan_id"],
            "planNameSnapshot": event["plan_name_snapshot"], "sessionID": event["session_id"],
            "notes": event["notes"], "createdAt": event["created_at"], "updatedAt": event["updated_at"],
        })

    sessions = []
    for session in conn.execute("SELECT * FROM workout_sessions ORDER BY start_at DESC").fetchall():
        exercises = conn.execute(
            "SELECT * FROM performed_exercises WHERE session_id = ? ORDER BY order_index, rowid", (session["id"],)
        ).fetchall()
        exercise_list = []
        for exercise in exercises:
            sets = conn.execute(
                "SELECT * FROM performed_sets WHERE exercise_id = ? ORDER BY set_number, rowid", (exercise["id"],)
            ).fetchall()
            exercise_list.append({
                "id": exercise["id"], "name": exercise["name"],
                "muscleGroupRaw": exercise["muscle_group_raw"],
                "exerciseDescription": exercise["exercise_description"],
                "notes": exercise["notes"], "restSeconds": exercise["rest_seconds"],
                "targetSets": exercise["target_sets"], "targetReps": exercise["target_reps"],
                "targetWeight": exercise["target_weight"], "orderIndex": exercise["order_index"],
                "isCompleted": bool(exercise["is_completed"]),
                "sets": [{
                    "id": s["id"], "setNumber": s["set_number"], "reps": s["reps"],
                    "weight": s["weight"], "isCompleted": bool(s["is_completed"]),
                } for s in sets],
            })
        sessions.append({
            "id": session["id"], "planID": session["plan_id"],
            "planNameSnapshot": session["plan_name_snapshot"], "eventID": session["event_id"],
            "startDate": session["start_at"], "completedAt": session["completed_at"],
            "notes": session["notes"], "exercises": exercise_list,
        })

    nutrition_plans = []
    for plan in conn.execute("SELECT * FROM nutrition_plans ORDER BY name COLLATE NOCASE").fetchall():
        meals = conn.execute(
            "SELECT * FROM meal_templates WHERE plan_id = ? ORDER BY order_index, rowid", (plan["id"],)
        ).fetchall()
        meal_list = []
        for meal in meals:
            items = conn.execute(
                "SELECT * FROM food_items WHERE meal_id = ? ORDER BY order_index, rowid", (meal["id"],)
            ).fetchall()
            meal_list.append({
                "id": meal["id"], "name": meal["name"], "notes": meal["notes"],
                "orderIndex": meal["order_index"], "items": [_food_dto(i) for i in items],
            })
        nutrition_plans.append({
            "id": plan["id"], "name": plan["name"], "planDescription": plan["plan_description"],
            "notes": plan["notes"], "createdAt": plan["created_at"], "updatedAt": plan["updated_at"],
            "meals": meal_list,
        })

    nutrition_days = []
    for day in conn.execute("SELECT * FROM nutrition_days ORDER BY date").fetchall():
        planned = conn.execute(
            "SELECT * FROM planned_meals WHERE day_key = ? ORDER BY order_index, rowid", (day["day_key"],)
        ).fetchall()
        consumed = conn.execute(
            "SELECT * FROM consumed_meals WHERE day_key = ? ORDER BY order_index, rowid", (day["day_key"],)
        ).fetchall()
        nutrition_days.append({
            "dayKey": day["day_key"], "date": day["date"], "planID": day["plan_id"],
            "planNameSnapshot": day["plan_name_snapshot"], "createdAt": day["created_at"],
            "updatedAt": day["updated_at"],
            "plannedMeals": [_planned_meal_dto(conn, meal) for meal in planned],
            "consumedMeals": [_consumed_meal_dto(conn, meal) for meal in consumed],
        })

    health_workouts = []
    for workout in conn.execute("SELECT * FROM health_workouts ORDER BY start_at DESC").fetchall():
        samples = conn.execute(
            "SELECT * FROM heart_rate_samples WHERE workout_uuid = ? ORDER BY timestamp, rowid", (workout["healthkit_uuid"],)
        ).fetchall()
        health_workouts.append({
            "healthKitUUID": workout["healthkit_uuid"], "activityTypeRaw": workout["activity_type_raw"],
            "activityName": workout["activity_name"], "symbolName": workout["symbol_name"],
            "startDate": workout["start_at"], "endDate": workout["end_at"],
            "durationSeconds": workout["duration_seconds"],
            "activeEnergyKcal": workout["active_energy_kcal"], "distanceMeters": workout["distance_meters"],
            "distanceTypeName": workout["distance_type_name"],
            "averageHeartRate": workout["average_heart_rate"], "maxHeartRate": workout["max_heart_rate"],
            "sourceName": workout["source_name"], "sourceBundleID": workout["source_bundle_id"],
            "deviceName": workout["device_name"], "importedAt": workout["imported_at"],
            "heartRateSamples": [{"id": s["id"], "timestamp": s["timestamp"], "bpm": s["bpm"]} for s in samples],
        })

    return {
        "meta": {
            "app": "FormaWeb", "version": "1.6.0", "platform": "windows-web",
            "backupSchemaVersion": 1, "today": db.today_local(),
            "healthAvailable": False, "healthImported": len(health_workouts),
            "storagePath": str(db.db_path()),
        },
        "settings": {
            "dailyCalorieGoal": settings_row["daily_calorie_goal"],
            "dailyProteinGoal": settings_row["daily_protein_goal"],
            "dailyCarbGoal": settings_row["daily_carb_goal"],
            "dailyFatGoal": settings_row["daily_fat_goal"],
            "dashboard": dashboard,
            "updatedAt": settings_row["updated_at"],
        },
        "workoutPlans": workout_plans,
        "calendarEvents": events,
        "workoutSessions": sessions,
        "nutritionPlans": nutrition_plans,
        "nutritionDays": nutrition_days,
        "healthWorkouts": health_workouts,
    }


def backup_dto(conn) -> dict:
    """Backup JSON compatibile con l'app iOS (schema versione 1)."""
    snap = snapshot(conn)
    events = []
    for event in snap["calendarEvents"]:
        events.append({
            "id": event["id"],
            "date": db.local_midnight_utc_iso(event["date"]),
            "time": db.local_datetime_utc_iso(event["date"], event["time"]) if event["time"] else None,
            "kindRaw": event["kindRaw"], "planID": event["planID"],
            "planNameSnapshot": event["planNameSnapshot"], "sessionID": event["sessionID"],
            "notes": event["notes"], "createdAt": event["createdAt"], "updatedAt": event["updatedAt"],
        })
    days = []
    for day in snap["nutritionDays"]:
        days.append({
            "dayKey": day["dayKey"],
            "date": db.local_midnight_utc_iso(day["date"]),
            "planID": day["planID"], "planNameSnapshot": day["planNameSnapshot"],
            "createdAt": day["createdAt"], "updatedAt": day["updatedAt"],
            "plannedMeals": day["plannedMeals"], "consumedMeals": day["consumedMeals"],
        })
    return {
        "schemaVersion": 1,
        "app": "Forma",
        "exportedAt": db.now_utc_iso(),
        "settings": {
            "dailyCalorieGoal": snap["settings"]["dailyCalorieGoal"],
            "dailyProteinGoal": snap["settings"]["dailyProteinGoal"],
            "dailyCarbGoal": snap["settings"]["dailyCarbGoal"],
            "dailyFatGoal": snap["settings"]["dailyFatGoal"],
            "updatedAt": snap["settings"]["updatedAt"],
        },
        "workoutPlans": snap["workoutPlans"],
        "workoutSessions": snap["workoutSessions"],
        "calendarEvents": events,
        "nutritionPlans": snap["nutritionPlans"],
        "nutritionDays": days,
        "healthWorkouts": snap["healthWorkouts"],
    }


# MARK: Helpers dominio


def _fetch_plan(conn, plan_id):
    row = conn.execute("SELECT * FROM workout_plans WHERE id = ?", (plan_id,)).fetchone()
    if row is None:
        raise ActionError("Scheda non trovata.")
    return row


def _fetch_event(conn, event_id):
    row = conn.execute("SELECT * FROM calendar_events WHERE id = ?", (event_id,)).fetchone()
    if row is None:
        raise ActionError("Evento non trovato.")
    return row


def _fetch_session(conn, session_id):
    row = conn.execute("SELECT * FROM workout_sessions WHERE id = ?", (session_id,)).fetchone()
    if row is None:
        raise ActionError("Sessione non trovata.")
    return row


def _active_session_for_event(conn, event_id):
    return conn.execute(
        "SELECT id FROM workout_sessions WHERE event_id = ? AND completed_at IS NULL", (event_id,)
    ).fetchone()


def _ensure_day(conn, date_str, day_key=None):
    if not db.valid_date_str(date_str):
        raise ActionError("Data non valida.")
    key = day_key or date_str
    row = conn.execute("SELECT * FROM nutrition_days WHERE day_key = ?", (key,)).fetchone()
    if row is not None:
        return row
    now = db.now_utc_iso()
    conn.execute(
        "INSERT INTO nutrition_days (day_key, date, plan_id, plan_name_snapshot, created_at, updated_at) VALUES (?, ?, NULL, '', ?, ?)",
        (key, date_str, now, now),
    )
    return conn.execute("SELECT * FROM nutrition_days WHERE day_key = ?", (key,)).fetchone()


def _touch_day(conn, day_key):
    conn.execute("UPDATE nutrition_days SET updated_at = ? WHERE day_key = ?", (db.now_utc_iso(), day_key))


def _validate_food(item, index=0):
    name = _clean(item.get("name"))
    unit = _clean(item.get("unit"), "g")
    quantity = _num(item.get("quantity"), 0)
    if not name:
        raise ActionError("Ogni alimento deve avere un nome.")
    if quantity <= 0:
        raise ActionError(f"Alimento \"{name}\": la quantità deve essere maggiore di zero.")
    if not unit:
        raise ActionError(f"Alimento \"{name}\": inserisci un'unità di misura.")
    return {
        "id": _new_id(item.get("id")), "name": name, "quantity": quantity, "unit": unit,
        "calories": _num(item.get("calories"), 0, 0), "protein": _num(item.get("protein"), 0, 0),
        "carbs": _num(item.get("carbs"), 0, 0), "fat": _num(item.get("fat"), 0, 0),
        "notes": _clean(item.get("notes")), "order_index": index,
    }


def _validate_meal(meal, index=0):
    name = _clean(meal.get("name"))
    if not name:
        raise ActionError("Ogni pasto deve avere un nome.")
    items = [_validate_food(item, i) for i, item in enumerate(meal.get("items") or [])]
    return {"id": _new_id(meal.get("id")), "name": name, "notes": _clean(meal.get("notes")), "order_index": index, "items": items}


def _insert_food(conn, table, meal_id, item):
    conn.execute(
        f"INSERT INTO {table} (id, meal_id, name, quantity, unit, calories, protein, carbs, fat, notes, order_index) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)",
        (item["id"], meal_id, item["name"], item["quantity"], item["unit"], item["calories"], item["protein"], item["carbs"], item["fat"], item["notes"], item["order_index"]),
    )


def _renumber(conn, table, parent_col, parent_id):
    rows = conn.execute(f"SELECT id FROM {table} WHERE {parent_col} = ? ORDER BY order_index, rowid", (parent_id,)).fetchall()
    for idx, row in enumerate(rows):
        conn.execute(f"UPDATE {table} SET order_index = ? WHERE id = ?", (idx, row["id"]))


# MARK: Azioni - Schede allenamento


def _save_plan(conn, p):
    name = _clean(p.get("name"))
    if not name:
        raise ActionError("Inserisci un nome per la scheda.")
    exercises = []
    for i, raw in enumerate(p.get("exercises") or []):
        ex_name = _clean(raw.get("name"))
        if not ex_name:
            raise ActionError(f"Esercizio {i + 1}: inserisci il nome.")
        exercises.append({
            "id": _new_id(raw.get("id")), "name": ex_name,
            "exercise_description": _clean(raw.get("exerciseDescription")),
            "muscle_group_raw": _muscle(raw.get("muscleGroupRaw") or raw.get("muscleGroup")),
            "target_sets": _int(raw.get("targetSets"), 3, 1, 20),
            "target_reps": _int(raw.get("targetReps"), 10, 1, 200),
            "target_weight": _num(raw.get("targetWeight"), 0, 0),
            "rest_seconds": _int(raw.get("restSeconds"), 60, 0, 3600),
            "notes": _clean(raw.get("notes")), "order_index": i,
        })
    now = db.now_utc_iso()
    plan_id = _clean(p.get("id"))
    if plan_id:
        existing = conn.execute("SELECT id FROM workout_plans WHERE id = ?", (plan_id,)).fetchone()
    else:
        existing = None
    if existing:
        conn.execute(
            "UPDATE workout_plans SET name = ?, plan_description = ?, notes = ?, updated_at = ? WHERE id = ?",
            (name, _clean(p.get("planDescription")), _clean(p.get("notes")), now, plan_id),
        )
        conn.execute("DELETE FROM workout_exercises WHERE plan_id = ?", (plan_id,))
    else:
        plan_id = plan_id or db.new_id()
        conn.execute(
            "INSERT INTO workout_plans (id, name, plan_description, notes, created_at, updated_at) VALUES (?, ?, ?, ?, ?, ?)",
            (plan_id, name, _clean(p.get("planDescription")), _clean(p.get("notes")), now, now),
        )
    for ex in exercises:
        conn.execute(
            "INSERT INTO workout_exercises (id, plan_id, name, exercise_description, muscle_group_raw, target_sets, target_reps, target_weight, rest_seconds, notes, order_index) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)",
            (ex["id"], plan_id, ex["name"], ex["exercise_description"], ex["muscle_group_raw"], ex["target_sets"], ex["target_reps"], ex["target_weight"], ex["rest_seconds"], ex["notes"], ex["order_index"]),
        )
    return {"id": plan_id}


def _duplicate_plan(conn, p):
    plan = _fetch_plan(conn, _clean(p.get("id")))
    now = db.now_utc_iso()
    new_plan_id = db.new_id()
    conn.execute(
        "INSERT INTO workout_plans (id, name, plan_description, notes, created_at, updated_at) VALUES (?, ?, ?, ?, ?, ?)",
        (new_plan_id, f"{plan['name']} (copia)", plan["plan_description"], plan["notes"], now, now),
    )
    exercises = conn.execute("SELECT * FROM workout_exercises WHERE plan_id = ? ORDER BY order_index, rowid", (plan["id"],)).fetchall()
    for idx, ex in enumerate(exercises):
        conn.execute(
            "INSERT INTO workout_exercises (id, plan_id, name, exercise_description, muscle_group_raw, target_sets, target_reps, target_weight, rest_seconds, notes, order_index) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)",
            (db.new_id(), new_plan_id, ex["name"], ex["exercise_description"], ex["muscle_group_raw"], ex["target_sets"], ex["target_reps"], ex["target_weight"], ex["rest_seconds"], ex["notes"], idx),
        )
    return {"id": new_plan_id}


def _delete_plan(conn, p):
    conn.execute("DELETE FROM workout_plans WHERE id = ?", (_clean(p.get("id")),))
    return {}


# MARK: Azioni - Calendario allenamenti


def _save_event(conn, p):
    date_str = _clean(p.get("date"))
    if not db.valid_date_str(date_str):
        raise ActionError("Data non valida.")
    time_str = _clean(p.get("time")) or None
    if not db.valid_time_str(time_str):
        raise ActionError("Orario non valido.")
    plan_id = _clean(p.get("planID") or p.get("planId"))
    plan = _fetch_plan(conn, plan_id)
    notes = _clean(p.get("notes"))
    now = db.now_utc_iso()
    event_id = _clean(p.get("id"))
    existing = None
    if event_id:
        existing = _fetch_event(conn, event_id)
        if existing["kind_raw"] in ("rest", "completed"):
            raise ActionError("Questo evento non può essere modificato.")
        if _active_session_for_event(conn, event_id) is not None:
            raise ActionError("C'è un allenamento in corso collegato a questo evento. Terminalo o annullalo prima di modificarlo.")
    conn.execute("DELETE FROM calendar_events WHERE date = ? AND kind_raw = 'rest' AND id != ?", (date_str, event_id or ""))
    if existing:
        conn.execute(
            "UPDATE calendar_events SET date = ?, time = ?, kind_raw = 'scheduled', plan_id = ?, plan_name_snapshot = ?, notes = ?, updated_at = ? WHERE id = ?",
            (date_str, time_str, plan["id"], plan["name"], notes, now, event_id),
        )
    else:
        event_id = event_id or db.new_id()
        conn.execute(
            "INSERT INTO calendar_events (id, date, time, kind_raw, plan_id, plan_name_snapshot, session_id, notes, created_at, updated_at) VALUES (?, ?, ?, 'scheduled', ?, ?, NULL, ?, ?, ?)",
            (event_id, date_str, time_str, plan["id"], plan["name"], notes, now, now),
        )
    return {"id": event_id}


def _mark_event_completed(conn, p):
    event = _fetch_event(conn, _clean(p.get("id")))
    if event["kind_raw"] != "scheduled":
        raise ActionError("Questa operazione non è disponibile per lo stato attuale dell'evento.")
    if _active_session_for_event(conn, event["id"]) is not None:
        raise ActionError("C'è un allenamento in corso collegato a questo evento.")
    conn.execute("UPDATE calendar_events SET kind_raw = 'completed', session_id = NULL, updated_at = ? WHERE id = ?", (db.now_utc_iso(), event["id"]))
    return {}


def _mark_event_skipped(conn, p):
    event = _fetch_event(conn, _clean(p.get("id")))
    if event["kind_raw"] != "scheduled":
        raise ActionError("Solo un evento programmato può essere saltato.")
    if _active_session_for_event(conn, event["id"]) is not None:
        raise ActionError("C'è un allenamento in corso collegato a questo evento.")
    conn.execute("UPDATE calendar_events SET kind_raw = 'skipped', updated_at = ? WHERE id = ?", (db.now_utc_iso(), event["id"]))
    return {}


def _restore_event(conn, p):
    event = _fetch_event(conn, _clean(p.get("id")))
    if event["kind_raw"] != "skipped":
        raise ActionError("Solo un evento saltato può essere ripristinato.")
    conn.execute("UPDATE calendar_events SET kind_raw = 'scheduled', updated_at = ? WHERE id = ?", (db.now_utc_iso(), event["id"]))
    return {}


def _reopen_event(conn, p):
    event = _fetch_event(conn, _clean(p.get("id")))
    if event["kind_raw"] != "completed":
        raise ActionError("Solo un evento completato può essere riaperto.")
    linked = conn.execute("SELECT id FROM workout_sessions WHERE event_id = ? OR id = ?", (event["id"], event["session_id"] or "")).fetchone()
    if linked is not None:
        raise ActionError("L'evento ha una sessione registrata e non può essere riaperto.")
    conn.execute("UPDATE calendar_events SET kind_raw = 'scheduled', session_id = NULL, updated_at = ? WHERE id = ?", (db.now_utc_iso(), event["id"]))
    return {}


def _delete_event(conn, p):
    event = _fetch_event(conn, _clean(p.get("id")))
    linked = conn.execute("SELECT id FROM workout_sessions WHERE event_id = ? OR id = ?", (event["id"], event["session_id"] or "")).fetchone()
    if linked is not None:
        raise ActionError("L'evento ha una sessione registrata e non può essere eliminato.")
    conn.execute("DELETE FROM calendar_events WHERE id = ?", (event["id"],))
    return {}


def _mark_rest(conn, p):
    date_str = _clean(p.get("date"))
    if not db.valid_date_str(date_str):
        raise ActionError("Data non valida.")
    events = conn.execute("SELECT * FROM calendar_events WHERE date = ?", (date_str,)).fetchall()
    if any(e["kind_raw"] != "rest" for e in events):
        raise ActionError("Nel giorno selezionato sono presenti allenamenti. Spostali o eliminali prima di segnare un giorno di riposo.")
    if any(e["kind_raw"] == "rest" for e in events):
        return {}
    now = db.now_utc_iso()
    conn.execute(
        "INSERT INTO calendar_events (id, date, time, kind_raw, plan_id, plan_name_snapshot, session_id, notes, created_at, updated_at) VALUES (?, ?, NULL, 'rest', NULL, '', NULL, ?, ?, ?)",
        (db.new_id(), date_str, _clean(p.get("notes")), now, now),
    )
    return {}


def _remove_rest(conn, p):
    date_str = _clean(p.get("date"))
    conn.execute("DELETE FROM calendar_events WHERE date = ? AND kind_raw = 'rest'", (date_str,))
    return {}


# MARK: Azioni - Sessioni


def _start_session(conn, p):
    event = _fetch_event(conn, _clean(p.get("eventID")))
    if event["kind_raw"] in ("rest", "skipped"):
        raise ActionError("Questo evento non può essere avviato.")
    if event["session_id"]:
        existing = conn.execute("SELECT * FROM workout_sessions WHERE id = ?", (event["session_id"],)).fetchone()
        if existing is not None:
            if existing["completed_at"] is None:
                return {"sessionID": existing["id"]}
            raise ActionError("Questo allenamento è già stato completato e registrato.")
    other = conn.execute("SELECT id FROM workout_sessions WHERE completed_at IS NULL AND COALESCE(event_id, '') != ?", (event["id"],)).fetchone()
    if other is not None:
        raise ActionError("C'è già un altro allenamento in corso. Terminalo o annullalo prima di iniziarne uno nuovo.")
    plan_id = event["plan_id"]
    plan = conn.execute("SELECT * FROM workout_plans WHERE id = ?", (plan_id,)).fetchone() if plan_id else None
    if plan is None:
        raise ActionError("La scheda collegata non è più disponibile. Scegli una scheda per questo allenamento.")
    exercises = conn.execute("SELECT * FROM workout_exercises WHERE plan_id = ? ORDER BY order_index, rowid", (plan["id"],)).fetchall()
    if not exercises:
        raise ActionError("La scheda non contiene esercizi. Aggiungine almeno uno prima di iniziare.")
    now = db.now_utc_iso()
    session_id = db.new_id()
    conn.execute(
        "INSERT INTO workout_sessions (id, plan_id, plan_name_snapshot, event_id, start_at, completed_at, notes) VALUES (?, ?, ?, ?, ?, NULL, '')",
        (session_id, plan["id"], plan["name"], event["id"], now),
    )
    for idx, ex in enumerate(exercises):
        performed_id = db.new_id()
        conn.execute(
            "INSERT INTO performed_exercises (id, session_id, name, muscle_group_raw, exercise_description, notes, rest_seconds, target_sets, target_reps, target_weight, order_index, is_completed) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, 0)",
            (performed_id, session_id, ex["name"], ex["muscle_group_raw"], ex["exercise_description"], ex["notes"], ex["rest_seconds"], ex["target_sets"], ex["target_reps"], ex["target_weight"], idx),
        )
        for set_index in range(max(1, ex["target_sets"])):
            conn.execute(
                "INSERT INTO performed_sets (id, exercise_id, set_number, reps, weight, is_completed) VALUES (?, ?, ?, 0, 0, 0)",
                (db.new_id(), performed_id, set_index + 1),
            )
    conn.execute(
        "UPDATE calendar_events SET session_id = ?, plan_name_snapshot = ?, updated_at = ? WHERE id = ?",
        (session_id, plan["name"], now, event["id"]),
    )
    return {"sessionID": session_id}


def _active_exercise(conn, exercise_id):
    exercise = conn.execute("SELECT * FROM performed_exercises WHERE id = ?", (exercise_id,)).fetchone()
    if exercise is None:
        raise ActionError("Esercizio della sessione non trovato.")
    session = _fetch_session(conn, exercise["session_id"])
    if session["completed_at"] is not None:
        raise ActionError("La sessione è già completata e non può essere modificata.")
    return exercise, session


def _update_set(conn, p):
    set_id = _clean(p.get("setID"))
    set_row = conn.execute("SELECT * FROM performed_sets WHERE id = ?", (set_id,)).fetchone()
    if set_row is None:
        raise ActionError("Serie non trovata.")
    exercise, _ = _active_exercise(conn, set_row["exercise_id"])
    reps = _int(p["reps"], set_row["reps"], 0, 10000) if "reps" in p else set_row["reps"]
    weight = _num(p["weight"], set_row["weight"], 0) if "weight" in p else set_row["weight"]
    completed = int(_bool(p["isCompleted"])) if "isCompleted" in p else set_row["is_completed"]
    conn.execute("UPDATE performed_sets SET reps = ?, weight = ?, is_completed = ? WHERE id = ?", (reps, weight, completed, set_id))
    if "isCompleted" in p:
        sets = conn.execute("SELECT is_completed FROM performed_sets WHERE exercise_id = ?", (exercise["id"],)).fetchall()
        all_done = bool(sets) and all(bool(s["is_completed"]) for s in sets)
        if completed:
            conn.execute("UPDATE performed_exercises SET is_completed = ? WHERE id = ?", (1 if all_done else 0, exercise["id"]))
        else:
            conn.execute("UPDATE performed_exercises SET is_completed = 0 WHERE id = ?", (exercise["id"],))
    return {}


def _toggle_exercise(conn, p):
    exercise, _ = _active_exercise(conn, _clean(p.get("exerciseID")))
    value = _bool(p["isCompleted"]) if "isCompleted" in p else not bool(exercise["is_completed"])
    conn.execute("UPDATE performed_exercises SET is_completed = ? WHERE id = ?", (1 if value else 0, exercise["id"]))
    return {}


def _add_set(conn, p):
    exercise, _ = _active_exercise(conn, _clean(p.get("exerciseID")))
    row = conn.execute("SELECT COALESCE(MAX(set_number), 0) AS n FROM performed_sets WHERE exercise_id = ?", (exercise["id"],)).fetchone()
    next_number = int(row["n"]) + 1
    new_set_id = db.new_id()
    conn.execute("INSERT INTO performed_sets (id, exercise_id, set_number, reps, weight, is_completed) VALUES (?, ?, ?, 0, 0, 0)", (new_set_id, exercise["id"], next_number))
    conn.execute("UPDATE performed_exercises SET is_completed = 0 WHERE id = ?", (exercise["id"],))
    return {"setID": new_set_id}


def _delete_set(conn, p):
    set_row = conn.execute("SELECT * FROM performed_sets WHERE id = ?", (_clean(p.get("setID")),)).fetchone()
    if set_row is None:
        raise ActionError("Serie non trovata.")
    exercise, _ = _active_exercise(conn, set_row["exercise_id"])
    count = conn.execute("SELECT COUNT(*) AS n FROM performed_sets WHERE exercise_id = ?", (exercise["id"],)).fetchone()["n"]
    if count <= 1:
        raise ActionError("Ogni esercizio deve mantenere almeno una serie.")
    conn.execute("DELETE FROM performed_sets WHERE id = ?", (set_row["id"],))
    rows = conn.execute("SELECT id FROM performed_sets WHERE exercise_id = ? ORDER BY set_number, rowid", (exercise["id"],)).fetchall()
    for idx, row in enumerate(rows):
        conn.execute("UPDATE performed_sets SET set_number = ? WHERE id = ?", (idx + 1, row["id"]))
    sets = conn.execute("SELECT is_completed FROM performed_sets WHERE exercise_id = ?", (exercise["id"],)).fetchall()
    if exercise["is_completed"] and not all(bool(s["is_completed"]) for s in sets):
        conn.execute("UPDATE performed_exercises SET is_completed = 0 WHERE id = ?", (exercise["id"],))
    return {}


def _update_exercise_notes(conn, p):
    exercise, _ = _active_exercise(conn, _clean(p.get("exerciseID")))
    conn.execute("UPDATE performed_exercises SET notes = ? WHERE id = ?", (_clean(p.get("notes")), exercise["id"]))
    return {}


def _update_session_notes(conn, p):
    session = _fetch_session(conn, _clean(p.get("sessionID")))
    if session["completed_at"] is not None:
        raise ActionError("La sessione è già completata e non può essere modificata.")
    conn.execute("UPDATE workout_sessions SET notes = ? WHERE id = ?", (_clean(p.get("notes")), session["id"]))
    return {}


def _finish_session(conn, p):
    session = _fetch_session(conn, _clean(p.get("sessionID")))
    if session["completed_at"] is not None:
        return {}
    now = db.now_utc_iso()
    notes_value = _clean(p.get("notes")) if "notes" in p else session["notes"]
    conn.execute("UPDATE workout_sessions SET completed_at = ?, notes = ? WHERE id = ?", (now, notes_value, session["id"]))
    if session["event_id"]:
        event = conn.execute("SELECT * FROM calendar_events WHERE id = ?", (session["event_id"],)).fetchone()
        if event is not None:
            conn.execute(
                "UPDATE calendar_events SET kind_raw = 'completed', session_id = ?, plan_name_snapshot = ?, updated_at = ? WHERE id = ?",
                (session["id"], session["plan_name_snapshot"] or event["plan_name_snapshot"], now, event["id"]),
            )
    return {}


def _cancel_session(conn, p):
    session = _fetch_session(conn, _clean(p.get("sessionID")))
    if session["completed_at"] is not None:
        raise ActionError("La sessione è già completata.")
    if session["event_id"]:
        conn.execute(
            "UPDATE calendar_events SET session_id = NULL, updated_at = ? WHERE id = ? AND session_id = ?",
            (db.now_utc_iso(), session["event_id"], session["id"]),
        )
    conn.execute("DELETE FROM workout_sessions WHERE id = ?", (session["id"],))
    return {}


# MARK: Azioni - Piani alimentari


def _save_nutrition_plan(conn, p):
    name = _clean(p.get("name"))
    if not name:
        raise ActionError("Inserisci un nome per il piano alimentare.")
    meals = [_validate_meal(meal, i) for i, meal in enumerate(p.get("meals") or [])]
    now = db.now_utc_iso()
    plan_id = _clean(p.get("id"))
    existing = conn.execute("SELECT id FROM nutrition_plans WHERE id = ?", (plan_id,)).fetchone() if plan_id else None
    if existing:
        conn.execute(
            "UPDATE nutrition_plans SET name = ?, plan_description = ?, notes = ?, updated_at = ? WHERE id = ?",
            (name, _clean(p.get("planDescription")), _clean(p.get("notes")), now, plan_id),
        )
        conn.execute("DELETE FROM meal_templates WHERE plan_id = ?", (plan_id,))
    else:
        plan_id = plan_id or db.new_id()
        conn.execute(
            "INSERT INTO nutrition_plans (id, name, plan_description, notes, created_at, updated_at) VALUES (?, ?, ?, ?, ?, ?)",
            (plan_id, name, _clean(p.get("planDescription")), _clean(p.get("notes")), now, now),
        )
    for meal in meals:
        conn.execute(
            "INSERT INTO meal_templates (id, plan_id, name, notes, order_index) VALUES (?, ?, ?, ?, ?)",
            (meal["id"], plan_id, meal["name"], meal["notes"], meal["order_index"]),
        )
        for item in meal["items"]:
            _insert_food(conn, "food_items", meal["id"], item)
    return {"id": plan_id}


def _duplicate_nutrition_plan(conn, p):
    plan_id = _clean(p.get("id"))
    plan = conn.execute("SELECT * FROM nutrition_plans WHERE id = ?", (plan_id,)).fetchone()
    if plan is None:
        raise ActionError("Piano alimentare non trovato.")
    now = db.now_utc_iso()
    new_plan_id = db.new_id()
    conn.execute(
        "INSERT INTO nutrition_plans (id, name, plan_description, notes, created_at, updated_at) VALUES (?, ?, ?, ?, ?, ?)",
        (new_plan_id, f"{plan['name']} (copia)", plan["plan_description"], plan["notes"], now, now),
    )
    meals = conn.execute("SELECT * FROM meal_templates WHERE plan_id = ? ORDER BY order_index, rowid", (plan_id,)).fetchall()
    for meal_idx, meal in enumerate(meals):
        new_meal_id = db.new_id()
        conn.execute(
            "INSERT INTO meal_templates (id, plan_id, name, notes, order_index) VALUES (?, ?, ?, ?, ?)",
            (new_meal_id, new_plan_id, meal["name"], meal["notes"], meal_idx),
        )
        items = conn.execute("SELECT * FROM food_items WHERE meal_id = ? ORDER BY order_index, rowid", (meal["id"],)).fetchall()
        for item_idx, item in enumerate(items):
            _insert_food(conn, "food_items", new_meal_id, {
                "id": db.new_id(), "name": item["name"], "quantity": item["quantity"], "unit": item["unit"],
                "calories": item["calories"], "protein": item["protein"], "carbs": item["carbs"], "fat": item["fat"],
                "notes": item["notes"], "order_index": item_idx,
            })
    return {"id": new_plan_id}


def _delete_nutrition_plan(conn, p):
    conn.execute("DELETE FROM nutrition_plans WHERE id = ?", (_clean(p.get("id")),))
    return {}


# MARK: Azioni - Giornate alimentari


def _assign_plan(conn, p):
    date_str = _clean(p.get("date"))
    if not db.valid_date_str(date_str):
        raise ActionError("Data non valida.")
    plan = conn.execute("SELECT * FROM nutrition_plans WHERE id = ?", (_clean(p.get("planID")),)).fetchone()
    if plan is None:
        raise ActionError("Piano alimentare non trovato.")
    meals = conn.execute("SELECT * FROM meal_templates WHERE plan_id = ? ORDER BY order_index, rowid", (plan["id"],)).fetchall()
    if not meals:
        raise ActionError("Il piano non contiene pasti. Aggiungine almeno uno prima di assegnarlo.")
    day = _ensure_day(conn, date_str)
    now = db.now_utc_iso()
    old_planned = conn.execute("SELECT id, name FROM planned_meals WHERE day_key = ? ORDER BY order_index, rowid", (day["day_key"],)).fetchall()
    linked = conn.execute("SELECT id, planned_meal_id FROM consumed_meals WHERE day_key = ? AND planned_meal_id IS NOT NULL", (day["day_key"],)).fetchall()
    old_name_by_id = {row["id"]: _clean(row["name"]).casefold() for row in old_planned}
    conn.execute("UPDATE consumed_meals SET planned_meal_id = NULL WHERE day_key = ?", (day["day_key"],))
    conn.execute("DELETE FROM planned_meals WHERE day_key = ?", (day["day_key"],))
    conn.execute(
        "UPDATE nutrition_days SET date = ?, plan_id = ?, plan_name_snapshot = ?, updated_at = ? WHERE day_key = ?",
        (date_str, plan["id"], plan["name"], now, day["day_key"]),
    )
    new_ids_by_name = {}
    for meal_idx, meal in enumerate(meals):
        new_meal_id = db.new_id()
        new_ids_by_name.setdefault(_clean(meal["name"]).casefold(), []).append(new_meal_id)
        conn.execute(
            "INSERT INTO planned_meals (id, day_key, name, notes, order_index) VALUES (?, ?, ?, ?, ?)",
            (new_meal_id, day["day_key"], meal["name"], meal["notes"], meal_idx),
        )
        items = conn.execute("SELECT * FROM food_items WHERE meal_id = ? ORDER BY order_index, rowid", (meal["id"],)).fetchall()
        for item_idx, item in enumerate(items):
            _insert_food(conn, "planned_foods", new_meal_id, {
                "id": db.new_id(), "name": item["name"], "quantity": item["quantity"], "unit": item["unit"],
                "calories": item["calories"], "protein": item["protein"], "carbs": item["carbs"], "fat": item["fat"],
                "notes": item["notes"], "order_index": item_idx,
            })
    # Preserve the link for meals already consumed when the new plan has a
    # meal with the same name; otherwise the consumed meal becomes an extra.
    used_new_ids = set()
    for row in linked:
        candidates = new_ids_by_name.get(old_name_by_id.get(row["planned_meal_id"], ""), [])
        target = next((candidate for candidate in candidates if candidate not in used_new_ids), None)
        if target:
            used_new_ids.add(target)
            conn.execute("UPDATE consumed_meals SET planned_meal_id = ? WHERE id = ?", (target, row["id"]))
    return {"dayKey": day["day_key"]}


def _remove_plan_from_day(conn, p):
    day_key = _clean(p.get("dayKey"))
    day = conn.execute("SELECT * FROM nutrition_days WHERE day_key = ?", (day_key,)).fetchone()
    if day is None:
        return {}
    conn.execute("UPDATE consumed_meals SET planned_meal_id = NULL WHERE day_key = ?", (day_key,))
    conn.execute("DELETE FROM planned_meals WHERE day_key = ?", (day_key,))
    conn.execute("UPDATE nutrition_days SET plan_id = NULL, plan_name_snapshot = '', updated_at = ? WHERE day_key = ?", (db.now_utc_iso(), day_key))
    return {}


def _save_planned_meal(conn, p):
    day_key = _clean(p.get("dayKey"))
    date_str = _clean(p.get("date"))
    if not db.valid_date_str(date_str):
        raise ActionError("Data non valida.")
    day = _ensure_day(conn, date_str, day_key or None)
    meal = _validate_meal({"name": p.get("name"), "notes": p.get("notes"), "items": p.get("items") or []})
    meal_id = _clean(p.get("mealID") or p.get("id"))
    existing = conn.execute("SELECT * FROM planned_meals WHERE id = ? AND day_key = ?", (meal_id, day["day_key"])).fetchone() if meal_id else None
    if meal_id and existing is None and conn.execute("SELECT 1 FROM planned_meals WHERE id = ?", (meal_id,)).fetchone():
        raise ActionError("Pasto previsto non trovato in questa giornata.")
    now = db.now_utc_iso()
    if existing:
        conn.execute("UPDATE planned_meals SET name = ?, notes = ? WHERE id = ?", (meal["name"], meal["notes"], meal_id))
        conn.execute("DELETE FROM planned_foods WHERE meal_id = ?", (meal_id,))
    else:
        meal_id = meal_id or db.new_id()
        row = conn.execute("SELECT COALESCE(MAX(order_index), -1) AS n FROM planned_meals WHERE day_key = ?", (day["day_key"],)).fetchone()
        conn.execute(
            "INSERT INTO planned_meals (id, day_key, name, notes, order_index) VALUES (?, ?, ?, ?, ?)",
            (meal_id, day["day_key"], meal["name"], meal["notes"], int(row["n"]) + 1),
        )
    for item in meal["items"]:
        _insert_food(conn, "planned_foods", meal_id, item)
    _touch_day(conn, day["day_key"])
    return {"mealID": meal_id, "dayKey": day["day_key"]}


def _delete_planned_meal(conn, p):
    meal_id = _clean(p.get("mealID"))
    meal = conn.execute("SELECT * FROM planned_meals WHERE id = ?", (meal_id,)).fetchone()
    if meal is None:
        return {}
    conn.execute("UPDATE consumed_meals SET planned_meal_id = NULL WHERE planned_meal_id = ?", (meal_id,))
    conn.execute("DELETE FROM planned_meals WHERE id = ?", (meal_id,))
    _renumber(conn, "planned_meals", "day_key", meal["day_key"])
    _touch_day(conn, meal["day_key"])
    return {}


def _mark_consumed(conn, p):
    planned = conn.execute("SELECT * FROM planned_meals WHERE id = ?", (_clean(p.get("plannedMealID")),)).fetchone()
    if planned is None:
        raise ActionError("Pasto previsto non trovato.")
    existing = conn.execute("SELECT id FROM consumed_meals WHERE planned_meal_id = ?", (planned["id"],)).fetchone()
    if existing is not None:
        return {"consumedID": existing["id"]}
    items = conn.execute("SELECT * FROM planned_foods WHERE meal_id = ? ORDER BY order_index, rowid", (planned["id"],)).fetchall()
    row = conn.execute("SELECT COALESCE(MAX(order_index), -1) AS n FROM consumed_meals WHERE day_key = ?", (planned["day_key"],)).fetchone()
    consumed_id = db.new_id()
    conn.execute(
        "INSERT INTO consumed_meals (id, day_key, name, notes, order_index, planned_meal_id, consumed_at) VALUES (?, ?, ?, ?, ?, ?, ?)",
        (consumed_id, planned["day_key"], planned["name"], planned["notes"], int(row["n"]) + 1, planned["id"], db.now_utc_iso()),
    )
    for idx, item in enumerate(items):
        _insert_food(conn, "consumed_foods", consumed_id, {
            "id": db.new_id(), "name": item["name"], "quantity": item["quantity"], "unit": item["unit"],
            "calories": item["calories"], "protein": item["protein"], "carbs": item["carbs"], "fat": item["fat"],
            "notes": item["notes"], "order_index": idx,
        })
    _touch_day(conn, planned["day_key"])
    return {"consumedID": consumed_id}


def _undo_consumed(conn, p):
    planned_id = _clean(p.get("plannedMealID"))
    planned = conn.execute("SELECT * FROM planned_meals WHERE id = ?", (planned_id,)).fetchone()
    if planned is None:
        raise ActionError("Pasto previsto non trovato.")
    conn.execute("DELETE FROM consumed_meals WHERE planned_meal_id = ?", (planned_id,))
    _renumber(conn, "consumed_meals", "day_key", planned["day_key"])
    _touch_day(conn, planned["day_key"])
    return {}


def _save_consumed_meal(conn, p):
    day_key = _clean(p.get("dayKey"))
    date_str = _clean(p.get("date"))
    if not db.valid_date_str(date_str):
        raise ActionError("Data non valida.")
    day = _ensure_day(conn, date_str, day_key or None)
    meal = _validate_meal({"name": p.get("name"), "notes": p.get("notes"), "items": p.get("items") or []})
    meal_id = _clean(p.get("mealID") or p.get("id"))
    existing = conn.execute("SELECT * FROM consumed_meals WHERE id = ? AND day_key = ?", (meal_id, day["day_key"])).fetchone() if meal_id else None
    if meal_id and existing is None and conn.execute("SELECT 1 FROM consumed_meals WHERE id = ?", (meal_id,)).fetchone():
        raise ActionError("Pasto consumato non trovato in questa giornata.")
    now = db.now_utc_iso()
    if existing:
        conn.execute("UPDATE consumed_meals SET name = ?, notes = ? WHERE id = ?", (meal["name"], meal["notes"], meal_id))
        conn.execute("DELETE FROM consumed_foods WHERE meal_id = ?", (meal_id,))
    else:
        meal_id = meal_id or db.new_id()
        row = conn.execute("SELECT COALESCE(MAX(order_index), -1) AS n FROM consumed_meals WHERE day_key = ?", (day["day_key"],)).fetchone()
        planned_id = _clean(p.get("plannedMealID")) or None
        conn.execute(
            "INSERT INTO consumed_meals (id, day_key, name, notes, order_index, planned_meal_id, consumed_at) VALUES (?, ?, ?, ?, ?, ?, ?)",
            (meal_id, day["day_key"], meal["name"], meal["notes"], int(row["n"]) + 1, planned_id, now),
        )
    for item in meal["items"]:
        _insert_food(conn, "consumed_foods", meal_id, item)
    _touch_day(conn, day["day_key"])
    return {"mealID": meal_id, "dayKey": day["day_key"]}


def _delete_consumed_meal(conn, p):
    meal_id = _clean(p.get("mealID"))
    meal = conn.execute("SELECT * FROM consumed_meals WHERE id = ?", (meal_id,)).fetchone()
    if meal is None:
        return {}
    conn.execute("DELETE FROM consumed_meals WHERE id = ?", (meal_id,))
    _renumber(conn, "consumed_meals", "day_key", meal["day_key"])
    _touch_day(conn, meal["day_key"])
    return {}


# MARK: Azioni - Impostazioni e dati


def _save_goals(conn, p):
    conn.execute(
        "UPDATE settings SET daily_calorie_goal = ?, daily_protein_goal = ?, daily_carb_goal = ?, daily_fat_goal = ?, updated_at = ? WHERE id = 1",
        (_num(p.get("calories"), 0, 0), _num(p.get("protein"), 0, 0), _num(p.get("carbs"), 0, 0), _num(p.get("fat"), 0, 0), db.now_utc_iso()),
    )
    return {}


def _save_dashboard(conn, p):
    row = conn.execute("SELECT dashboard_json FROM settings WHERE id = 1").fetchone()
    try:
        current = json.loads(row["dashboard_json"])
    except Exception:
        current = {}
    current = {**db.default_dashboard(), **current}
    for key in ("showNutrition", "showHealth", "showUpcoming", "showProgress"):
        if key in p:
            current[key] = _bool(p[key])
    conn.execute("UPDATE settings SET dashboard_json = ?, updated_at = ? WHERE id = 1", (json.dumps(current), db.now_utc_iso()))
    return {"dashboard": current}


def _merge_health_workouts(conn, p):
    incoming = p.get("healthWorkouts")
    if not isinstance(incoming, list) or not incoming:
        raise ActionError("Nessun allenamento Apple Salute da importare.")
    existing = set()
    fingerprint = {}
    for row in conn.execute("SELECT healthkit_uuid, start_at, end_at, activity_name FROM health_workouts"):
        existing.add(row["healthkit_uuid"])
        fingerprint[(row["start_at"], row["end_at"], row["activity_name"])] = row["healthkit_uuid"]
    seen = set()
    added = updated = skipped = samples = 0
    for raw in incoming:
        if not isinstance(raw, dict):
            continue
        uuid = _clean(raw.get("healthKitUUID")) or db.new_id()
        if uuid in seen:
            continue
        seen.add(uuid)
        start_at = db.normalize_utc(raw.get("startDate"))
        end_at = db.normalize_utc(raw.get("endDate"))
        name = _clean(raw.get("activityName")) or "Allenamento"
        fp = (start_at, end_at, name)
        if uuid not in existing:
            other = fingerprint.get(fp)
            if other and other != uuid:
                # Same workout re-exported with a synthetic/different UUID:
                # update the existing record instead of dropping newer data.
                uuid = other
        values = (
            _int(raw.get("activityTypeRaw"), 0), name, _clean(raw.get("symbolName")) or "figure.mixed.cardio",
            start_at, end_at, _num(raw.get("durationSeconds"), 0, 0),
            _num(raw.get("activeEnergyKcal"), 0, 0) if raw.get("activeEnergyKcal") is not None else None,
            _num(raw.get("distanceMeters"), 0, 0) if raw.get("distanceMeters") is not None else None,
            _clean(raw.get("distanceTypeName")) or None,
            _num(raw.get("averageHeartRate"), 0, 0) if raw.get("averageHeartRate") is not None else None,
            _num(raw.get("maxHeartRate"), 0, 0) if raw.get("maxHeartRate") is not None else None,
            _clean(raw.get("sourceName")), _clean(raw.get("sourceBundleID")), _clean(raw.get("deviceName")) or None,
            db.normalize_utc(raw.get("importedAt")),
        )
        if uuid in existing:
            conn.execute(
                "UPDATE health_workouts SET activity_type_raw = ?, activity_name = ?, symbol_name = ?, start_at = ?, end_at = ?, duration_seconds = ?, active_energy_kcal = COALESCE(?, active_energy_kcal), distance_meters = COALESCE(?, distance_meters), distance_type_name = COALESCE(?, distance_type_name), average_heart_rate = COALESCE(?, average_heart_rate), max_heart_rate = COALESCE(?, max_heart_rate), source_name = ?, source_bundle_id = ?, device_name = COALESCE(?, device_name), imported_at = ? WHERE healthkit_uuid = ?",
                values + (uuid,),
            )
            if raw.get("heartRateSamples"):
                conn.execute("DELETE FROM heart_rate_samples WHERE workout_uuid = ?", (uuid,))
            updated += 1
        else:
            conn.execute(
                "INSERT INTO health_workouts (activity_type_raw, activity_name, symbol_name, start_at, end_at, duration_seconds, active_energy_kcal, distance_meters, distance_type_name, average_heart_rate, max_heart_rate, source_name, source_bundle_id, device_name, imported_at, healthkit_uuid) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)",
                values + (uuid,),
            )
            existing.add(uuid)
            added += 1
        fingerprint[fp] = uuid
        for sample in raw.get("heartRateSamples") or []:
            if not isinstance(sample, dict):
                continue
            bpm = _num(sample.get("bpm"), 0, 0)
            if bpm <= 0:
                continue
            sample_id = _new_id(sample.get("id"))
            if conn.execute("SELECT 1 FROM heart_rate_samples WHERE id = ?", (sample_id,)).fetchone():
                sample_id = db.new_id()
            conn.execute(
                "INSERT INTO heart_rate_samples (id, workout_uuid, timestamp, bpm) VALUES (?, ?, ?, ?)",
                (sample_id, uuid, db.normalize_utc(sample.get("timestamp")), bpm),
            )
            samples += 1
    return {"added": added, "updated": updated, "skipped": skipped, "total": added + updated, "samples": samples}


def _delete_imported_health(conn, p):
    conn.execute("DELETE FROM health_workouts")
    return {}


def _delete_all_data(conn, p):
    for table in db.DOMAIN_TABLES:
        conn.execute(f"DELETE FROM {table}")
    conn.execute("DELETE FROM settings")
    conn.execute(
        "INSERT INTO settings (id, daily_calorie_goal, daily_protein_goal, daily_carb_goal, daily_fat_goal, dashboard_json, updated_at) VALUES (1, 0, 0, 0, 0, ?, ?)",
        (json.dumps(db.default_dashboard()), db.now_utc_iso()),
    )
    return {}


ACTIONS = {
    "save_plan": _save_plan,
    "duplicate_plan": _duplicate_plan,
    "delete_plan": _delete_plan,
    "save_event": _save_event,
    "mark_event_completed": _mark_event_completed,
    "mark_event_skipped": _mark_event_skipped,
    "restore_event": _restore_event,
    "reopen_event": _reopen_event,
    "delete_event": _delete_event,
    "mark_rest": _mark_rest,
    "remove_rest": _remove_rest,
    "start_session": _start_session,
    "update_set": _update_set,
    "toggle_exercise": _toggle_exercise,
    "add_set": _add_set,
    "delete_set": _delete_set,
    "update_exercise_notes": _update_exercise_notes,
    "update_session_notes": _update_session_notes,
    "finish_session": _finish_session,
    "cancel_session": _cancel_session,
    "save_nutrition_plan": _save_nutrition_plan,
    "duplicate_nutrition_plan": _duplicate_nutrition_plan,
    "delete_nutrition_plan": _delete_nutrition_plan,
    "assign_plan": _assign_plan,
    "remove_plan_from_day": _remove_plan_from_day,
    "save_planned_meal": _save_planned_meal,
    "delete_planned_meal": _delete_planned_meal,
    "mark_consumed": _mark_consumed,
    "undo_consumed": _undo_consumed,
    "save_consumed_meal": _save_consumed_meal,
    "delete_consumed_meal": _delete_consumed_meal,
    "save_goals": _save_goals,
    "save_dashboard": _save_dashboard,
    "merge_health_workouts": _merge_health_workouts,
    "delete_imported_health": _delete_imported_health,
    "delete_all_data": _delete_all_data,
}


def handle_action(conn, action_type, payload=None):
    handler = ACTIONS.get(action_type)
    if handler is None:
        raise ActionError("Azione non riconosciuta.")
    payload = payload or {}
    if not isinstance(payload, dict):
        raise ActionError("Dati non validi.")
    try:
        result = handler(conn, payload)
        conn.commit()
        return result or {}
    except ActionError:
        conn.rollback()
        raise
    except sqlite3.Error as exc:
        conn.rollback()
        raise ActionError(f"Errore del database: {exc}") from exc
    except Exception:
        conn.rollback()
        raise
