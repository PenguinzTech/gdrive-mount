#!/usr/bin/env bash
# setup.sh — Mount Google Drive as a local FUSE filesystem via rclone
#
# - Installs rclone and fuse3
# - Guides through Google Drive OAuth (browser-based)
# - Creates ~/GoogleDrive mount point
# - Installs a systemd user service to auto-mount on login
# - Grants Flatpak apps access to the mount point
#
# Usage:
#   ./setup.sh
#   ./setup.sh --uninstall

set -euo pipefail

GREEN='\033[0;32m'; CYAN='\033[0;36m'; YELLOW='\033[1;33m'; RED='\033[0;31m'; NC='\033[0m'
ok()   { echo -e "${GREEN}[OK]${NC}    $*"; }
info() { echo -e "${CYAN}[INFO]${NC}  $*"; }
warn() { echo -e "${YELLOW}[WARN]${NC}  $*"; }
err()  { echo -e "${RED}[ERR]${NC}   $*"; exit 1; }

REMOTE_NAME="gdrive"
MOUNT_POINT="$HOME/GoogleDrive"
SERVICE_NAME="rclone-gdrive"
SERVICE_FILE="$HOME/.config/systemd/user/${SERVICE_NAME}.service"
CACHE_SIZE="2G"

# ── Uninstall ─────────────────────────────────────────────────────────────────
if [[ "${1:-}" == "--uninstall" ]]; then
    echo ""
    echo "══════════════════════════════════════════════════════════════"
    echo "  Uninstalling Google Drive mount"
    echo "══════════════════════════════════════════════════════════════"
    echo ""
    systemctl --user stop "$SERVICE_NAME" 2>/dev/null && ok "Service stopped" || true
    systemctl --user disable "$SERVICE_NAME" 2>/dev/null && ok "Service disabled" || true
    rm -f "$SERVICE_FILE"
    systemctl --user daemon-reload
    fusermount3 -u "$MOUNT_POINT" 2>/dev/null || true
    rmdir "$MOUNT_POINT" 2>/dev/null && ok "Mount point removed" || \
        warn "$MOUNT_POINT not empty or already gone"
    info "rclone remote config kept at ~/.config/rclone/rclone.conf"
    info "To remove it: rclone config delete $REMOTE_NAME"
    echo ""
    ok "Uninstall complete"
    exit 0
fi

# ── Header ────────────────────────────────────────────────────────────────────
echo ""
echo "══════════════════════════════════════════════════════════════"
echo "  Google Drive Local Mount (rclone + FUSE)"
echo "  Mount point: $MOUNT_POINT"
echo "══════════════════════════════════════════════════════════════"
echo ""

# ── Step 1: Install rclone and fuse3 ─────────────────────────────────────────
if ! command -v rclone &>/dev/null; then
    info "Installing rclone..."
    sudo apt-get update -qq
    sudo apt-get install -y rclone
    ok "rclone installed ($(rclone --version | head -1))"
else
    ok "rclone already installed ($(rclone --version | head -1))"
fi

if ! command -v fusermount3 &>/dev/null && ! dpkg -l fuse3 &>/dev/null 2>&1; then
    info "Installing fuse3..."
    sudo apt-get install -y fuse3
    ok "fuse3 installed"
else
    ok "fuse3 already installed"
fi

# Ensure /etc/fuse.conf allows user mounts
if ! grep -q "^user_allow_other" /etc/fuse.conf 2>/dev/null; then
    info "Enabling user_allow_other in /etc/fuse.conf..."
    echo "user_allow_other" | sudo tee -a /etc/fuse.conf > /dev/null
    ok "user_allow_other enabled"
fi

# ── Step 2: Configure rclone remote ───────────────────────────────────────────
echo ""
if rclone listremotes 2>/dev/null | grep -q "^${REMOTE_NAME}:"; then
    ok "rclone remote '${REMOTE_NAME}' already configured"
    info "To reconfigure: rclone config reconnect ${REMOTE_NAME}:"
else
    echo "──────────────────────────────────────────────────────────────"
    echo "  Google Drive Authentication"
    echo "──────────────────────────────────────────────────────────────"
    echo ""
    info "Starting rclone config for Google Drive..."
    info "When prompted:"
    info "  - Choose: n (new remote)"
    info "  - Name:   ${REMOTE_NAME}"
    info "  - Type:   drive  (Google Drive)"
    info "  - Leave client_id and client_secret blank (use rclone defaults)"
    info "  - Scope:  1 (full access)"
    info "  - A browser window will open for Google sign-in"
    echo ""
    read -r -p "Press Enter to start rclone config..."
    rclone config
    if ! rclone listremotes 2>/dev/null | grep -q "^${REMOTE_NAME}:"; then
        err "Remote '${REMOTE_NAME}' not found after config. Re-run setup when ready."
    fi
    ok "Google Drive remote configured"
