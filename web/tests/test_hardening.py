"""Regression tests for the 1.6.0 data-safety/security hardening."""
import json
import os
import shutil
import subprocess
import sys
import tempfile
import unittest
from datetime import date, timedelta
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
os.environ.setdefault("FORMAWEB_DATA_DIR", tempfile.mkdtemp(prefix="formaweb-test-"))

import analytics  # noqa: E402
import core  # noqa: E402
import db  # noqa: E402
import exports  # noqa: E402
import server  # noqa: E402

WEB_DIR = Path(__file__).resolve().parents[1] / "web"


class HardeningTests(unittest.TestCase):
    def setUp(self):
        db.init_db()
        self.conn = db.get_conn()
        core.handle_action(self.conn, "delete_all_data", {})

    def tearDown(self):
        self.conn.close()

    def test_csv_formula_injection_neutralized_but_negative_number_kept(self):
        text = exports._csv_bytes([["=2+2", "+cmd", "-cmd", "@cmd", "\t=cmd", " =cmd", "-1,5", "normale"]]).decode("utf-8-sig")
        self.assertIn("'=2+2;'+cmd;'-cmd;'@cmd;'\t=cmd;' =cmd;-1,5;normale", text)

    def test_minimal_backup_is_rejected_without_deleting_data(self):
        core.handle_action(self.conn, "save_plan", {"name": "Push", "exercises": []})
        with self.assertRaises(core.ActionError):
            exports.import_backup(self.conn, b'{"schemaVersion": 1}')
        self.assertEqual([p["name"] for p in core.snapshot(self.conn)["workoutPlans"]], ["Push"])

    def test_assign_plan_preserves_consumed_link_by_meal_name(self):
        plan = core.handle_action(self.conn, "save_nutrition_plan", {
            "name": "Piano",
            "meals": [{"name": "Pranzo", "items": [
                {"name": "Pasta", "quantity": 100, "unit": "g", "calories": 350,
                 "protein": 12, "carbs": 70, "fat": 1}]}],
        })
        today = date.today().isoformat()
        core.handle_action(self.conn, "assign_plan", {"date": today, "planID": plan["id"]})
        day = core.snapshot(self.conn)["nutritionDays"][0]
        planned_id = day["plannedMeals"][0]["id"]
        core.handle_action(self.conn, "mark_consumed", {"plannedMealID": planned_id})
        core.handle_action(self.conn, "assign_plan", {"date": today, "planID": plan["id"]})
        day = core.snapshot(self.conn)["nutritionDays"][0]
        self.assertEqual(day["consumedMeals"][0]["plannedMealID"], day["plannedMeals"][0]["id"])

    def test_health_reimport_updates_fingerprint_and_sample_collision(self):
        base = {
            "healthKitUUID": "11111111-1111-4111-8111-111111111111",
            "activityName": "Corsa",
            "startDate": "2026-12-20T09:00:00Z",
            "endDate": "2026-12-20T09:30:00Z",
            "durationSeconds": 1800,
            "activeEnergyKcal": 300,
            "heartRateSamples": [{"id": "sample-1", "timestamp": "2026-12-20T09:10:00Z", "bpm": 140}],
        }
        core.handle_action(self.conn, "merge_health_workouts", {"healthWorkouts": [base]})
        updated = dict(base)
        updated["healthKitUUID"] = "22222222-2222-4222-8222-222222222222"
        updated["activeEnergyKcal"] = 320
        updated["heartRateSamples"] = [{"id": "sample-1", "timestamp": "2026-12-20T09:11:00Z", "bpm": 145}]
        result = core.handle_action(self.conn, "merge_health_workouts", {"healthWorkouts": [updated]})
        workouts = core.snapshot(self.conn)["healthWorkouts"]
        self.assertEqual(result["updated"], 1)
        self.assertEqual(len(workouts), 1)
        self.assertEqual(workouts[0]["activeEnergyKcal"], 320)
        self.assertEqual(workouts[0]["heartRateSamples"][0]["bpm"], 145)

    def test_adherence_ignores_future_scheduled_events(self):
        today = date.today()
        snap = {
            "workoutSessions": [],
            "healthWorkouts": [],
            "calendarEvents": [
                {"date": today.isoformat(), "kindRaw": "completed"},
                {"date": (today + timedelta(days=7)).isoformat(), "kindRaw": "scheduled"},
            ],
            "nutritionDays": [],
        }
        summary = analytics.training_summary(snap, today - timedelta(days=1), today + timedelta(days=30))
        self.assertEqual(summary["adherence"], 1.0)

    def test_local_request_requires_host(self):
        from email.message import Message
        self.assertFalse(server.is_local_request(Message()))
        headers = Message()
        headers["Host"] = "127.0.0.1:8765"
        headers["Sec-Fetch-Site"] = "same-site"
        self.assertFalse(server.is_local_request(headers))


