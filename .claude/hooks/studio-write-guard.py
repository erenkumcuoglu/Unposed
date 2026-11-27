#!/usr/bin/env python3
"""Stüdyo ajanlarının yazma sınırı (PreToolUse hook).

Ajan tanımlarının frontmatter'ındaki `hooks:` alanından çağrılır; yalnızca o ajan
çalışırken devrededir, ana oturumu (beyni) etkilemez.

Kullanım:  studio-write-guard.py <ajan-adı>      (girdi: hook JSON'u, stdin)

İzin verilen yazma yolları:
  market-researcher  <stüdyo>/intel/analyses
  rnd-engineer       <stüdyo>/intel/analyses, <stüdyo>/intel/workspace
  legal-reviewer     <app>/legal      (stüdyo kökünde: hiçbir yer)
  support-analyst    <app>/support    (stüdyo kökünde: hiçbir yer)

Çıkış 0 = karışma (normal izin akışı sürer), çıkış 2 = engelle (stderr ajana gösterilir).
Emin olunamayan her durumda engeller.

Ana kopya: studio-plugin/hooks/. `.claude/hooks/` altındaki kopyayı düzenleme;
`scripts/sync-studio.sh` ile güncellenir.
"""
import json
import os
import re
import sys

PROTECTED = ("apps", "studio-plugin", "_app-template")


def deny(msg):
    print("Stüdyo yazma sınırı: " + msg, file=sys.stderr)
    sys.exit(2)


def inside(path, base):
    return path == base or path.startswith(base + os.sep)


def main():
    try:
        data = json.load(sys.stdin)
    except Exception:
        deny("hook girdisi okunamadı; işlem engellendi.")

    role = sys.argv[1] if len(sys.argv) > 1 else (data.get("agent_type") or "")
    project = os.path.realpath(
        os.environ.get("CLAUDE_PROJECT_DIR") or data.get("cwd") or os.getcwd()
    )

    # Stüdyo kökü: kökteysek proje klasörünün kendisi, app'teysek studio.json'daki yol.
    studio = None
    if os.path.isdir(os.path.join(project, "studio-plugin")):
        studio = project
    else:
        try:
            with open(os.path.join(project, ".claude", "studio.json")) as f:
                candidate = json.load(f).get("studio_path") or ""
            if os.path.isdir(os.path.join(candidate, "studio-plugin")):
                studio = os.path.realpath(candidate)
        except Exception:
            studio = None
    at_studio_root = studio == project

    if role in ("market-researcher", "rnd-engineer"):
        if studio is None:
            deny(
                "stüdyo kökü bulunamadı (.claude/studio.json geçersiz). "
                "Stüdyoda ./scripts/sync-studio.sh çalıştırılmalı."
            )
        allowed = [os.path.join(studio, "intel", "analyses")]
        if role == "rnd-engineer":
            allowed.append(os.path.join(studio, "intel", "workspace"))
    elif role == "legal-reviewer":
        allowed = [] if at_studio_root else [os.path.join(project, "legal")]
    elif role == "support-analyst":
        allowed = [] if at_studio_root else [os.path.join(project, "support")]
    else:
        deny("tanınmayan ajan '%s'; işlem engellendi." % role)

    tool = data.get("tool_name") or ""
    tool_input = data.get("tool_input") or {}

    if tool == "Bash":
        # Kaba ek önlem: korunan klasörlere kabuk üzerinden dokunmayı engeller.
        # Tam koruma değildir; asıl sınır Write/Edit denetimidir.
        cmd = tool_input.get("command") or ""
        hit = None
        for name in PROTECTED:
            if studio and (os.path.join(studio, name) in cmd):
                hit = name
            elif re.search(r"(^|[\s\"'=(;&|])(\./)?" + re.escape(name) + r"(/|\s|\"|'|$)", cmd):
                hit = name
        if hit:
            deny(
                "'%s' klasörüne kabuk komutuyla erişemezsin. Okumak için Read/Grep/Glob kullan; "
                "değişiklik gerekiyorsa öneri olarak beyne bildir." % hit
            )
        sys.exit(0)

    path = tool_input.get("file_path") or tool_input.get("notebook_path")
    if not path:
        deny("dosya yolu okunamadı; işlem engellendi.")
    target = os.path.realpath(path if os.path.isabs(path) else os.path.join(project, path))

    for base in allowed:
        if inside(target, os.path.realpath(base)):
            sys.exit(0)

    if allowed:
        where = ", ".join(allowed)
    else:
        where = "hiçbir yer (stüdyo kökünde yalnızca okursun; çıktını beyne özet olarak döndür)"
    deny(
        "%s yalnızca şuraya yazabilir: %s. Engellenen yol: %s. "
        "Başka bir yere yazılması gerekiyorsa öneri olarak beyne bildir." % (role, where, path)
    )


if __name__ == "__main__":
    main()
