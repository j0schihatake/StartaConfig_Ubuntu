#!/usr/bin/env bash
# Set the installed profile's idle unload timeout (default: five minutes).
set -euo pipefail
SECONDS_IDLE=${1:-300}
[[ $# -le 1 && "$SECONDS_IDLE" =~ ^[1-9][0-9]*$ ]] || {
  echo "Использование: sudo bash $0 [секунды, по умолчанию 300]" >&2
  exit 1
}
if (( EUID != 0 )); then
  echo "Нужен root: sudo bash $0 $SECONDS_IDLE" >&2
  exit 1
fi
python3 - "$SECONDS_IDLE" <<'PY'
import json, os, pathlib, sys, tempfile
profile = pathlib.Path('/etc/strata/iq2-xs-performance.json')
data = json.loads(profile.read_text())
data['idle_unload_s'] = int(sys.argv[1])
with tempfile.NamedTemporaryFile(mode='w', dir=profile.parent, delete=False) as f:
    temp = pathlib.Path(f.name)
    try:
        json.dump(data, f, ensure_ascii=False, indent=2)
        f.write('\n')
        f.flush()
        os.fsync(f.fileno())
        os.chmod(temp, 0o644)
        os.replace(temp, profile)
    finally:
        temp.unlink(missing_ok=True)
PY
systemctl restart strata.service
echo "Установлено: выгрузка модели через $SECONDS_IDLE секунд простоя."
