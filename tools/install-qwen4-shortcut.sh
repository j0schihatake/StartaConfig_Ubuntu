#!/usr/bin/env bash
# Installs an on-demand user service; does not enable boot-time model loading.
set -euo pipefail
ROOT=$(cd -- "$(dirname -- "$0")/.." && pwd)
UNIT="$HOME/.config/systemd/user/strata-qwen4.service"
WRAPPER="$HOME/.local/bin/strata-qwen4-start.sh"
DESKTOP=$(xdg-user-dir DESKTOP 2>/dev/null || echo "$HOME/Desktop")
SHORTCUT="$DESKTOP/strata-qwen4.desktop"
STOP_WRAPPER="$HOME/.local/bin/strata-stop.sh"
STOP_SHORTCUT="$DESKTOP/strata-stop.desktop"
OLD_WRAPPER="$HOME/.local/bin/strata-start.sh"
OLD_BACKUP="$HOME/.local/bin/strata-start.sh.before-qwen4"
if [[ ${1:-} == --off ]]; then
  systemctl --user stop strata-qwen4.service || true
  rm -f -- "$UNIT" "$WRAPPER" "$SHORTCUT" "$STOP_WRAPPER" "$STOP_SHORTCUT"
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
printf '#!/usr/bin/env bash\nexec bash %q "$@"\n' "$ROOT/tools/stop-strata.sh" > "$STOP_WRAPPER"
cat > "$STOP_SHORTCUT" <<EOF
[Desktop Entry]
Type=Application
Name=Остановить Strata
Comment=Остановить службы IQ2_XS и Qwen4 и освободить память
Exec=/usr/bin/gnome-terminal --title=Strata -- "$STOP_WRAPPER"
Icon=process-stop
Terminal=false
Categories=Development;
StartupNotify=false
EOF
chmod 755 "$STOP_WRAPPER" "$STOP_SHORTCUT"
chmod 644 "$UNIT"
chmod 755 "$WRAPPER" "$SHORTCUT"
# Only replace the known original or the same managed launcher; keep custom launchers.
if [[ -f "$OLD_WRAPPER" ]]; then
  old_sha=$(sha256sum "$OLD_WRAPPER" | cut -d ' ' -f1)
  if [[ "$old_sha" == 4ae067b3a139220d797d126ddb78c144e26b8201ccf1ecf7c183c928d7d4305d || "$old_sha" == cfae8acfb6b77dda3cf36eae4f68387cfe7d5968d36675df3329635cee084261 ]] || [[ "$old_sha" == b124a7947d9b67dfb236eebe84810d2b59b2f8f7d914e3728362ff957121c63b ]] || cmp -s "$OLD_WRAPPER" "$ROOT/local/strata-start.sh"; then
    [[ -f "$OLD_BACKUP" ]] || cp -p -- "$OLD_WRAPPER" "$OLD_BACKUP"
    # Pin the actual checkout path for installed copies outside this repository.
    python3 - "$ROOT/local/strata-start.sh" "$OLD_WRAPPER" "$ROOT" <<'PYINSTALL'
import pathlib, shlex, sys
src, dest, root = sys.argv[1:]
s = pathlib.Path(src).read_text().replace('/home/j0schi/Program/Strata}', shlex.quote(root) + '}')
pathlib.Path(dest).write_text(s)
PYINSTALL
    chmod 755 "$OLD_WRAPPER"
    echo "Обновлено переключение моделей: $OLD_WRAPPER; копия: $OLD_BACKUP"
  else
    echo "Пользовательский скрипт $OLD_WRAPPER отличается; оставлен без изменений."
  fi
fi
systemctl --user daemon-reload
if command -v gio >/dev/null; then
  gio set "$SHORTCUT" metadata::trusted true 2>/dev/null || true
  gio set "$STOP_SHORTCUT" metadata::trusted true 2>/dev/null || true
fi
echo "Созданы ярлыки: $SHORTCUT; $STOP_SHORTCUT"
echo "Создана служба: $UNIT (запускается ярлыком, автозапуск не включён)"
echo "Откат: bash $ROOT/tools/install-qwen4-shortcut.sh --off"
