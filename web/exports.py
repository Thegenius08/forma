import csv
import io
import json
import math
import zipfile
from datetime import datetime, timedelta

import analytics
import core
import db

EXPORT_CONTENT_LABELS = {
    "complete": "Report completo",
    "workoutPlans": "Schede di allenamento",
    "workoutHistory": "Storico allenamenti",
    "healthWorkouts": "Dati Apple Salute",
    "nutritionPlans": "Piani alimentari",
    "nutritionHistory": "Storico alimentazione",
    "statistics": "Statistiche",
}


def timestamp_now():
    return datetime.now().strftime("%Y-%m-%d_%H%M%S")


# MARK: JSON


def export_json(conn):
    backup = core.backup_dto(conn)
    data = json.dumps(backup, ensure_ascii=False, indent=2).encode("utf-8")
    return f"Forma_Backup_{timestamp_now()}.json", "application/json; charset=utf-8", data


# MARK: CSV helpers


def _csv_cell(cell):
    text = "" if cell is None else str(cell)
    stripped = text.lstrip(" \t\r\n\x0b\x0c")
    if stripped[:1] in ("=", "+", "-", "@"):
        # Keep legitimate negative numbers numeric; neutralize text that a
        # spreadsheet could interpret as a formula/DDE command.
        if not (stripped.startswith("-") and stripped[1:].replace(",", ".", 1).replace(".", "", 1).isdigit()):
            return "'" + text
    return text


def _csv_bytes(rows):
    buffer = io.StringIO()
    writer = csv.writer(buffer, delimiter=";", lineterminator="\r\n", quoting=csv.QUOTE_MINIMAL)
    for row in rows:
        writer.writerow([_csv_cell(cell) for cell in row])
    return b"\xef\xbb\xbf" + buffer.getvalue().encode("utf-8")


def _n(value, digits=1):
    if value is None:
        return ""
    try:
        number = float(value)
    except Exception:
        return ""
    if not math.isfinite(number):
        return ""
    text = f"{number:.{digits}f}"
    if "." in text:
        text = text.rstrip("0").rstrip(".")
    return text.replace(".", ",")


def _minutes(seconds):
    return _n((seconds or 0) / 60, 2)


def _yesno(value):
    return "Sì" if value else "No"


def _dt_text(value):
    dt = analytics.utc_to_local(value)
    return dt.strftime("%Y-%m-%d %H:%M") if dt else ""


def _local_date(value):
    dt = analytics.utc_to_local(value)
    return dt.strftime("%Y-%m-%d") if dt else ""


def _local_time(value):
    dt = analytics.utc_to_local(value)
    return dt.strftime("%H:%M") if dt else ""


# MARK: Tabelle CSV


def _table_workout_plans(snap):
    rows = [["Scheda", "Descrizione_scheda", "Note_scheda", "Esercizio", "Gruppo_muscolare", "Descrizione_esercizio", "Serie", "Ripetizioni", "Peso_kg", "Recupero_secondi", "Note_esercizio"]]
    for plan in snap["workoutPlans"]:
        exercises = plan.get("exercises", [])
        if not exercises:
            rows.append([plan["name"], plan["planDescription"], plan["notes"], "", "", "", "", "", "", "", ""])
        for ex in exercises:
            rows.append([plan["name"], plan["planDescription"], plan["notes"], ex["name"], ex["muscleGroupRaw"], ex["exerciseDescription"], ex["targetSets"], ex["targetReps"], _n(ex["targetWeight"], 2), ex["restSeconds"], ex["notes"]])
    return rows


