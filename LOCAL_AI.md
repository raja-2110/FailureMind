# FailureMind RC7 | Local AI

## Fastest demonstration on Windows

Use Python 3.12 and Ollama on the same computer. Install Ollama from https://ollama.com/download and start its desktop app. The first download needs internet. Run these in PowerShell from the extracted project folder.

```powershell
ollama pull qwen2.5:1.5b
py -3.12 -m venv .venv
.\.venv\Scripts\python.exe -m pip install -r backend/requirements.txt
.\.venv\Scripts\python.exe backend/local_demo.py
```

The demo invokes the actual investigation handler twice using fictional HTTP 503 and 429 summaries, an in-memory random report token and the loopback Ollama service. No phone, paid API key or database is needed. Check that the 503 explanation recommends comparing server logs and the 429 explanation suggests reducing requests. A model can give incorrect advice even when its API returns successfully.

## Connect a phone to a trusted backend

Run the backend natively alongside Ollama. The standard Docker Compose API container has its own loopback interface, so use this native configuration for the local model. Set FM_REPORT_TOKEN privately in the server environment to a separate high-entropy secret of at least 32 characters. A report token allows reading and replacing the shared report. Only give it to trusted users.

```powershell
$env:FM_AI_PROVIDER = 'ollama'
$env:FM_AI_MODEL = 'qwen2.5:1.5b'
.\.venv\Scripts\python.exe -m uvicorn main:app --app-dir backend --host 127.0.0.1 --port 8000
```

Use an authenticated HTTPS deployment with a trusted certificate, rate limits, and a proxy read timeout above 90 seconds. The phone needs a reachable HTTPS origin for that server. Its own localhost points to the phone. Keep port 11434 private. The APK contains no model or tokens. No server has been provisioned for you.

## How retrieval works

The backend selects a curated note for each status and adds recovery, timing and evidence limits when relevant. Ollama receives those notes, numbered status codes, counts, incident flags and up to four questions. The phone sends p95 to the trusted backend but the Ollama prompt omits this measurement because no corresponding latency limit is supplied. Prior answers are not sent. Retrieval is deterministic and uses no vector database. Reopen Reports when the monitored services change. The model cannot see hostnames, timestamps or phone metrics unless you enter them yourself. Keep secrets and identifying details out of questions.

Only use a downloaded local model tag. The Ollama adapter uses a fixed loopback address and never retries against a cloud provider. The normal compatible and Gemini modes are separate server configurations. Review evidence and confirm hypotheses before acting.
