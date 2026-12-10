#!/usr/bin/env python3
"""Backend for the cyan1de store.

One process per request. Reads JSON from the Quickshell frontend and writes
JSON or JSON-lines back. Only the three sources the store ships with are
supported: pacman, AUR and Flatpak.
"""

from __future__ import annotations

import argparse
import json
import os
import re
import shlex
import shutil
import subprocess
import sys
import urllib.error
import urllib.parse
import urllib.request
from concurrent.futures import ThreadPoolExecutor

HOME = os.path.expanduser("~")
SETTINGS_PATH = os.path.join(HOME, ".config/quickshell/store/settings.json")
FLATHUB = "https://flathub.org/repo/flathub.flatpakrepo"
USER_AGENT = "cyan1de-store/1.0"

DEFAULT_SETTINGS = {
    "sources": {"pacman": True, "aur": True, "flatpak": True},
    "aurHelper": "auto",
    "flatpakScope": "user",
    "flatpakRemote": "flathub",
}

PROTECTED = {
    "base", "base-devel", "hyprland", "quickshell", "hyprpolkitagent",
    "hypridle", "xdg-desktop-portal", "xdg-desktop-portal-gtk",
    "xdg-desktop-portal-hyprland", "networkmanager", "pipewire",
    "pipewire-pulse", "wireplumber", "bluez", "bluez-utils",
}

PRETTY_WORDS = {
    "libreoffice": "LibreOffice", "nextcloud": "Nextcloud",
    "keepassxc": "KeePassXC", "qbittorrent": "qBittorrent",
    "openshot": "OpenShot", "kdenlive": "Kdenlive", "obs": "OBS",
    "vscode": "VSCode", "gnome": "GNOME", "kde": "KDE", "gtk": "GTK",
    "qt": "Qt", "qt5": "Qt5", "qt6": "Qt6", "vlc": "VLC", "mpv": "mpv",
    "gimp": "GIMP", "ffmpeg": "FFmpeg", "nvidia": "NVIDIA", "amd": "AMD",
    "intel": "Intel", "llvm": "LLVM", "sql": "SQL", "ssh": "SSH",
    "vpn": "VPN", "pdf": "PDF", "iso": "ISO", "usb": "USB",
    "api": "API", "ide": "IDE", "gui": "GUI", "cli": "CLI", "sdk": "SDK",
    "gpu": "GPU", "cpu": "CPU", "dvd": "DVD", "mp3": "MP3", "flac": "FLAC",
}

ICON_ALIASES = {
    "code": "vscode",
    "visual-studio-code": "vscode",
    "visual-studio-code-bin": "vscode",
    "google-chrome": "google-chrome",
    "brave-bin": "brave-browser",
    "brave": "brave-browser",
    "obs-studio": "obs",
    "libreoffice-fresh": "libreoffice",
    "libreoffice-still": "libreoffice",
    "heroic-games-launcher-bin": "heroic-games-launcher",
    "zen-browser-bin": "zen-browser",
    "qbittorrent": "qbittorrent",
    "keepassxc": "keepassxc",
}

POPULAR_PACMAN = [
    "firefox", "chromium", "code", "steam", "discord", "vlc", "mpv",
    "gimp", "inkscape", "obs-studio", "libreoffice-fresh", "thunderbird",
    "telegram-desktop", "signal-desktop", "keepassxc", "qbittorrent",
    "blender", "godot", "lutris", "neovim", "docker", "gparted",
]

POPULAR_AUR = [
    "visual-studio-code-bin", "google-chrome", "brave-bin", "spotify",
    "slack-desktop", "zoom", "vesktop", "heroic-games-launcher-bin",
    "proton-vpn-gtk-app", "localsend-bin", "zen-browser-bin", "yay",
]