def _table_workout_history(snap):
    rows = [["ID_sessione", "Data", "Ora_inizio", "Ora_fine", "Durata_min", "Scheda", "Esercizio", "Gruppo_muscolare", "Numero_serie", "Ripetizioni", "Peso_kg", "Volume_kg", "Serie_completata", "Note_sessione", "Note_esercizio"]]
    for session in analytics.completed_sessions(snap):
        base = [session["id"], _local_date(session["startDate"]), _local_time(session["startDate"]), _local_time(session.get("completedAt")), _minutes(analytics.session_duration(session)), session["planNameSnapshot"], "", "", "", "", "", "", "", session["notes"], ""]
        exercises = session.get("exercises", [])
        if not exercises:
            rows.append(base)
        for ex in exercises:
            ex_base = base[:6] + [ex["name"], ex["muscleGroupRaw"], "", "", "", "", "", session["notes"], ex["notes"]]
            sets = ex.get("sets", [])
            if not sets:
                rows.append(ex_base)
            for s in sets:
                rows.append([session["id"], _local_date(session["startDate"]), _local_time(session["startDate"]), _local_time(session.get("completedAt")), _minutes(analytics.session_duration(session)), session["planNameSnapshot"], ex["name"], ex["muscleGroupRaw"], s["setNumber"], max(0, s["reps"]), _n(s["weight"], 2), _n(analytics.set_volume(s), 2) if s.get("isCompleted") else "", _yesno(s.get("isCompleted")), session["notes"], ex["notes"]])
    return rows


def _table_health_summary(snap):
    rows = [["ID_HealthKit", "Tipo_attivita", "Codice_tipo", "Inizio", "Fine", "Durata_min", "Calorie_attive_kcal", "Distanza_m", "Tipo_distanza", "FC_media_bpm", "FC_massima_bpm", "Campioni_FC", "Fonte", "Bundle_fonte", "Dispositivo", "Importato_il"]]
    for w in snap["healthWorkouts"]:
        rows.append([w["healthKitUUID"], w["activityName"], w["activityTypeRaw"], _dt_text(w["startDate"]), _dt_text(w["endDate"]), _minutes(w["durationSeconds"]), _n(w.get("activeEnergyKcal")), _n(w.get("distanceMeters")), w.get("distanceTypeName") or "", _n(w.get("averageHeartRate")), _n(w.get("maxHeartRate")), len(w.get("heartRateSamples", [])), w.get("sourceName") or "", w.get("sourceBundleID") or "", w.get("deviceName") or "", _dt_text(w.get("importedAt"))])
    return rows


def _table_health_samples(snap):
    rows = [["ID_HealthKit", "Tipo_attivita", "Inizio_allenamento", "Timestamp_campione", "Frequenza_cardiaca_bpm"]]
    for w in snap["healthWorkouts"]:
        for sample in sorted(w.get("heartRateSamples", []), key=lambda s: s["timestamp"]):
            rows.append([w["healthKitUUID"], w["activityName"], _dt_text(w["startDate"]), _dt_text(sample["timestamp"]), _n(sample["bpm"])])
    return rows


def _table_nutrition_plans(snap):
    rows = [["Piano", "Descrizione_piano", "Note_piano", "Pasto", "Note_pasto", "Alimento", "Quantita", "Unita", "Calorie_kcal", "Proteine_g", "Carboidrati_g", "Grassi_g", "Note_alimento"]]
    for plan in snap["nutritionPlans"]:
        meals = plan.get("meals", [])
        if not meals:
            rows.append([plan["name"], plan["planDescription"], plan["notes"], "", "", "", "", "", "", "", "", "", ""])
        for meal in meals:
            items = meal.get("items", [])
            if not items:
                rows.append([plan["name"], plan["planDescription"], plan["notes"], meal["name"], meal["notes"], "", "", "", "", "", "", "", ""])
            for item in items:
                rows.append([plan["name"], plan["planDescription"], plan["notes"], meal["name"], meal["notes"], item["name"], _n(item["quantity"], 2), item["unit"], _n(item["calories"]), _n(item["protein"]), _n(item["carbs"]), _n(item["fat"]), item["notes"]])
    return rows


