import unittest, tempfile, os
from unittest.mock import patch
from fastapi.testclient import TestClient
import main

client = TestClient(main.app)


class Tests(unittest.TestCase):
    def setUp(self):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        env = patch.dict(os.environ, LOCAL_DB=folder.name+"/test.db", DATABASE_URL="", FM_VIEW_TOKEN="", FM_INGEST_TOKEN="")
        env.start()
        self.addCleanup(env.stop)

    def test_health(self):
        assert client.get("/health").json()["status"] == "ok"


    def test_history(self):
        for i in range(12):
            body = client.post("/api/v1/check").json()
            assert len(body["history"]) == min(i+1, 10)
            assert body["history"][0]["ms"] >= 0
            assert body["engine"] == "SQLite"


    def test_outage(self):
        with patch.object(main, "connect", side_effect=OSError):
            assert client.post("/api/v1/check").status_code == 503
        assert client.get("/health").status_code == 200

    def test_ingestion(self):
        with patch.dict(os.environ, FM_INGEST_TOKEN="x"*32):
            url = "/api/v1/telemetry"
            headers = {"Authorization": "Bearer "+"x"*32}
            def send(code, ms):
                return client.post(url, headers=headers, json={"status":code,"ms":ms}).status_code
            def events():
                return client.post("/api/v1/check").json()["monitoring"]["incidents"]
            self.assertEqual(client.post(url,json={"status":200,"ms":1}).status_code,401)
            self.assertEqual(send(600, 1),422)
            self.assertEqual(send(200, -1),422)
            self.assertEqual(send(200, 499),200)
            self.assertEqual(events(),[])
            self.assertEqual(send(200,500),200)
            send(503,10)
            send(200,1)
            self.assertEqual(len(events()),1)
            self.assertIsNone(events()[0]["closed"])
            send(200,2)
            self.assertIsNotNone(events()[0]["closed"])
            send(500,2)
            self.assertEqual(len(events()),2)

    def test_viewer(self):
        import secrets
        token = secrets.token_hex(32)
        with patch.dict(os.environ, FM_VIEW_TOKEN=token, FM_OPERATOR="Test viewer"):
            self.assertEqual(client.post("/api/v1/check").status_code, 401)
            headers = {"Authorization": "Bearer " + token}
            response = client.post("/api/v1/check", headers=headers)
            self.assertEqual(response.json()["operator"], "Test viewer")
            self.assertNotIn(token, response.text)
            self.assertEqual(client.post("/api/v1/telemetry", headers=headers,
                                         json={"status":200,"ms":10}).status_code, 401)
