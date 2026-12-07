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
