#!/usr/bin/env bash
set -euo pipefail
ROOT="$HOME/Program/Strata"
NANO="$ROOT/model/nemochonk-data/models/nemochonk/NemoChonk-Nano-95B-A7B-Compact.strata"
finish() { code=$?; if ((code)); then echo "Strata: операция не завершилась ($code)." >&2; if [[ -t 0 ]]; then read -r -p 'Нажмите Enter...' || true; fi; fi; }
trap finish EXIT
exec 9>"${XDG_RUNTIME_DIR:?Рабочий пользовательский сеанс не найден}/strata-model-switch.lock"
flock -n 9 || { echo 'Дождитесь завершения переключения Strata.'; exit 1; }
stop_unit() {
  local load active
  load=$(systemctl --user show "$1" -p LoadState --value 2>/dev/null || true)
  [[ "$load" == loaded ]] || return 0
  active=$(systemctl --user show "$1" -p ActiveState --value)
  if [[ "$active" != inactive && "$active" != failed ]]; then systemctl --user stop "$1"; fi
  active=$(systemctl --user show "$1" -p ActiveState --value)
  [[ "$active" == inactive || "$active" == failed ]]
}
case "${1:-}" in
  stop)
    stop_unit strata-nano.service
    stop_unit strata-qwen4.service
    echo 'Обе модели Strata остановлены.'; exit 0;;
  qwen4) unit=strata-qwen4.service; other=strata-nano.service; match='qwen4';;
  nano)
    if [[ ! -f "$NANO" ]] || [[ $(stat -c %s "$NANO") != 38153666560 ]]; then
      echo 'Mistral Nano Compact пока загружается. Дождитесь окончания и проверки SHA256.'
      if [[ -f "$NANO.part" ]]; then du -h "$NANO.part"; fi; exit 1
    fi
    unit=strata-nano.service; other=strata-qwen4.service; match='nemochonk|mistral';;
  *) echo 'Используйте qwen4, nano или stop.' >&2; exit 2;;
esac
if [[ -f "$ROOT/local/components/.updates/update.lock" ]] && ! flock -n "$ROOT/local/components/.updates/update.lock" true; then echo 'Strata обновляется. Повторите запуск после завершения обновления.'; exit 1; fi
[[ $(systemctl --user show "$unit" -p LoadState --value 2>/dev/null || true) == loaded ]] || { echo 'Профиль модели ещё готовится.'; exit 1; }
stop_unit "$other"
if ! systemctl --user is-active --quiet "$unit"; then
  if ss -H -ltn 'sport = :8080' | grep -q .; then echo 'Порт 8080 уже занят другим процессом. Ничего постороннего не останавливаю.'; exit 1; fi
  systemctl --user start "$unit"
fi
for ((i=0;i<180;i++)); do
  if curl -fsS --max-time 2 http://127.0.0.1:8080/v1/models 2>/dev/null | python3 -c 'import json,re,sys; sys.exit(not any(re.search(sys.argv[1],str(x.get("id","")),re.I) for x in json.load(sys.stdin).get("data",[])))' "$match" 2>/dev/null; then
    echo 'Модель доступна на http://127.0.0.1:8080/';
    if [[ ${2:-} != --no-open ]]; then xdg-open http://127.0.0.1:8080/ >/dev/null 2>&1 || true; fi
    exit 0
  fi
  sleep 1
done
echo 'Сервер не подтвердил готовность нужной модели.' >&2; exit 1
