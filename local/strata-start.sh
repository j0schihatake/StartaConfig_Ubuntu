#!/usr/bin/env bash
# Installed by install-qwen4-shortcut.sh; root override is useful after relocation.
set -euo pipefail
ROOT=${STRATA_ROOT:-/home/j0schi/Program/Strata}
URL=http://127.0.0.1:8080
source "$ROOT/tools/strata-services.sh"
finish() {
  local status=$?
  if (( status != 0 )); then
    echo 'Не удалось запустить IQ2_XS. Журнал: journalctl -u strata -n 40'
    if [[ -t 0 ]]; then read -r -n1 -s -p 'Нажмите любую клавишу...' || true; echo; fi
  fi
}
trap finish EXIT
strata_lock
# A single endpoint lets Javader discover whichever model the user selected.
strata_stop_unit user strata-qwen4.service
strata_stop_unit user strata-iq2xs.service
if ! systemctl is-active --quiet strata.service; then strata_admin start strata.service; fi
ready=0
for ((attempt=0;attempt<90;attempt++)); do
  if curl -fsS --max-time 2 "$URL/v1/models" 2>/dev/null | python3 -c 'import json,sys; sys.exit(0 if any(m.get("id")=="qwen3.8-flash-next-iq2_xs" for m in json.load(sys.stdin).get("data", [])) else 1)' 2>/dev/null; then ready=1;break;fi
  sleep 1
done
(( ready == 1 )) || { echo 'Сервер не подтвердил модель IQ2_XS.' >&2; exit 1; }
echo "Готово: IQ2_XS, $URL/ (Javader: strata)"
flock -u 9
exec 9>&-
if [[ ${1:-} != --no-open ]]; then xdg-open "$URL/" >/dev/null 2>&1 || true;fi
