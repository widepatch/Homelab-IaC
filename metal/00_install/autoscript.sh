# Das ist das Skript was in das Image `homelab-installer.iso` eingebunden ist 
#!/bin/bash
set -euo pipefail

# ==========================================
# VARIABLEN
# ==========================================
REPO_URL="git@github.com:widepatch/homelab-install-setup.git"
CLONE_DIR="$HOME/homelab-install-setup"
KEY_FILE="$HOME/.ssh/homelab-install-setup"
# Privater Deploy-Key liegt NEBEN diesem Skript (Datei "deploy_key", ungetrackt,
# siehe .gitignore) und wird NICHT eingebettet – Key-Material gehört nicht ins
# Repo. Für einen ISO-(Neu-)Bau via FAIme muss die Datei mit ins Image bzw. der
# Key vor dem Bau lokal eingesetzt werden.
KEY_SRC="$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)/deploy_key"
if [ ! -f "$KEY_SRC" ]; then
    echo "FEHLER: Deploy-Key fehlt: $KEY_SRC"
    echo "        (privater Key, ungetrackt – siehe Kopf dieses Skripts)"
    exit 1
fi
KEY_CONTENT="$(cat "$KEY_SRC")"

# ==========================================
# 1. WARTEN BIS INTERNET DA IST
# ==========================================
echo "Warte auf Internetverbindung..."
until ping -c1 -W 2 1.1.1.1 >/dev/null 2>&1; do
    sleep 2
done
echo "Internet verfügbar."

# ==========================================
# 2. DEPLOY-KEY HINTERLEGEN
# ==========================================
mkdir -p "$HOME/.ssh"
chmod 700 "$HOME/.ssh"
printf '%s\n' "$KEY_CONTENT" > "$KEY_FILE"
chmod 600 "$KEY_FILE"

# SSH nutzt den Deploy-Key nur für github.com (kein Fallback auf andere Keys)
cat > "$HOME/.ssh/config" << EOF
Host github.com
    HostName github.com
    User git
    IdentityFile $KEY_FILE
    IdentitiesOnly yes
EOF
chmod 600 "$HOME/.ssh/config"

# github.com einmalig als bekannten Host akzeptieren (Klone laufen sonst mit ask).
ssh-keyscan -H github.com >> "$HOME/.ssh/known_hosts" 2>/dev/null || true

# ==========================================
# 3. REPO KLONEN
# ==========================================
if [ ! -d "$CLONE_DIR" ]; then
    echo "Klone $REPO_URL ..."
    git clone "$REPO_URL" "$CLONE_DIR"
else
    echo "Repo existiert bereits – aktualisiere..."
    git -C "$CLONE_DIR" pull
fi
echo "Clone abgeschlossen: $CLONE_DIR"

# ==========================================
# 4. SSH-SERVER STARTEN
# ==========================================
echo "Starte SSH-Server..."
if command -v systemctl >/dev/null 2>&1; then
    systemctl start ssh 2>/dev/null || systemctl start sshd 2>/dev/null || true
else
    service ssh start 2>/dev/null || service sshd start 2>/dev/null || true
fi
echo "Fertig."
