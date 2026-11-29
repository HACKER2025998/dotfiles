#!/usr/bin/env python3
"""Waybar image-module icons in an iOS style: battery, wifi, and Claude/Codex/Gemini agents.

Used by the latto bar (AppleIcon.qml). Usage: applebar.py battery|wifi|claude|codex|gemini
Prints two lines for the waybar "image" module: the SVG path, then the tooltip.
Each state gets its own file name so waybar notices the change and redraws.
"""
import glob
import math
import os
import subprocess
import sys
import time

FG = "#f5f5f7"        # icon colour on the dark bar
GREEN = "#34c759"     # charging
RED = "#ff3b30"       # low battery
YELLOW = "#ffcc00"    # power saver look (unused for now)
CACHE = os.path.expanduser("~/.cache/applebar")
ASSETS = os.path.join(os.path.dirname(os.path.realpath(__file__)), "..", "icons")
os.makedirs(CACHE, exist_ok=True)


def read(path, default=""):
    try:
        with open(path) as f:
            return f.read().strip()
    except OSError:
        return default


def emit(name, svg, tooltip):
    path = os.path.join(CACHE, name + ".svg")
    if not os.path.exists(path):
        tmp = path + ".tmp"
        with open(tmp, "w") as f:
            f.write(svg)
        os.replace(tmp, path)
    print(path)
    print(tooltip)


# ---------------------------------------------------------------- battery
def battery():
    bat = next(iter(sorted(glob.glob("/sys/class/power_supply/BAT*"))), None)
    if not bat:
        print("")
        return
    pct = max(0, min(100, int(read(bat + "/capacity", "0") or 0)))
    status = read(bat + "/status", "Unknown")
    charging = status in ("Charging", "Full") or read("/sys/class/power_supply/ADP0/online") == "1"
    charging_now = status == "Charging"

    if charging:
        fill = GREEN
    elif pct <= 20:
        fill = RED
    else:
        fill = FG

    # Body 25x13 with an iOS-like squircle radius, cap on the right.
    bx, by, bw, bh, r = 0.5, 0.5, 25.0, 13.0, 4.3
    fw = max(0.0, bw * pct / 100.0)
    label = str(pct)
    size = 9.2 if pct < 100 else 8.0
    tx = 12.0 if charging_now else 13.0
    bolt = ""
    if charging_now:
        # small lightning bolt right of the number
        bolt = (
            '<path d="M20.6 3.2 L17.6 7.6 H19.5 L18.6 10.8 L21.7 6.3 H19.8 Z" '
            'fill="url(#txt)"/>'
        )
    svg = f'''<svg xmlns="http://www.w3.org/2000/svg" width="58" height="28" viewBox="0 0 29 14">
  <defs>
    <clipPath id="body"><rect x="{bx}" y="{by}" width="{bw}" height="{bh}" rx="{r}"/></clipPath>
    <clipPath id="filled"><rect x="{bx}" y="0" width="{fw:.2f}" height="14"/></clipPath>
    <linearGradient id="txt" x1="0" x2="29" y1="0" y2="0" gradientUnits="userSpaceOnUse">
      <stop offset="{(bx + fw) / 29:.4f}" stop-color="#1c1c1e"/>
      <stop offset="{(bx + fw) / 29:.4f}" stop-color="{FG}"/>
    </linearGradient>
  </defs>
  <rect x="{bx}" y="{by}" width="{bw}" height="{bh}" rx="{r}" fill="{FG}" fill-opacity="0.32"/>
  <g clip-path="url(#body)"><rect x="{bx}" y="{by}" width="{fw:.2f}" height="{bh}" fill="{fill}"/></g>
  <rect x="26.3" y="4.5" width="1.9" height="5" rx="0.95" fill="{FG}" fill-opacity="0.4"/>
  <text x="{tx}" y="10.25" text-anchor="middle" font-family="Inter, SF Pro Text, Noto Sans, sans-serif"
        font-weight="800" font-size="{size}" letter-spacing="-0.3" fill="url(#txt)">{label}</text>
  {bolt}
</svg>'''
    state = {"Charging": "En charge", "Discharging": "Sur batterie", "Full": "Chargée",
             "Not charging": "Branchée (charge en pause)"}.get(status, status)
    tip = f"Batterie {pct}% · {state}"
    try:
        out = subprocess.run(["upower", "-i", "/org/freedesktop/UPower/devices/battery_BAT0"],
                             capture_output=True, text=True, timeout=2).stdout
        for line in out.splitlines():
            line = line.strip()
            if line.startswith("time to empty:"):
                tip += "\nAutonomie restante : " + line.split(":", 1)[1].strip()
            elif line.startswith("time to full:"):
                tip += "\nPleine dans : " + line.split(":", 1)[1].strip()
    except Exception:
        pass
    emit(f"bat-{pct}-{int(charging)}{int(charging_now)}-{fill[1:]}", svg, tip)


