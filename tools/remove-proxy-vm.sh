#!/usr/bin/env bash
# Удаляет всё, что связано с Proxy_VM: VirtualBox-машину proxy-gateway,
# systemd-юнит proxy-gateway-uplink-auto, каталог ~/Develop/Claude/Proxy_VM (17 ГБ).
#
#   bash remove-proxy-vm.sh               # показать план (ничего не меняет)
#   bash remove-proxy-vm.sh --apply       # выполнить
#   bash remove-proxy-vm.sh --apply --adguard   # ещё и /opt/adguardvpn_cli (sudo)
#
set -uo pipefail

H=/home/j0schi
PROJ="$H/Develop/Claude/Proxy_VM"
UNIT="$H/.config/systemd/user/proxy-gateway-uplink-auto.service"
VBOX_XML="$H/.config/VirtualBox/VirtualBox.xml"
VM_NAME=proxy-gateway
APPLY=0; ADGUARD=0
for a in "$@"; do
  [[ "$a" == "--apply" ]] && APPLY=1
  [[ "$a" == "--adguard" ]] && ADGUARD=1
done
run() { printf '  %s\n' "$*"; if (( APPLY )); then "$@" || echo "    ! ошибка: $*"; fi; }
note() { printf '%s\n' "$*"; }

note "== план (применение: $([[ $APPLY == 1 ]] && echo ДА || echo НЕТ)) =="

note
note "[1] VirtualBox: снять регистрацию машины $VM_NAME"
if command -v VBoxManage >/dev/null; then
  uuid=$(timeout 10 VBoxManage list vms 2>/dev/null | sed -n "s/^\"$VM_NAME\" {\(.*\)}$/\1/p" | head -1)
  if [[ -n "$uuid" ]]; then
    run timeout 60 VBoxManage unregistervm "$uuid" --delete
  else
    note "  машина не зарегистрирована (или vboxdrv не загружен) — пропуск"
  fi
else
  note "  VBoxManage не найден — пропуск"
fi

note
note "[2] systemd-юнит"
run systemctl --user disable --now proxy-gateway-uplink-auto.service
if [[ -f "$UNIT" ]]; then run rm -f "$UNIT"; fi
run systemctl --user daemon-reload

note
note "[3] каталог проекта (17 ГБ)"
if [[ -d "$PROJ" ]]; then run rm -rf "$PROJ"; else note "  уже нет"; fi

note
note "[4] запись в VirtualBox.xml (если осталась)"
if [[ -f "$VBOX_XML" ]] && grep -q "$VM_NAME" "$VBOX_XML"; then
  if (( APPLY )); then
    cp -a "$VBOX_XML" "$VBOX_XML.bak-$(date +%Y%m%d%H%M%S)"
    python3 - "$VBOX_XML" "$VM_NAME" <<'PY'
import re, sys
p, name = sys.argv[1], sys.argv[2]
t = open(p, encoding='utf-8').read()
t2 = re.sub(r'\s*<MachineEntry[^>]*src="[^"]*' + re.escape(name) + r'[^"]*"[^>]*/>', '', t)
open(p, 'w', encoding='utf-8').write(t2)
print('MachineEntry удалён' if t2 != t else 'запись не найдена')
PY
  else
    note "  останется запись — она будет удалена при --apply"
  fi
else
  note "  чисто"
fi

note
note "[5] AdGuard CLI"
if (( ADGUARD )); then
  note "  удаляю /opt/adguardvpn_cli (нужен sudo)"
  if (( APPLY )); then sudo rm -rf /opt/adguardvpn_cli; sudo rm -f /usr/local/bin/adguardvpn-cli 2>/dev/null; fi
else
  note "  пропущено (добавьте --adguard, если он больше не нужен)"
fi

note
note "[6] проверка остатков"
for p in "$PROJ" "$UNIT" "$VBOX_XML"; do
  if [[ "$p" == "$VBOX_XML" ]]; then
    grep -q "$VM_NAME" "$p" 2>/dev/null && note "  ещё упоминается: $p" || note "  чисто: $p"
  else
    [[ -e "$p" ]] && note "  осталось: $p" || note "  чисто: $p"
  fi
done

note
note "Готово. Освободится около 17 ГБ."
