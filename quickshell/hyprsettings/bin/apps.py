#!/usr/bin/env python3
"""Default applications for Settings (HyprSettingsLatto).

  apps.py list            JSON: each category, its current app and the installed candidates
  apps.py set CAT DESKTOP make DESKTOP (e.g. firefox.desktop) the default for CAT
"""
import glob, json, os, subprocess, sys

HOME = os.path.expanduser("~")
CATS = [
    ("browser", "Web browser", ["x-scheme-handler/http", "x-scheme-handler/https", "text/html", "application/xhtml+xml"]),
    ("files", "Files (folders)", ["inode/directory"]),
    ("images", "Images", ["image/png", "image/jpeg", "image/gif", "image/webp", "image/bmp", "image/svg+xml"]),
    ("video", "Videos", ["video/mp4", "video/x-matroska", "video/webm", "video/quicktime", "video/x-msvideo"]),
    ("audio", "Music", ["audio/mpeg", "audio/flac", "audio/ogg", "audio/x-wav", "audio/mp4", "audio/opus"]),
    ("pdf", "PDF", ["application/pdf"]),
    ("text", "Text", ["text/plain", "text/markdown", "application/x-shellscript"]),
    ("archive", "Archives (zip…)", ["application/zip", "application/x-tar", "application/x-7z-compressed", "application/vnd.rar", "application/gzip"]),
    ("mail", "Email", ["x-scheme-handler/mailto"]),
]
DIRS = [f"{HOME}/.local/share/applications", "/usr/share/applications", "/var/lib/flatpak/exports/share/applications",
        f"{HOME}/.local/share/flatpak/exports/share/applications"]


def entries():
    seen, out = set(), []
    for d in DIRS:
        for f in sorted(glob.glob(d + "/*.desktop")):
            base = os.path.basename(f)
            if base in seen: continue
            seen.add(base)
            name, mimes, hidden, section = "", [], False, ""
            try:
                for line in open(f, errors="ignore"):
                    line = line.strip()
                    if line.startswith("["): section = line; continue
                    if section != "[Desktop Entry]": continue
                    if line.startswith("Name=") and not name: name = line[5:]
                    elif line.startswith("MimeType="): mimes = [m for m in line[9:].split(";") if m]
                    elif line in ("NoDisplay=true", "Hidden=true"): hidden = True
            except OSError:
                continue
            out.append({"desktop": base, "name": name or base, "mimes": mimes, "hidden": hidden})
    return out


def query(mime):
    r = subprocess.run(["xdg-mime", "query", "default", mime], capture_output=True, text=True)
    return r.stdout.strip()


def main():
    if len(sys.argv) > 1 and sys.argv[1] == "set":
        cat, desk = sys.argv[2], sys.argv[3]
        mimes = next(c[2] for c in CATS if c[0] == cat)
        if cat == "browser":
            subprocess.run(["xdg-settings", "set", "default-web-browser", desk], capture_output=True)
        subprocess.run(["xdg-mime", "default", desk] + mimes, capture_output=True)
        print(json.dumps({"ok": query(mimes[0]) == desk}))
        return
    ents = entries()
    res = []
    for cid, label, mimes in CATS:
        cands = [e for e in ents if any(m in e["mimes"] for m in mimes) and not e["hidden"]]
        cur = query(mimes[0])
        if cur and not any(e["desktop"] == cur for e in cands):
            names = [e["name"] for e in ents if e["desktop"] == cur]
            cands.insert(0, {"desktop": cur, "name": names[0] if names else cur})
        res.append({"id": cid, "label": label, "current": cur,
                    "candidates": [{"value": e["desktop"], "label": e["name"]} for e in cands]})
    print(json.dumps(res, ensure_ascii=False))


if __name__ == "__main__":
    main()