fi

# ── Step 3: Create mount point ────────────────────────────────────────────────
echo ""
mkdir -p "$MOUNT_POINT"
ok "Mount point ready: $MOUNT_POINT"

# ── Step 4: Install systemd user service ──────────────────────────────────────
echo ""
mkdir -p "$(dirname "$SERVICE_FILE")"

cat > "$SERVICE_FILE" << EOF
[Unit]
Description=Google Drive (rclone FUSE mount)
After=network-online.target
Wants=network-online.target

[Service]
Type=notify
ExecStartPre=/bin/mkdir -p %h/GoogleDrive
ExecStart=rclone mount ${REMOTE_NAME}: %h/GoogleDrive \\
    --vfs-cache-mode full \\
    --vfs-cache-max-size ${CACHE_SIZE} \\
    --vfs-cache-max-age 24h \\
    --dir-cache-time 30m \\
    --poll-interval 15s \\
    --allow-other \\
    --log-level INFO
ExecStop=/bin/fusermount3 -u %h/GoogleDrive
Restart=on-failure
RestartSec=5s

[Install]
WantedBy=default.target
EOF

systemctl --user daemon-reload
systemctl --user enable "$SERVICE_NAME"
ok "systemd user service installed and enabled"

# ── Step 5: Start the mount ───────────────────────────────────────────────────
echo ""
if systemctl --user is-active "$SERVICE_NAME" &>/dev/null; then
    info "Service already running — restarting to apply any changes..."
    systemctl --user restart "$SERVICE_NAME"
else
    info "Starting Google Drive mount..."
    systemctl --user start "$SERVICE_NAME"
fi

# Wait for mount to be ready
for i in {1..10}; do
    if mountpoint -q "$MOUNT_POINT" 2>/dev/null; then
        ok "Google Drive mounted at $MOUNT_POINT"
        break
    fi
    sleep 1
done
if ! mountpoint -q "$MOUNT_POINT" 2>/dev/null; then
    warn "Mount not confirmed yet — may still be connecting"
    info "Check status: systemctl --user status $SERVICE_NAME"
fi

# ── Step 6: Grant Flatpak app access ─────────────────────────────────────────
echo ""
echo "──────────────────────────────────────────────────────────────"
echo "  Flatpak App Access"
echo "──────────────────────────────────────────────────────────────"
echo ""

if command -v flatpak &>/dev/null; then
    # Common apps that benefit from Google Drive access
    declare -A FLATPAK_APPS=(
        ["OBS Studio"]="com.obsproject.Studio"
        ["GIMP"]="org.gimp.GIMP"
        ["Kdenlive"]="org.kde.kdenlive"
        ["VLC"]="org.videolan.VLC"
        ["Inkscape"]="org.inkscape.Inkscape"
    )
    granted=0
    for name in "${!FLATPAK_APPS[@]}"; do
        id="${FLATPAK_APPS[$name]}"
        if flatpak list 2>/dev/null | grep -q "^${id}[[:space:]]"; then
            flatpak override --user --filesystem="$MOUNT_POINT" "$id" 2>/dev/null && \
                ok "$name granted access to $MOUNT_POINT" || true
            granted=$((granted + 1))
        fi
    done
    if [[ $granted -eq 0 ]]; then
        info "No known Flatpak apps detected — skipping overrides"
        info "To grant access manually: flatpak override --user --filesystem=$MOUNT_POINT <app-id>"
    fi
else
    info "Flatpak not installed — skipping app overrides"
fi

# ── Summary ───────────────────────────────────────────────────────────────────
echo ""
echo "══════════════════════════════════════════════════════════════"
echo "  Done"
echo "══════════════════════════════════════════════════════════════"
echo ""
echo "  Mount point:  $MOUNT_POINT"
echo "  Auto-mounts:  on login (systemd user service)"
echo "  Cache size:   $CACHE_SIZE (in ~/.cache/rclone/)"
echo ""
info "Useful commands:"
echo "    systemctl --user status $SERVICE_NAME    # check status"
echo "    systemctl --user restart $SERVICE_NAME   # remount"
echo "    rclone config reconnect ${REMOTE_NAME}:  # re-auth if token expires"
echo "    ./setup.sh --uninstall                    # remove everything"
echo ""
