#!/usr/bin/env python3
"""Refresh the bundled contributor snapshot before packaging; no runtime requests."""
import argparse
import base64
import datetime
import json
import os
from pathlib import Path
import re
import tempfile
from urllib.parse import parse_qsl, urlencode, urlsplit, urlunsplit
from urllib.request import Request, urlopen

ROOT = Path(__file__).resolve().parents[1]
SNAPSHOT = ROOT / "Sources/Resources/Help/contributors.js"
REPOSITORY = "Q1ngSong/Cabinet"
PREFIX = "window.CABINET_CONTRIBUTORS = "
LOGIN = re.compile(r"[a-z\d](?:[a-z\d-]{0,38})", re.IGNORECASE)
IMAGE_LIMIT = 512 * 1024


def download(url, limit, accept):
    """Read bounded public GitHub data without credentials."""
    request = Request(url, headers={"Accept": accept, "User-Agent": "Cabinet-contributor-snapshot"})
    with urlopen(request, timeout=25) as response:
        if urlsplit(response.url).hostname != urlsplit(url).hostname:
            raise ValueError("Unexpected contributor download redirect")
        data = response.read(limit + 1)
    if len(data) > limit:
        raise ValueError("Contributor response exceeds the size limit")
    return data


def image_type(data):
    if data.startswith(b"\x89PNG\r\n\x1a\n"):
        return "image/png"
    if data.startswith(b"\xff\xd8\xff"):
        return "image/jpeg"
    if data[:6] in (b"GIF87a", b"GIF89a"):
        return "image/gif"
    if data.startswith(b"RIFF") and data[8:12] == b"WEBP":
        return "image/webp"
    raise ValueError("Contributor avatar is not a supported raster image")


def validate(snapshot):
    """Reject remote images, invalid names and incomplete local snapshots."""
    if snapshot.get("repository") != REPOSITORY:
        raise ValueError("Contributor repository differs from Cabinet")
    datetime.date.fromisoformat(snapshot["date"])
    users = snapshot["users"]
    if not isinstance(users, list) or not users:
        raise ValueError("Contributor snapshot must not be empty")
    seen = set()
    for user in users:
        login = user["login"]
        if not isinstance(login, str) or not LOGIN.fullmatch(login) or login.lower() in seen:
            raise ValueError("Invalid or duplicate contributor login")
        seen.add(login.lower())
        mime, data = user["avatar"].split(";base64,", 1)
        decoded = base64.b64decode(data, validate=True)
        if len(decoded) > IMAGE_LIMIT or mime != "data:" + image_type(decoded):
            raise ValueError("Invalid bundled avatar")
    return snapshot


def load_snapshot(path=SNAPSHOT):
    source = path.read_text()
    if not source.startswith(PREFIX) or not source.endswith(";\n"):
        raise ValueError("Invalid contributor snapshot script")
    return validate(json.loads(source[len(PREFIX):-2]))


def refresh_snapshot(path=SNAPSHOT):
    """Fetch every page and avatar before atomically replacing the valid snapshot."""
    users = []
    seen = set()
    for page in range(1, 101):
        url = f"https://api.github.com/repos/{REPOSITORY}/contributors?per_page=100&page={page}"
        batch = json.loads(download(url, 4 * 1024 * 1024, "application/vnd.github+json"))
        if not isinstance(batch, list):
            raise ValueError("GitHub did not return a contributor list")
        for user in batch:
            if user.get("type") != "User":
                continue
            login = user.get("login", "")
            if not isinstance(login, str) or not LOGIN.fullmatch(login):
                raise ValueError("GitHub returned an invalid contributor login")
            if login.lower() in seen:
                raise ValueError("GitHub returned duplicate contributors across pages")
            seen.add(login.lower())
            avatar = urlsplit(user["avatar_url"])
            if avatar.scheme != "https" or avatar.netloc != "avatars.githubusercontent.com":
                raise ValueError("GitHub returned an unexpected avatar host")
            query = [(key, value) for key, value in parse_qsl(avatar.query) if key != "s"]
            url = urlunsplit(avatar._replace(query=urlencode([*query, ("s", "96")])))
            data = download(url, IMAGE_LIMIT, "image/png,image/jpeg,image/webp,image/gif")
            users.append({"login": login, "avatar": "data:" + image_type(data) + ";base64," + base64.b64encode(data).decode("ascii")})
        if len(batch) < 100:
            break
    else:
        raise ValueError("Contributor pagination did not finish")
    snapshot = validate({"repository": REPOSITORY, "date": datetime.datetime.now(datetime.timezone.utc).date().isoformat(), "users": users})
    source = PREFIX + json.dumps(snapshot, ensure_ascii=True, indent=2) + ";\n"
    temporary = None
    try:
        with tempfile.NamedTemporaryFile(mode="w", dir=path.parent, prefix=".contributors-", delete=False) as handle:
            temporary = Path(handle.name)
            handle.write(source)
        os.replace(temporary, path)
    finally:
        if temporary is not None:
            temporary.unlink(missing_ok=True)
    return snapshot


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--refresh", action="store_true", help="download public names and avatars before packaging")
    args = parser.parse_args()
    snapshot = refresh_snapshot() if args.refresh else load_snapshot()
    print(f"Bundled {len(snapshot['users'])} contributors with offline avatars ({snapshot['date']} UTC)")


if __name__ == "__main__":
    main()
