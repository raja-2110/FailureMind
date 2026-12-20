import unittest, tempfile, os
from unittest.mock import patch
from fastapi.testclient import TestClient
import main

client = TestClient(main.app)


class Tests(unittest.TestCase):
    def setUp(self):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        env = patch.dict(os.environ, LOCAL_DB=folder.name+"/test.db", DATABASE_URL="", FM_VIEW_TOKEN="", FM_INGEST_TOKEN="", FM_PUSH_TOKEN="", FM_PUSH_TOPIC="")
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

    def test_server_push_only_on_transitions(self):
        import secrets
        token = secrets.token_hex(32)
        with patch.dict(os.environ, FM_INGEST_TOKEN=token), patch.object(main, "push_transition") as push:
            for code in [503, 503, 200, 200, 200]:
                response = client.post("/api/v1/telemetry", json={"ms":20,"status":code},
                                       headers={"Authorization":"Bearer " + token})
                self.assertEqual(response.status_code,200)
            self.assertEqual(push.call_count,2)

    def test_push_transport(self):
        import secrets
        with patch.dict(os.environ, FM_PUSH_TOKEN=secrets.token_hex(32)), patch("http.client.HTTPSConnection") as host:
            for target in ["", "http://example.org/topic", "https://example.org"]:
                os.environ["FM_PUSH_TOPIC"] = target
                main.push_transition("Test")
            host.assert_not_called()
            os.environ["FM_PUSH_TOPIC"] = "https://example.org/topic"
            host.return_value.getresponse.return_value.status = 200
            main.push_transition("Test")
            host.assert_called_once_with("example.org", 443, timeout=4)
            self.assertEqual(host.return_value.request.call_args.args[:3], ("POST","/topic",b"Test"))

    def test_reports(self):
        import secrets
        token = secrets.token_hex(32)
        headers = {"Authorization":"Bearer " + token}
        path = "/api/v1/report"
        data = {"services":[dict(checks=3, breaches=1, last=503, active=True, p95=108)]}
        with patch.dict(os.environ, FM_REPORT_TOKEN=token):
            self.assertEqual(client.get(path).status_code,401)
            self.assertEqual(client.put(path,json=data).status_code,401)
            self.assertEqual(client.get(path,headers=headers).status_code,404)
            for i in [1,2]:
                data["services"][0]["breaches"] = i
                self.assertEqual(client.put(path,json=data,headers=headers).status_code,200)
                self.assertEqual(client.get(path,headers=headers).json()["services"],data["services"])
            data["services"][0]["breaches"] = 4
            self.assertEqual(client.put(path,json=data,headers=headers).status_code,422)
            data["services"][0]["url"] = "https://example.org"
            self.assertEqual(client.put(path,json=data,headers=headers).status_code,422)

    def test_assistant(self):
        import secrets
        token = secrets.token_hex(32)
        data = {"services":[dict(checks=1, breaches=1, last=0, active=True, p95=None)]}
        path = "/api/v1/investigate"
        headers = {"Authorization":"Bearer "+token}
        with patch.dict(os.environ, FM_REPORT_TOKEN=token, FM_AI_ENDPOINT="", FM_AI_MODEL="test",
                        FM_AI_KEY=secrets.token_hex(32)), patch("http.client.HTTPSConnection") as host:
            self.assertEqual(client.post(path,json=data,headers=headers).status_code,503)
            host.assert_not_called()
            os.environ["FM_AI_ENDPOINT"]="https://model.example/test"
            response = host.return_value.getresponse.return_value
            response.status=200
            response.read.return_value=b'{"choices":[{"message":{"content":"Check DNS"}}]}'
            self.assertEqual(client.post(path,json=data,headers=headers).json()["answer"],"Check DNS")
            self.assertNotIn(token.encode(),host.return_value.request.call_args.args[2])
            response.status=500
            self.assertEqual(client.post(path,json=data,headers=headers).status_code,502)

    def test_chat_scope(self):
        import secrets
        import json
        token = secrets.token_hex(32)
        headers = {"Authorization":"Bearer "+token}
        data = {"services":[dict(checks=3,breaches=1,last=200,active=False,p95=200)],
                "questions":["What failed?", "How should I verify it?"]}
        with patch.dict(os.environ, FM_REPORT_TOKEN=token, FM_AI_ENDPOINT="https://model.example/chat",
                        FM_AI_KEY=secrets.token_hex(32),FM_AI_MODEL="test"), patch("http.client.HTTPSConnection") as host:
            res=host.return_value.getresponse.return_value
            res.status=200
            res.read.return_value=b'{"choices":[{"message":{"content":"Check logs"}}]}'
            path="/api/v1/investigate"
            self.assertEqual(client.post(path,json=data,headers=headers).status_code,200)
            body=json.loads(host.return_value.request.call_args.args[2])
            self.assertEqual(json.loads(body["messages"][-1]["content"]),data)
            self.assertEqual(client.put("/api/v1/report",json=data,headers=headers).status_code,422)
            data["questions"]=["x"*401]
            self.assertEqual(client.post(path,json=data,headers=headers).status_code,422)
            data["questions"]=["status"]*5
            self.assertEqual(client.post(path,json=data,headers=headers).status_code,422)
            self.assertEqual(host.call_count,1)

class ProviderTests(unittest.TestCase):
    def test_gemini_uses_fixed_host_and_only_numbered_payload(self):
        import json
        import secrets
        token = secrets.token_hex(32)
        key = secrets.token_hex(32)
        headers = {"Authorization": "Bearer " + token}
        data = {"services": [dict(checks=4, breaches=2, last=301, active=False, p95=373)],
                "questions": ["Is it recovered?"]}
        with patch.dict(os.environ, FM_REPORT_TOKEN=token, FM_AI_PROVIDER="gemini",
                        FM_AI_KEY=key, FM_AI_MODEL="test", FM_AI_ENDPOINT="https://unused.test/path"), \
                patch("http.client.HTTPSConnection") as host:
            response = host.return_value.getresponse.return_value
            response.status = 200
            response.read.return_value = b'{"choices":[{"message":{"content":"Verify redirect"}}]}'
            path = "/api/v1/investigate"
            self.assertEqual(client.post(path,json=data,headers=headers).json(), {"answer":"Verify redirect"})
            host.assert_called_once_with("generativelanguage.googleapis.com",443,timeout=12)
            args = host.return_value.request.call_args.args
            self.assertEqual(args[1], "/v1beta/openai/chat/completions")
            self.assertEqual(json.loads(json.loads(args[2])["messages"][1]["content"]), data)
            self.assertNotIn(token.encode(),args[2])
            self.assertNotIn(key.encode(),args[2])
            self.assertEqual(args[3]["Authorization"], "Bearer "+key)
            response.read.return_value = b'{"choices":[]}'
            self.assertEqual(client.post(path,json=data,headers=headers).status_code,502)
            for provider in ["unknown", "compatible"]:
                with patch.dict(os.environ,FM_AI_PROVIDER=provider,FM_AI_ENDPOINT="https://bad.test:bad/path"):
                    self.assertEqual(client.post(path,json=data,headers=headers).status_code,503)
            self.assertEqual(host.call_count,2)