def _table_nutrition_history(snap):
    rows = [["Data", "Pasto", "Origine", "Collegato_a_pasto_previsto", "Alimento", "Quantita", "Unita", "Calorie_kcal", "Proteine_g", "Carboidrati_g", "Grassi_g", "Note_alimento", "Note_pasto"]]
    for day in snap["nutritionDays"]:
        planned_ids = {m["id"] for m in day.get("plannedMeals", [])}
        for meal in sorted(day.get("consumedMeals", []), key=lambda m: (m.get("orderIndex", 0), m.get("consumedAt", ""))):
            linked = meal.get("plannedMealID") in planned_ids
            base = [day["date"], meal["name"], "Da piano" if linked else "Extra", _yesno(linked), "", "", "", "", "", "", "", "", meal["notes"]]
            items = meal.get("items", [])
            if not items:
                rows.append(base)
            for item in items:
                rows.append([day["date"], meal["name"], "Da piano" if linked else "Extra", _yesno(linked), item["name"], _n(item["quantity"], 2), item["unit"], _n(item["calories"]), _n(item["protein"]), _n(item["carbs"]), _n(item["fat"]), item["notes"], meal["notes"]])
    return rows


def _table_stats_training(snap):
    start, end = analytics.report_period(snap)
    training = analytics.training_summary(snap, start, end)
    health = analytics.health_summary(snap, start, end)
    rows = [["Periodo", "Inizio", "Fine", "Allenamenti_in_app", "Durata_in_app_min", "Volume_in_app_kg", "Allenamenti_Apple_Watch", "Durata_Apple_Watch_min"]]
    for b in training["buckets"]:
        rows.append([b["label"], b["start"].isoformat(), (b["end"] - timedelta(days=1)).isoformat(), b["appCount"], _minutes(b["appDuration"]), _n(b["volume"], 1) if b["volume"] > 0 else "", b["healthCount"], _minutes(b["healthDuration"])])
    rows.append(["TOTALE", start.isoformat(), (end - timedelta(days=1)).isoformat(), len(training["sessions"]), _minutes(training["totalDuration"]), _n(training["totalVolume"], 1) if training["hasVolumeData"] else "", training["healthCount"], _minutes(training["healthDuration"])])
    rows.append([])
    rows.append(["Riepilogo", "Valore"])
    rows.append(["Periodo statistica", f"{start.isoformat()} – {(end - timedelta(days=1)).isoformat()}"])
    rows.append(["Eventi completati", training["completedEvents"]])
    rows.append(["Eventi programmati (non ancora completati)", training["pendingEvents"]])
    rows.append(["Eventi saltati", training["skippedEvents"]])
    rows.append(["Eventi totali", training["totalEvents"]])
    rows.append(["Aderenza al piano (%)", _n(training["adherence"] * 100, 1) if training["adherence"] is not None else ""])
    rows.append(["Serie completate", training["completedSets"]])
    rows.append(["Ripetizioni totali", training["totalReps"]])
    rows.append(["Volume totale (kg)", _n(training["totalVolume"], 1) if training["hasVolumeData"] else ""])
    rows.append(["Durata allenamenti in app (min)", _minutes(training["totalDuration"])])
    rows.append(["Allenamenti Apple Watch", health["totalCount"]])
    rows.append(["Durata Apple Watch (min)", _minutes(health["totalDuration"])])
    rows.append(["Calorie attive Apple Watch (kcal)", _n(health["totalActiveEnergy"], 1) if health["activeEnergyCount"] else ""])
    rows.append(["Distanza Apple Watch (m)", _n(health["totalDistanceMeters"], 1) if health["distanceCount"] else ""])
    rows.append(["Frequenza cardiaca media Apple Watch (bpm)", _n(health["averageHeartRate"], 1)])
    return rows


def _table_stats_exercises(snap):
    rows = [["Esercizio", "Data", "Scheda", "Serie_completate", "Ripetizioni_totali", "Carico_massimo_kg", "Volume_kg"]]
    for history in analytics.exercise_histories(snap):
        for point in history["points"]:
            rows.append([history["name"], point["dateDay"].isoformat(), point["planName"], point["sets"], point["totalReps"], _n(point["maxWeight"], 2), _n(point["volume"], 2)])
    return rows


