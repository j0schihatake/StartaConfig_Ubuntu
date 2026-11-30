#!/usr/bin/env bash
# Install a systemd override, preserving the immutable original profile and unit.
# Sets idle unload to 300 seconds; keeps inference flags.
# sudo bash tools/apply-strata-performance.sh [--off]
set -euo pipefail
ROOT=$(cd -- "$(dirname -- "$0")/.." && pwd)
SOURCE="$ROOT/analysis/strata-performance-2026-11-12/strata-iq2_xs-performance.json"
DROPIN=/etc/systemd/system/strata.service.d/90-strata-performance.conf
PROFILE=/etc/strata/iq2-xs-performance.json
if (( EUID != 0 )); then
  echo "Нужен root: sudo bash $0 [--off]" >&2
  exit 1
fi
if [[ ${1:-} == --off ]]; then
  rm -f -- "$DROPIN"
  systemctl daemon-reload
  systemctl restart strata.service
  echo "Возвращён исходный профиль systemd."
  exit 0
fi
[[ $# == 0 ]] || { echo "Использование: $0 [--off]" >&2; exit 1; }
[[ -f "$SOURCE" ]] || { echo "Нет профиля: $SOURCE" >&2; exit 1; }
if [[ -e "$DROPIN" ]]; then
  echo "Override уже существует: $DROPIN. Для повторного применения сначала выполните --off." >&2
  exit 1
fi
python3 - "$SOURCE" <<'PY'
import json, sys
d = json.load(open(sys.argv[1]))
assert d['port'] == 8080 and d['host'] == '127.0.0.1'
assert d['model_name'] == 'qwen3.8-flash-next-iq2_xs'
PY
install -d -m 755 /etc/strata "$(dirname -- "$DROPIN")"
install -m 644 -- "$SOURCE" "$PROFILE"
cat > "$DROPIN" <<EOF
[Service]
ExecStart=
ExecStart=$ROOT/local/terminal/bin/strata serve --profile $PROFILE
EOF
chmod 644 "$DROPIN"
systemctl daemon-reload
if ! systemctl restart strata.service; then
  rm -f -- "$DROPIN"
  systemctl daemon-reload
  systemctl restart strata.service
  echo "Не удалось применить профиль, override снят." >&2
  exit 1
fi
for ((attempt=0; attempt<30; attempt++)); do
  if curl -fsS --max-time 2 http://127.0.0.1:8080/health; then
    echo
    echo "Применено. Модель загрузится по первому запросу."
    echo "Откат: sudo bash $ROOT/tools/apply-strata-performance.sh --off"
    exit 0
  fi
  sleep 1
done
rm -f -- "$DROPIN"
systemctl daemon-reload
systemctl restart strata.service
echo "Сервис не ответил, override снят; проверьте journalctl -u strata." >&2
exit 1
