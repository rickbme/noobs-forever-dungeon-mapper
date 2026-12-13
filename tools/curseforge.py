# Adapted from OpenMap (MIT, Copyright (c) 2026 OpenMap contributors,
# https://github.com/openmap-world/openmap): tools/package/curseforge.py. See CREDITS.md.
"""Upload a release's CurseForge zip to the project on CurseForge.

    python3 -P tools/package.py v0.2.8-beta --curseforge          (build the zip first)
    python3 -P tools/curseforge.py v0.2.8-beta --dry-run          (check everything, upload nothing)
    CF_API_KEY=... python3 -P tools/curseforge.py v0.2.8-beta     (upload: only with the maintainer's go-ahead)

- The project: the toc's `## X-Curse-Project-ID:` (or CF_PROJECT_ID). Add that line once the project exists.
- The game version: the one CurseForge names after the toc's `## Interface:` (16001 -> 1.60.1). If CurseForge
  names it differently the lookup fails and says so; then set CF_GAME_VERSIONS to CurseForge's id(s).
- The release type: beta for a -beta tag, alpha for -alpha, otherwise release.
- The changelog: the commit subjects since the previous tag (version bumps left out).
The release workflow runs this only when it is started by hand and approved (docs/curseforge.md). A dry run
without CF_API_KEY checks the files and shows what would be sent, but can't look up the game version.
"""
import json
import os
import re
import subprocess
import sys
import urllib.request
import uuid

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
ADDON = "NoobsForeverDungeonMapper"
API = "https://wow.curseforge.com/api"


def changelog(tag):
    def git(*args):
        return subprocess.run(["git", *args], cwd=ROOT, capture_output=True, text=True).stdout.strip()
    previous = git("describe", "--tags", "--abbrev=0", tag + "^")
    span = (previous + ".." + tag) if previous else tag
    subjects = [s for s in git("log", "--no-merges", "--format=%s", span).splitlines()
                if s and not s.startswith("Set version")]
    head = "Changes since %s:" % previous if previous else "Changes:"
    return "\n".join([head, ""] + ["- " + s for s in subjects] + [
        "", "Map pictures of Forever's new dungeons are by Santiago Reyes (sreyesmaps.com), used with thanks."])


def main():
    args = [a for a in sys.argv[1:] if not a.startswith("--")]
    dry = "--dry-run" in sys.argv[1:]
    if len(args) != 1:
        sys.exit(__doc__)
    tag = args[0]
    toc = open(os.path.join(ROOT, ADDON, ADDON + ".toc"), encoding="utf-8").read()
    version = re.search(r"^## Version:\s*(\S+)", toc, re.M)
    if not version or tag != "v" + version.group(1):
        sys.exit("tag %s doesn't match the toc's ## Version:" % tag)
    project = os.environ.get("CF_PROJECT_ID") or (re.search(r"^## X-Curse-Project-ID:\s*(\d+)", toc, re.M) or [None, None])[1]
    if not project:
        sys.exit("no CurseForge project yet: add '## X-Curse-Project-ID: <id>' to the toc (or set CF_PROJECT_ID)")
    n = int(re.search(r"^## Interface:\s*(\d+)", toc, re.M).group(1))
    game_version = "%d.%d.%d" % (n // 10000, n // 100 % 100, n % 100)
    zip_path = os.path.join(ROOT, "dist", "%s-%s-curseforge.zip" % (ADDON, tag))
    if not os.path.exists(zip_path):
        sys.exit("%s isn't there: run python3 -P tools/package.py %s --curseforge first" % (os.path.relpath(zip_path, ROOT), tag))

    token = os.environ.get("CF_API_KEY", "")

    def request(url, data=None, headers=None):
        req = urllib.request.Request(url, data=data, headers=dict({"X-Api-Token": token}, **(headers or {})))
        with urllib.request.urlopen(req, timeout=120) as r:
            return json.loads(r.read().decode("utf-8") or "null")

    ids = [int(i) for i in os.environ.get("CF_GAME_VERSIONS", "").replace(" ", "").split(",") if i]
    if not ids and token:
        found = [v for v in request(API + "/game/versions") if v.get("name") == game_version]
        if len(found) != 1:
            sys.exit("CurseForge has %d game versions named %s (the toc's Interface %d): set CF_GAME_VERSIONS to its id"
                     % (len(found), game_version, n))
        ids = [found[0]["id"]]

    release = "alpha" if "-alpha" in tag else "beta" if "-beta" in tag else "release"
    meta = {
        "changelog": changelog(tag),
        "changelogType": "markdown",
        "displayName": "Noobs Forever Dungeon Mapper %s" % tag,
        "gameVersions": ids,
        "releaseType": release,
    }
    print("project %s, game version %s %s, %s, %s (%d KB)" % (project, game_version, ids or "(not looked up: no CF_API_KEY)",
          release, os.path.relpath(zip_path, ROOT), os.path.getsize(zip_path) // 1024))
    print("changelog:\n" + meta["changelog"])
    if dry:
        print("dry run: nothing uploaded")
        return
    if not token:
        sys.exit("CF_API_KEY isn't set")

    boundary = uuid.uuid4().hex
    body = b"".join([
        b"--%s\r\nContent-Disposition: form-data; name=\"metadata\"\r\n\r\n" % boundary.encode(),
        json.dumps(meta).encode("utf-8"),
        b"\r\n--%s\r\nContent-Disposition: form-data; name=\"file\"; filename=\"%s\"\r\nContent-Type: application/zip\r\n\r\n"
        % (boundary.encode(), os.path.basename(zip_path).encode()),
        open(zip_path, "rb").read(),
        b"\r\n--%s--\r\n" % boundary.encode(),
    ])
    out = request("%s/projects/%s/upload-file" % (API, project), body,
                  {"Content-Type": "multipart/form-data; boundary=" + boundary})
    print("uploaded: file id %s" % (out or {}).get("id"))


main()
