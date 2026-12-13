"""Run a loopback HTTP fixture and report measured requests to FailureMind."""
import json
import os
from http.server import BaseHTTPRequestHandler, HTTPServer
from threading import Thread
from time import perf_counter, sleep
from urllib.request import Request, urlopen
from urllib.error import HTTPError


class Demo(BaseHTTPRequestHandler):
    def do_GET(self):
        if self.path == "/slow":
            sleep(0.7)
        self.send_response(503 if self.path == "/outage" else 200)
        self.end_headers()
        self.wfile.write(b"demo")


def run():
    token = os.environ["FM_INGEST_TOKEN"]
    with HTTPServer(("127.0.0.1", 0), Demo) as server:
        Thread(target=server.serve_forever, daemon=True).start()
        for path in ["ok", "ok", "slow", "outage", "ok", "ok", "ok"]:
            start = perf_counter()
            try:
                with urlopen(f"http://127.0.0.1:{server.server_port}/{path}", timeout=3) as response:
                    response.read()
                    status = response.status
            except HTTPError as exc:
                status = exc.code
                exc.close()
            data = dict(status=status, ms=round((perf_counter()-start)*1000, 2))
            req = Request("http://127.0.0.1:8000/api/v1/telemetry", json.dumps(data).encode(),
                          {"Authorization": f"Bearer {token}", "Content-Type": "application/json"})
            with urlopen(req, timeout=5) as result:
                print(result.status, data, flush=True)
            sleep(float(os.getenv("FM_DEMO_INTERVAL", "5")))
        server.shutdown()


if __name__ == "__main__":
    run()