def _table_stats_nutrition(snap):
    start, end = analytics.report_period(snap)
    summary = analytics.nutrition_summary(snap, start, end)
    avg = summary["dailyAverage"]
    rows = [["Riepilogo", "Valore"]]
    rows.append(["Periodo statistica", f"{start.isoformat()} – {(end - timedelta(days=1)).isoformat()}"])
    rows.append(["Giorni registrati", summary["recordedDayCount"]])
    rows.append(["Media giornaliera calorie (kcal)", _n(avg["calories"], 1)])
    rows.append(["Media giornaliera proteine (g)", _n(avg["protein"], 1)])
    rows.append(["Media giornaliera carboidrati (g)", _n(avg["carbs"], 1)])
    rows.append(["Media giornaliera grassi (g)", _n(avg["fat"], 1)])
    rows.append(["Pasti previsti", summary["plannedMeals"]])
    rows.append(["Pasti previsti consumati", summary["plannedConsumed"]])
    rows.append(["Aderenza pasti previsti (%)", _n(summary["adherence"] * 100, 1) if summary["adherence"] is not None else ""])
    rows.append(["Pasti consumati fuori piano", summary["unplannedMeals"]])
    rows.append([])
    rows.append(["Data", "Calorie_kcal", "Proteine_g", "Carboidrati_g", "Grassi_g", "Pasti_registrati", "Pasti_previsti", "Pasti_previsti_consumati", "Pasti_fuori_piano"])
    for day in summary["daily"]:
        t = day["totals"]
        rows.append([day["date"].isoformat(), _n(t["calories"], 1), _n(t["protein"], 1), _n(t["carbs"], 1), _n(t["fat"], 1), day["recordedMealCount"], day["plannedMealCount"], day["plannedConsumedCount"], day["unplannedMealCount"]])
    return rows


def _csv_files(snap, content):
    stamp = timestamp_now()
    if content == "complete":
        content = "all"
    if content == "all":
        return [
            (f"Forma_Schede_allenamento_{stamp}.csv", _csv_bytes(_table_workout_plans(snap))),
            (f"Forma_Storico_allenamenti_{stamp}.csv", _csv_bytes(_table_workout_history(snap))),
            (f"Forma_Apple_Watch_allenamenti_{stamp}.csv", _csv_bytes(_table_health_summary(snap))),
            (f"Forma_Apple_Watch_frequenza_cardiaca_{stamp}.csv", _csv_bytes(_table_health_samples(snap))),
            (f"Forma_Piani_alimentari_{stamp}.csv", _csv_bytes(_table_nutrition_plans(snap))),
            (f"Forma_Storico_alimentazione_{stamp}.csv", _csv_bytes(_table_nutrition_history(snap))),
            (f"Forma_Statistiche_allenamento_{stamp}.csv", _csv_bytes(_table_stats_training(snap))),
            (f"Forma_Statistiche_esercizi_{stamp}.csv", _csv_bytes(_table_stats_exercises(snap))),
            (f"Forma_Statistiche_alimentazione_{stamp}.csv", _csv_bytes(_table_stats_nutrition(snap))),
        ]
    if content == "workoutPlans":
        return [(f"Forma_Schede_allenamento_{stamp}.csv", _csv_bytes(_table_workout_plans(snap)))]
    if content == "workoutHistory":
        return [(f"Forma_Storico_allenamenti_{stamp}.csv", _csv_bytes(_table_workout_history(snap)))]
    if content == "healthWorkouts":
        return [
            (f"Forma_Apple_Watch_allenamenti_{stamp}.csv", _csv_bytes(_table_health_summary(snap))),
            (f"Forma_Apple_Watch_frequenza_cardiaca_{stamp}.csv", _csv_bytes(_table_health_samples(snap))),
        ]
    if content == "nutritionPlans":
        return [(f"Forma_Piani_alimentari_{stamp}.csv", _csv_bytes(_table_nutrition_plans(snap)))]
    if content == "nutritionHistory":
        return [(f"Forma_Storico_alimentazione_{stamp}.csv", _csv_bytes(_table_nutrition_history(snap)))]
    if content == "statistics":
        return [
            (f"Forma_Statistiche_allenamento_{stamp}.csv", _csv_bytes(_table_stats_training(snap))),
            (f"Forma_Statistiche_esercizi_{stamp}.csv", _csv_bytes(_table_stats_exercises(snap))),
            (f"Forma_Statistiche_alimentazione_{stamp}.csv", _csv_bytes(_table_stats_nutrition(snap))),
        ]
    raise core.ActionError("Contenuto di esportazione non valido.")