POPULAR_FLATPAK = [
    ("org.mozilla.firefox", "Firefox", "Web browser"),
    ("com.spotify.Client", "Spotify", "Online music streaming"),
    ("com.discordapp.Discord", "Discord", "Group chat and voice"),
    ("org.gimp.GIMP", "GIMP", "Image editor"),
    ("org.blender.Blender", "Blender", "3D creation suite"),
    ("com.visualstudio.code", "Visual Studio Code", "Code editor"),
    ("org.videolan.VLC", "VLC", "Media player"),
    ("md.obsidian.Obsidian", "Obsidian", "Markdown notes"),
    ("org.telegram.desktop", "Telegram", "Messaging"),
    ("com.obsproject.Studio", "OBS Studio", "Recording and streaming"),
    ("org.libreoffice.LibreOffice", "LibreOffice", "Office suite"),
    ("net.lutris.Lutris", "Lutris", "Game manager"),
    ("org.kde.kdenlive", "Kdenlive", "Video editor"),
    ("org.audacityteam.Audacity", "Audacity", "Audio editor"),
]


def emit(value):
    print(json.dumps(value, ensure_ascii=False), flush=True)


def fail(message):
    emit({"error": str(message)})
    return 1


def clean(value):
    return re.sub(r"<[^>]+>", "", str(value or "")).replace("&amp;", "&").strip()


def run(command, timeout=40, text=True):
    try:
        return subprocess.run(
            command, capture_output=True, text=text, timeout=timeout,
            env=dict(os.environ, LC_ALL="C"),
        )
    except (FileNotFoundError, subprocess.TimeoutExpired):
        return None


def load_settings():
    data = {}
    try:
        with open(SETTINGS_PATH, encoding="utf-8") as handle:
            data = json.load(handle)
    except Exception:
        pass
    merged = json.loads(json.dumps(DEFAULT_SETTINGS))
    if isinstance(data, dict):
        for key in ("aurHelper", "flatpakScope", "flatpakRemote"):
            if isinstance(data.get(key), str) and data[key]:
                merged[key] = data[key]
        sources = data.get("sources")
        if isinstance(sources, dict):
            for key in ("pacman", "aur", "flatpak"):
                if key in sources:
                    merged["sources"][key] = bool(sources[key])
    return merged


def save_settings(payload):
    settings = load_settings()
    if isinstance(payload.get("aurHelper"), str) and payload["aurHelper"]:
        settings["aurHelper"] = payload["aurHelper"]
    if payload.get("flatpakScope") in ("user", "system"):
        settings["flatpakScope"] = payload["flatpakScope"]
    if isinstance(payload.get("flatpakRemote"), str) and payload["flatpakRemote"]:
        settings["flatpakRemote"] = payload["flatpakRemote"]
    sources = payload.get("sources")
    if isinstance(sources, dict):
        for key in ("pacman", "aur", "flatpak"):
            if key in sources:
                settings["sources"][key] = bool(sources[key])
    os.makedirs(os.path.dirname(SETTINGS_PATH), exist_ok=True)
    with open(SETTINGS_PATH, "w", encoding="utf-8") as handle:
        json.dump(settings, handle, indent=2)
        handle.write("\n")
    return settings


def base_package(name):
    base = str(name or "")
    for suffix in ("-appimage", "-app", "-desktop", "-launcher", "-debug",
                   "-bin", "-git", "-svn", "-hg"):
        if base.endswith(suffix):
            base = base[:-len(suffix)]
            break
    return base


def pretty_name(name):
    base = base_package(name)
    words = [word for word in re.split(r"[-_.]+", base) if word]
    pretty = []
    for word in words:
        low = word.lower()
        if low in PRETTY_WORDS:
            pretty.append(PRETTY_WORDS[low])
        elif re.fullmatch(r"\d+", word):
            pretty.append(word)
        else:
            pretty.append(word[:1].upper() + word[1:].lower())
    return " ".join(pretty) or str(name)


def guess_icon(name):
    base = base_package(name)
    return ICON_ALIASES.get(str(name), ICON_ALIASES.get(base, base))


