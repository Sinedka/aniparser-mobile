"""Build and send a stable-release announcement with Telegram's Bot API.

Release metadata is read from the GitHub event JSON, never interpolated into
shell or Python source. Credentials are only read at the send step.
"""

import argparse
import html
import json
import os
import re
import sys
import urllib.error
import urllib.request
from pathlib import Path

REPOSITORY = "Sinedka/aniparser-mobile"
TAG = re.compile(r"v(0|[1-9][0-9]{0,5})\.(0|[1-9][0-9]{0,5})\.(0|[1-9][0-9]{0,5})\Z")
PREVIEW_TITLE = re.compile(r"(?:\b(?:beta|alpha|pre[ -]?release|preview|rc(?:[ ._-]?\d+)?|бета|альфа)\b)[\s)\]]*$", re.I)
MAX_NOTES_UNITS = 3000
ABI_LABELS = (("arm64-v8a", "📱 Android · ARM64"), ("x86_64", "💻 Android · x86_64"))


def utf16_units(text):
    return len(text.encode("utf-16-le")) // 2


def shorten(text, budget):
    if utf16_units(text) <= budget:
        return text
    suffix = "\n\n… Полное описание на GitHub."
    remaining = budget - utf16_units(suffix)
    chars = []
    for char in text:
        units = 2 if ord(char) > 0xFFFF else 1
        if units > remaining:
            break
        chars.append(char)
        remaining -= units
    return "".join(chars).rstrip() + suffix


def format_notes(body):
    if not isinstance(body, str) or not body.strip():
        return "Смотрите список изменений на GitHub."
    # Preserve release notes as text; convert basic headings/list markers.
    # HTML is escaped afterwards; links supplied by metadata are not buttons.
    body = body.replace("\r\n", "\n").replace("\r", "\n")
    body = re.sub(r"(?m)^[ \t]{0,3}#{1,6}[ \t]+", "", body)
    body = re.sub(r"(?m)^([ \t]*)[-*][ \t]+", r"\1• ", body)
    body = re.sub(r"\n{3,}", "\n\n", body).strip()
    return html.escape(shorten(body, MAX_NOTES_UNITS), quote=False)


def prepare(event, chat_id):
    """Return a Telegram payload, or None for any event outside scope."""
    if not isinstance(event, dict) or event.get("action") != "published":
        return None
    repo = event.get("repository")
    if not isinstance(repo, dict) or not isinstance(repo.get("full_name"), str):
        return None
    if repo["full_name"].casefold() != REPOSITORY.casefold():
        return None
    release = event.get("release")
    if not isinstance(release, dict):
        return None
    if release.get("draft") is not False or release.get("prerelease") is not False:
        return None
    tag = release.get("tag_name")
    if not isinstance(tag, str) or not TAG.fullmatch(tag):
        return None
    name = release.get("name")
    if isinstance(name, str) and PREVIEW_TITLE.search(name.strip()):
        return None

    version = tag[1:]
    page = f"https://github.com/{REPOSITORY}/releases/tag/{tag}"
    download = f"https://github.com/{REPOSITORY}/releases/download/{tag}"
    raw_assets = release.get("assets")
    assets = {
        a["name"]: a["size"]
        for a in raw_assets if (
            isinstance(a, dict)
            and isinstance(a.get("name"), str)
            and a.get("state") == "uploaded"
            and type(a.get("size")) is int
            and a["size"] > 0
        )
    } if isinstance(raw_assets, list) else {}

    options = []
    rows = []
    for abi, label in ABI_LABELS:
        filename = f"aniparser-mobile-{version}-{abi}.apk"
        if filename in assets:
            size = assets[filename] / (1024 * 1024)
            options.append(f"{label} · {size:.1f} МБ")
            rows.append([{"text": f"Скачать {abi}", "url": f"{download}/{filename}"}])
    rows.append([{"text": "Релиз и все файлы на GitHub", "url": page}])
    text = (
        f"🚀 <b>AniParser Mobile {version}</b>\n"
        "Новая стабильная версия для Android!\n\n"
        "<b>Что нового</b>\n"
        f"{format_notes(release.get('body'))}\n\n"
        "<b>📦 Скачать</b>\n"
        + ("\n".join(options) if options else "Файлы и инструкция доступны на странице релиза.")
    )
    return {
        "chat_id": chat_id,
        "text": text,
        "parse_mode": "HTML",
        "link_preview_options": {"is_disabled": True},
        "reply_markup": {"inline_keyboard": rows},
    }


class NoRedirect(urllib.request.HTTPRedirectHandler):
    def redirect_request(self, *args, **kwargs):
        return None


def send(token, payload):
    """One send attempt; do not retry an uncertain delivery and risk duplicates."""
    if not re.fullmatch(r"[0-9]{6,12}:[A-Za-z0-9_-]{20,100}", token):
        raise RuntimeError("TELEGRAM_TOKEN is missing or invalid.")
    if not re.fullmatch(r"(?:-?[0-9]{1,20}|@[A-Za-z0-9_]{5,})", payload["chat_id"]):
        raise RuntimeError("TELEGRAM_CHAT_ID is missing or invalid.")
    request = urllib.request.Request(
        f"https://api.telegram.org/bot{token}/sendMessage",
        data=json.dumps(payload, ensure_ascii=False).encode("utf-8"),
        headers={"Content-Type": "application/json"},
        method="POST",
    )
    try:
        # Never follow a redirect with credentials, nor output raw response
        # bodies (they may contain unrelated chat or message data).
        with urllib.request.build_opener(NoRedirect).open(request, timeout=25) as response:
            result = json.loads(response.read(65536))
    except urllib.error.HTTPError as error:
        raise RuntimeError(f"Telegram rejected the request (HTTP {error.code}).") from None
    except Exception:
        raise RuntimeError("Telegram delivery is unconfirmed; check the channel before retrying.") from None
    if not isinstance(result, dict) or result.get("ok") is not True:
        raise RuntimeError("Telegram did not confirm delivery.")
    print("Telegram acknowledged the release announcement.")


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--event", default=os.environ.get("GITHUB_EVENT_PATH"))
    parser.add_argument("--dry-run", action="store_true", help="Render JSON without accessing secrets or sending.")
    args = parser.parse_args()
    if not args.event:
        parser.error("Provide --event or GITHUB_EVENT_PATH.")
    event = json.loads(Path(args.event).read_text(encoding="utf-8"))
    payload = prepare(event, "dry-run" if args.dry_run else os.environ.get("TELEGRAM_CHAT_ID", ""))
    if payload is None:
        print("Skipped: not a published stable AniParser Mobile release.")
        return 0
    if args.dry_run:
        print(json.dumps(payload, ensure_ascii=False, indent=2))
        return 0
    try:
        send(os.environ.get("TELEGRAM_TOKEN", ""), payload)
    except RuntimeError as error:
        print(str(error), file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
