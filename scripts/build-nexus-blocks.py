"""Generate the release body from nexus_changelog.md.

  ## Release body   pasted into the GitHub Release. The v3 changelog endpoint splits the text on
                    NEWLINES, one line to one bullet, so the entries are emitted unwrapped and
                    without a leading "- ". Markdown does not survive: a dash renders inside the
                    bullet.

    python scripts/build-nexus-blocks.py

Rewrites that section of nexus_changelog.md in place; the prose above it is left alone. Run it
after ANY edit to a changelog entry, and update FILE_DESCRIPTION for each release.

Preset releases (1.0.0joker and friends) are excluded: they track their own history.
"""

import io
import os
import re

HERE = os.path.dirname(os.path.abspath(__file__))
CHANGELOG = os.path.join(HERE, os.pardir, "nexus_changelog.md")

BODY_MARKER = "\n---\n## Release body"

# A preset carries a per-file suffixed tag - "1.0.1apartments", "1.0.0kp" - and releases on its
# own schedule. Those belong to the preset's file, not to this mod's page changelog.
# Matched by shape, so a new suffix needs no edit here.
SLM_VERSION = re.compile(r"^\d+\.\d+\.\d+$")

# Nexus v3 validates an artifact's display name and 422s the upload otherwise. It fails AFTER
# the file has been sent, so the release looks like it is working right up until it is not -
# "Vanilla & DLC Apartments Preset" and "Balatro / Jim B Joker Preset" both did.
NEXUS_NAME = re.compile(r"^[a-zA-Z0-9 _'().-]+$")

# The file description field, capped by Nexus at 255 characters. The workflow truncates at a
# word boundary and warns, so overrunning is quiet rather than loud.
FILE_DESCRIPTION = (
    "Teleporting to a saved location now puts your view back at the same angle. Fixes a crash "
    "when a save reloads while the mod's window is open. Requires Codeware and Map Waypoint "
    "Bug Fixes, Window Utils is optional."
)
DESCRIPTION_LIMIT = 255

# How many of the newest versions go into the release body. Nexus groups by the version field
# it is posted under, so one is the norm; raise it only if a version ships that never went up
# on its own, and label the extras - a heading arrives as a bare bullet.
BODY_VERSIONS = 1
CARRIED_LABEL = None


def read_sections(body):
    """Every version section, newest first, as (version, [bullet, ...])."""
    sections = []
    for m in re.finditer(r"^### (.+?)\n(.*?)(?=^### |\Z)", body, re.S | re.M):
        title, rest = m.group(1).strip(), m.group(2)
        unreleased = re.match(r"\[Unreleased - v(.+)\]$", title)
        version = unreleased.group(1) if unreleased else title.removeprefix("v")
        if not SLM_VERSION.match(version):
            continue
        bullets = [ln[2:].strip() for ln in rest.splitlines() if ln.startswith("- ")]
        if bullets:
            sections.append((version, bullets))
    return sections


def check_display_names():
    """Every artifact name Nexus will accept. Checked here because this script runs before a
    release by definition - the wording change that breaks a name is the same edit that brings
    someone to this file."""
    import json
    bad = []
    with io.open("release-manifest.json", encoding="utf-8") as fh:
        for key, art in json.load(fh)["artifacts"].items():
            name = art.get("displayName", "")
            if not NEXUS_NAME.match(name):
                offending = sorted({c for c in name if not NEXUS_NAME.match(c)})
                bad.append(f"{key}: {name!r} contains {offending}")
    if bad:
        raise SystemExit("displayName rejected by Nexus (^[a-zA-Z0-9 _'().-]+$):\n  "
                         + "\n  ".join(bad))
    print("display names: all accepted by Nexus")


def main():
    check_display_names()

    s = io.open(CHANGELOG, encoding="utf-8").read()
    sections = read_sections(s.split("\n---\n## Notes")[0])

    # ---- Release body ----------------------------------------------------------------
    # One line per entry, unwrapped, no leading dash: the changelog endpoint splits on
    # newlines and renders a dash inside the bullet.
    body = [FILE_DESCRIPTION, "<!-- nexus-description-end -->"]
    for i, (version, bullets) in enumerate(sections[:BODY_VERSIONS]):
        if i > 0 and CARRIED_LABEL:
            body.append(CARRIED_LABEL)
        body.extend(bullets)
    body_text = "\n".join(body) + "\n"

    over = len(FILE_DESCRIPTION) - DESCRIPTION_LIMIT
    print("file description: %d / %d %s"
          % (len(FILE_DESCRIPTION), DESCRIPTION_LIMIT, "OK" if over <= 0 else "OVER by %d" % over))
    print("release body: %d entries from %s"
          % (len(body) - 2 - (BODY_VERSIONS - 1),
             ", ".join(v for v, _ in sections[:BODY_VERSIONS])))
    if over > 0:
        raise SystemExit("file description is over %d characters; nothing written" % DESCRIPTION_LIMIT)

    out = [BODY_MARKER + "\n"]
    out.append(
        "\nPaste this whole block into the GitHub Release body. Everything above the marker becomes"
        " the Nexus **file description**; everything below is appended to the page **changelog**,"
        " which splits on newlines - so the lines stay unwrapped and carry no `- ` prefix.\n"
    )
    out.append("\n```\n%s```\n" % body_text)

    io.open(CHANGELOG, "w", encoding="utf-8", newline="").write(s.split(BODY_MARKER)[0] + "".join(out))
    print("written:", os.path.normpath(CHANGELOG))


if __name__ == "__main__":
    main()
