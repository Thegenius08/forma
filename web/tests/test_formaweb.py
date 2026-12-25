"""Regression tests for FormaWeb (run: python -m unittest discover -s web/tests)."""
import json
import os
import sys
import tempfile
import unittest
from email.message import Message
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
os.environ.setdefault("FORMAWEB_DATA_DIR", tempfile.mkdtemp(prefix="formaweb-test-"))

import core  # noqa: E402
import db  # noqa: E402
import exports  # noqa: E402
import server  # noqa: E402


def headers(**items):
    msg = Message()
    for key, value in items.items():
        msg[key.replace("_", "-")] = value
    return msg


class LocalRequestGuardTests(unittest.TestCase):
    def test_local_host_allowed(self):
        self.assertTrue(server.is_local_request(headers(Host="127.0.0.1:8765")))
        self.assertTrue(server.is_local_request(headers(Host="localhost:8765")))
        self.assertTrue(server.is_local_request(headers(Host="[::1]:8765")))

    def test_foreign_host_rejected_dns_rebinding(self):
        self.assertFalse(server.is_local_request(headers(Host="evil.example.com")))

    def test_cross_site_origin_rejected(self):
        self.assertFalse(server.is_local_request(
            headers(Host="127.0.0.1:8765", Origin="https://evil.example.com")))
        self.assertTrue(server.is_local_request(
            headers(Host="127.0.0.1:8765", Origin="http://127.0.0.1:8765")))

    def test_cross_site_fetch_rejected(self):
        self.assertFalse(server.is_local_request(
            headers(Host="127.0.0.1:8765", Sec_Fetch_Site="cross-site")))
        self.assertTrue(server.is_local_request(
            headers(Host="127.0.0.1:8765", Sec_Fetch_Site="same-origin")))


class CoreRoundTripTests(unittest.TestCase):
    def setUp(self):
        db.init_db()
        self.conn = db.get_conn()
        core.handle_action(self.conn, "delete_all_data", {})

    def tearDown(self):
        self.conn.close()

    def test_save_plan_and_snapshot(self):
        result = core.handle_action(self.conn, "save_plan", {
            "name": "Push",
            "exercises": [{"name": "Panca piana", "muscleGroupRaw": "Petto",
                           "targetSets": 4, "targetReps": 8, "targetWeight": 60}],
        })
        self.assertTrue(result["id"])
        snap = core.snapshot(self.conn)
        self.assertEqual([p["name"] for p in snap["workoutPlans"]], ["Push"])
        self.assertEqual(snap["workoutPlans"][0]["exercises"][0]["targetWeight"], 60)

    def test_backup_export_import_round_trip(self):
        core.handle_action(self.conn, "save_nutrition_plan", {
            "name": "Mantenimento",
            "meals": [{"name": "Colazione", "items": [
                {"name": "Yogurt", "quantity": 170, "unit": "g",
                 "calories": 100, "protein": 17, "carbs": 6, "fat": 0}]}],
        })
        _, _, data = exports.export_json(self.conn)
        backup = json.loads(data.decode("utf-8"))
        self.assertEqual(backup["schemaVersion"], 1)

        core.handle_action(self.conn, "delete_all_data", {})
        self.assertEqual(core.snapshot(self.conn)["nutritionPlans"], [])

        exports.import_backup(self.conn, data)
        self.conn.commit()
        snap = core.snapshot(self.conn)
        self.assertEqual([p["name"] for p in snap["nutritionPlans"]], ["Mantenimento"])

    def test_import_rejects_wrong_schema(self):
        with self.assertRaises(core.ActionError):
            exports.import_backup(self.conn, b'{"schemaVersion": 99}')

    def test_unknown_action_rejected(self):
        with self.assertRaises(core.ActionError):
            core.handle_action(self.conn, "non_esiste", {})


if __name__ == "__main__":
    unittest.main()
