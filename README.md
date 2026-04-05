# gdrive-mount

Mount Google Drive as a real local FUSE filesystem on Linux via [rclone](https://rclone.org).

Unlike GNOME Online Accounts (GVFS), this creates an actual mount point at `~/GoogleDrive` that works everywhere — file pickers, browser upload dialogs, OBS, terminal, all apps including Flatpak sandboxes.

## Why not GNOME Online Accounts?

GNOME's built-in Google Drive integration uses GVFS, a virtual filesystem that:
- Is invisible to Flatpak-sandboxed apps (OBS, GIMP, etc.)
- Doesn't work in browser upload dialogs
- Doesn't support write operations from all apps

`rclone mount` uses FUSE to create a real POSIX mount point — every app treats it like any other local directory.

## Requirements

- Ubuntu 22.04+ / Debian 12+ (or any distro with `apt`)
- A Google account
- Internet connection for initial OAuth

## Install

```bash
git clone https://github.com/PenguinzTech/gdrive-mount
cd gdrive-mount
chmod +x setup.sh
./setup.sh
```

A browser window will open for Google sign-in during setup. After that, `~/GoogleDrive` auto-mounts on every login.

## What it does

1. Installs `rclone` and `fuse3` via apt
2. Walks you through Google Drive OAuth (browser-based, no API keys needed)
3. Creates `~/GoogleDrive` as the mount point
4. Installs a **systemd user service** that auto-mounts on login
5. Grants access to installed Flatpak apps (OBS, GIMP, Kdenlive, VLC, Inkscape)

## Flatpak Access

The script automatically grants `~/GoogleDrive` filesystem access to any of these Flatpak apps it detects:

| App | Flatpak ID |
|-----|-----------|
| OBS Studio | `com.obsproject.Studio` |
| GIMP | `org.gimp.GIMP` |
| Kdenlive | `org.kde.kdenlive` |
| VLC | `org.videolan.VLC` |
| Inkscape | `org.inkscape.Inkscape` |

To grant access to other Flatpak apps:
```bash
flatpak override --user --filesystem=~/GoogleDrive <app-id>
```

## Useful Commands

```bash
# Check mount status
systemctl --user status rclone-gdrive

# Restart / remount
systemctl --user restart rclone-gdrive

# Re-authenticate (if token expires)
rclone config reconnect gdrive:

# Uninstall everything
./setup.sh --uninstall
```

## Cache

Files are cached locally in `~/.cache/rclone/` (up to 2GB by default) using `--vfs-cache-mode full`. This ensures writes work correctly — apps that open-then-write (like video editors) need full caching to function properly.

To change the cache size, edit the `CACHE_SIZE` variable in `setup.sh` before running.

## License

MIT
