# A stand-in for an OpenAI-compatible LLM, so paperless's AI suggestions can be developed and tested
# without a model. It answers the one call paperless makes - a chat completion that must come back
# as a call of the tool paperless offers - with suggestions derived from the prompt, deterministically.
#
# What it suggests, so every branch of the app's UI has something to show:
#   - title: the document's first meaningful content line, else its filename
#   - tags/correspondents/document types/storage paths: every seed.json name that appears in the
#     content (these resolve to existing ids), plus one name that exists nowhere (these come back
#     as paperless's suggested_* "create new" names)
#   - the first matched correspondent is misspelled just enough to fuzzy-match, which paperless
#     reports both as an id and as a "create new" name - see near_miss()
#   - dates: up to three dates found in the content
#
# Failure modes are triggered by a marker in the document's content or filename, because that is the
# only part of the request the person testing controls:
#   fake-llm:error    -> HTTP 500 from the "provider"
#   fake-llm:timeout  -> sleeps past PAPERLESS_AI_LLM_REQUEST_TIMEOUT
#   fake-llm:slow     -> 20 s delay instead of the usual one
# paperless caches only successful answers, per document, so a marker has no effect on a document
# that already has one cached. Pick a fresh document, or drop its entry:
#   docker exec paperless-dev-redis-1 redis-cli del :1:doc_<id>_suggest

import difflib
import json
import os
import re
import sys
import time
import uuid
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path

DELAY = float(os.environ.get("FAKE_LLM_DELAY", "3"))
SEED_PATH = Path(os.environ.get("FAKE_LLM_SEED", "/seed/seed.json"))

# Unmistakably fake, so they can neither collide with a seed name nor fuzzy-match one.
NEW_NAMES = {
    "tags": "Fake LLM Tag",
    "correspondents": "Fake LLM Correspondent",
    "document_types": "Fake LLM Document Type",
    "storage_paths": "Fake LLM Storage Path",
}


def load_seed_names():
    try:
        seed = json.loads(SEED_PATH.read_text())
    except (OSError, ValueError) as exc:
        print(f"fake-llm: no seed names ({exc})", file=sys.stderr)
        return {key: [] for key in NEW_NAMES}
    # seed.json lists some kinds as bare names and others as objects with a name.
    return {
        key: [item if isinstance(item, str) else item["name"] for item in seed.get(key, [])]
        for key in NEW_NAMES
    }


SEED_NAMES = load_seed_names()


def split_prompt(prompt):
    filename = ""
    content = prompt
    match = re.search(r"Filename:[ \t]*\n(.*?)\n", prompt)
    if match:
        filename = match.group(1).strip()
    # paperless strips the prompt, so empty content leaves no newline after the label.
    match = re.search(r"\n[ \t]*Content[^\n]*:[ \t]*\n?(.*)", prompt, re.DOTALL)
    if match:
        content = match.group(1)
    return filename, content


def find_dates(content):
    found = []
    for match in re.finditer(r"\b(\d{4})-(\d{2})-(\d{2})\b|\b(\d{1,2})\.(\d{1,2})\.(\d{4})\b", content):
        if match.group(1):
            year, month, day = match.group(1), match.group(2), match.group(3)
        else:
            day, month, year = match.group(4), match.group(5), match.group(6)
        try:
            date = f"{int(year):04d}-{int(month):02d}-{int(day):02d}"
        except ValueError:
            continue
        if 1 <= int(month) <= 12 and 1 <= int(day) <= 31 and date not in found:
            found.append(date)
        if len(found) == 3:
            break
    return found


def suggest(prompt):
    filename, content = split_prompt(prompt)
    lowered = f"{filename}\n{content}".lower()

    # paperless stores files under numbered names like 0000001.pdf, which make a poor title.
    stem = Path(filename).stem
    title = next(
        (line.strip() for line in content.splitlines() if len(line.strip()) >= 4),
        stem if stem and not stem.isdigit() else "Suggested Title",
    )[:60]

    suggestion = {"title": title, "dates": find_dates(content)}
    for key, names in SEED_NAMES.items():
        matched = [name for name in names if name.lower() in lowered]
        if key == "correspondents" and matched:
            matched[0] = near_miss(matched[0])
        suggestion[key] = matched + [NEW_NAMES[key]]
    return suggestion


def normalize(name):
    return re.sub(r"[^\w\s]", "", name.lower()).strip()


# The correspondent paperless reports twice: its fuzzy match resolves the name to the existing
# object's id, but extract_unmatched_names only drops names that match exactly after normalizing,
# so the same name also comes back in suggested_correspondents. Replacing the exact name rather
# than adding a variant matters - paperless matches each object once, so an exact name would claim
# the object first and leave the variant purely "new". The suffix has to stay within paperless's
# 0.8 difflib cutoff, which a long suffix on a short name like "N26" does not.
def near_miss(name):
    for suffix in (" GmbH", " AG", "s"):
        candidate = name + suffix
        if difflib.SequenceMatcher(None, normalize(candidate), normalize(name)).ratio() >= 0.8:
            return candidate
    return name


class Handler(BaseHTTPRequestHandler):

    def log_message(self, format, *args):
        print(f"fake-llm: {self.address_string()} {format % args}", file=sys.stderr)

    def send_json(self, status, body):
        payload = json.dumps(body).encode()
        self.send_response(status)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(payload)))
        self.end_headers()
        self.wfile.write(payload)

    def do_GET(self):
        if self.path.rstrip("/") in ("/health", "/v1/models"):
            self.send_json(200, {"object": "list", "data": [{"id": "fake-llm", "object": "model"}]})
        else:
            self.send_json(404, {"error": {"message": "not found"}})

    def do_POST(self):
        if self.path.rstrip("/") != "/v1/chat/completions":
            self.send_json(404, {"error": {"message": "not found"}})
            return

        request = json.loads(self.rfile.read(int(self.headers.get("Content-Length", 0))) or b"{}")
        prompt = "\n".join(
            message.get("content") or ""
            for message in request.get("messages", [])
            if message.get("role") == "user" and isinstance(message.get("content"), str)
        )

        if "fake-llm:error" in prompt:
            self.send_json(500, {"error": {"message": "fake-llm: provider error on request"}})
            return
        if "fake-llm:timeout" in prompt:
            time.sleep(3600)
            return
        time.sleep(20 if "fake-llm:slow" in prompt else DELAY)

        # The tool's name comes from paperless (it is the pydantic schema's class name); echoing it
        # back keeps this working if paperless renames it.
        tools = request.get("tools") or []
        tool_name = tools[0]["function"]["name"] if tools else "DocumentClassifierSchema"
        suggestion = suggest(prompt)
        print(f"fake-llm: suggesting {json.dumps(suggestion)}", file=sys.stderr)

        self.send_json(200, {
            "id": f"chatcmpl-{uuid.uuid4().hex}",
            "object": "chat.completion",
            "created": int(time.time()),
            "model": request.get("model", "fake-llm"),
            "choices": [{
                "index": 0,
                "finish_reason": "tool_calls",
                "message": {
                    "role": "assistant",
                    "content": None,
                    "tool_calls": [{
                        "id": f"call_{uuid.uuid4().hex[:24]}",
                        "type": "function",
                        "function": {"name": tool_name, "arguments": json.dumps(suggestion)},
                    }],
                },
            }],
            "usage": {"prompt_tokens": 0, "completion_tokens": 0, "total_tokens": 0},
        })


if __name__ == "__main__":
    ThreadingHTTPServer(("0.0.0.0", 8080), Handler).serve_forever()
