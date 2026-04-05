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

## Creating Your Own Google API Client ID (Recommended)

rclone ships with a shared internal key, but creating your own takes 2 minutes and avoids shared rate limits:

1. Go to [console.cloud.google.com](https://console.cloud.google.com)
2. Create a new project (e.g. **rclone-gdrive**)
3. **APIs & Services → Enable APIs & Services** → search **Google Drive API** → Enable
4. **APIs & Services → Credentials → Create Credentials → OAuth client ID**
5. Application type: **Desktop app** → name it anything → Create
6. Copy the **Client ID** and **Client Secret** shown

When rclone asks during setup:

```
client_id> paste-your-client-id-here
client_secret> paste-your-client-secret-here
```

### rclone Config Prompts Explained

| Prompt | What to do |
|--------|-----------|
| `client_id` | Paste your Client ID from Google Cloud Console (or leave blank for shared key) |
| `client_secret` | Paste your Client Secret from Google Cloud Console (or leave blank) |
| `scope` | Choose **1** — full access |
| `service_account_file` | **Leave blank** — this is for server-to-server auth, not personal use |
| `Configure as Shared Drive?` | No, unless you specifically need a Team Drive |

After the prompts a browser window opens for Google sign-in. Once authorized, rclone stores the OAuth token locally — you won't need to re-authenticate unless you revoke access.

## What the Script Does

1. Installs `rclone` and `fuse3` via apt
2. Walks you through Google Drive OAuth (browser-based)
3. Creates `~/GoogleDrive` as the mount point
4. Installs a **systemd user service** that auto-mounts on login
5. Grants filesystem access to installed Flatpak apps (OBS, GIMP, Kdenlive, VLC, Inkscape)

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

Files are cached locally in `~/.cache/rclone/` (up to 2GB by default) using `--vfs-cache-mode full`. This ensures writes work correctly — apps that open-then-write (like video editors and OBS) need full caching since Google Drive's API isn't seekable like a real filesystem.

To change the cache size, edit the `CACHE_SIZE` variable in `setup.sh` before running.

## License

MIT
