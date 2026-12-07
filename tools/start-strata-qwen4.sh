#!/usr/bin/env bash
# Launch the separately validated Qwen4 profile from its desktop shortcut.
set -euo pipefail
ROOT=$(cd -- "$(dirname -- "$0")/.." && pwd)
URL=http://127.0.0.1:8080
source "$ROOT/tools/strata-services.sh"
finish() {
  status=$?
  if (( status != 0 )); then
    echo "Не удалось запустить Qwen4. Журнал: journalctl --user -u strata-qwen4 -n 40"
    if [[ -t 0 ]]; then read -r -n1 -s -p 'Нажмите любую клавишу...' || true; echo; fi
  fi
}
trap finish EXIT
[[ -f "$ROOT/local/strata-qwen4-iq4_xs.json" ]] || { echo 'Профиль Qwen4 ещё не подготовлен.' >&2; exit 1; }
# Stop the old listener as well as its model: Javader always uses port 8080.
strata_lock
strata_stop_iq2
echo 'Запускаю Qwen4 IQ4_XS...'
systemctl --user start strata-qwen4.service
ready=0
for ((attempt=0;attempt<60;attempt++)); do
  if curl -fsS --max-time 2 "$URL/health" 2>/dev/null | python3 -c 'import json,sys; sys.exit(0 if "qwen4" in json.load(sys.stdin).get("model", "").lower() else 1)' 2>/dev/null; then ready=1;break;fi
  sleep 1
done
(( ready == 1 )) || { echo 'Сервер Qwen4 не ответил.' >&2; exit 1; }
echo 'Загружаю модель; после пяти минут простоя она выгрузится автоматически.'
curl -fsS --max-time 600 -X POST "$URL/load" -H 'Content-Type: application/json' -d '{}'
echo
curl -fsS --max-time 5 "$URL/health" | python3 -c 'import json,sys; sys.exit(0 if json.load(sys.stdin).get("loaded") else 1)'
curl -fsS --max-time 5 "$URL/v1/models" | python3 -c 'import json,sys; sys.exit(0 if any(m.get("id")=="qwen4-35b-a3b-ud-iq4_xs" for m in json.load(sys.stdin).get("data", [])) else 1)'
echo "Готово: Qwen4, $URL/ (Javader: strata)"
flock -u 9
exec 9>&-
if [[ ${1:-} != --no-open ]]; then xdg-open "$URL/" >/dev/null 2>&1 || true;fi