def read_desktop(path):
    name = ""
    icon = ""
    try:
        with open(path, encoding="utf-8", errors="ignore") as handle:
            for line in handle:
                if line.startswith("Name=") and not name:
                    name = line[5:].strip()
                elif line.startswith("Icon=") and not icon:
                    icon = line[5:].strip()
                if name and icon:
                    break
    except Exception:
        pass
    return name, icon


def desktop_metadata():
    names = {}
    icons = {}
    app_packages = set()
    result = run(["pacman", "-Ql"], timeout=60)
    if result and result.returncode == 0:
        for line in result.stdout.splitlines():
            fields = line.split(None, 1)
            if len(fields) != 2:
                continue
            package, path = fields
            if not path.startswith("/usr/share/applications/") or not path.endswith(".desktop"):
                continue
            app_packages.add(package)
            if package in names:
                continue
            name, icon = read_desktop(path)
            if name:
                names[package] = name
            if icon:
                icons[package] = icon
    return names, icons, app_packages


def display_name(package, names):
    return names.get(package) or pretty_name(package)


def display_icon(package, icons):
    return icons.get(package) or guess_icon(package)


def detect_aur_helper(preferred="auto"):
    if preferred in ("yay", "paru") and shutil.which(preferred):
        return preferred
    for candidate in ("yay", "paru"):
        if shutil.which(candidate):
            return candidate
    return ""


def flatpak_version():
    if not shutil.which("flatpak"):
        return ""
    result = run(["flatpak", "--version"])
    return result.stdout.strip() if result and result.returncode == 0 else ""


def pacman_sets():
    installed = set()
    foreign = set()
    result = run(["pacman", "-Qq"])
    if result and result.returncode == 0:
        installed = {line.strip() for line in result.stdout.splitlines() if line.strip()}
    result = run(["pacman", "-Qm"])
    if result and result.returncode == 0:
        foreign = {line.split()[0] for line in result.stdout.splitlines() if line.strip()}
    return installed, foreign


def pacman_search(query):
    result = run(["pacman", "-Ss", "--", query])
    if not result or result.returncode != 0:
        return []
    installed, _ = pacman_sets()
    desktop_names, desktop_icons, _ = desktop_metadata()
    apps = []
    current = None
    for line in result.stdout.splitlines():
        match = re.match(r"^(\S+)/(\S+)\s+(\S+)", line)
        if match and not line.startswith(" "):
            repo, name, version = match.groups()
            current = {
                "source": "pacman",
                "id": name,
                "name": display_name(name, desktop_names),
                "description": "",
                "version": version,
                "repo": repo,
                "icon": display_icon(name, desktop_icons),
                "installed": name in installed,
                "installable": True,
            }
            apps.append(current)
        elif current is not None and line.startswith(" "):
            text = line.strip()
            if text:
                current["description"] = (current["description"] + " " + text).strip()
        if len(apps) >= 40:
            break
    return apps


def pacman_info_many(names, installed=None):
    if not names:
        return []
    result = run(["pacman", "-Si", "--"] + names)
    if not result or result.returncode != 0:
        # One missing package makes pacman fail; query the rest one by one.
        results = []
        for name in names:
            result = run(["pacman", "-Si", "--", name])
            if result and result.returncode == 0:
                results.append(result.stdout)
        text = "\n\n".join(results)
    else:
        text = result.stdout
    if installed is None:
        installed, _ = pacman_sets()
    desktop_names, desktop_icons, _ = desktop_metadata()
    apps = []
    for block in text.strip().split("\n\n"):
        fields = {}
        key = None
        for line in block.splitlines():
            match = re.match(r"^([^:]+?)\s*:\s*(.*)$", line)
            if match:
                key = match.group(1).strip()
                fields[key] = match.group(2).strip()
            elif key and line.strip():
                fields[key] += " " + line.strip()
        name = fields.get("Name", "")
        if not name:
            continue
        apps.append({
            "source": "pacman",
            "id": name,
            "name": display_name(name, desktop_names),
            "description": clean(fields.get("Description", "")),
            "version": fields.get("Version", ""),
            "repo": fields.get("Repository", ""),
            "size": fields.get("Installed Size", ""),
            "icon": display_icon(name, desktop_icons),
            "installed": name in installed,
            "installable": True,
        })
    order = {name: index for index, name in enumerate(names)}
    apps.sort(key=lambda app: order.get(app["id"], 999))
    return apps


