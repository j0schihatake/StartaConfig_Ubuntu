#!/usr/bin/env bash
# Ярлык Strata: поднять системную службу по требованию и открыть интерфейс.
#
# Устанавливается в ~/.local/bin/strata-start.sh и запускается из
# ~/Desktop/strata.desktop в окне gnome-terminal, поэтому видно прогресс,
# запрос пароля и ошибки.
#
# Почему не pkexec: в этой системе polkit отвечает на запросы pkexec отказом
# без диалога («Error executing command as another user: Not authorized»),
# из-за чего прежний ярлык молча ничего не делал. sudo из терминала работает
# штатно: служба остаётся системной, менять её может только администратор.
set -u

SERVICE=${STRATA_SERVICE:-strata.service}
URL=${STRATA_URL:-http://127.0.0.1:8080/}
HEALTH=${URL}health

say() { printf '%s\n' "$*"; }
pause() { if [ -t 0 ]; then read -r -n1 -s -p "Нажмите любую клавишу, чтобы закрыть окно..."; fi; echo; }
notify() { command -v notify-send >/dev/null 2>&1 && notify-send -a Strata "$1" "${2:-}" >/dev/null 2>&1; }

# 1. Уже запущена — сразу открываем интерфейс, пароль не нужен.
if systemctl is-active --quiet "$SERVICE"; then
  say "Служба Strata уже работает."
  xdg-open "$URL" >/dev/null 2>&1 || true
  exit 0
fi

# 2. Запуск. Сначала без пароля (если админ один раз настроил NOPASSWD-правило
#    для этой службы), иначе sudo спросит пароль прямо в этом окне.
say "Запускаю службу Strata (системная служба: нужен пароль администратора)..."
say
if ! sudo -n systemctl start "$SERVICE" 2>/dev/null; then
  sudo systemctl start "$SERVICE"
fi

if [ $? -ne 0 ]; then
  say
  say "Не удалось запустить службу $SERVICE."
  say "Если пароль не подошёл или ввод отменён — запустите ярлык ещё раз."
  say
  say "Последние строки журнала:"
  journalctl -u "$SERVICE" -n 30 --no-pager 2>/dev/null || true
  notify "Strata не запустилась" "journalctl -u strata -n 50"
  pause
  exit 1
fi

# 3. Ждём, пока сервер начнёт отвечать (модель грузится лениво, при первом запросе).
printf 'Ожидаю ответ сервера'
ready=0
for _ in $(seq 90); do
  if curl -fs -o /dev/null --max-time 2 "$HEALTH"; then ready=1; break; fi
  printf '.'
  sleep 1
done
echo

if [ "$ready" -eq 1 ]; then
  say "Готово: $URL"
  xdg-open "$URL" >/dev/null 2>&1 || true
  exit 0
fi

say "Служба запущена, но $HEALTH не отвечает."
say "Последние строки журнала:"
journalctl -u "$SERVICE" -n 30 --no-pager 2>/dev/null || true
notify "Strata не отвечает" "journalctl -u strata -n 50"
pause
exit 1
