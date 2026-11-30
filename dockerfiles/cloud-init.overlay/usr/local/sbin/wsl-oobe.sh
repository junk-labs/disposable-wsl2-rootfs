#!/bin/bash
set -e

# 1. Windows側に .cloud-init がある場合は尊重してスキップ（DataSourceWSL に任せる）
if command -v cmd.exe >/dev/null 2>&1 && command -v wslpath >/dev/null 2>&1; then
    WIN_PROFILE=$(cmd.exe /c "echo %USERPROFILE%" 2>/dev/null | tr -d '\r')
    WSL_CLOUD_INIT_DIR="$(wslpath "$WIN_PROFILE")/.cloud-init"
    if [ -d "$WSL_CLOUD_INIT_DIR" ] && [ -n "$(ls -A "$WSL_CLOUD_INIT_DIR" 2>/dev/null)" ]; then
        echo "Detected existing configuration in %USERPROFILE%\.cloud-init. Applying via DataSourceWSL..."
        exit 0
    fi
fi

# 3. NoCloud シードを偽造して cloud-init にバトンタッチ
echo "No .cloud-init found on Windows host. Initializing default user (dev)..."
SEED_DIR="/var/lib/cloud/seed/nocloud"
mkdir -p "$SEED_DIR"

cat <<EOT > "$SEED_DIR/meta-data"
instance-id: wsl-local-$(date +%s)
EOT

cat <<EOT > "$SEED_DIR/user-data"
#cloud-config
users:
  - default
final_message: |
  ====================================================================
  Default user 'dev' has no password (NOPASSWD sudo).
  If you need a password, please set one with: sudo passwd dev
  ====================================================================
EOT

echo "Setup complete!"