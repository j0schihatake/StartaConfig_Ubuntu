#!/usr/bin/env bash
# Установка ярлыка Strata на рабочий стол.
#
#   bash /home/j0schi/Program/Strata/local/install-shortcut.sh
#
# Копирует strata-start.sh в ~/.local/bin и перезаписывает ~/Desktop/strata.desktop
# так, чтобы запуск шёл в окне терминала через sudo. Root не нужен: меняются
# только файлы в домашнем каталоге пользователя.
set -euo pipefail

HERE=$(cd -- "$(dirname -- "$0")" && pwd -P)
BIN_DIR=$HOME/.local/bin
DEST_SCRIPT=$BIN_DIR/strata-start.sh

DESKTOP_DIR=$(xdg-user-dir DESKTOP 2>/dev/null || true)
[ -n "${DESKTOP_DIR:-}" ] || DESKTOP_DIR=$HOME/Desktop
TARGET=$DESKTOP_DIR/strata.desktop

TERM_BIN=/usr/bin/gnome-terminal
if [ ! -x "$TERM_BIN" ]; then
  TERM_BIN=$(command -v x-terminal-emulator || command -v gnome-terminal || true)
fi
if [ -z "$TERM_BIN" ] || [ ! -x "$TERM_BIN" ]; then
  echo "Не найден эмулятор терминала (gnome-terminal / x-terminal-emulator)." >&2
  exit 1
fi

install -D -m 755 "$HERE/strata-start.sh" "$DEST_SCRIPT"

BACKUP=$DESKTOP_DIR/.strata.desktop.bak
[ -f "$TARGET" ] && cp -f "$TARGET" "$BACKUP"

cat > "$TARGET" <<EOF
[Desktop Entry]
Type=Application
Name=Strata (Qwen3.8 IQ2_XS)
Comment=Локальный сервис Strata: запуск по требованию
Exec=$TERM_BIN --title=Strata -- $DEST_SCRIPT
Icon=utilities-terminal
Terminal=false
Categories=Development;
StartupNotify=false
EOF

chmod 755 "$TARGET"
gio set "$TARGET" metadata::trusted true 2>/dev/null || true

if command -v desktop-file-validate >/dev/null 2>&1; then
  desktop-file-validate "$TARGET" || true
fi

echo "Скрипт запуска: $DEST_SCRIPT"
echo "Ярлык:          $TARGET"
if [ -f "$BACKUP" ]; then
  echo "Резервная копия старого ярлыка: $BACKUP"
fi
echo
echo "Проверить сейчас: двойной щелчок по «Strata (Qwen3.8 IQ2_XS)» на рабочем столе."