def pacman_info(name, installed=None):
    apps = pacman_info_many([name], installed)
    return apps[0] if apps else None


def popular_pacman():
    installed, _ = pacman_sets()
    return pacman_info_many(POPULAR_PACMAN, installed)


def aur_rpc(query):
    url = "https://aur.archlinux.org/rpc/v5/search/" + urllib.parse.quote(query)
    request = urllib.request.Request(url + "?by=name-desc", headers={"User-Agent": USER_AGENT})
    try:
        with urllib.request.urlopen(request, timeout=15) as response:
            return json.load(response).get("results", [])
    except Exception:
        return []


def aur_info(names):
    if not names:
        return []
    pairs = [("arg[]", name) for name in names]
    url = "https://aur.archlinux.org/rpc/v5/info?" + urllib.parse.urlencode(pairs)
    request = urllib.request.Request(url, headers={"User-Agent": USER_AGENT})
    try:
        with urllib.request.urlopen(request, timeout=15) as response:
            return json.load(response).get("results", [])
    except Exception:
        return []


def aur_mode():
    helper = detect_aur_helper(load_settings().get("aurHelper", "auto"))
    if helper:
        return helper
    if shutil.which("git") and shutil.which("makepkg"):
        return "makepkg"
    return ""


def aur_app(item, installed_foreign, mode="", desktop_names=None, desktop_icons=None):
    name = item.get("Name", "")
    desktop_names = desktop_names or {}
    desktop_icons = desktop_icons or {}
    return {
        "source": "aur",
        "id": name,
        "name": display_name(name, desktop_names),
        "icon": display_icon(name, desktop_icons),
        "description": clean(item.get("Description", "")),
        "version": item.get("Version", ""),
        "repo": "AUR",
        "votes": item.get("NumVotes", 0),
        "popularity": item.get("Popularity", 0),
        "outOfDate": item.get("OutOfDate") is not None,
        "installed": name in installed_foreign,
        "installable": bool(mode),
    }


def aur_search(query):
    installed, foreign = pacman_sets()
    names, icons, _ = desktop_metadata()
    mode = aur_mode()
    return [aur_app(item, foreign, mode, names, icons) for item in aur_rpc(query)[:30]]


def popular_aur():
    installed, foreign = pacman_sets()
    names, icons, _ = desktop_metadata()
    mode = aur_mode()
    return [aur_app(item, foreign, mode, names, icons) for item in aur_info(POPULAR_AUR)]


FLATHUB_ICONS = {}


def flathub_icon(app_id):
    if app_id in FLATHUB_ICONS:
        return FLATHUB_ICONS[app_id]
    icon = ""
    try:
        request = urllib.request.Request(
            "https://flathub.org/api/v2/appstream/" + urllib.parse.quote(app_id),
            headers={"User-Agent": USER_AGENT},
        )
        with urllib.request.urlopen(request, timeout=12) as response:
            icon = json.load(response).get("icon", "") or ""
    except Exception:
        pass
    FLATHUB_ICONS[app_id] = icon
    return icon


def flatpak_installed():
    if not shutil.which("flatpak"):
        return set(), []
    result = run(["flatpak", "list", "--app", "--columns=application,name,version,origin"])
    ids = set()
    apps = []
    if result and result.returncode == 0:
        for line in result.stdout.splitlines():
            fields = line.split("\t")
            if not fields or not fields[0].strip():
                continue
            app_id = fields[0].strip()
            ids.add(app_id)
            apps.append({
                "source": "flatpak",
                "id": app_id,
                "name": fields[1].strip() if len(fields) > 1 and fields[1].strip() else app_id,
                "description": "",
                "version": fields[2].strip() if len(fields) > 2 else "",
                "repo": fields[3].strip() if len(fields) > 3 else "flatpak",
                "icon": flathub_icon(app_id),
                "installed": True,
                "installable": True,
            })
    return ids, apps


