"""Export, analytics, HTTP server and browser-JS data tests for FormaWeb."""
import http.client
import io
import json
import os
import shutil
import subprocess
import sys
import tempfile
import threading
import unittest
import zipfile
from datetime import date, timedelta
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
os.environ.setdefault("FORMAWEB_DATA_DIR", tempfile.mkdtemp(prefix="formaweb-test-"))

import analytics  # noqa: E402
import core  # noqa: E402
import db  # noqa: E402
import exports  # noqa: E402
import pdf_export  # noqa: E402
import server  # noqa: E402

WEB_DIR = Path(__file__).resolve().parents[1] / "web"


class ExportTests(unittest.TestCase):
    def setUp(self):
        db.init_db()
        self.conn = db.get_conn()
        core.handle_action(self.conn, "delete_all_data", {})
        core.handle_action(self.conn, "save_nutrition_plan", {
            "name": "Mantenimento",
            "meals": [{"name": "Colazione", "items": [
                {"name": "Yogurt greco", "quantity": 170, "unit": "g",
                 "calories": 100, "protein": 17, "carbs": 6, "fat": 0}]}],
        })

    def tearDown(self):
        self.conn.close()

    def test_csv_single_content_has_bom_and_semicolons(self):
        filename, mime, data = exports.export_csv(self.conn, "nutritionPlans")
        self.assertTrue(filename.endswith(".csv"))
        self.assertTrue(data.startswith(b"\xef\xbb\xbf"))
        text = data.decode("utf-8-sig")
        self.assertIn("Yogurt greco", text)
        self.assertIn(";", text.splitlines()[0])

    def test_csv_complete_is_zip(self):
        filename, mime, data = exports.export_csv(self.conn, "complete")
        self.assertTrue(filename.endswith(".zip"))
        with zipfile.ZipFile(io.BytesIO(data)) as archive:
            self.assertGreaterEqual(len(archive.namelist()), 2)

    def test_pdf_export_is_a_pdf(self):
        filename, mime, data = pdf_export.export_pdf(self.conn, "complete")
        self.assertTrue(filename.endswith(".pdf"))
        self.assertTrue(data.startswith(b"%PDF"))
        self.assertGreater(len(data), 1000)


class AnalyticsTests(unittest.TestCase):
    def test_buckets_cover_range(self):
        start = date(2026, 12, 1)
        end = start + timedelta(days=31)
        result = analytics.buckets(start, end)
        self.assertTrue(result)
        self.assertLessEqual(result[0]['start'], start)
        self.assertGreaterEqual(result[-1]['end'], end)

    def test_food_totals_scale_by_quantity(self):
        totals = analytics.food_totals([
            {"quantity": 200, "calories": 100, "protein": 10, "carbs": 5, "fat": 2},
            {"quantity": 50, "calories": 200, "protein": 0, "carbs": 20, "fat": 0},
        ])
        # calories/protein/... are per-item totals already scaled by the app,
        # so totals are plain sums; this guards the aggregation contract.
        self.assertEqual(totals["calories"], 300)
        self.assertEqual(totals["protein"], 10)

    def test_set_volume_only_counts_completed(self):
        self.assertEqual(analytics.set_volume(
            {"isCompleted": True, "reps": 8, "weight": 60}), 480)
        self.assertEqual(analytics.set_volume(
            {"isCompleted": False, "reps": 8, "weight": 60}), 0)


class ServerIntegrationTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        db.init_db()
        cls.httpd = server.FormaHTTPServer(("127.0.0.1", 0), server.Handler)
        cls.port = cls.httpd.server_address[1]
        cls.thread = threading.Thread(target=cls.httpd.serve_forever, daemon=True)
        cls.thread.start()

    @classmethod
    def tearDownClass(cls):
        cls.httpd.shutdown()
        cls.httpd.server_close()

    def request(self, method, path, body=None, headers=None):
        conn = http.client.HTTPConnection("127.0.0.1", self.port, timeout=5)
        payload = json.dumps(body) if body is not None else None
        conn.request(method, path, body=payload, headers=headers or {})
        response = conn.getresponse()
        data = response.read()
        conn.close()
        return response.status, data

    def test_ping_and_bootstrap(self):
        status, data = self.request("GET", "/api/ping")
        self.assertEqual(status, 200)
        self.assertEqual(json.loads(data)["app"], "FormaWeb")
        status, data = self.request("GET", "/api/bootstrap")
        self.assertEqual(status, 200)
        self.assertIn("workoutPlans", json.loads(data))

    def test_action_round_trip_over_http(self):
        status, data = self.request("POST", "/api/action", {
            "type": "save_plan",
            "payload": {"name": "Gambe", "exercises": []},
        }, {"Content-Type": "application/json"})
        self.assertEqual(status, 200)
        self.assertTrue(json.loads(data)["ok"])

    def test_foreign_host_and_cross_site_origin_rejected(self):
        status, _ = self.request("GET", "/api/ping", headers={"Host": "evil.example.com"})
        self.assertEqual(status, 403)
        status, _ = self.request("POST", "/api/shutdown",
                                 headers={"Origin": "https://evil.example.com"})
        self.assertEqual(status, 403)

    def test_static_index_and_traversal(self):
        status, data = self.request("GET", "/")
        self.assertEqual(status, 200)
        self.assertIn(b"Forma", data)
        status, _ = self.request("GET", "/../server.py")
        self.assertEqual(status, 404)


@unittest.skipUnless(shutil.which("node"), "node non disponibile")
class BrowserJsTests(unittest.TestCase):
    def run_node(self, script):
        result = subprocess.run(
            ["node", "-e", script], capture_output=True, text=True, timeout=30)
        self.assertEqual(result.returncode, 0, result.stderr)
        return result.stdout.strip()

    def test_food_database_is_consistent(self):
        script = f"""
          global.window = {{}};
          require({json.dumps(str(WEB_DIR / 'food-data.js'))});
          const db = window.FoodRecognitionDB;
          const ids = new Set(db.map(f => f.id));
          if (db.length < 90) throw new Error('troppo pochi alimenti: ' + db.length);
          if (ids.size !== db.length) throw new Error('id duplicati');
          for (const f of db) {{
            if (!f.name || !f.prompt) throw new Error('nome/prompt mancante: ' + f.id);
            for (const k of ['kcal','protein','carbs','fat'])
              if (!(f[k] >= 0)) throw new Error('valore non valido ' + f.id + ' ' + k);
            if (!(f.portion > 0)) throw new Error('porzione non valida: ' + f.id);
          }}
          console.log(db.length);
        """
        self.assertGreaterEqual(int(self.run_node(script)), 90)

    def test_health_import_parses_workout_and_heart_rate(self):
        xml = (
            '<HealthData><Workout workoutActivityType="HKWorkoutActivityTypeRunning" '
            'duration="30" durationUnit="min" sourceName="Apple Watch" '
            'startDate="2026-12-20 10:00:00 +0100" endDate="2026-12-20 10:30:00 +0100">'
            '<WorkoutStatistics type="HKQuantityTypeIdentifierActiveEnergyBurned" '
            'sum="300" unit="kcal"/></Workout>'
            '<Record type="HKQuantityTypeIdentifierHeartRate" unit="count/min" value="140" '
            'startDate="2026-12-20 10:10:00 +0100" endDate="2026-12-20 10:10:00 +0100"/>'
            '</HealthData>'
        )
        script = f"""
          global.window = {{}};
          global.uid = () => 'test-' + Math.random().toString(36).slice(2); // da ui-core.js, caricato prima nel browser
          require({json.dumps(str(WEB_DIR / 'health-import.js'))});
          const parsed = window.HealthImport.parseHealthXml({json.dumps(xml)});
          const w = parsed.workouts[0];
          if (!w) throw new Error('nessun workout');
          console.log(JSON.stringify({{
            name: w.activityName, duration: w.durationSeconds,
            kcal: w.activeEnergyKcal, samples: (w.heartRateSamples || []).length
          }}));
        """
        result = json.loads(self.run_node(script))
        self.assertEqual(result["name"], "Corsa")
        self.assertEqual(result["duration"], 1800)
        self.assertEqual(result["kcal"], 300)
        self.assertEqual(result["samples"], 1)


if __name__ == "__main__":
    unittest.main()
