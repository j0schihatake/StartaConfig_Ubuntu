#!/usr/bin/env bash
# Shared lifecycle operations for the two desktop launchers.
strata_lock() {
  exec 9>"${XDG_RUNTIME_DIR:-/run/user/$(id -u)}/strata-model-switch.lock"
  if ! flock -n 9; then
    echo 'Уже выполняется переключение или остановка Strata. Дождитесь завершения.' >&2
    return 1
  fi
}
strata_systemctl() {
  local scope=$1
  shift
  if [[ $scope == user ]]; then systemctl --user "$@"; else systemctl "$@"; fi
}
strata_admin() {
  if sudo -n systemctl "$@" 2>/dev/null; then return 0; fi
  echo 'Для управления системной Strata нужен пароль администратора.'
  sudo systemctl "$@"
}
strata_stop_unit() {
  local scope=$1 unit=$2 state
  state=$(strata_systemctl "$scope" show "$unit" --property=ActiveState --value) || return 1
  case "$state" in
    inactive|failed|'') return 0 ;;
    *)
      echo "Останавливаю $unit ($scope)..."
      if [[ $scope == user ]]; then
        systemctl --user stop "$unit" || return 1
      else
        strata_admin stop "$unit" || return 1
      fi
      state=$(strata_systemctl "$scope" show "$unit" --property=ActiveState --value) || return 1
      [[ $state == inactive || $state == failed ]] || {
        echo "Служба $unit осталась в состоянии $state" >&2; return 1;
      }
      ;;
  esac
}
strata_stop_iq2() {
  local status=0
  strata_stop_unit system strata.service || status=1
  strata_stop_unit user strata-iq2xs.service || status=1
  return "$status"
}

strata_health() {
  curl -fsS --max-time 5 "$url/health" | python3 -c '
import json, sys
d = json.load(sys.stdin)
if d.get("model") != sys.argv[1] or (sys.argv[3] == "loaded" and not d.get("loaded")):
    sys.exit(1)
if str(d.get("max_context")) != sys.argv[2]:
    sys.exit("max_context=%s, GGUF=%s" % (d.get("max_context"), sys.argv[2]))
' "$model" "$limit" "$1"
}

strata_launch() {
  local scope=$1 unit=$2 profile=$3 url=http://127.0.0.1:8080
  local info model limit changed attempt
  trap 'echo "Ошибка Strata. Проверьте journalctl -u strata или journalctl --user -u strata-qwen4" >&2
        if [[ -t 0 ]]; then read -r -n1 -s -p "Нажмите любую клавишу..." || true; fi' ERR
  strata_lock
  info=$(python3 -B "$ROOT/tools/strata-context.py" "$profile" --apply)
  read -r model limit changed <<< "$info"
  echo "$model — контекст GGUF $limit"
  if [[ $scope == user ]]; then
    strata_stop_iq2
  else
    strata_stop_unit user strata-qwen4.service
    strata_stop_unit user strata-iq2xs.service
  fi
  if strata_systemctl "$scope" is-active --quiet "$unit"; then
    if (( changed )) || ! strata_health ready 2>/dev/null; then
      strata_stop_unit "$scope" "$unit"
    fi
  fi
  if [[ $scope == user ]]; then
    systemctl --user start "$unit"
  elif ! systemctl is-active --quiet "$unit"; then
    strata_admin start "$unit"
  fi
  for ((attempt=0;attempt<90;attempt++)); do
    if curl -fsS --max-time 2 "$url/v1/models" 2>/dev/null | python3 -c '
import json, sys
sys.exit(not any(m.get("id") == sys.argv[1] for m in json.load(sys.stdin)["data"]))
' "$model" 2>/dev/null; then break; fi
    sleep 1
  done
  (( attempt < 90 )) || { echo "Сервер не подтвердил $model" >&2; return 1; }
  strata_health ready
  if [[ $scope == user ]]; then
    curl -fsS --max-time 600 -X POST "$url/load" -H 'Content-Type: application/json' -d '{}'
    strata_health loaded
  fi
  echo "Готово: $model, $limit, $url/"
  flock -u 9
  exec 9>&-
  trap - ERR
  if [[ $4 != --no-open ]]; then xdg-open "$url/" >/dev/null 2>&1 || true; fi
}
