#!/bin/bash
# Instala layoutosx en este Mac. Se puede correr varias veces sin problema.
set -euo pipefail
cd "$(dirname "$0")"
export PATH="/opt/homebrew/bin:/usr/local/bin:$PATH"

CONFIG_DIR="$HOME/.config/layoutosx"
BIN_DIR="$HOME/.local/bin"
HS_DIR="$HOME/.hammerspoon"

if ! command -v brew >/dev/null 2>&1; then
  echo "Necesitas Homebrew: https://brew.sh" >&2; exit 1
fi
command -v displayplacer >/dev/null 2>&1 || { echo "Instalando displayplacer..."; brew install displayplacer; }
[ -d "/Applications/Hammerspoon.app" ] || { echo "Instalando Hammerspoon..."; brew install --cask hammerspoon; }

mkdir -p "$BIN_DIR" "$CONFIG_DIR/profiles" "$HS_DIR"
install -m 755 bin/layoutosx "$BIN_DIR/layoutosx"
install -m 644 hammerspoon/layoutosx.lua hammerspoon/layoutosx-ui.html "$HS_DIR/"

if [ ! -s "$CONFIG_DIR/token" ]; then
  LC_ALL=C tr -dc 'A-Za-z0-9' < /dev/urandom | head -c 24 > "$CONFIG_DIR/token"
  chmod 600 "$CONFIG_DIR/token"
fi

# Hammerspoon puede usar otro archivo de configuración si el usuario lo cambió.
INIT="$(defaults read org.hammerspoon.Hammerspoon MJConfigFile 2>/dev/null || true)"
INIT="${INIT/#\~/$HOME}"
[ -n "$INIT" ] || INIT="$HS_DIR/init.lua"
mkdir -p "$(dirname "$INIT")"
if [ "$(dirname "$INIT")" != "$HS_DIR" ]; then
  install -m 644 hammerspoon/layoutosx.lua hammerspoon/layoutosx-ui.html "$(dirname "$INIT")/"
fi
touch "$INIT"
if ! grep -q 'require("layoutosx")' "$INIT"; then
  cat hammerspoon/init.example.lua >> "$INIT"
fi
if grep -q 'require("layoutosx")' "$INIT"; then
  echo "Configuración de Hammerspoon lista en $INIT"
else
  echo "No pude escribir $INIT. Copia hammerspoon/init.example.lua ahí a mano." >&2
  exit 1
fi

echo
echo "Listo. Pasos siguientes:"
echo "  1. Abre Hammerspoon y dale permiso de Accesibilidad cuando lo pida."
echo "  2. Acomoda tus pantallas en Ajustes del Sistema y corre: layoutosx save stand"
echo "  3. Acomódalas en la otra posición y corre:               layoutosx save mesa"
echo "  4. Recarga Hammerspoon (menú > Reload Config)."
echo "  5. Para ver y editar perfiles: ícono de LayoutOsx en la barra de menú > Abrir panel de perfiles…"
case ":$PATH:" in *":$BIN_DIR:"*) ;; *) echo "  Nota: agrega $BIN_DIR a tu PATH (ej. en ~/.zshrc) para usar 'layoutosx' en la terminal.";; esac
echo "Token para el teléfono: $(cat "$CONFIG_DIR/token")"
