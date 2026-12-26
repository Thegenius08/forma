import unicodedata
from datetime import date as date_cls, datetime, timedelta

import db

MONTHS_SHORT = ["gen", "feb", "mar", "apr", "mag", "giu", "lug", "ago", "set", "ott", "nov", "dic"]
MONTHS_LONG = ["gennaio", "febbraio", "marzo", "aprile", "maggio", "giugno", "luglio", "agosto", "settembre", "ottobre", "novembre", "dicembre"]
WEEKDAYS_LONG = ["lunedì", "martedì", "mercoledì", "giovedì", "venerdì", "sabato", "domenica"]


# MARK: Formattazione e date


def fmt_num(value, digits=1):
    if value is None:
        return ""
    try:
        number = float(value)
    except Exception:
        return ""
    text = f"{number:,.{digits}f}".replace(",", "X").replace(".", ",").replace("X", ".")
    if "," in text:
        text = text.rstrip("0").rstrip(",")
    return text or "0"


def fmt_int(value):
    return f"{int(round(value)):,}".replace(",", ".")


def fmt_kcal(value):
    return f"{fmt_num(value, 0)} kcal"


def fmt_g(value):
    return f"{fmt_num(value, 1)} g"


def fmt_kg(value):
    return f"{fmt_num(value, 1)} kg"


