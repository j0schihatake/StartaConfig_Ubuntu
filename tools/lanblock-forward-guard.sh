#!/usr/bin/env bash
# Закрывает ещё одну дыру: Docker при публикации порта (-p) делает DNAT,
# и такой трафик идёт через FORWARD, минуя цепочку input из lanblock.
# Скрипт добавляет в /etc/lanblock.nft цепочку forward: входящие с LAN
# интерфейсов отбрасываются, исходящие/ответы контейнеров работают.
#
#   sudo bash lanblock-forward-guard.sh          # применить (идемпотентно)
#   sudo bash lanblock-forward-guard.sh --status # показать
#
set -euo pipefail

NFT_FILE=/etc/lanblock.nft

if [[ "${EUID}" -ne 0 ]]; then
  echo "нужен root: sudo bash $0 [--status]" >&2
  exit 1
fi

if [[ "${1:-}" == "--status" ]]; then
  nft list chain inet lanblock forward 2>/dev/null || echo "цепочки forward пока нет"
  exit 0
fi

if grep -q 'chain forward' "$NFT_FILE" 2>/dev/null; then
  echo "цепочка forward уже есть в $NFT_FILE"
else
  cp -a "$NFT_FILE" "$NFT_FILE.bak-$(date +%Y%m%d%H%M%S)"
  python3 - "$NFT_FILE" <<'PY'
import sys
from pathlib import Path
p = Path(sys.argv[1])
t = p.read_text()
forward = """
	chain forward {
		type filter hook forward priority filter - 10; policy accept;
		iifname "wlp2s0" ct state established,related accept
		iifname "wlp2s0" drop
		iifname "enp4s0" ct state established,related accept
		iifname "enp4s0" drop
	}
"""
# вставляем перед закрывающей скобкой таблицы (последняя строка "}")
idx = t.rstrip().rfind('}')
if idx == -1:
    raise SystemExit('не найден конец таблицы inet lanblock')
t = t[:idx] + forward + t[idx:]
p.write_text(t)
print('добавлена цепочка forward')
PY
fi

systemctl restart lanblock.service
sleep 1
systemctl is-active lanblock.service
echo
nft list chain inet lanblock forward 2>/dev/null | head -12
