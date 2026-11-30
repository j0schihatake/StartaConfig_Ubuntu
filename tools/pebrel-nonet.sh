#!/usr/bin/env bash
# Блокирует Pebrel (сервис pebrel-now.service) от выхода в интернет.
# Loopback и docker-сети остаются доступны: Strata (127.0.0.1:8080) и
# локальный gateway javader (172.20.0.6) продолжают работать.
#
#   sudo bash pebrel-nonet.sh          # только Pebrel
#   sudo bash pebrel-nonet.sh --all    # весь интернет, кроме loopback и docker
#   sudo bash pebrel-nonet.sh --off    # снять блокировку
#
set -euo pipefail

MODE="${1:-pebrel}"
USER_ID="${SUDO_UID:-1000}"
CG="user.slice/user-${USER_ID}.slice/user@${USER_ID}.service/app.slice/pebrel-now.service"

if [[ "${EUID}" -ne 0 ]]; then
  echo "нужен root: sudo bash $0 [--all|--off]" >&2
  exit 1
fi

nft delete table inet pebrelblock 2>/dev/null || true

if [[ "$MODE" == "--off" ]]; then
  echo "Блокировка снята."
  exit 0
fi

if [[ "$MODE" == "--all" ]]; then
  nft -f - <<EOF
table inet pebrelblock {
  chain out {
    type filter hook output priority 0; policy accept;
    oifname "lo" accept
    ip daddr 127.0.0.0/8 accept
    ip6 daddr ::1 accept
    ip daddr 172.16.0.0/12 accept
    drop
  }
}
EOF
  echo "Интернет заблокирован полностью (локальное и docker разрешены)."
  nft list table inet pebrelblock
  exit 0
fi

nft -f - <<EOF
table inet pebrelblock {
  chain out {
    type filter hook output priority 0; policy accept;
    socket cgroupv2 level 5 "${CG}" ip daddr 127.0.0.0/8 accept
    socket cgroupv2 level 5 "${CG}" ip6 daddr ::1 accept
    socket cgroupv2 level 5 "${CG}" ip daddr 172.16.0.0/12 accept
    socket cgroupv2 level 5 "${CG}" drop
  }
}
EOF
echo "Pebrel заблокирован (loopback и docker разрешены)."
nft list table inet pebrelblock
