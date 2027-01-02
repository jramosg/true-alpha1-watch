#!/usr/bin/env python3
"""Write store/<version>/PASTE_IN_PORTAL.txt: every text field of a listing in
one file, in the order of the Connect IQ portal, to copy and paste. Built from
the single-field files of that version folder so they cannot drift apart.

  python3 scripts/make_portal_paste.py            every store/<version>/ folder
  python3 scripts/make_portal_paste.py 1.1.0      one version

Each store/<version>/ folder holds description_en.txt, description_es.txt,
whats_new_en.txt and whats_new_es.txt. French is optional: when the folder
also has description_fr.txt or whats_new_fr.txt, those fields are added.
Images are shared and stay in store/.
"""

import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
STORE = ROOT / "store"
NAME_EN = "TrueAlpha1: Live DFA α1, HRV & Zone 2"
NAME_ES = "TrueAlpha1: DFA α1, VFC y Zona 2"
NAME_FR = "TrueAlpha1 : DFA α1, VFC et Zone 2"
LEGACY_NAME_EN = "TrueAlpha1 — Live DFA α1 & Thresholds"
LEGACY_NAME_ES = "TrueAlpha1 — DFA α1 y Umbrales en Vivo"
LEGACY_BEFORE = (1, 2, 5)
VERSION_DIR = re.compile(r"^\d+\.\d+\.\d+$")


def names_for(version):
    if tuple(int(n) for n in version.split(".")) < LEGACY_BEFORE:
        return LEGACY_NAME_EN, LEGACY_NAME_ES
    return NAME_EN, NAME_ES


def versions():
    """Version folders under store/, oldest first."""
    found = [
        p.name for p in STORE.iterdir() if p.is_dir() and VERSION_DIR.match(p.name)
    ]
    return sorted(found, key=lambda v: tuple(int(n) for n in v.split(".")))


def previous_version(version):
    """Return the preceding store version, if one exists."""
    all_versions = versions()
    index = all_versions.index(version)
    return all_versions[index - 1] if index else None


def build(version):
    folder = STORE / version

    def read(name):
        return (folder / name).read_text(encoding="utf-8")

    name_en, name_es = names_for(version)
    previous = previous_version(version)
    sections = []
    if previous is None:
        previous_names = None
        previous_folder = None
    else:
        previous_names = names_for(previous)
        previous_folder = STORE / previous

    if previous_names is None or name_en != previous_names[0]:
        sections.append(("APP NAME (English)", name_en))
    if previous_names is None or name_es != previous_names[1]:
        sections.append(("APP NAME (Spanish)", name_es))
    has_fr_description = (folder / "description_fr.txt").is_file()
    has_fr_whats_new = (folder / "whats_new_fr.txt").is_file()
    if has_fr_description or has_fr_whats_new:
        previous_has_fr = previous_folder is not None and (
            (previous_folder / "description_fr.txt").is_file()
            or (previous_folder / "whats_new_fr.txt").is_file()
        )
        if not previous_has_fr:
            sections.append(("APP NAME (French)", NAME_FR))
    description_locales = [
        ("English", "description_en.txt"),
        ("Spanish", "description_es.txt"),
    ]
    if has_fr_description:
        description_locales.append(("French", "description_fr.txt"))
    for locale, filename in description_locales:
        description = read(filename)
        previous_description = (
            (previous_folder / filename).read_text(encoding="utf-8")
            if previous_folder and (previous_folder / filename).is_file()
            else None
        )
        if (
            previous_description is None
            or description.strip() != previous_description.strip()
        ):
            sections.append((f"DESCRIPTION ({locale})", description))
    sections.extend(
        [
            ("WHAT'S NEW (English)", read("whats_new_en.txt")),
            ("WHAT'S NEW (Spanish)", read("whats_new_es.txt")),
        ]
    )
    if has_fr_whats_new:
        sections.append(("WHAT'S NEW (French)", read("whats_new_fr.txt")))
    header = (
        f"TrueAlpha1 {version}: texts for the Connect IQ portal.\n"
        "Copy what is between two ##### lines, without the ##### lines.\n"
        "APP NAME and DESCRIPTION appear only when changed from the previous version.\n"
        "Plain text, no angle brackets (the portal rejects them).\n"
        "Limit: 4000 characters per field.\n"
    )
    out = [header]
    for title, body in sections:
        out.append(f"##### {title} ({len(body.strip())} chars) #####")
        out.append(body.strip())
    out.append("##### END #####\n")
    return "\n\n".join(out)


if __name__ == "__main__":
    for v in sys.argv[1:] or versions():
        target = STORE / v / "PASTE_IN_PORTAL.txt"
        target.write_text(build(v), encoding="utf-8")
        print("wrote", target)
