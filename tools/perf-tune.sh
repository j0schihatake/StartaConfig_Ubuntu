#!/usr/bin/env bash
# Максимальная производительность ноутбука MSI GT62VR (Ubuntu).
# Требует root. Часть настроек — на текущую сессию (сбрасываются после ребута),
# поэтому скрипт можно запускать после каждой загрузки.
#
#   sudo bash perf-tune.sh            # применить
#   sudo bash perf-tune.sh --status  # только показать
#   sudo bash perf-tune.sh --off     # вернуть энергосбережение
#
set -uo pipefail

OWNER="${SUDO_USER:-j0schi}"

status() {
  echo "CPU governor:      $(cat /sys/devices/system/cpu/cpu0/cpufreq/scaling_governor 2>/dev/null)"
  echo "CPU EPP:           $(cat /sys/devices/system/cpu/cpu0/cpufreq/energy_performance_preference 2>/dev/null)"
  echo "turbo disabled:    $(cat /sys/devices/system/cpu/intel_pstate/no_turbo 2>/dev/null)  (0 = турбо включён)"
  echo "power profile:     $(runuser -u "$OWNER" -- powerprofilesctl get 2>/dev/null)"
  echo "GPU persistence:   $(nvidia-smi --query-gpu=persistence_mode --format=csv,noheader 2>/dev/null)"
  echo "GPU power/temp:    $(nvidia-smi --query-gpu=power.draw,temperature.gpu --format=csv,noheader 2>/dev/null)"
  echo "SSD scheduler:     $(cat /sys/block/sda/queue/scheduler 2>/dev/null)"
  echo "vm.swappiness:     $(cat /proc/sys/vm/swappiness 2>/dev/null)"
}

if [[ "${1:-apply}" == "--status" ]]; then status; exit 0; fi

if [[ "${1:-apply}" == "--off" ]]; then
  runuser -u "$OWNER" -- powerprofilesctl set balanced 2>/dev/null || true
  cpupower frequency-set -g powersave 2>/dev/null || true
  for c in /sys/devices/system/cpu/cpu*/cpufreq/energy_performance_preference; do
    echo balance_performance > "$c" 2>/dev/null || true
  done
  nvidia-smi -pm 0 2>/dev/null || true
  for d in /sys/block/sda/queue/scheduler; do echo mq-deadline > "$d" 2>/dev/null || true; done
  sysctl -w vm.swappiness=60 >/dev/null 2>&1 || true
  echo "Возвращены энергосберегающие настройки."
  status
  exit 0
fi

# 1. CPU: профиль производительности, EPP=performance, турбо включён
runuser -u "$OWNER" -- powerprofilesctl set performance 2>/dev/null || true
cpupower frequency-set -g performance 2>/dev/null || true
for c in /sys/devices/system/cpu/cpu*/cpufreq/energy_performance_preference; do
  echo performance > "$c" 2>/dev/null || true
done
echo 0 > /sys/devices/system/cpu/intel_pstate/no_turbo 2>/dev/null || true

# 2. GPU: persistence mode + предпочитать максимальные частоты
nvidia-smi -pm 1 2>/dev/null || true
runuser -u "$OWNER" -- nvidia-settings -a "[gpu:0]/GPUPowerMizerMode=1" 2>/dev/null || true

# 3. SSD: планировщик none (у HDD sdb оставляем mq-deadline)
for d in /sys/block/sda/queue/scheduler; do echo none > "$d" 2>/dev/null || true; done

# 4. Память: агрессивнее держать страницы, swap почти не трогать
sysctl -w vm.swappiness=10 >/dev/null 2>&1 || true
sysctl -w vm.vfs_cache_pressure=50 >/dev/null 2>&1 || true

echo "Настройки максимальной производительности применены."
status
