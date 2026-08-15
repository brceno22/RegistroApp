#!/bin/zsh
set -euo pipefail

ROOT="$(cd "$(dirname "$0")" && pwd)"
LABEL="local.notifapi"
PLIST_DST="$HOME/Library/LaunchAgents/${LABEL}.plist"
PYTHON="$ROOT/.venv/bin/python"
UID_NUM="$(id -u)"
DOMAIN="gui/${UID_NUM}"
LOG="$HOME/Library/Logs/notif-api.log"

echo "==> notif-api en $ROOT"

if [[ ! -x "$PYTHON" ]]; then
  echo "==> Creando .venv"
  python3 -m venv "$ROOT/.venv"
fi

echo "==> Dependencias"
"$PYTHON" -m pip install -q --upgrade pip
"$PYTHON" -m pip install -q -r "$ROOT/requirements.txt"

mkdir -p "$HOME/Library/LaunchAgents" "$HOME/Library/Logs" \
  "$HOME/Library/Application Support/Registro"

# La app Registro lee esta ruta para rearrancar la API si hace falta.
printf '%s\n' "$ROOT" > "$HOME/Library/Application Support/Registro/api-root"

cat > "$PLIST_DST" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
	<key>Label</key>
	<string>${LABEL}</string>
	<key>RunAtLoad</key>
	<true/>
	<key>KeepAlive</key>
	<true/>
	<key>WorkingDirectory</key>
	<string>${ROOT}</string>
	<key>ProgramArguments</key>
	<array>
		<string>${PYTHON}</string>
		<string>-m</string>
		<string>app</string>
	</array>
	<key>StandardOutPath</key>
	<string>${LOG}</string>
	<key>StandardErrorPath</key>
	<string>${LOG}</string>
</dict>
</plist>
EOF

if launchctl print "$DOMAIN/$LABEL" >/dev/null 2>&1; then
  echo "==> Agent ya cargado, kickstart"
  launchctl kickstart -k "$DOMAIN/$LABEL"
else
  echo "==> bootstrap LaunchAgent"
  launchctl bootstrap "$DOMAIN" "$PLIST_DST"
fi

sleep 1
echo "==> Health"
if curl -sS "http://127.0.0.1:8787/health"; then
  echo
else
  echo "La API no respondió todavía. Revisá $LOG"
fi

echo
echo "==> Acceso completo al disco"
echo "Ajustes del Sistema → Privacidad y seguridad → Acceso completo al disco"
echo "Activá este Python (es el que lee el Centro de notificaciones):"
echo "  $PYTHON"
echo "Si Registro levantó la API a mano, activá también Registro.app"
echo "Log: $LOG"