@unittest.skipUnless(shutil.which("node"), "node non disponibile")
class HealthImportJsTests(unittest.TestCase):
    def run_node(self, script):
        result = subprocess.run(["node", "-e", script], capture_output=True, text=True, timeout=30)
        self.assertEqual(result.returncode, 0, result.stderr)
        return json.loads(result.stdout.strip())

    def test_health_import_stable_uuid_dedup_and_official_hr_stats(self):
        workout = (
            '<Workout workoutActivityType="HKWorkoutActivityTypeRunning" duration="30" durationUnit="min" '
            'sourceName="Apple Watch" startDate="2026-12-20 10:00:00 +0100" endDate="2026-12-20 10:30:00 +0100">'
            '<WorkoutStatistics type="HKQuantityTypeIdentifierHeartRate" average="150" maximum="180" unit="count/min"/>'
            '</Workout>'
        )
        xml = (
            '<HealthData>' + workout + workout +
            '<Record type="HKQuantityTypeIdentifierHeartRate" unit="count/min" value="100" '
            'startDate="2026-12-20 10:10:00 +0100" endDate="2026-12-20 10:10:00 +0100"/></HealthData>'
        )
        # Same workout alone vs after another one must keep the fallback UUID.
        other = (
            '<Workout workoutActivityType="HKWorkoutActivityTypeWalking" duration="10" durationUnit="min" '
            'sourceName="iPhone" startDate="2026-12-19 10:00:00 +0100" endDate="2026-12-19 10:10:00 +0100"/>'
        )
        script = f"""
          global.window = {{}};
          global.uid = () => 'sample-' + Math.random().toString(36).slice(2);
          require({json.dumps(str(WEB_DIR / 'health-import.js'))});
          const alone = window.HealthImport.parseHealthXml({json.dumps('<HealthData>' + workout + '</HealthData>')}).workouts[0];
          const parsed = window.HealthImport.parseHealthXml({json.dumps(xml)});
          const afterOther = window.HealthImport.parseHealthXml({json.dumps('<HealthData>' + other + workout + '</HealthData>')}).workouts
            .find(w => w.activityName === 'Corsa');
          console.log(JSON.stringify({{
            alone: alone.healthKitUUID, afterOther: afterOther.healthKitUUID,
            count: parsed.workouts.length, avg: parsed.workouts[0].averageHeartRate,
            max: parsed.workouts[0].maxHeartRate, samples: parsed.workouts.reduce((n,w)=>n+w.heartRateSamples.length,0)
          }}));
        """
        result = self.run_node(script)
        self.assertEqual(result["alone"], result["afterOther"])
        self.assertEqual(result["count"], 2)  # exact twins without UUID stay distinct
        self.assertEqual(result["avg"], 150)
        self.assertEqual(result["max"], 180)
        self.assertEqual(result["samples"], 1)


if __name__ == "__main__":
    unittest.main()