def flathub_search(query):
    ids, _ = flatpak_installed()
    request = urllib.request.Request(
        "https://flathub.org/api/v2/search",
        data=json.dumps({"query": query}).encode(),
        headers={"Content-Type": "application/json", "User-Agent": USER_AGENT},
    )
    try:
        with urllib.request.urlopen(request, timeout=15) as response:
            hits = json.load(response).get("hits", [])
    except Exception:
        return []
    apps = []
    for hit in hits[:30]:
        app_id = hit.get("app_id", "")
        if not app_id:
            continue
        apps.append({
            "source": "flatpak",
            "id": app_id,
            "name": hit.get("name", app_id),
            "description": clean(hit.get("summary", "")),
            "version": "",
            "repo": "Flathub",
            "icon": hit.get("icon", ""),
            "installs": hit.get("installs_last_month", 0),
            "installed": app_id in ids,
            "installable": bool(shutil.which("flatpak")),
        })
    return apps


def popular_flatpak():
    ids, _ = flatpak_installed()
    app_ids = [item[0] for item in POPULAR_FLATPAK]
    with ThreadPoolExecutor(max_workers=6) as pool:
        icons = dict(zip(app_ids, pool.map(flathub_icon, app_ids)))
    return [{
        "source": "flatpak",
        "id": app_id,
        "name": name,
        "description": description,
        "version": "",
        "repo": "Flathub",
        "icon": icons.get(app_id, ""),
        "installed": app_id in ids,
        "installable": bool(shutil.which("flatpak")),
    } for app_id, name, description in POPULAR_FLATPAK]


def installed_apps():
    installed, foreign = pacman_sets()
    names, icons, gui_packages = desktop_metadata()
    result = run(["pacman", "-Qe"])
    apps = []
    if result and result.returncode == 0:
        for line in result.stdout.splitlines():
            fields = line.split()
            if not fields:
                continue
            name = fields[0]
            if name not in gui_packages:
                continue
            apps.append({
                "source": "aur" if name in foreign else "pacman",
                "id": name,
                "name": display_name(name, names),
                "description": "Installed package",
                "version": fields[1] if len(fields) > 1 else "",
                "repo": "AUR" if name in foreign else "local",
                "icon": display_icon(name, icons),
                "installed": True,
                "installable": True,
                "protected": name in PROTECTED,
            })
    _, flatpak_apps = flatpak_installed()
    apps.extend(flatpak_apps)
    apps.sort(key=lambda app: (app["source"], app["name"].lower()))
    return apps


def popular():
    settings = load_settings()
    apps = []
    errors = []
    if settings["sources"].get("pacman"):
        apps.extend(popular_pacman())
    if settings["sources"].get("aur"):
        aur = popular_aur()
        if aur:
            apps.extend(aur)
        else:
            errors.append("AUR is unreachable")
    if settings["sources"].get("flatpak"):
        apps.extend(popular_flatpak())
    # Interleave the three sources so the first screen is not all pacman.
    groups = {
        "pacman": [app for app in apps if app["source"] == "pacman"],
        "aur": [app for app in apps if app["source"] == "aur"],
        "flatpak": [app for app in apps if app["source"] == "flatpak"],
    }
    mixed = []
    index = 0
    while any(index < len(group) for group in groups.values()):
        for key in ("pacman", "aur", "flatpak"):
            if index < len(groups[key]):
                mixed.append(groups[key][index])
        index += 1
    return {"apps": mixed, "errors": errors}


def search(query):
    settings = load_settings()
    apps = []
    errors = []
    if settings["sources"].get("pacman"):
        apps.extend(pacman_search(query))
    if settings["sources"].get("aur"):
        aur = aur_search(query)
        if aur:
            apps.extend(aur)
        else:
            errors.append("AUR is unreachable")
    if settings["sources"].get("flatpak"):
        apps.extend(flathub_search(query))
    return {"apps": apps[:90], "errors": errors}


