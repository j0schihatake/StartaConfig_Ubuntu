#!/usr/bin/env bash
# Закрепляет lanblock (системный firewall) от изменений: юнит и правила
# становятся immutable — правка/удаление только через sudo chattr -i.
#
#   sudo bash lock-lanblock.sh           # закрепить
#   sudo bash lock-lanblock.sh --off     # снять
#   sudo bash lock-lanblock.sh --status  # показать
#
set -euo pipefail

UNIT=/etc/systemd/system/lanblock.service
RULES=/etc/lanblock.nft

if [[ "${EUID}" -ne 0 ]]; then
  echo "нужен root: sudo bash $0 [--off|--status]" >&2
  exit 1
fi

case "${1:-apply}" in
  --status)
    systemctl is-enabled lanblock.service 2>/dev/null || true
    systemctl is-active lanblock.service 2>/dev/null || true
    lsattr -d "$UNIT" "$RULES" 2>/dev/null || true
    exit 0
    ;;
  --off)
    chattr -i "$UNIT" "$RULES" 2>/dev/null || true
    echo "Закрепление снято — файлы снова можно менять."
    ;;
  *)
    for f in "$UNIT" "$RULES"; do
      if [[ -e "$f" ]]; then
        chattr +i "$f" && echo "закреплён: $f"
      else
        echo "нет файла: $f" >&2
      fi
    done
    ;;
esac

echo
lsattr -d "$UNIT" "$RULES" 2>/dev/null || true
echo
echo "Статус: systemctl status lanblock"
echo "Изменить правила: sudo chattr -i $RULES, правка, sudo chattr +i $RULES, sudo systemctl restart lanblock"