def export_csv(conn, content):
    snap = core.snapshot(conn)
    files = _csv_files(snap, content)
    if len(files) == 1:
        return files[0][0], "text/csv; charset=utf-8", files[0][1]
    buffer = io.BytesIO()
    with zipfile.ZipFile(buffer, "w", zipfile.ZIP_DEFLATED) as archive:
        for filename, data in files:
            archive.writestr(filename, data)
    return f"Forma_CSV_{timestamp_now()}.zip", "application/zip", buffer.getvalue()


# MARK: Import backup JSON


def _d(value, default=""):
    return "" if value is None else str(value).strip() if isinstance(value, str) else value


def _s(value, default=""):
    return default if value is None else str(value).strip()


def _f(value, default=0.0, minimum=None, maximum=None):
    try:
        number = float(value)
    except Exception:
        number = float(default)
    if not math.isfinite(number):
        number = float(default)
    if minimum is not None:
        number = max(minimum, number)
    if maximum is not None:
        number = min(maximum, number)
    return number


def _i(value, default=0, minimum=None, maximum=None):
    try:
        number = int(round(float(value)))
    except Exception:
        number = int(default)
    if minimum is not None:
        number = max(minimum, number)
    if maximum is not None:
        number = min(maximum, number)
    return number


def _uid(value):
    text = _s(value)
    return text if text else db.new_id()


def _insert_food_rows(conn, table, meal_id, items):
    for idx, item in enumerate(items or []):
        conn.execute(
            f"INSERT INTO {table} (id, meal_id, name, quantity, unit, calories, protein, carbs, fat, notes, order_index) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)",
            (_uid(item.get("id")), meal_id, _s(item.get("name")), _f(item.get("quantity"), 0), _s(item.get("unit"), "g") or "g",
             _f(item.get("calories"), 0, 0), _f(item.get("protein"), 0, 0), _f(item.get("carbs"), 0, 0), _f(item.get("fat"), 0, 0),
             _s(item.get("notes")), _i(item.get("orderIndex"), idx)),
        )


def _validate_backup(data):
    keys = ("workoutPlans", "workoutSessions", "calendarEvents", "nutritionPlans", "nutritionDays", "healthWorkouts")
    for key in keys:
        if key not in data:
            raise core.ActionError(f"Backup non valido: manca '{key}'. Un backup completo di Forma deve contenere tutte le sezioni.")
        if not isinstance(data[key], list):
            raise core.ActionError(f"Backup non valido: '{key}' deve essere una lista.")
        if any(not isinstance(item, dict) for item in data[key]):
            raise core.ActionError(f"Backup non valido: '{key}' contiene elementi non validi.")
    settings = data.get("settings")
    if settings is not None and not isinstance(settings, dict):
        raise core.ActionError("Backup non valido: 'settings' deve essere un oggetto.")
    def unique(values, label):
        seen = set()
        for value in values:
            text = _s(value)
            if not text:
                continue
            if text in seen:
                raise core.ActionError(f"Backup non valido: {label} duplicati.")
            seen.add(text)
    unique((p.get("id") for p in data["workoutPlans"]), "identificativi scheda")
    unique((s.get("id") for s in data["workoutSessions"]), "identificativi sessione")
    unique((e.get("id") for e in data["calendarEvents"]), "identificativi evento")
    unique((p.get("id") for p in data["nutritionPlans"]), "identificativi piano alimentare")
    unique((d.get("dayKey") for d in data["nutritionDays"]), "giornate alimentari")
    unique((w.get("healthKitUUID") for w in data["healthWorkouts"]), "allenamenti Apple Salute")
    for w in data["healthWorkouts"]:
        if not _s(w.get("healthKitUUID")):
            raise core.ActionError("Backup non valido: allenamento Apple Salute senza identificativo HealthKit.")
    nested = [
        ("workoutPlans", "exercises"), ("workoutSessions", "exercises"),
        ("nutritionPlans", "meals"), ("nutritionDays", "plannedMeals"),
        ("nutritionDays", "consumedMeals"), ("healthWorkouts", "heartRateSamples"),
    ]
    for parent_key, child_key in nested:
        for parent in data[parent_key]:
            children = parent.get(child_key)
            if children is not None and (not isinstance(children, list) or any(not isinstance(c, dict) for c in children)):
                raise core.ActionError(f"Backup non valido: '{child_key}' deve essere una lista di oggetti.")