def stream(command, intro):
    emit({"type": "log", "text": intro})
    try:
        process = subprocess.Popen(
            command, stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
            text=True, bufsize=1, env=dict(os.environ, LC_ALL="C"),
        )
    except FileNotFoundError:
        emit({"type": "log", "text": "Command not found: " + command[0]})
        emit({"type": "done", "ok": False, "code": 127})
        return
    for line in process.stdout:
        emit({"type": "log", "text": line.rstrip()})
    code = process.wait()
    emit({"type": "done", "ok": code == 0, "code": code})


def terminal_makepkg(package):
    terminal = next((term for term in ("alacritty", "kitty", "foot") if shutil.which(term)), "")
    if not terminal:
        emit({"type": "log", "text": "No terminal found for makepkg."})
        emit({"type": "done", "ok": False, "code": 127})
        return
    safe = shlex.quote(package)
    script = (
        "tmp=$(mktemp -d)\n"
        "git clone --depth 1 https://aur.archlinux.org/" + safe + ".git \"$tmp/" + safe + "\"\n"
        "cd \"$tmp/" + safe + "\" || exit 1\n"
        "makepkg -si --noconfirm\n"
        "status=$?\n"
        "cd /\n"
        "rm -rf \"$tmp\"\n"
        "echo\n"
        "read -n1 -r -p 'Press any key to close'\n"
        "exit $status"
    )
    emit({"type": "log", "text": "No AUR helper; building with git + makepkg in a terminal."})
    process = subprocess.Popen([terminal, "-e", "bash", "-lc", script])
    code = process.wait()
    emit({"type": "done", "ok": code == 0, "code": code})


def terminal_aur(helper, action, package):
    terminal = next((term for term in ("alacritty", "kitty", "foot") if shutil.which(term)), "")
    if not terminal:
        emit({"type": "log", "text": "No terminal found for the AUR helper."})
        emit({"type": "done", "ok": False, "code": 127})
        return
    if action == "install":
        command = f"{shlex.quote(helper)} -S --needed --noconfirm {shlex.quote(package)}"
    else:
        command = f"{shlex.quote(helper)} -Rns --noconfirm {shlex.quote(package)}"
    script = command + "; status=$?; echo; read -n1 -r -p 'Press any key to close'; exit $status"
    emit({"type": "log", "text": "Opening a terminal for the AUR helper."})
    process = subprocess.Popen([terminal, "-e", "bash", "-lc", script])
    code = process.wait()
    emit({"type": "done", "ok": code == 0, "code": code})


def install(source, package):
    settings = load_settings()
    if source == "pacman":
        stream(["pkexec", "pacman", "-S", "--needed", "--noconfirm", package],
               "Installing " + package + " from the official repositories…")
    elif source == "aur":
        mode = aur_mode()
        if mode == "makepkg":
            terminal_makepkg(package)
            return
        if not mode:
            emit({"type": "log", "text": "No AUR helper or makepkg setup found."})
            emit({"type": "done", "ok": False, "code": 127})
            return
        terminal_aur(mode, "install", package)
    elif source == "flatpak":
        if not shutil.which("flatpak"):
            emit({"type": "log", "text": "Flatpak is not installed. Install the flatpak package first."})
            emit({"type": "done", "ok": False, "code": 127})
            return
        scope = settings.get("flatpakScope", "user")
        remote = settings.get("flatpakRemote", "flathub")
        ensure_flatpak_remote(remote, scope)
        command = ["flatpak", "install", "--" + scope, "--noninteractive", "-y", remote, package]
        if scope == "system":
            command = ["pkexec"] + command
        stream(command, "Installing " + package + " from Flathub…")
    else:
        emit({"type": "done", "ok": False, "code": 2})


