import os
import time
import json
import logging
from typing import List, Dict, Any, Tuple

import azure.functions as func
import requests


def _get_env_int(name: str, default: int) -> int:
    raw = os.getenv(name)
    if not raw:
        return default
    try:
        return int(raw)
    except ValueError:
        return default


def _parse_urls(url_list: str) -> List[str]:
    # Supports comma-separated list
    urls = [u.strip() for u in (url_list or "").split(",")]
    return [u for u in urls if u]


def _check_url(url: str, timeout_seconds: int = 10) -> Tuple[bool, int, float, str]:
    """
    Returns: (ok, status_code, latency_ms, error)
    """
    start = time.time()
    try:
        r = requests.get(url, timeout=timeout_seconds, headers={"User-Agent": "azure-url-monitor/1.0"})
        latency_ms = (time.time() - start) * 1000.0
        ok = 200 <= r.status_code < 300
        return ok, r.status_code, latency_ms, ""
    except Exception as e:
        latency_ms = (time.time() - start) * 1000.0
        return False, 0, latency_ms, str(e)


def _send_alert(webhook_url: str, payload: Dict[str, Any]) -> None:
    """
    Generic webhook post. Works for many endpoints.
    For Teams, a simple JSON with "text" is often accepted by incoming webhooks.
    For Slack, "text" also works for incoming webhooks.
    """
    if not webhook_url:
        logging.warning("ALERT_WEBHOOK_URL not set; skipping alert send.")
        return

    # Keep it compatible: send { "text": "...", "attachments": ... } style payload
    try:
        requests.post(webhook_url, json=payload, timeout=10)
    except Exception as e:
        logging.error("Failed to send alert: %s", e)


def main(mytimer: func.TimerRequest) -> None:
    env = os.getenv("ENV", "dev")
    url_list = os.getenv("URL_LIST", "")
    threshold_ms = _get_env_int("LATENCY_THRESHOLD_MS", 1500)
    webhook_url = os.getenv("ALERT_WEBHOOK_URL", "")

    urls = _parse_urls(url_list)
    if not urls:
        logging.warning("No URLs configured in URL_LIST. Nothing to check.")
        return

    logging.info("URL Monitor run started (env=%s). URLs=%d threshold_ms=%d", env, len(urls), threshold_ms)

    results = []
    failures = []

    for url in urls:
        ok, status, latency_ms, err = _check_url(url)
        latency_int = int(latency_ms)

        record = {
            "url": url,
            "ok": ok,
            "status": status,
            "latency_ms": latency_int,
            "error": err,
        }
        results.append(record)

        # Fail if not 2xx OR too slow
        if (not ok) or (latency_int > threshold_ms):
            failures.append(record)

        # Logs go to Application Insights automatically
        if ok:
            logging.info("OK url=%s status=%s latency_ms=%d", url, status, latency_int)
        else:
            logging.warning("FAIL url=%s status=%s latency_ms=%d err=%s", url, status, latency_int, err)

    if failures:
        # Build a concise message
        lines = []
        for f in failures:
            if f["status"] == 0:
                lines.append(f'- {f["url"]}: ERROR ({f["error"]}) latency_ms={f["latency_ms"]}')
            else:
                lines.append(f'- {f["url"]}: status={f["status"]} latency_ms={f["latency_ms"]}')

        text = (
            f"🚨 Azure URL Monitor Alert ({env})\n"
            f"Threshold: {threshold_ms}ms\n"
            f"Issues detected:\n" + "\n".join(lines)
        )

        payload = {
            "text": text,
            "metadata": {
                "env": env,
                "threshold_ms": threshold_ms,
                "failures": failures,
            },
        }

        _send_alert(webhook_url, payload)
        logging.warning("Alert sent for %d issue(s).", len(failures))
    else:
        logging.info("All checks passed. No alert sent.")
