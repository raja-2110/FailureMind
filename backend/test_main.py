import unittest, tempfile, os
from unittest.mock import patch
from fastapi.testclient import TestClient
import main

client = TestClient(main.app)


class Tests(unittest.TestCase):
    def setUp(self):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        env = patch.dict(os.environ, LOCAL_DB=folder.name+"/test.db", DATABASE_URL="")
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