def remove(source, package):
    settings = load_settings()
    if source in ("pacman", "aur") and package in PROTECTED:
        emit({"type": "log", "text": package + " is required by the cyan1de desktop."})
        emit({"type": "done", "ok": False, "code": 1})
        return
    if source == "pacman":
        stream(["pkexec", "pacman", "-Rns", "--noconfirm", package],
               "Removing " + package + "…")
    elif source == "aur":
        mode = aur_mode()
        if mode == "makepkg":
            stream(["pkexec", "pacman", "-Rns", "--noconfirm", package],
                   "Removing " + package + "…")
            return
        if not mode:
            emit({"type": "log", "text": "No AUR helper or makepkg setup found."})
            emit({"type": "done", "ok": False, "code": 127})
            return
        terminal_aur(mode, "remove", package)
    elif source == "flatpak":
        if not shutil.which("flatpak"):
            emit({"type": "done", "ok": False, "code": 127})
            return
        scope = settings.get("flatpakScope", "user")
        command = ["flatpak", "uninstall", "--" + scope, "-y", package]
        if scope == "system":
            command = ["pkexec"] + command
        stream(command, "Removing " + package + "…")
    else:
        emit({"type": "done", "ok": False, "code": 2})


def ensure_flatpak_remote(remote, scope):
    if not shutil.which("flatpak"):
        return
    command = ["flatpak", "remote-add", "--if-not-exists", "--" + scope,
               remote, FLATHUB]
    if scope == "system":
        command = ["pkexec"] + command
    run(command, timeout=60)


def refresh(source):
    if source == "pacman":
        stream(["pkexec", "pacman", "-Sy"], "Refreshing the pacman databases…")
    elif source == "flatpak":
        if not shutil.which("flatpak"):
            emit({"type": "done", "ok": False, "code": 127})
            return
        ensure_flatpak_remote(load_settings().get("flatpakRemote", "flathub"), "user")
        stream(["flatpak", "update", "--appstream"], "Refreshing Flatpak appstream…")
    else:
        emit({"type": "log", "text": "The AUR has no local database to refresh."})
        emit({"type": "done", "ok": True, "code": 0})


def detect():
    settings = load_settings()
    return {
        "settings": settings,
        "tools": {
            "pacman": shutil.which("pacman") or "",
            "aurHelper": detect_aur_helper(settings.get("aurHelper", "auto")),
            "aurMode": aur_mode(),
            "flatpak": flatpak_version(),
        },
    }


def main():
    parser = argparse.ArgumentParser()
    sub = parser.add_subparsers(dest="command", required=True)

    sub.add_parser("popular")
    sub.add_parser("installed")
    sub.add_parser("detect")
    sub.add_parser("get-settings")
    sub.add_parser("add-flathub")

    search_parser = sub.add_parser("search")
    search_parser.add_argument("query")

    install_parser = sub.add_parser("install")
    install_parser.add_argument("source")
    install_parser.add_argument("package")

    remove_parser = sub.add_parser("remove")
    remove_parser.add_argument("source")
    remove_parser.add_argument("package")

    refresh_parser = sub.add_parser("refresh")
    refresh_parser.add_argument("source")

    save_parser = sub.add_parser("save-settings")
    save_parser.add_argument("payload")

    args = parser.parse_args()

    if args.command == "popular":
        emit(popular())
    elif args.command == "search":
        emit(search(args.query))
    elif args.command == "installed":
        emit({"apps": installed_apps()})
    elif args.command == "detect":
        emit(detect())
    elif args.command == "get-settings":
        emit(load_settings())
    elif args.command == "save-settings":
        try:
            emit(save_settings(json.loads(args.payload)))
        except Exception as exc:
            fail(exc)
    elif args.command == "install":
        install(args.source, args.package)
    elif args.command == "remove":
        remove(args.source, args.package)
    elif args.command == "refresh":
        refresh(args.source)
    elif args.command == "add-flathub":
        if not shutil.which("flatpak"):
            emit({"ok": False, "error": "flatpak is not installed"})
            return 1
        ensure_flatpak_remote(load_settings().get("flatpakRemote", "flathub"), "user")
        emit({"ok": True})
    return 0


if __name__ == "__main__":
    sys.exit(main())
