# Hyprland dotfiles

A keyboard-first Hyprland desktop (Arch, Omarchy, Fedora, Debian, Ubuntu, Kali, NixOS), with a minimal black top bar
and a dynamic island in the middle that shows what your coding agents (Claude
Code, Codex) are doing right now. Every panel is written in
[Quickshell](https://quickshell.org): app launcher, wallpaper picker, theme
picker, clipboard, emoji picker, keybind cheat sheet, monitor layout and a
package installer, all in one dark glass style.

Built on top of [Fadilix's dotfiles](https://github.com/Fadilix/dotfiles)
(itself grown from [JaKooLit's](https://github.com/JaKooLit) configuration),
with my own additions: an iOS 27 battery, Claude, Codex and Gemini on the bar, live
agent activity, Apple-style icons, GNOME-like floating workspaces for network
labs (Cisco Packet Tracer, GNS3), a window "center with margin" toggle and a
Starship prompt.

![Desktop: btop, Neovim and fastfetch in floating kitty windows](./screenshots/desktop.png)

## Settings (`Super+Ctrl+S`)

![Settings: sleep and hibernation](./screenshots/settings-sleep.png)

One window for the whole desktop, like System Settings on macOS: no more editing
Lua files by hand. Everything applies the moment you change it and survives a
reboot. Open it with `Super+Ctrl+S`, the gear on the bar, or "Settings" in the
app launcher.

| | |
|---|---|
| ![Wi-Fi](./screenshots/settings-wifi.png) | ![Battery](./screenshots/settings-battery.png) |
| **Wi-Fi**: join, forget, hidden networks, personal hotspot; plus Bluetooth and Network (cable, VPN, airplane mode) | **Battery**: health, cycles, power profile, Lenovo charge protection, low-battery levels |
| ![Appearance](./screenshots/settings-appearance.png) | ![Windows](./screenshots/settings-windows.png) |
| **Appearance**: color themes with a preview, wallpapers, icons, cursor, dark mode | **Windows & Animations**: gaps, borders, rounding, opacity, blur, shadows, animation styles |
| ![Latto bar](./screenshots/settings-bar.png) | ![Keybinds](./screenshots/settings-keybinds.png) |
| **Latto Bar**: show, hide, reorder every item, left or right; clock format | **Keybinds**: every shortcut, searchable; change the keys, turn one off, add your own |
| ![Keyboard](./screenshots/settings-keyboard.png) | ![Language](./screenshots/settings-language.png) |
| **Keyboard**: all 600 xkb layouts and variants, repeat, Caps Lock options | **Language**: English or French for everything, switched live |

The other pages: **Sound** (output and input devices, per-app volume), **Display**
(brightness, night light and its warmth, projection layout and scale), **Sleep &
Hibernation** (lock, screen off, sleep, hibernate delay, lid and power button),
**Energy** (see below), **Island & Notifications**, **Mouse & Touchpad**, **Date & Time**, **Default
Apps** and **System** (hardware, updates, disks).

### Energy: a real Low Power Mode (Settings → Energy)

![Settings → Energy](./screenshots/settings-energy.png)

The three power modes behave like on a Mac. Measured on an i7-1255U laptop with the same apps
open (browser, Discord, Docker, a VMware VM): **23.4 W before, 8.8 W in power saver**.

| | Performance | Balanced | Power saver |
|---|---|---|---|
| Turbo | on | on, only when needed | off |
| Processor power cap | firmware | firmware on AC, 15/30 W on battery | 9/18 W |
| CPU cores | all | all | efficiency cores only (P-cores stay asleep) |
| Intel graphics clock | max | max | 700 MHz |
| Wi-Fi, PCIe, audio, USB power saving | off | on | deepest |
| Desktop | normal | normal | blur and shadows off, screen dimmed 20 % |

- **Balanced adapts by itself**: energy policy `balance_performance` on AC, `balance_power`
  on battery. It is the default on AC and on battery.
- **Automatic**: at 20 % on battery power saver turns on with a notification; plugging the
  charger brings your previous mode back.
- Everything is adjustable on the page (levels, watts, cores, GPU clock, dimming).
  Applying asks for the password once; the first Apply installs it.
- How: `/etc/tlp.d/50-latto-power.conf` (TLP per-profile settings) and `latto-powerd.service`
  (`/usr/local/lib/latto/latto-powerd`, config `/etc/latto/power.conf`), which adds what TLP
  can't do: RAPL package power limits, `AllowedCPUs=` on `user.slice`/`system.slice`, iGPU
  clock, auto switch. It follows the profile over D-Bus, so it also works with
  power-profiles-daemon (without the TLP part). The desktop side is
  `hypr/scripts/PowerMode.sh` (options in `~/.config/hyprsettings-latto/powermode.conf`).
  Sources and installer: `quickshell/hyprsettings/bin/power/`, `bin/power-setup.sh`.
- Stopping the service gives back the firmware limits and all cores.

### Personal hotspot (Settings → Wi-Fi)

Share this computer's internet with your phone, like the iPhone's Personal Hotspot: a switch,
the network name and password, a QR code to scan with the phone, and the devices connected
(IP, signal, for how long). While at least one device is connected, a green chain pill shows
on the bar after the screen-recording button; it goes away when nobody is connected.

- **Internet by cable (or none):** NetworkManager runs the access point on the Wi-Fi card.
- **Internet by Wi-Fi:** the Wi-Fi stays connected and the access point runs next to it, on a
  second, virtual interface (`ap0`) of the same card. Intel cards allow one client plus one
  access point on the **same channel**, so the hotspot uses the channel of the network you are
  on (5 GHz works on an Intel AX201). NetworkManager can't drive that second interface, so a
  small root service does it, like `create_ap`: `latto-hotspot@<user>.service` runs
  `/usr/local/lib/latto/hotspot-ap` (`hostapd` + its own `dnsmasq`, DHCP on `ap0` only, never
  `/etc/dnsmasq.conf`), with NAT through the firewalld zone `nm-shared` and policy `latto-hotspot`.
- The first time, one password prompt installs `hostapd`, that service, an NM rule leaving `ap0`
  alone and a polkit rule letting you start and stop it without a password. After an update of
  `hotspot-ap`, the next start reinstalls it the same way.
- If you change Wi-Fi network (another channel), turn the hotspot off and on again.
- Name and password: `~/.config/hyprsettings-latto/hotspot.json` (mode 600).
  Script: `quickshell/hyprsettings/bin/hotspot.sh status|start|stop`.

How it stays out of your way:

- Hyprland options go to `hypr/lua/user_settings.lua`, loaded last, so your own
  config files are never rewritten. Delete that file (or press Reset) to go back.
- Keybinds you add or turn off go to `hypr/lua/user_binds.lua`. Changing the keys
  of an existing bind edits `bindings.lua` after a backup, and the old file comes
  back if Hyprland reports an error.
- System settings (sleep, lid, battery thresholds) are written to drop-in files
  in `/etc`, with one password prompt.
- It is its own Quickshell process: about 150 MB while the window is open,
  nothing at all once you close it.

### Languages

Everything this setup draws (Settings, the bar, the island menus, the power
menu, the recording and music windows, the desktop widgets) follows the system
language: English, or French when `LANG` starts with `fr`. **Settings →
Language & Region** switches between the two live, with a "Changing language…"
screen like on a phone, and writes `~/.config/locale.conf` so your apps follow
at the next login. French texts live in `quickshell/i18n/fr/*.json`: adding a
language means adding a folder of translations.

## Screenshots

| | |
|---|---|
| ![App launcher](./screenshots/launcher.png) | ![Wallpaper picker](./screenshots/wallpapers.png) |
| App launcher (`Super+D`) | Wallpaper picker (`Super+W`) |
| ![Theme picker](./screenshots/themes.png) | ![Keybind cheat sheet](./screenshots/keybinds.png) |
| Theme picker (`Super+Shift+T`) | Keybind cheat sheet (`Super+F1`) |
| ![Island: system stats](./screenshots/island-stats.png) | ![Island: quick controls](./screenshots/island-controls.png) |
| The island: CPU, memory, network and disk | The island: quick controls, battery, network, volume, brightness |
| ![Island: calendar](./screenshots/island-calendar.png) | ![Dolphin with WhiteSur icons](./screenshots/dolphin.png) |
| The island: calendar | Dolphin with the WhiteSur (Apple-style) icons |

### System dashboard and live stats

![System dashboard](./screenshots/sysinfo.png)

`Super+I` opens the system dashboard in the middle of the screen: user and
host, distro, kernel, uptime and package count, then six cards. **Processor**:
model, generation and codename (read from the CPU name, e.g. "12th gen · Alder
Lake"), cores and threads, clock, temperature, live load. **Memory**: RAM and
swap rings. **Machine**: brand and model, board, BIOS, GPU, battery and its
health. **Storage**: the disk model and how full each partition is.
**Display**: resolution, refresh rate, scale, size in inches, aspect and pixel
density for every screen. **Network**: Wi-Fi name, local IP, gateway, DNS,
interface, MAC and live throughput. `Esc`, `I` or a click outside closes it.

<img src="./screenshots/edge.png" alt="Live stats from the right edge" align="right" width="260">

Push the pointer against the **right edge of the screen** and a live stats
card slides out, the same way the island opens from the top: CPU load with a
graph, clock, temperature and load average, one bar per CPU thread, memory
used and cached, swap (zram and swap file separately) and network
throughput. Move the pointer away and it slides back. It stays out of the way
in fullscreen and can also be opened with `qs ipc call sysedge toggle`.

Both panels only read stats while they are open (once a second), and nothing
they show leaves the machine.

<br clear="right">

### Workspace overview

`Super+Shift+A` shows every workspace side by side, with a live picture of
each window where it really sits, plus a **+** tile for a new workspace.

- **Click a window** to go to it (its workspace comes with it), or **click a
  workspace** to go there.
- **Drag a window onto another workspace** to move it there (onto **+** to
  start a new one). You stay in the overview, so you can sort several.
- **Type** to find an open app by name or title: matching windows light up,
  the rest fade, and `Enter` goes to the most recently used match.
- Arrows pick a workspace, `1`-`9` jump straight to one, `Esc` closes.

It can also be opened with a four-finger swipe up on the touchpad (swipe down to close it),
or with `qs ipc call overview toggle` (also `open` / `close`).

### Dock

![Dock: icons swell under the pointer, with the app name above](./screenshots/dock.png)

A macOS-style dock at the bottom of every screen: Launchpad (opens the app
launcher), your pinned apps, the apps you have open that aren't pinned, then
the trash. Icons swell under the pointer, the app name shows above it, a dot
marks running apps, and an app bounces while it starts.

- **It moves out of the way by itself.** When a window reaches down to it (a
  tiled window, a maximized one) it slides under the screen edge. Push the
  pointer against the **bottom edge** to bring it back; it tucks away again
  when the pointer leaves. When nothing is in the way (an empty workspace, a
  floating or `Super+Shift+C` centered window that stops above it) it stays
  up. Fullscreen hides it completely.
- **Click** an app to open it, or bring its last window forward (with its
  workspace). Click again to walk through its windows. **Middle-click** opens a
  new window.
- **Right-click** lists the app's windows, then **New Window**, **Keep in
  Dock** / **Remove from Dock** and **Quit**. Right-click the trash to empty it.
- `Super+Shift+D` turns the dock on and off (`qs ipc call dock toggle`, or
  `show` / `hide`).

Pinned apps and the on/off state are kept in `~/.config/quickshell/dock.json`
(`"pinned"` is a list of desktop file names without `.desktop`). The dock is
`quickshell/Dock.qml`, `DockItem.qml`, `DockMenu.qml` and `DockState.qml`.

### Desktop widgets (workspace 1)

![Photo, weather, date and Docker widgets](./screenshots/widgets.png)

macOS-style widgets in the top left corner of **workspace 1 only**. They sit on
the desktop, above the wallpaper and under every window, stay put when the
wallpaper changes, and move with workspace 1 when you switch: they slide with
it on `Super+scroll` or a keybind, and **follow your fingers during a
three-finger swipe** (cancel the swipe and they come back). Workspace 1 is
kept even when empty, so you can always swipe back to it.

Hyprland doesn't tell anyone how far a swipe has gone, so a small helper,
`quickshell/scripts/swipe-watch.c`, reads the touchpad's swipe gestures through
libinput (without grabbing it) and the widgets apply the same maths as
Hyprland's swipe. It is compiled on first use (`gcc`, `libinput`) and needs
your user in the `input` group.

- **Photos**: the latest picture in `~/Pictures/Camera`. Click to open it.
- **Weather**: where you are (from [wttr.in](https://wttr.in)), now and the
  next 18 hours, in French. Click for the full forecast in a terminal.
- **Calendar**: today and this week. Click for three months (`cal`).
- **Docker**: how many containers, how many running and stopped, and the
  number of images. The widget only asks Docker while the service is running,
  so it never starts it.

### Docker manager (`Super+D`, then "Docker")

A **Docker** entry in the app launcher opens
[lazydocker](https://github.com/jesseduffield/lazydocker) in kitty, a
Portainer-like manager in the terminal:

- **Every container**, grouped by compose project (stacks), with its state and
  exit code; start, stop, restart, pause, remove, or a shell inside (`E`).
- **Live CPU and memory graphs** per container (`Stats` tab), plus logs,
  environment, processes (`Top`) and the full config: ports, mounts, networks.
- **Images, volumes and networks**, with where each volume lives on disk, and
  bulk clean-ups (`b`).
- **Whole compose projects (stacks)**: on any container of a project, `c`
  opens the custom commands: start, stop or restart the whole project, remove
  it (containers and networks, after a confirmation; volumes are kept), or
  list its containers. They use the project's label, so no compose file is
  needed.
- `?` lists every action of the panel you are in.

It always starts outside any compose folder, so every project shows up. The
config is `lazydocker/config.yml`; if lazydocker is missing, the entry offers
to install it.

![The widgets on the desktop](./screenshots/widgets-desktop.png)

The widgets are `quickshell/DesktopWidgets.qml`; change `=== 1` in it to show
them on another workspace.

### Workspaces from the left edge

Push the pointer against the **left edge** of the screen: a panel lists the
workspaces in use and their windows (icon, app, title), with the current
workspace highlighted. It follows changes live. Click a window to jump to it, or
a workspace number to go there; the dropdown terminal is listed too. Without the
mouse: `qs ipc call wsedge toggle`. The panel is `quickshell/EdgeWsPanel.qml`.

### Projection

`Super+Shift+P` offers duplicate, extend, external screen only and laptop only.
Every screen gets the bar, the dock and the wallpaper, including a screen that is
plugged in later (`hypr/scripts/WallpaperSync.sh` gives it the current
wallpaper). A screen extended to the left or above the laptop is moved so that
no screen sits at negative coordinates, where XWayland apps (GNS3, Packet
Tracer) take no clicks; what you see stays the same.

### Move a window to another workspace with the mouse

Hold `Super`, grab a window with the left button and push it against the
**right edge** of the screen: after a short pause (about 0.35 s) the window
goes to the next workspace and the view follows it, the window still under
the pointer. Stay against the edge to keep going. The **left edge** does the
same towards the previous workspace (down to workspace 1).

### The bar

![The whole bar](./screenshots/bar.png)

Left to right: workspaces, keep-awake, screen recording, the hotspot pill (only while a device
is connected to your [personal hotspot](#personal-hotspot-settings--wi-fi)), the agent chip (how many agent sessions
are running), the island, then Claude, Codex, Gemini, notifications, Wi-Fi, Bluetooth,
volume, battery, the clock and the power menu.

![Agent activity in the island](./screenshots/bar-island.png)

The island shows the agent that is working, in which project, what it is doing
("Thinking", "Running a command", "Editing main.rs") and for how long. Orange
spinner for Claude, blue for Codex.

![Claude, Codex, Gemini and the iOS 27 battery](./screenshots/bar-right.png)

- **Claude, Codex and Gemini**: their logos, dimmed when no session is
  running. Hover for the number of sessions running and started today; click
  to open a new session in kitty (`claude`, `codex`, `gemini`).
- **Battery**: the iOS 27 "percentage on" battery. The number is cut out of a
  solid pill that fills with the charge; green while plugged in, red at 20% and
  below. Hover for the time left. Click it for the battery popover: charge,
  time left, current draw in watts, and the power mode (Power saver, Balanced,
  Performance) in one click. It uses the power-profiles D-Bus API, so it works
  with tlp-pd or power-profiles-daemon, without a password.

### Power menu and hibernation

![The power menu over the blurred screen](./screenshots/powermenu.png)

Click the power icon at the far right of the bar, press the power button, or
`Ctrl+Alt+P`. The screen blurs behind **Sleep**, **Hibernate**, **Restart**,
**Shut down**, **Lock** and **Log out** (labels in French; keys `V` `H` `R` `E`
`L` `D`, arrows and `Enter`, `Esc` cancels). Restart, shut down and log out ask
for a second press.

| When | What happens |
|---|---|
| 10 minutes idle | The screen locks |
| 15 minutes idle | The machine suspends |
| Lid closed, or the sleep key | The machine suspends (closing the lid does nothing while an external screen is connected) |
| 1 hour asleep, on battery | It hibernates: the session is saved to disk and the machine turns off |
| Battery at 5% | It hibernates |
| Power button | Opens the menu; holding it still powers off |

On mains power it stays suspended. After hibernating, turning the machine on
brings the session back, locked, with every app where it was.

**Set it up first**, once, otherwise hibernating can lose your session:

```bash
sudo ./setup-hibernate.sh   # then reboot
```

It creates a swap file as large as the RAM (`--swap N` for N GiB), adds the
`resume` hook and parameters to the boot image, and writes the sleep, lid and
battery rules to `/etc`. It needs systemd-boot with a unified kernel image,
mkinitcpio, an ext4 root without disk encryption, and Secure Boot off. The
previous boot image stays in the boot menu as a second entry, and edited files
are saved in `/var/backups/hibernate-setup/`.

Good to know: reboot after a kernel update before hibernating; network
connections may drop across a hibernation; the memory is written to disk
unencrypted.

### Screen recording (`Super+Alt+S`)

Press `Super+Alt+S`, or click the record button on the bar (right after the
keep-awake cup). A centered panel asks which sound to record:

| Key | Sound |
|---|---|
| `S` | PC sound only (what you hear) |
| `M` | Microphone only |
| `D` | PC sound and microphone |
| `A` | No sound |

Click a tile or press its key (arrows and `Enter` work too, `Esc` cancels). The
last choice is selected the next time. Then the screen darkens: **click** a
screen to record all of it, or **drag** to record an area (`Esc` cancels).

While it records, the bar button turns red with the elapsed time. Press
`Super+Alt+S` again, or click the red button, to stop. A notification offers to
open the video or its folder. Videos go to `~/Videos/Recordings` (mp4, 60 fps).
Right-click the button for "Open recordings folder".

It needs `gpu-screen-recorder` (`sudo pacman -S gpu-screen-recorder`). The
script is `hypr/scripts/ScreenRecord.sh`, the panel `quickshell/RecordPanel.qml`.

### Music downloader (`Super+Y`)

![The yt-dlp window: ready, downloading, done and error](./screenshots/ytdl.png)

A small window around [yt-dlp](https://github.com/yt-dlp/yt-dlp). Open it with
`Super+Y`, or type "yt-dlp" in the launcher (`Super+D`). It floats in the
middle of the screen.

- Paste a link (a YouTube link already in the clipboard is filled in), pick
  **MP3**, **M4A**, **Opus** or **FLAC** (`Tab` switches), press `Enter`.
- Progress with percentage, size, speed and time left, then the conversion.
  **Cancel** stops it. A playlist link downloads the whole list.
- Files go to `~/Music`, named after the video, with title, artist and cover
  art (cover art in Opus and FLAC needs `python-mutagen`).
- `Super+Q` closes it. During a download it carries on in the background and
  sends a notification when it is done; `Super+Y` brings the window back.

It is its own Quickshell instance (`quickshell/ytdl/`), so nothing runs once it
is closed. The launcher entry is `applications/yt-dlp-gui.desktop`.

### Lecture notes (`Super+Shift+R`)

![Lecture notes: pick the AI, name the file, the recording chip under the bar, a notification passing over it](./screenshots/lecture-notes.png)

Records a class, then the AI you pick writes clean study notes as a Markdown
file. Open it with `Super+Shift+R`, or type "Lecture notes" in the launcher
(`Super+D`).

1. **Pick the AI**: Claude (Claude Code), Gemini (Gemini CLI) or Codex (Codex
   CLI). Click it or press `C`, `G`, `X` (arrows and `Enter` work too). Only
   the one you pick is used. If it is signed out, its sign-in opens in a
   terminal and the browser; once you are signed in, the panel comes back.
2. **Name the file** (default `Class <date> <time>`), press `Enter`.
3. **Recording**: the panel goes, and a chip floats centered just under the bar
   with a mic, live level bars, the time and a stop button. It stays on every
   workspace and over full-screen apps. Notifications and the calendar open
   over it, then it shows again.
4. **Stop** (the button, or `Super+Shift+R` again): a notification says the
   work is in progress. When the notes are written, another one gives the path:
   the folder `~/Documents/Notes/<name>/` (course sheet with explanations, prerequisites, complements and glossary; one-page summary sheet; quiz sheet with answers), with **Open** and **Show in folder**.

How it works: [whisper.cpp](https://github.com/ggml-org/whisper.cpp) turns the
audio into text **on your machine**, with the GPU through Vulkan when
`ggml-vulkan` is installed (an hour of class takes about 10 to 25 minutes on an
i7-1255U). Silences are skipped (Silero VAD). Then only the text goes to the AI
you picked, which writes the notes in the language of the class: summary, one
section per topic, definitions, formulas, key points, homework. The audio and
the text are deleted afterwards: only the `.md` stays. If something fails,
nothing is deleted and the notification offers **Retry**.

Also:
- The laptop does not go to sleep while it records (the screen still locks and
  turns off). Closing the lid still suspends.
- If the microphone clips, its volume is lowered during the recording, then put
  back.
- The Whisper model (`ggml-small`, 465 MB) downloads on first use into
  `~/.local/share/whisper/`. Put `ggml-large-v3-turbo-q5_0.bin` there for better
  accuracy (about 2× slower): it is used when present.
- Nothing runs until you call it: the app is its own Quickshell instance
  (`quickshell/lecture/`) and quits once the recording is handed over. The chip
  is `quickshell/latto/latto-island/components/LectureChip.qml`.
- Set `LECTURE_NOTES_DIR` to save the notes somewhere else.

It needs `whisper-cpp` and `ffmpeg` (`ggml-vulkan` for the GPU), and at least
one of the three agents installed: Claude Code, Gemini CLI or Codex CLI.

## What is included

| Part | Where | What it does |
|---|---|---|
| Hyprland | `hypr/lua/` | Configuration in Lua: master layout, window rules, keybinds whose descriptions feed the cheat sheet |
| Quickshell panels | `quickshell/` | Launcher with fuzzy search and frecency, wallpapers, themes, clipboard, emoji, web search, power menu, monitor layout, package installer, keybind cheat sheet, system dashboard (`Super+I`), workspace overview (`Super+Shift+A`), a macOS-style dock (`Super+Shift+D`), desktop widgets on workspace 1 (photo, weather, calendar, Docker) and live stats on the right edge |
| Latto bar | `quickshell/latto/` | Top bar with the dynamic island: media, agent activity, notifications, stats, timers, clipboard, calendar, quick controls |
| Music downloader | `quickshell/ytdl/` | A yt-dlp window (`Super+Y`): link, format, progress, saved to `~/Music` |
| Lecture notes | `quickshell/lecture/` | Records a class (`Super+Shift+R`); Whisper transcribes it locally, then Claude, Gemini or Codex writes the notes as a `.md` |
| Theme system | `themes/` | Seven themes that recolor Quickshell, the bar, Dolphin and Qt apps (Kvantum, qt6ct) |
| Terminal | `kitty/`, `.zshrc`, `starship/` | kitty with vivid colors on black, zsh with oh-my-zsh, a Starship prompt |
| Editors and tools | `nvim/`, `tmux/`, `yazi/`, `cava/` | LazyVim, tmux, the yazi file manager, the cava visualizer |
| Look | `gtk/`, `qt6ct/` | WhiteSur-dark icons, Bibata Modern Ice cursor, GTK and Qt settings |
| Lock and idle | `hypr/hyprlock.conf`, `hypr/hypridle.conf` | The lock screen shows your current wallpaper, slightly dimmed; locks at 10 minutes idle, suspends at 15 |
| Agents | `setup-agents.sh` | Connects Claude Code and Codex to the bar |

## Keybinds

`Super+F1` opens a searchable cheat sheet built from the live binds, so it is
always up to date. The ones used most:

### Panels

| Keys | Action |
|---|---|
| `Super+D` | App launcher. Type `>` to run a command, `=` to calculate, `?` to search the web |
| `Super+W` | Wallpaper picker |
| `Ctrl+Alt+W` | Random wallpaper |
| `Super+Shift+T` | Theme picker |
| `Super+V` | Clipboard history |
| `Super+M` | Emoji picker |
| `Alt+Space` | Web search |
| `Super+I` | System dashboard: IP, user, host, CPU, RAM, swap, disks, screens, battery |
| Right screen edge | Live CPU, RAM and swap stats (push the pointer against the edge) |
| Left screen edge | Workspaces in use and their windows; click to jump |
| `Super+Shift+I` | Install or remove packages (pacman and AUR) |
| `Super+Shift+P` | Projection: clone, extend, or external screen only |
| `Super+Shift+A` | Overview of every workspace and window: click to go, drag a window onto a workspace to move it, type to find an app |
| `Super+Shift+D` | Show or hide the dock (it also tucks itself away when a window reaches it; push the pointer against the bottom edge to bring it back) |
| `Super+F1` | Keybind cheat sheet |
| `Ctrl+Alt+P`, power button, bar icon | Power menu: sleep, hibernate, restart, shut down |

### Windows

| Keys | Action |
|---|---|
| `Super+Shift+C` | Float the window at 80% of the screen with a wide margin, centered. It gets the same frame as the Quickshell panels (rounded corners, thin faint white border). Press again to put it back exactly as it was |
| `Super+Shift+F` | Toggle floating for one window |
| `Super+Alt+F` | Float every window of the workspace in a cascade, all the same size. New windows opened there join the cascade. Press again to go back to tiling |
| `Super+F` | Fullscreen |
| `Super+Q` | Close |
| `Super+S` | Move the focused window to the big slot |
| `Super+$` / `Super+^` | Rotate the tiled windows forward / back (the keys next to Enter, AZERTY or QWERTY) |
| `Super+Shift+Space` / `Super+Ctrl+Space` | Move the big slot: left, top, right, bottom, center |
| `Super+Arrows` | Focus; add `Ctrl` to move, `Shift` to resize |
| `Super` + left / right drag | Move / resize with the mouse |
| `Super` + drag against the left / right screen edge | Send the window to the previous / next workspace, the view follows |

### Apps

| Keys | Action |
|---|---|
| `Super+Return` | Terminal |
| `Super+B`, `Super+C`, `Super+E`, `Super+O`, `Super+K` | Browser, VS Code, Dolphin, Obsidian, tiled terminal: jump to the open window or start one. Add `Ctrl` for a new window |
| `Super+T` | Neovim in tmux |
| `Super+Y` | Music downloader (yt-dlp) |
| `Super+Shift+R` | Lecture notes: record a class, the AI writes the `.md` (press again to stop) |
| `Super+Ctrl+S` | Settings |
| `Super+Alt+C` | Color picker |

### System

| Keys | Action |
|---|---|
| `Super+Space` | Switch the keyboard between French and English |
| `Super+Ctrl+L` | Lock the screen |
| `Super+Shift+S` | Screenshot of an area, then edit it |
| `Super+Alt+S` | Record the screen (pick the sound, then a screen or an area); again to stop |
| `Super+Alt+N` | Do not disturb |
| `Super+1…0` | Go to workspace 1 to 10; add `Shift` to take the window along |

## Lab workspaces 5 and 6 float, like GNOME

Workspace 5 is for GNS3 and workspace 6 for Cisco Packet Tracer. Every window
opened there, and every new instance of an app (a router console, a second
terminal), floats and joins a cascade (see below) with **square corners** and
a thin border. Device windows (Router0, PC0, CLI, Config) and dialogs from
Packet Tracer and GNS3 float centered on every workspace, so they never
squash the topology.

GNS3 starts under XWayland (`applications/gns3.desktop` sets
`QT_QPA_PLATFORM=xcb`). On native Wayland, the "Server selection" dialog that
opens when you drop a node on the topology ignores every click, because of
Qt's drag-and-drop grab. Its dialogs also keep their own size: forcing one
stretched the Qt layout.

`Super+Alt+F` on a lab workspace tiles everything back. Once the workspace is
empty again (all its windows closed or moved away), it goes back to floating
by itself. To change which workspaces are labs, edit the first lines of
`hypr/lua/bindings.lua`:

```lua
local lab_workspaces = { [5] = true, [6] = true }
local allfloat_by_workspace = { [5] = true, [6] = true }
local cascade_by_workspace = { [5] = true, [6] = true }
```

### Cascade on any workspace

On any other workspace, `Super+Alt+F` floats every window and spreads them in
a cascade: same size (62% x 68% of the screen, 80% for a lone window), from
top left to bottom right so the top and left edge of each stays visible, the
active one on top. They get the same frame as a `Super+Shift+C` centered
window: rounded corners and a thin, faint white border. Dialogs and pop-ups
opened there get the rounded frame too. A window keeps it when moved to
another workspace while it floats, except into a lab workspace, where it
turns square.

The workspace then **stays in cascade mode**: every new window opened on it,
even another instance of an app already there, floats, gets the same size and
joins the pile on top. Other workspaces are not affected. Dialogs and pop-ups
that open floating anyway keep their own size. Press `Super+Alt+F` again to
tile everything back; new windows then open normally. A Hyprland config
reload forgets which workspaces were in cascade mode (the labs are back to
floating).

A window you move or resize by hand stays where you put it: the next window
opened there only re-spreads the others.

## Themes

Open the picker with `Super+Shift+T`, or use the `theme` command:

```sh
theme list            # the current theme is marked with *
theme set nord        # glass, catppuccin-mocha, gruvbox, nord, rose-pine, tokyo-night, wallpaper
```

- Quickshell and the bar change color at once. Open Dolphin windows close and
  reopen in place, because Qt apps only read their colors at startup.
- `wallpaper` takes its colors from the current wallpaper and follows it.
- Fonts, kitty and Neovim keep their own colors.
- Each theme is a small JSON file in `themes/themes/`. Copy one to make your own.

## Wallpapers

Put your wallpapers in `~/Pictures/Wallpapers` (PNG, JPG, WebP or GIF).
`Super+W` shows them as a grid you can filter by name; thumbnails are made
once and cached. The lock screen uses the wallpaper on screen when you lock.

## Prompt

[Starship](https://starship.rs) with a short, git-focused setup
(`starship/starship.toml`):

```
dotfiles  main ✚2 ●1 ?3 ⇡1  took 3s
❯
```

`✚` staged, `●` modified, `?` untracked, `✖` deleted, `⇡` commits to push,
`⇣` commits to pull, `✓` clean. It also shows the Python, Node, Rust or Go
version in a real project (not for a lone `.py` file in a folder), and how
long slow commands took. The arrow turns red
when the last command failed.

## Agent activity (Claude Code and Codex)

```sh
./setup-agents.sh
```

- **Claude Code**: installs small hook scripts in `~/.claude/hooks` and
  registers them in `~/.claude/settings.json`, keeping your other settings and
  hooks. Running sessions pick them up after `/hooks` or a restart.
- **Codex**: builds the `latto-agent` helper (needs Go), adds a `notify` line
  to `~/.codex/config.toml` and writes `~/.codex/hooks.json`. Then open Codex,
  run `/hooks` and trust the Latto commands once.

You also get a notification on the island when an agent needs your input or
finishes, unless you are already looking at its terminal.
`./setup-agents.sh --remove` takes everything out again. Every file it changes
is backed up next to itself first.

## Installation

One script for every common distribution. It finds out which Linux it runs on,
installs what this desktop needs with the system's own package manager, builds
from source what the system does not ship, backs up your configs, copies these,
checks that Hyprland accepts the result, and offers to reboot.

```bash
git clone https://github.com/HACKER2025998/dotfiles
cd dotfiles
./install.sh --dry-run   # see what it would do
./install.sh
./setup-agents.sh        # optional: Claude Code and Codex on the bar
```

| System | How the packages come in |
|---|---|
| **Arch**, **Omarchy**, EndeavourOS, CachyOS, Manjaro | pacman and the AUR (yay is installed first if needed). On Omarchy, its Hyprland and shell configs are backed up, then replaced. |
| **Fedora** (44, 45) | dnf, with the [sdegler/hyprland](https://copr.fedorainfracloud.org/coprs/sdegler/hyprland/) and [errornointernet/quickshell](https://copr.fedorainfracloud.org/coprs/errornointernet/quickshell/) COPRs. awww, pywal, pyprland, the WhiteSur icons, the Bibata cursor, the Nerd Font, yazi, Starship and lazydocker come from upstream. |
| **Debian 13**, **Ubuntu 26.04** and derivatives (Mint, Pop!_OS) | apt for everything packaged. Hyprland 0.57 (Ubuntu only has 0.53, Debian none), Quickshell and awww are built from source by `lib/build-from-source.sh` into `/usr/local`: 15 to 40 minutes. |
| **Kali Linux** (rolling) | apt for almost everything, including Hyprland 0.57.2 and Quickshell 0.3.2, which Kali ships (it follows Debian testing): nothing big is compiled. Only awww is built with cargo (about 2 minutes). See [Kali Linux](#kali-linux) below. |
| **NixOS** | Nothing is installed behind your back: the script writes a module (`~/.config/hyprland-latto/latto.nix`) with every package and service, offers to add it to your `configuration.nix` and runs `nixos-rebuild switch`. |

The package list for every distribution is one table, `lib/packages.sh`.

**What has been tested (December 2026)**

| System | Status |
|---|---|
| Arch / Omarchy | Daily driver: this is the machine the screenshots come from. |
| Fedora 45 | Full `./install.sh --yes` run in a clean container: Hyprland 0.57.2, Quickshell, hypridle, hyprlock, hyprsunset, the tools, icons, fonts, configs and theme all installed. Fixes made after that run (pip, awww, Starship, the final check) are **not re-tested yet**. Not tried on real hardware. |
| Ubuntu 26.04 | Quickshell 0.3.2 and awww build from source in a clean container, and so do all the hyprwm libraries. The final Hyprland 0.57.2 build is **not verified yet** (the last missing dependency, hyprland-protocols 0.8.0, was fixed after the test was stopped). |
| Debian 13 | Quickshell 0.3.2 and awww build from source (with newer wayland-protocols and a private Rust toolchain, both done by the script). Hyprland 0.57 **cannot be built**: Debian 13 has GCC 14 and Hyprland needs GCC 15. The installer says so and installs everything else; use Debian testing, Ubuntu 26.04 or Fedora instead. |
| Kali Linux rolling (2026.3) | Full `./install.sh --yes` run in a clean `kalilinux/kali-rolling` container: Hyprland 0.57.2, the portal, hypridle, hyprlock, hyprsunset, hyprpicker and Quickshell 0.3.2 from apt, awww built with cargo (after adding its missing Wayland build dependencies), pywal, pyprland, icons, cursor, fonts, yazi, lazydocker, configs and theme. Every program the desktop starts was found, and Kali's Hyprland says `config ok` for this config. Not tried on real hardware or in a real graphical session yet. |
| NixOS | Every package name checked against nixpkgs-unstable (Hyprland 0.57.2, Quickshell 0.3.2, awww). The generated module is **not verified** on a real NixOS install. |

Before it copies anything, `install.sh` backs up every file it is about to
replace to `~/.dotfiles-backups`. The first backup is kept as your original
setup, so installing again never overwrites it. On Arch it also writes down
which packages it installed that you did not already have.

Two extras are off by default and offered during the install:

- `--with-zsh` installs the `.zshrc` with oh-my-zsh, its autosuggestion and
  syntax highlighting plugins, zoxide and fzf
- `--with-kde-portal` uses KDE file dialogs in every app (about 50 KDE packages, Arch)

When it is done, log out, pick Hyprland on the login screen, and log in (the
script offers to reboot).

### Kali Linux

Kali is detected from `/etc/os-release` (`ID=kali`) and handled like Debian,
with one big difference: Kali rolling follows Debian testing, which already
ships **Hyprland 0.57.2, xdg-desktop-portal-hyprland, hypridle, hyprlock,
hyprsunset, hyprpicker and Quickshell 0.3.2**. The installer checks the
version apt would install and, when it is new enough, installs those with apt
instead of compiling them. The same check helps Debian testing/sid.

```bash
sudo apt update && sudo apt full-upgrade   # Kali is rolling: be up to date first
sudo apt install -y git
git clone https://github.com/HACKER2025998/dotfiles
cd dotfiles
./install.sh --dry-run
./install.sh                               # as your normal user (kali), not root
```

- **Built from source**: only awww (the wallpaper daemon), with Kali's own
  Rust and cargo, into `/usr/local/bin`. Everything else is a Kali package or
  a release download (WhiteSur icons, Bibata cursor, JetBrainsMono Nerd Font,
  yazi, lazydocker); pywal and pyprland come from pip (`--user`).
- **Time**: 10 to 20 minutes on a normal connection, mostly downloads (about
  670 MB of packages, 2.8 GB on disk, on a minimal Kali); the awww build takes 2 to 3 minutes.
- **Log in**: Kali's login screen (LightDM) lists "Hyprland" after the
  install. Pick it; Xfce stays available.
- **Polkit agent**: Kali has no `polkit-gnome`, so `mate-polkit` is installed
  (the startup script already looks for it).

Known limits on Kali:

- Not packaged, so left out: `gpu-screen-recorder` (screen recording button),
  `whisper-cpp` (lecture notes transcription) and `deno`.
- If a future Kali update ships an older Hyprland than 0.55, or drops it, the
  installer falls back to the full source build (15 to 40 minutes, GCC 15+).
  That fallback has not been run on Kali.
- Kali's Xfce settings (panel, xfce4-notifyd) are left alone; they do not run
  inside the Hyprland session.
- Tested in a container only: a real Kali laptop (GPU drivers, Wi-Fi, the
  hotspot, Bluetooth, battery modes) has not been tried yet.

### Make it yours

- **Screen**: `hypr/lua/monitors.lua` uses the screen's preferred mode at scale
  1. `Super+Shift+P` sets up a second screen.
- **Keyboard**: Settings → Keyboard (or `hypr/lua/settings.lua`).
- **Wallpapers**: `~/Pictures/Wallpapers`.

### Going back

```bash
./restore.sh
```

This puts back the configs you had before the first install, and removes the
ones that did not exist then. It then offers to uninstall the packages the
install added. Packages you already had are never touched. Your current configs
are backed up first, so a restore can be undone too.

```bash
./backup.sh               # back up your current configs
./backup.sh --list        # list the backups
./restore.sh --list       # restore any backup, not only the original
```

### Keeping the repo up to date

`./fetch_latest_config.sh` copies your live configs back into the repository.
It skips machine-specific files such as the monitor profile, usage counters and
the current theme.

## Troubleshooting

- **A panel does not open**: `qs log -p ~/.config/quickshell`. Quickshell keeps
  the last working configuration running when a file has an error.
- **The bar is missing**: `latto restart`, then `latto logs`.
- **Agents don't show on the island**: run `./setup-agents.sh` again; for
  Codex, check that the Latto hooks are trusted in `/hooks`.
- **Dolphin keeps its old colors**: close it and open it again.
- **Scripts do nothing**: make sure they are executable with `chmod +x`.
- **Quickshell warns about a Qt version mismatch**: rebuild or update the
  `quickshell` package after a Qt update.

## Credits

- [Fadilix](https://github.com/Fadilix/dotfiles), for the dotfiles, the
  Quickshell panels and the latto bar this setup is built on.
- [JaKooLit](https://github.com/JaKooLit), for the original Hyprland
  configuration.
- [vinceliuice](https://github.com/vinceliuice/WhiteSur-icon-theme) for the
  WhiteSur icons, [ful1e5](https://github.com/ful1e5/Bibata_Cursor) for the
  Bibata cursor.
- The Hyprland, Quickshell and Starship projects.
- Catppuccin, Gruvbox, Nord, Rose Pine and Tokyo Night, for their palettes.