def fmt_duration(seconds):
    if seconds is None or seconds <= 0:
        return "0 min"
    total_min = int(seconds // 60)
    if total_min < 1:
        return f"{max(1, int(seconds))} s"
    h, m = divmod(total_min, 60)
    return f"{h} h {m:02d} min" if h > 0 else f"{m} min"


def fmt_distance(meters):
    if meters is None:
        return ""
    if meters >= 1000:
        return f"{fmt_num(meters / 1000, 2)} km"
    return f"{fmt_num(meters, 0)} m"


def fmt_percent(fraction):
    return f"{fmt_num(fraction * 100, 0)}%"


def date_short(day: date_cls) -> str:
    return f"{day.day} {MONTHS_SHORT[day.month - 1]} {day.year}"


def date_long(day: date_cls) -> str:
    return f"{WEEKDAYS_LONG[day.weekday()].capitalize()} {day.day} {MONTHS_LONG[day.month - 1]} {day.year}"


def date_compact(day: date_cls) -> str:
    return f"{day.day} {MONTHS_SHORT[day.month - 1]}"


def month_year(day: date_cls) -> str:
    return f"{MONTHS_LONG[day.month - 1].capitalize()} {day.year}"


def range_label(start: date_cls, end_exclusive: date_cls) -> str:
    last = max(start, end_exclusive - timedelta(days=1))
    if start == last:
        return date_short(start)
    if start.year == last.year:
        return f"{date_compact(start)} – {date_compact(last)} {start.year}"
    return f"{date_short(start)} – {date_short(last)}"


def utc_to_local(value):
    dt = db.parse_iso(value)
    return dt.astimezone() if dt else None


def local_date_of(value):
    dt = utc_to_local(value)
    return dt.date() if dt else None


def local_time_of(value):
    dt = utc_to_local(value)
    return dt.strftime("%H:%M") if dt else ""


def local_datetime_text(value):
    dt = utc_to_local(value)
    if not dt:
        return ""
    return f"{date_short(dt.date())}, {dt.strftime('%H:%M')}"


def now_local_date():
    return datetime.now().astimezone().date()


def report_period(snap):
    today = now_local_date()
    dates = []
    for session in snap["workoutSessions"]:
        if session.get("completedAt"):
            d = local_date_of(session.get("startDate"))
            if d:
                dates.append(d)
    for event in snap["calendarEvents"]:
        try:
            dates.append(date_cls.fromisoformat(event["date"]))
        except Exception:
            pass
    for day in snap["nutritionDays"]:
        try:
            dates.append(date_cls.fromisoformat(day["date"]))
        except Exception:
            pass
    for workout in snap["healthWorkouts"]:
        d = local_date_of(workout.get("startDate"))
        if d:
            dates.append(d)
    past = [d for d in dates if d <= today]
    start = min(past) if past else today
    return start, today + timedelta(days=1)


# MARK: Bucket


def granularity(start: date_cls, end_exclusive: date_cls):
    days = max(1, (end_exclusive - start).days)
    if days <= 14:
        return "day"
    if days <= 120:
        return "week"
    return "month"


def _bucket_label(gran, bucket_start):
    if gran == "month":
        return f"{MONTHS_SHORT[bucket_start.month - 1]} {str(bucket_start.year)[2:]}"
    return date_compact(bucket_start)


def buckets(start: date_cls, end_exclusive: date_cls, gran=None):
    gran = gran or granularity(start, end_exclusive)
    result = []
    if gran == "day":
        current = start
        while current < end_exclusive:
            nxt = current + timedelta(days=1)
            result.append({"id": f"d-{current.isoformat()}", "label": _bucket_label(gran, current), "start": current, "end": nxt})
            current = nxt
    elif gran == "week":
        current = start - timedelta(days=start.weekday())
        while current < end_exclusive:
            nxt = current + timedelta(days=7)
            b_start, b_end = max(current, start), min(nxt, end_exclusive)
            if b_end > b_start:
                result.append({"id": f"w-{current.isoformat()}", "label": _bucket_label(gran, current), "start": current, "end": nxt})
            current = nxt
    else:
        current = start.replace(day=1)
        while current < end_exclusive:
            if current.month == 12:
                nxt = current.replace(year=current.year + 1, month=1, day=1)
            else:
                nxt = current.replace(month=current.month + 1, day=1)
            b_start, b_end = max(current, start), min(nxt, end_exclusive)
            if b_end > b_start:
                result.append({"id": f"m-{current.isoformat()}", "label": _bucket_label(gran, current), "start": current, "end": nxt})
            current = nxt
    return result


def _bucket_for(day, bucket_list):
    for bucket in bucket_list:
        if bucket["start"] <= day < bucket["end"]:
            return bucket
    return bucket_list[-1] if bucket_list else None


# MARK: Allenamento


def set_volume(s):
    return max(0, s.get("reps") or 0) * max(0, s.get("weight") or 0) if s.get("isCompleted") else 0.0


def session_totals(session):
    completed_sets = 0
    total_sets = 0
    total_reps = 0
    volume = 0.0
    for ex in session.get("exercises", []):
        for s in ex.get("sets", []):
            total_sets += 1
            if s.get("isCompleted"):
                completed_sets += 1
                total_reps += max(0, s.get("reps") or 0)
                volume += set_volume(s)
    return {"completedSets": completed_sets, "totalSets": total_sets, "totalReps": total_reps, "volume": volume}


def session_duration(session):
    start = db.parse_iso(session.get("startDate"))
    end = db.parse_iso(session.get("completedAt"))
    if not start or not end:
        return 0.0
    return max(0.0, (end - start).total_seconds())


def completed_sessions(snap):
    result = []
    for session in snap["workoutSessions"]:
        if not session.get("completedAt"):
            continue
        start = utc_to_local(session.get("startDate"))
        if not start:
            continue
        item = dict(session)
        item["_start_dt"] = start
        item["_day"] = start.date()
        result.append(item)
    return sorted(result, key=lambda s: s["_start_dt"], reverse=True)


def training_summary(snap, start, end):
    gran = granularity(start, end)
    blist = buckets(start, end, gran)
    for b in blist:
        b.update({"appCount": 0, "healthCount": 0, "appDuration": 0.0, "healthDuration": 0.0, "volume": 0.0})
    sessions = []
    total_duration = 0.0
    total_volume = 0.0
    completed_sets = 0
    total_reps = 0
    for session in completed_sessions(snap):
        if not (start <= session["_day"] < end):
            continue
        totals = session_totals(session)
        duration = session_duration(session)
        session["_totals"] = totals
        session["_duration"] = duration
        sessions.append(session)
        total_duration += duration
        total_volume += totals["volume"]
        completed_sets += totals["completedSets"]
        total_reps += totals["totalReps"]
        bucket = _bucket_for(session["_day"], blist)
        if bucket:
            bucket["appCount"] += 1
            bucket["appDuration"] += duration
            bucket["volume"] += totals["volume"]
    sessions.sort(key=lambda s: s["_start_dt"])
    events = [e for e in snap["calendarEvents"] if e["kindRaw"] != "rest" and start <= date_cls.fromisoformat(e["date"]) < end]
    completed_events = sum(1 for e in events if e["kindRaw"] == "completed")
    pending_events = sum(1 for e in events if e["kindRaw"] == "scheduled")
    skipped_events = sum(1 for e in events if e["kindRaw"] == "skipped")
    today = date_cls.today()
    due_events = [e for e in events if not (e["kindRaw"] == "scheduled" and date_cls.fromisoformat(e["date"]) > today)]
    due_completed = sum(1 for e in due_events if e["kindRaw"] == "completed")
    health = []
    for w in snap["healthWorkouts"]:
        d = local_date_of(w.get("startDate"))
        if d and start <= d < end:
            health.append(w)
    health_duration = 0.0
    for w in health:
        bucket = _bucket_for(local_date_of(w.get("startDate")), blist)
        if bucket:
            bucket["healthCount"] += 1
            bucket["healthDuration"] += w.get("durationSeconds") or 0
        health_duration += w.get("durationSeconds") or 0
    days = max(1, (end - start).days)
    return {
        "granularity": gran, "buckets": blist, "sessions": sessions, "events": events,
        "totalDuration": total_duration, "totalVolume": total_volume, "hasVolumeData": total_volume > 0,
        "completedSets": completed_sets, "totalReps": total_reps,
        "completedEvents": completed_events, "pendingEvents": pending_events, "skippedEvents": skipped_events,
        "totalEvents": len(events), "adherence": (due_completed / len(due_events)) if due_events else None,
        "averagePerWeek": (len(sessions) / (days / 7)) if days >= 7 else None,
        "averagePerMonth": (len(sessions) / (days / 30.4375)) if days >= 28 else None,
        "healthCount": len(health), "healthDuration": health_duration, "hasHealthData": bool(health),
    }


def normalize_name(name):
    text = unicodedata.normalize("NFKD", (name or "").strip()).encode("ascii", "ignore").decode("ascii")
    return text.lower().strip()


def exercise_histories(snap):
    groups = {}
    sessions = sorted(completed_sessions(snap), key=lambda s: s["_start_dt"])
    for session in sessions:
        per_key = {}
        names = {}
        sets_by_key = {}
        for ex in session.get("exercises", []):
            key = normalize_name(ex.get("name"))
            if not key:
                continue
            completed = [s for s in ex.get("sets", []) if s.get("isCompleted")]
            if not completed:
                continue
            names[key] = (ex.get("name") or "").strip()
            agg = per_key.setdefault(key, {"sets": 0, "reps": 0, "maxWeight": 0.0, "volume": 0.0})
            for s in completed:
                reps = max(0, s.get("reps") or 0)
                weight = max(0.0, s.get("weight") or 0)
                agg["sets"] += 1
                agg["reps"] += reps
                agg["maxWeight"] = max(agg["maxWeight"], weight)
                agg["volume"] += reps * weight
                sets_by_key.setdefault(key, []).append({
                    "id": s["id"], "date": session["_start_dt"], "sessionID": session["id"],
                    "setNumber": s.get("setNumber", 0), "reps": reps, "weight": weight, "volume": reps * weight,
                })
        for key, agg in per_key.items():
            group = groups.setdefault(key, {"key": key, "name": names.get(key) or "Esercizio", "points": [], "sets": []})
            if names.get(key):
                group["name"] = names[key]
            group["points"].append({
                "id": session["id"], "date": session["_start_dt"], "dateDay": session["_day"],
                "sessionID": session["id"], "planName": session.get("planNameSnapshot") or "",
                "sets": agg["sets"], "totalReps": agg["reps"], "maxWeight": agg["maxWeight"], "volume": agg["volume"],
            })
            group["sets"].extend(sets_by_key.get(key, []))
    histories = []
    for group in groups.values():
        points = sorted(group["points"], key=lambda p: p["date"])
        sets = sorted(group["sets"], key=lambda s: s["date"])
        weight_set = next(iter(sorted([s for s in sets if s["weight"] > 0], key=lambda s: (-s["weight"], -s["reps"], s["date"]))), None)
        volume_point = next(iter(sorted([p for p in points if p["volume"] > 0], key=lambda p: -p["volume"])), None)
        reps_set = next(iter(sorted([s for s in sets if s["reps"] > 0], key=lambda s: (-s["reps"], -s["weight"], s["date"]))), None)
        records = {
            "exerciseName": group["name"],
            "maxWeight": weight_set["weight"] if weight_set else None,
            "maxWeightReps": weight_set["reps"] if weight_set else None,
            "maxWeightDate": weight_set["date"] if weight_set else None,
            "maxVolume": volume_point["volume"] if volume_point else None,
            "maxVolumeDate": volume_point["date"] if volume_point else None,
            "maxReps": reps_set["reps"] if reps_set else None,
            "maxRepsWeight": reps_set["weight"] if reps_set else None,
            "maxRepsDate": reps_set["date"] if reps_set else None,
        }
        records["hasAnyRecord"] = any(records[k] is not None for k in ("maxWeight", "maxVolume", "maxReps"))
        histories.append({"key": group["key"], "name": group["name"], "points": points, "sets": sets, "records": records, "sessionCount": len(points)})
    return sorted(histories, key=lambda h: h["name"].lower())


# MARK: Alimentazione


def food_totals(items):
    return {
        "calories": sum(max(0.0, i.get("calories") or 0) for i in items),
        "protein": sum(max(0.0, i.get("protein") or 0) for i in items),
        "carbs": sum(max(0.0, i.get("carbs") or 0) for i in items),
        "fat": sum(max(0.0, i.get("fat") or 0) for i in items),
    }


def meal_totals(meal):
    return food_totals(meal.get("items", []))


def day_totals(day):
    totals = {"calories": 0.0, "protein": 0.0, "carbs": 0.0, "fat": 0.0, "planned": {"calories": 0.0, "protein": 0.0, "carbs": 0.0, "fat": 0.0}}
    for meal in day.get("consumedMeals", []):
        t = meal_totals(meal)
        for k in ("calories", "protein", "carbs", "fat"):
            totals[k] += t[k]
    for meal in day.get("plannedMeals", []):
        t = meal_totals(meal)
        for k in ("calories", "protein", "carbs", "fat"):
            totals["planned"][k] += t[k]
    return totals


def nutrition_summary(snap, start, end):
    period_days = []
    for day in snap["nutritionDays"]:
        try:
            d = date_cls.fromisoformat(day["date"])
        except Exception:
            continue
        if start <= d < end:
            period_days.append((d, day))
    period_days.sort(key=lambda x: x[0])
    daily = []
    planned_total = planned_consumed_total = unplanned_total = 0
    weekly = {}
    monthly = {}
    for d, day in period_days:
        planned_ids = {m["id"] for m in day.get("plannedMeals", [])}
        planned_count = len(planned_ids)
        consumed_planned_ids = {m.get("plannedMealID") for m in day.get("consumedMeals", []) if m.get("plannedMealID") in planned_ids}
        consumed_planned = [m for m in day.get("consumedMeals", []) if m.get("plannedMealID") in planned_ids]
        recorded = [m for m in day.get("consumedMeals", []) if m.get("items")]
        unplanned = [m for m in recorded if not (m.get("plannedMealID") in planned_ids)]
        if d <= date_cls.today() or consumed_planned_ids:
            planned_total += planned_count
            planned_consumed_total += len(consumed_planned_ids)
        unplanned_total += len(unplanned)
        if not recorded:
            continue
        totals = food_totals([item for meal in recorded for item in meal.get("items", [])])
        daily.append({
            "date": d, "totals": totals, "recordedMealCount": len(recorded),
            "plannedMealCount": planned_count, "plannedConsumedCount": len(consumed_planned),
            "unplannedMealCount": len(unplanned), "hasPlan": day.get("planID") is not None or bool(planned_ids),
        })
        week_start = d - timedelta(days=d.weekday())
        month_start = d.replace(day=1)
        for mapping, key, label in ((weekly, week_start, f"Settimana del {date_compact(week_start)}"), (monthly, month_start, month_year(month_start))):
            g = mapping.setdefault(key, {"start": key, "count": 0, "totals": {"calories": 0.0, "protein": 0.0, "carbs": 0.0, "fat": 0.0}, "label": label})
            g["count"] += 1
            for k in ("calories", "protein", "carbs", "fat"):
                g["totals"][k] += totals[k]
    total = {"calories": 0.0, "protein": 0.0, "carbs": 0.0, "fat": 0.0}
    for item in daily:
        for k in ("calories", "protein", "carbs", "fat"):
            total[k] += item["totals"][k]
    count = len(daily)
    daily_average = {k: (total[k] / count if count else 0.0) for k in total}

    def finish(groups):
        result = []
        for g in sorted(groups.values(), key=lambda x: x["start"]):
            avg = {k: g["totals"][k] / g["count"] for k in g["totals"]}
            result.append({"start": g["start"], "label": g["label"], "dayCount": g["count"], "average": avg})
        return result

    return {
        "daily": daily, "recordedDayCount": count, "total": total, "dailyAverage": daily_average,
        "weeklyAverages": finish(weekly), "monthlyAverages": finish(monthly),
        "plannedMeals": planned_total, "plannedConsumed": planned_consumed_total, "unplannedMeals": unplanned_total,
        "adherence": (planned_consumed_total / planned_total) if planned_total else None,
    }


# MARK: Apple Salute


def health_summary(snap, start, end):
    gran = granularity(start, end)
    blist = buckets(start, end, gran)
    for b in blist:
        b.update({"count": 0, "duration": 0.0})
    workouts = []
    for w in snap["healthWorkouts"]:
        d = local_date_of(w.get("startDate"))
        if d and start <= d < end:
            item = dict(w)
            item["_local"] = utc_to_local(w.get("startDate"))
            item["_day"] = d
            workouts.append(item)
    workouts.sort(key=lambda w: w["_local"], reverse=True)
    total_duration = 0.0
    energy_values = []
    distance_values = []
    hr_workouts = []
    for w in workouts:
        bucket = _bucket_for(w["_day"], blist)
        if bucket:
            bucket["count"] += 1
            bucket["duration"] += w.get("durationSeconds") or 0
        total_duration += w.get("durationSeconds") or 0
        if w.get("activeEnergyKcal") is not None:
            energy_values.append(w["activeEnergyKcal"])
        if w.get("distanceMeters") is not None:
            distance_values.append(w["distanceMeters"])
        if w.get("averageHeartRate") is not None:
            hr_workouts.append(w)
    weight_sum = sum(max(1.0, w.get("durationSeconds") or 0) for w in hr_workouts)
    weighted = sum((w.get("averageHeartRate") or 0) * max(1.0, w.get("durationSeconds") or 0) for w in hr_workouts)
    average_hr = weighted / weight_sum if weight_sum > 0 else None
    max_hr_values = [w["maxHeartRate"] for w in workouts if w.get("maxHeartRate") is not None]
    activity_map = {}
    for w in workouts:
        key = w.get("activityName") or "Allenamento"
        a = activity_map.setdefault(key, {"name": key, "symbolName": w.get("symbolName") or "figure.mixed.cardio", "count": 0, "duration": 0.0, "energyKcal": 0.0, "energyCount": 0})
        a["count"] += 1
        a["duration"] += w.get("durationSeconds") or 0
        if w.get("activeEnergyKcal") is not None:
            a["energyKcal"] += w["activeEnergyKcal"]
            a["energyCount"] += 1
    activities = sorted(activity_map.values(), key=lambda a: (-a["count"], a["name"].lower()))
    return {
        "granularity": gran, "buckets": blist, "workouts": workouts, "totalCount": len(workouts),
        "totalDuration": total_duration, "totalActiveEnergy": sum(energy_values), "activeEnergyCount": len(energy_values),
        "totalDistanceMeters": sum(distance_values), "distanceCount": len(distance_values),
        "averageHeartRate": average_hr, "heartRateCount": len(hr_workouts), "maxHeartRate": max(max_hr_values) if max_hr_values else None,
        "activityBreakdown": activities,
    }