def import_backup(conn, raw: bytes):
    try:
        text = raw.decode("utf-8-sig")
        data = json.loads(text)
    except Exception as exc:
        raise core.ActionError(f"Il file non è un backup JSON valido: {exc}") from exc
    if not isinstance(data, dict):
        raise core.ActionError("Il file non è un backup JSON valido di Forma.")
    if data.get("schemaVersion") != 1:
        if data.get("schemaVersion") is None:
            raise core.ActionError("Il file non è un backup di Forma (manca schemaVersion). Per i dati Apple Salute usa «Importa file Apple Salute» con export.zip o export.xml.")
        raise core.ActionError(f"Schema del backup non supportato (versione {data.get('schemaVersion')}). Versione supportata: 1.")
    _validate_backup(data)

    try:
        for table in db.DOMAIN_TABLES:
            conn.execute(f"DELETE FROM {table}")
        conn.execute("DELETE FROM settings")

        settings = data.get("settings") or {}
        conn.execute(
            "INSERT INTO settings (id, daily_calorie_goal, daily_protein_goal, daily_carb_goal, daily_fat_goal, dashboard_json, updated_at) VALUES (1, ?, ?, ?, ?, ?, ?)",
            (_f(settings.get("dailyCalorieGoal"), 0, 0), _f(settings.get("dailyProteinGoal"), 0, 0),
             _f(settings.get("dailyCarbGoal"), 0, 0), _f(settings.get("dailyFatGoal"), 0, 0),
             json.dumps(db.default_dashboard()), db.normalize_utc(settings.get("updatedAt"))),
        )

        for plan in data.get("workoutPlans") or []:
            plan_id = _uid(plan.get("id"))
            conn.execute(
                "INSERT INTO workout_plans (id, name, plan_description, notes, created_at, updated_at) VALUES (?, ?, ?, ?, ?, ?)",
                (plan_id, _s(plan.get("name"), "Scheda senza nome"), _s(plan.get("planDescription")), _s(plan.get("notes")),
                 db.normalize_utc(plan.get("createdAt")), db.normalize_utc(plan.get("updatedAt"))),
            )
            for idx, ex in enumerate(plan.get("exercises") or []):
                muscle = _s(ex.get("muscleGroupRaw"), "Altro")
                if muscle not in core.MUSCLE_GROUPS:
                    muscle = "Altro"
                conn.execute(
                    "INSERT INTO workout_exercises (id, plan_id, name, exercise_description, muscle_group_raw, target_sets, target_reps, target_weight, rest_seconds, notes, order_index) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)",
                    (_uid(ex.get("id")), plan_id, _s(ex.get("name"), "Esercizio"), _s(ex.get("exerciseDescription")), muscle,
                     _i(ex.get("targetSets"), 3, 1, 20), _i(ex.get("targetReps"), 10, 1, 200), _f(ex.get("targetWeight"), 0, 0),
                     _i(ex.get("restSeconds"), 60, 0, 3600), _s(ex.get("notes")), _i(ex.get("orderIndex"), idx)),
                )

        for session in data.get("workoutSessions") or []:
            session_id = _uid(session.get("id"))
            conn.execute(
                "INSERT INTO workout_sessions (id, plan_id, plan_name_snapshot, event_id, start_at, completed_at, notes) VALUES (?, ?, ?, ?, ?, ?, ?)",
                (session_id, _s(session.get("planID")) or None, _s(session.get("planNameSnapshot")), _s(session.get("eventID")) or None,
                 db.normalize_utc(session.get("startDate")), db.normalize_utc(session.get("completedAt")) if session.get("completedAt") else None,
                 _s(session.get("notes"))),
            )
            for e_idx, ex in enumerate(session.get("exercises") or []):
                ex_id = _uid(ex.get("id"))
                muscle = _s(ex.get("muscleGroupRaw"), "Altro")
                if muscle not in core.MUSCLE_GROUPS:
                    muscle = "Altro"
                conn.execute(
                    "INSERT INTO performed_exercises (id, session_id, name, muscle_group_raw, exercise_description, notes, rest_seconds, target_sets, target_reps, target_weight, order_index, is_completed) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)",
                    (ex_id, session_id, _s(ex.get("name"), "Esercizio"), muscle, _s(ex.get("exerciseDescription")), _s(ex.get("notes")),
                     _i(ex.get("restSeconds"), 60, 0, 3600), _i(ex.get("targetSets"), 3, 1, 20), _i(ex.get("targetReps"), 10, 1, 200),
                     _f(ex.get("targetWeight"), 0, 0), _i(ex.get("orderIndex"), e_idx), 1 if ex.get("isCompleted") else 0),
                )
                for s in ex.get("sets") or []:
                    conn.execute(
                        "INSERT INTO performed_sets (id, exercise_id, set_number, reps, weight, is_completed) VALUES (?, ?, ?, ?, ?, ?)",
                        (_uid(s.get("id")), ex_id, _i(s.get("setNumber"), 1, 1), _i(s.get("reps"), 0, 0), _f(s.get("weight"), 0, 0), 1 if s.get("isCompleted") else 0),
                    )

        for event in data.get("calendarEvents") or []:
            date_str = db.local_date_from_iso(event.get("date"))
            time_str = db.local_time_from_iso(event.get("time")) if event.get("time") else None
            kind = _s(event.get("kindRaw"), "scheduled")
            if kind not in ("scheduled", "completed", "skipped", "rest"):
                kind = "scheduled"
            conn.execute(
                "INSERT INTO calendar_events (id, date, time, kind_raw, plan_id, plan_name_snapshot, session_id, notes, created_at, updated_at) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)",
                (_uid(event.get("id")), date_str, time_str, kind, _s(event.get("planID")) or None, _s(event.get("planNameSnapshot")),
                 _s(event.get("sessionID")) or None, _s(event.get("notes")), db.normalize_utc(event.get("createdAt")), db.normalize_utc(event.get("updatedAt"))),
            )

        for plan in data.get("nutritionPlans") or []:
            plan_id = _uid(plan.get("id"))
            conn.execute(
                "INSERT INTO nutrition_plans (id, name, plan_description, notes, created_at, updated_at) VALUES (?, ?, ?, ?, ?, ?)",
                (plan_id, _s(plan.get("name"), "Piano senza nome"), _s(plan.get("planDescription")), _s(plan.get("notes")),
                 db.normalize_utc(plan.get("createdAt")), db.normalize_utc(plan.get("updatedAt"))),
            )
            for m_idx, meal in enumerate(plan.get("meals") or []):
                meal_id = _uid(meal.get("id"))
                conn.execute(
                    "INSERT INTO meal_templates (id, plan_id, name, notes, order_index) VALUES (?, ?, ?, ?, ?)",
                    (meal_id, plan_id, _s(meal.get("name"), "Pasto"), _s(meal.get("notes")), _i(meal.get("orderIndex"), m_idx)),
                )
                _insert_food_rows(conn, "food_items", meal_id, meal.get("items"))

        for day in data.get("nutritionDays") or []:
            date_str = db.local_date_from_iso(day.get("date"))
            day_key = _s(day.get("dayKey")) or date_str
            conn.execute(
                "INSERT INTO nutrition_days (day_key, date, plan_id, plan_name_snapshot, created_at, updated_at) VALUES (?, ?, ?, ?, ?, ?)",
                (day_key, date_str, _s(day.get("planID")) or None, _s(day.get("planNameSnapshot")),
                 db.normalize_utc(day.get("createdAt")), db.normalize_utc(day.get("updatedAt"))),
            )
            for m_idx, meal in enumerate(day.get("plannedMeals") or []):
                meal_id = _uid(meal.get("id"))
                conn.execute(
                    "INSERT INTO planned_meals (id, day_key, name, notes, order_index) VALUES (?, ?, ?, ?, ?)",
                    (meal_id, day_key, _s(meal.get("name"), "Pasto"), _s(meal.get("notes")), _i(meal.get("orderIndex"), m_idx)),
                )
                _insert_food_rows(conn, "planned_foods", meal_id, meal.get("items"))
            for m_idx, meal in enumerate(day.get("consumedMeals") or []):
                meal_id = _uid(meal.get("id"))
                conn.execute(
                    "INSERT INTO consumed_meals (id, day_key, name, notes, order_index, planned_meal_id, consumed_at) VALUES (?, ?, ?, ?, ?, ?, ?)",
                    (meal_id, day_key, _s(meal.get("name"), "Pasto"), _s(meal.get("notes")), _i(meal.get("orderIndex"), m_idx),
                     _s(meal.get("plannedMealID")) or None, db.normalize_utc(meal.get("consumedAt"))),
                )
                _insert_food_rows(conn, "consumed_foods", meal_id, meal.get("items"))

        for w in data.get("healthWorkouts") or []:
            uuid = _s(w.get("healthKitUUID"))
            if not uuid:
                raise core.ActionError("Backup non valido: allenamento Apple Salute senza identificativo HealthKit.")
            conn.execute(
                "INSERT INTO health_workouts (healthkit_uuid, activity_type_raw, activity_name, symbol_name, start_at, end_at, duration_seconds, active_energy_kcal, distance_meters, distance_type_name, average_heart_rate, max_heart_rate, source_name, source_bundle_id, device_name, imported_at) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)",
                (uuid, _i(w.get("activityTypeRaw"), 0), _s(w.get("activityName"), "Allenamento"), _s(w.get("symbolName"), "figure.mixed.cardio"),
                 db.normalize_utc(w.get("startDate")), db.normalize_utc(w.get("endDate")), _f(w.get("durationSeconds"), 0, 0),
                 _f(w["activeEnergyKcal"]) if w.get("activeEnergyKcal") is not None else None,
                 _f(w["distanceMeters"]) if w.get("distanceMeters") is not None else None,
                 _s(w.get("distanceTypeName")) or None,
                 _f(w["averageHeartRate"]) if w.get("averageHeartRate") is not None else None,
                 _f(w["maxHeartRate"]) if w.get("maxHeartRate") is not None else None,
                 _s(w.get("sourceName")), _s(w.get("sourceBundleID")), _s(w.get("deviceName")) or None,
                 db.normalize_utc(w.get("importedAt"))),
            )
            for s in w.get("heartRateSamples") or []:
                conn.execute(
                    "INSERT INTO heart_rate_samples (id, workout_uuid, timestamp, bpm) VALUES (?, ?, ?, ?)",
                    (_uid(s.get("id")), uuid, db.normalize_utc(s.get("timestamp")), _f(s.get("bpm"), 0, 0)),
                )

        conn.commit()
    except core.ActionError:
        conn.rollback()
        raise
    except Exception as exc:
        conn.rollback()
        raise core.ActionError(f"Importazione non riuscita: {exc}") from exc

    return {
        "workoutPlans": len(data.get("workoutPlans") or []),
        "workoutSessions": len(data.get("workoutSessions") or []),
        "calendarEvents": len(data.get("calendarEvents") or []),
        "nutritionPlans": len(data.get("nutritionPlans") or []),
        "nutritionDays": len(data.get("nutritionDays") or []),
        "healthWorkouts": len(data.get("healthWorkouts") or []),
    }
