"""Small reviewed playbook. Retrieve by observed status before generating prose."""
import re

CARDS = {
    "NET": "No HTTP response. Compare another network and check DNS or TLS evidence. Server availability is unknown.",
    "AUTH": "Access denied. Verify the route permits health checks. Do not share credentials.",
    "RATE": "Too many requests. Check Retry-After and reduce polling before retrying.",
    "SERVER": "Server error. Compare application and upstream logs near the check. The failing component is unknown.",
    "ROUTE": "Client error. Verify the endpoint path and supported request method.",
    "REDIRECT": "Only the redirect responded. Check the destination separately before claiming availability.",
    "TIMING": "A response can exceed a latency limit. Compare timings and the limit recorded at check time.",
    "CLEAR": "The latest response succeeded. The pass rate covers samples only.",
    "RECOVERY": "Two consecutive healthy checks close an incident. Earlier failures remain in history.",
    "LIMITS": "No timestamps, dependencies or device readings are provided. Avoid inferring simultaneous outages or exact causes.",
}


def retrieve(report):
    items = []
    for i, s in enumerate(report.services, 1):
        code = s.last
        key = ("NET" if code == 0 else "AUTH" if code in (401,403) else
               "RATE" if code == 429 else "SERVER" if code >= 500 else
               "ROUTE" if code >= 400 or code < 200 else "REDIRECT" if code >= 300 else
               "TIMING" if s.active else "CLEAR")
        items.append(f"S{i} [{key}] {CARDS[key]}")
    question = " ".join(report.questions).lower()
    if any(s.breaches or s.active for s in report.services) or 'recover' in question:
        items.append('[RECOVERY] ' + CARDS['RECOVERY'])
    if re.search(r'latency|slow|speed|delay|p95',question) and not any('[TIMING]' in x for x in items):
        items.append('[TIMING] ' + CARDS['TIMING'])
    items.append('[LIMITS] ' + CARDS['LIMITS'])
    return items
