# cyan1de Store

A Quickshell package store for **pacman**, the **AUR** and **Flatpak**.

Open it with `Super + Shift + P`, the **cyan1de Store** launcher entry, or:

```sh
~/.config/quickshell/store/toggle.sh
```

## Views

- **Browse** — popular packages without a search; search official repositories,
  AUR and Flathub from the top field. Filter by source.
- **Installed** — GUI packages installed from pacman/AUR plus Flatpak apps.
  Remove with the per-row button (double-click to confirm).
- **Settings** — enable sources, choose the AUR helper, pick the Flatpak scope,
  refresh package databases and add the Flathub remote.

## Install paths

- **pacman** — `pkexec pacman -S --needed --noconfirm`; the compositor's polkit
  agent handles authentication.
- **AUR** — uses `yay` or `paru` in a terminal. Without a helper, the store
  falls back to `git clone` + `makepkg -si` in a terminal. `base-devel` and
  `git` are required for the fallback.
- **Flatpak** — per-user Flathub installs by default; system scope is available
  in Settings. The Flathub remote is added on first install.

## Backend

`backend/store.py` is a small Python CLI. The QML frontend calls it with
`python3`; it returns JSON for lists and JSON-lines for install logs.

```sh
python3 backend/store.py detect
python3 backend/store.py popular
python3 backend/store.py search firefox
python3 backend/store.py installed
python3 backend/store.py install pacman firefox
```

Settings are stored in `~/.config/quickshell/store/settings.json`. The panel is
drawn with the same liquid-glass component as the bar and settings app, and
falls back to solid surfaces when glass is off.
