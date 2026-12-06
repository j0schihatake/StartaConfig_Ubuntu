#!/usr/bin/env bash
# Installs an on-demand user service; does not enable boot-time model loading.
set -euo pipefail
ROOT=$(cd -- "$(dirname -- "$0")/.." && pwd)
UNIT="$HOME/.config/systemd/user/strata-qwen4.service"
WRAPPER="$HOME/.local/bin/strata-qwen4-start.sh"
DESKTOP=$(xdg-user-dir DESKTOP 2>/dev/null || echo "$HOME/Desktop")
SHORTCUT="$DESKTOP/strata-qwen4.desktop"
OLD_WRAPPER="$HOME/.local/bin/strata-start.sh"
OLD_BACKUP="$HOME/.local/bin/strata-start.sh.before-qwen4"
if [[ ${1:-} == --off ]]; then
  systemctl --user stop strata-qwen4.service || true
  rm -f -- "$UNIT" "$WRAPPER" "$SHORTCUT"
  if [[ -f "$OLD_BACKUP" && -f "$OLD_WRAPPER" ]] && cmp -s "$OLD_WRAPPER" "$ROOT/local/strata-start.sh"; then
    cp -p -- "$OLD_BACKUP" "$OLD_WRAPPER"
    rm -f -- "$OLD_BACKUP"
    echo "Восстановлен прежний скрипт запуска Strata: $OLD_WRAPPER"
  fi
  systemctl --user daemon-reload
  echo 'Удалены ярлык и пользовательская служба Qwen4. Модель и конфиги сохранены.'
  exit 0
fi
[[ $# == 0 ]] || { echo "Использование: bash $0 [--off]" >&2;exit 1; }
[[ -f "$ROOT/local/strata-qwen4-iq4_xs.json" && -x "$ROOT/local/terminal/bin/strata" ]] || {
  echo 'Сначала необходимо подготовить и проверить профиль Qwen4.' >&2;exit 1;
}
mkdir -p -- "$(dirname -- "$UNIT")" "$(dirname -- "$WRAPPER")" "$DESKTOP"
cat > "$UNIT" <<EOF
[Unit]
Description=Strata Qwen4 IQ4_XS (unload after 5 minutes idle)
After=network.target

[Service]
Type=simple
Environment="STRATA_COMPONENTS_DIR=$ROOT/local/components"
WorkingDirectory=$ROOT/local
ExecStart="$ROOT/local/terminal/bin/strata" serve --profile "$ROOT/local/strata-qwen4-iq4_xs.json"
Restart=on-failure
RestartSec=15
TimeoutStopSec=90
EOF
printf '#!/usr/bin/env bash\nexec bash %q "$@"\n' "$ROOT/tools/start-strata-qwen4.sh" > "$WRAPPER"
cat > "$SHORTCUT" <<EOF
[Desktop Entry]
Type=Application
Name=Strata (Qwen4 IQ4_XS)
Comment=Qwen4 на SSD; выгрузка через 5 минут простоя
Exec=/usr/bin/gnome-terminal --title=Qwen4 -- "$WRAPPER"
Icon=utilities-terminal
Terminal=false
Categories=Development;
StartupNotify=false
EOF
chmod 644 "$UNIT"
chmod 755 "$WRAPPER" "$SHORTCUT"
# Only replace the known original or the same managed launcher; keep custom launchers.
if [[ -f "$OLD_WRAPPER" ]]; then
  old_sha=$(sha256sum "$OLD_WRAPPER" | cut -d ' ' -f1)
  if [[ "$old_sha" == cfae8acfb6b77dda3cf36eae4f68387cfe7d5968d36675df3329635cee084261 ]] || cmp -s "$OLD_WRAPPER" "$ROOT/local/strata-start.sh"; then
    [[ -f "$OLD_BACKUP" ]] || cp -p -- "$OLD_WRAPPER" "$OLD_BACKUP"
    install -m 755 "$ROOT/local/strata-start.sh" "$OLD_WRAPPER"
    echo "Обновлено переключение моделей: $OLD_WRAPPER; копия: $OLD_BACKUP"
  else
    echo "Пользовательский скрипт $OLD_WRAPPER отличается; оставлен без изменений."
  fi
fi
systemctl --user daemon-reload
if command -v gio >/dev/null; then gio set "$SHORTCUT" metadata::trusted true 2>/dev/null || true;fi
echo "Создан ярлык: $SHORTCUT"
echo "Создана служба: $UNIT (запускается ярлыком, автозапуск не включён)"
echo "Откат: bash $ROOT/tools/install-qwen4-shortcut.sh --off"