# ---------------------------------------------------------------- wifi
def arc_band(cx, cy, r_in, r_out, a0, a1):
    """Annular sector between angles a0..a1 (degrees, 0 = right, counter-clockwise up)."""
    def pt(r, a):
        t = math.radians(a)
        return cx + r * math.cos(t), cy - r * math.sin(t)
    x0, y0 = pt(r_out, a0)
    x1, y1 = pt(r_out, a1)
    x2, y2 = pt(r_in, a1)
    x3, y3 = pt(r_in, a0)
    return (f"M{x0:.3f} {y0:.3f} A{r_out} {r_out} 0 0 0 {x1:.3f} {y1:.3f} "
            f"L{x2:.3f} {y2:.3f} A{r_in} {r_in} 0 0 1 {x3:.3f} {y3:.3f} Z")


def wifi():
    iface, quality = None, None
    for line in read("/proc/net/wireless").splitlines()[2:]:
        parts = line.split()
        if len(parts) > 2:
            iface = parts[0].rstrip(":")
            quality = float(parts[2].rstrip("."))
    connected = bool(iface) and read(f"/sys/class/net/{iface}/operstate") == "up" and quality
    if connected:
        pct = max(0, min(100, int(quality / 70 * 100)))
        level = 3 if pct >= 55 else 2 if pct >= 30 else 1
    else:
        pct, level = 0, 0

    cx, cy = 10.0, 14.2
    a0, a1 = 45, 135
    shapes = [
        arc_band(cx, cy, 0.0001, 3.6, a0, a1),   # bottom wedge
        arc_band(cx, cy, 5.5, 8.4, a0, a1),
        arc_band(cx, cy, 10.3, 13.2, a0, a1),
    ]
    paths = []
    for i, d in enumerate(shapes, start=1):
        op = "1" if i <= level else "0.3"
        paths.append(f'<path d="{d}" fill="{FG}" fill-opacity="{op}" stroke="{FG}" '
                     f'stroke-opacity="{op}" stroke-width="0.9" stroke-linejoin="round"/>')
    svg = (f'<svg xmlns="http://www.w3.org/2000/svg" width="40" height="30" viewBox="0 0 20 15">'
           + "".join(paths) + "</svg>")

    if connected:
        ssid = ""
        try:
            ssid = subprocess.run(["iwgetid", "-r"], capture_output=True, text=True, timeout=2).stdout.strip()
        except Exception:
            pass
        if not ssid:
            try:
                ssid = subprocess.run(["nmcli", "-t", "-g", "GENERAL.CONNECTION", "device", "show", iface],
                                      capture_output=True, text=True, timeout=2).stdout.strip()
            except Exception:
                pass
        tip = f"{ssid or iface} · signal {pct}%\nClic : Wi-Fi · Clic droit : nmtui"
    else:
        tip = "Wi-Fi déconnecté\nClic : Wi-Fi · Clic droit : nmtui"
    emit(f"wifi-{level}", svg, tip)


# ---------------------------------------------------------------- agents
def running(pattern):
    try:
        out = subprocess.run(["pgrep", "-c", "-f", pattern], capture_output=True, text=True).stdout.strip()
        return int(out or 0)
    except Exception:
        return 0


def agent(name):
    today = time.strftime("%Y-%m-%d")
    midnight = time.mktime(time.strptime(today, "%Y-%m-%d"))
    if name == "claude":
        title = "Claude Code"
        n_run = running(r"(^|/)claude( |$)")
        files = glob.glob(os.path.expanduser("~/.claude/projects/*/*.jsonl"))
    elif name == "gemini":
        title = "Gemini CLI"
        n_run = running(r"(^|/)gemini( |$)")
        files = glob.glob(os.path.expanduser("~/.gemini/tmp/*/chats/*.json*"))
    else:
        title = "Codex"
        n_run = running(r"(^|/)codex( |$)|/bin/codex|codex\.js")
        files = glob.glob(os.path.expanduser("~/.codex/sessions/" + time.strftime("%Y/%m/%d") + "/*.jsonl"))
    today_sessions = sum(1 for f in files if os.path.getmtime(f) >= midnight)

    with open(os.path.join(ASSETS, name + ".svg")) as f:
        svg = f.read()
    active = n_run > 0
    if not active:
        svg = svg.replace("<svg ", '<svg opacity="0.45" ', 1)
    tip = f"{title}\n"
    tip += (f"{n_run} session(s) en cours" if active else "Aucune session en cours")
    tip += f"\n{today_sessions} session(s) aujourd'hui\nClic : nouvelle session"
    emit(f"{name}-{int(active)}", svg, tip)


if __name__ == "__main__":
    what = sys.argv[1] if len(sys.argv) > 1 else "battery"
    {"battery": battery, "wifi": wifi,
     "claude": lambda: agent("claude"), "codex": lambda: agent("codex"),
     "gemini": lambda: agent("gemini")}[what]()
