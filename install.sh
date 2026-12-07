#!/bin/bash
# Instala Polski en este equipo (sirve igual en el sobremesa y en el portátil).
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
plugin_dir="$HOME/.config/omarchy/plugins/zezenta.polski"

chmod +x "$here/polski"
mkdir -p "$HOME/.local/bin"
ln -sf "$here/polski" "$HOME/.local/bin/polski"

# Omarchy no admite enlaces simbólicos dentro de los plugins: se copia.
mkdir -p "$plugin_dir"
cp -r "$here/plugin/." "$plugin_dir/"
omarchy plugin validate "$plugin_dir"

omarchy bar put zezenta.polski --section right || true

bindings="$HOME/.config/hypr/bindings.lua"
if [[ -f $bindings ]] && ! grep -q "polski rec toggle" "$bindings"; then
  cp "$bindings" "$bindings.bak.$(date +%s)"
  cat >>"$bindings" <<LUA

-- Polski (aprender polaco): responder en voz alta al mini-reto (pulsa para grabar, otra vez para terminar)
o.bind("SUPER + ALT + P", "Polski: responder en voz alta", "$HOME/.local/bin/polski rec toggle")
LUA
  hyprctl reload >/dev/null && hyprctl configerrors
fi

mode=$(polski status | python3 -c 'import json,sys; print(json.load(sys.stdin)["mode"])')
echo "Polski instalado. Modo en este equipo: $mode"
[[ -f $here/.env ]] || echo "Falta la clave: cp $here/.env.example $here/.env y pon tu OPENAI_API_KEY"
