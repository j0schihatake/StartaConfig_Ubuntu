#!/usr/bin/env bash
# Stop every service used by the desktop launchers, not just unload weights.
set -euo pipefail
ROOT=$(cd -- "$(dirname -- "$0")/.." && pwd)
source "$ROOT/tools/strata-services.sh"
finish() {
  local status=$?
  if (( status != 0 )); then
    echo 'Не все службы Strata удалось остановить. Проверьте сообщения выше.'
    if [[ -t 0 ]]; then read -r -n1 -s -p 'Нажмите любую клавишу...' || true; echo; fi
  fi
}
trap finish EXIT
strata_lock
status=0
strata_stop_unit user strata-qwen4.service || status=1
strata_stop_iq2 || status=1
(( status == 0 )) || exit 1
echo 'Службы Strata остановлены. Память моделей освобождена.'
