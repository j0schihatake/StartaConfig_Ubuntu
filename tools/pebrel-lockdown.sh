#!/usr/bin/env bash
# Закрепляет настройки Pebrel, которые мы применили, и делает их неизменяемыми:
#   1) блокировка интернета для Pebrel (nft) — как systemd-юнит при загрузке;
#   2) лаунчер, сервисный лаунчер и ярлык — chattr +i (нельзя изменить/удалить);
#   3) сам AppRun 2.4.0 — chattr +i (встроенный апдейтер не подменит версию).
#
#   sudo bash pebrel-lockdown.sh          # применить
#   sudo bash pebrel-lockdown.sh --off    # снять (чтобы можно было обновлять Pebrel)
#
set -euo pipefail

if [[ "${EUID}" -ne 0 ]]; then
  echo "нужен root: sudo bash $0 [--off]" >&2
  exit 1
fi

UID_OWNER="${SUDO_UID:-1000}"
HOME_DIR="/home/j0schi"
FILES=(
  "$HOME_DIR/.local/bin/pebrel"
  "$HOME_DIR/.local/bin/pebrel-start"
  "$HOME_DIR/.local/share/applications/io.github.kuddev.pebrel.desktop"
  "$HOME_DIR/.local/opt/pebrel/Pebrel-v2.4.0-linux-x64/AppRun"
)
NFT_FILE="/etc/pebrel-nonet.nft"
UNIT_FILE="/etc/systemd/system/pebrel-nonet.service"

if [[ "${1:-}" == "--off" ]]; then
  for f in "${FILES[@]}"; do chattr -i "$f" 2>/dev/null || true; done
  chattr -i "$NFT_FILE" "$UNIT_FILE" 2>/dev/null || true
  systemctl disable --now pebrel-nonet.service 2>/dev/null || true
  rm -f "$UNIT_FILE"
  systemctl daemon-reload
  /usr/sbin/nft delete table inet pebrelblock 2>/dev/null || true
  echo "Настройки Pebrel снова изменяемы, блокировка снята."
  exit 0
fi

# 1. Правила nft + юнит
cat > "$NFT_FILE" <<'NFT'
table inet pebrelblock {
  chain out {
    type filter hook output priority 0; policy accept;
    socket cgroupv2 level 5 "user.slice/user-1000.slice/user@1000.service/app.slice/pebrel-now.service" ip daddr 127.0.0.0/8 accept
    socket cgroupv2 level 5 "user.slice/user-1000.slice/user@1000.service/app.slice/pebrel-now.service" ip6 daddr ::1 accept
    socket cgroupv2 level 5 "user.slice/user-1000.slice/user@1000.service/app.slice/pebrel-now.service" ip daddr 172.16.0.0/12 accept
    socket cgroupv2 level 5 "user.slice/user-1000.slice/user@1000.service/app.slice/pebrel-now.service" drop
  }
}
NFT

cat > "$UNIT_FILE" <<'UNIT'
[Unit]
Description=Block internet access for Pebrel (pebrelblock)
After=network.target

[Service]
Type=oneshot
RemainAfterExit=yes
ExecStartPre=-/usr/sbin/nft delete table inet pebrelblock
ExecStart=/usr/sbin/nft -f /etc/pebrel-nonet.nft
ExecStop=/usr/sbin/nft delete table inet pebrelblock

[Install]
WantedBy=multi-user.target
UNIT

systemctl daemon-reload
systemctl enable --now pebrel-nonet.service
/usr/sbin/nft list table inet pebrelblock >/dev/null 2>&1 || /usr/sbin/nft -f "$NFT_FILE"

# 2. Неизменяемые файлы
for f in "${FILES[@]}"; do
  if [[ -e "$f" ]]; then
    chattr +i "$f"
  else
    echo "ПРЕДУПРЕЖДЕНИЕ: нет файла $f" >&2
  fi
done
chattr +i "$NFT_FILE" "$UNIT_FILE"

# 3. Проверка
echo "--- закреплено ---"
lsattr "${FILES[@]}" "$NFT_FILE" "$UNIT_FILE" 2>/dev/null | sed 's|/home/j0schi|~|'
systemctl is-enabled pebrel-nonet.service
systemctl is-active pebrel-nonet.service
echo
echo "Готово. Снять блокировку и вернуть изменяемость: sudo bash $0 --off"
