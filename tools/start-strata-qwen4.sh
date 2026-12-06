#!/usr/bin/env bash
# Launch the separately validated Qwen4 profile from its desktop shortcut.
set -euo pipefail
ROOT=$(cd -- "$(dirname -- "$0")/.." && pwd)
URL=http://127.0.0.1:8081
finish() {
  status=$?
  if (( status != 0 )); then
    echo "Не удалось запустить Qwen4. Журнал: journalctl --user -u strata-qwen4 -n 40"
    if [[ -t 0 ]]; then read -r -n1 -s -p 'Нажмите любую клавишу...' || true; echo; fi
  fi
}
trap finish EXIT
[[ -f "$ROOT/local/strata-qwen4-iq4_xs.json" ]] || { echo 'Профиль Qwen4 ещё не подготовлен.' >&2; exit 1; }
# Selecting Qwen4 releases the other model's GPU memory; its system service stays up.
if health=$(curl -fsS --max-time 3 http://127.0.0.1:8080/health 2>/dev/null); then
  if python3 -c 'import json,sys; sys.exit(0 if json.load(sys.stdin).get("loaded") else 1)' <<< "$health"; then
    echo 'Выгружаю другую модель Strata из памяти перед запуском Qwen4...'
    curl -fsS --max-time 120 -X POST 'http://127.0.0.1:8080/unload?wait=1' -H 'Content-Type: application/json' -d '{}'
    echo
  fi
fi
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
echo "Готово: $URL/"
if [[ ${1:-} != --no-open ]]; then xdg-open "$URL/" >/dev/null 2>&1 || true;fi
