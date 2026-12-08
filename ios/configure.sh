#!/bin/bash
# Prepara la app de iPhone: escribe la dirección del Mac y el token, y genera el proyecto de Xcode.
# Uso: ./configure.sh [TEAM_ID]
#   TEAM_ID es opcional: si no lo pasas, eliges tu equipo en Xcode (Signing & Capabilities).
set -euo pipefail
cd "$(dirname "$0")"
export PATH="/opt/homebrew/bin:/usr/local/bin:$PATH"

TOKEN_FILE="$HOME/.config/layoutosx/token"
[ -s "$TOKEN_FILE" ] || { echo "Falta $TOKEN_FILE: corre primero ../install.sh" >&2; exit 1; }
TOKEN="$(tr -d '[:space:]' < "$TOKEN_FILE")"

# El nombre Bonjour del Mac (ej. macbook-pro-de-cristian.local) no cambia aunque cambie la IP.
HOST="${LAYOUTOSX_HOST:-$(scutil --get LocalHostName).local}"
PORT="${LAYOUTOSX_PORT:-8765}"
TEAM_ID="${1:-${TEAM_ID:-}}"
BUNDLE_ID_PREFIX="${BUNDLE_ID_PREFIX:-com.cristianlabadie}"

cat > Shared/Config.swift <<EOF
// Generado por ios/configure.sh. No lo subas al repo (contiene el token).
enum Config {
    static let baseURL = "http://$HOST:$PORT"
    static let token = "$TOKEN"
}
EOF

cat > Local.xcconfig <<EOF
// Generado por ios/configure.sh.
DEVELOPMENT_TEAM = $TEAM_ID
BUNDLE_ID_PREFIX = $BUNDLE_ID_PREFIX
EOF

command -v xcodegen >/dev/null 2>&1 || { echo "Instalando XcodeGen..."; brew install xcodegen; }
xcodegen generate --quiet

echo "Listo. Mac: http://$HOST:$PORT"
if [ -z "${NO_OPEN:-}" ]; then
  echo "Abriendo Xcode: conecta tu iPhone, elige el esquema LayoutOsx y tu iPhone, y dale ▶︎."
  open LayoutOsx.xcodeproj
fi
