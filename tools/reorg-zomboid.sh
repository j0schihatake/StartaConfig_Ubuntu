#!/usr/bin/env bash
# Приводит Project Zomboid к единому workspace: рабочее — только внутри
# .../ProjectZomboid, домашние копии/кэши уезжают в архив (ничего не удаляется).
#
#   bash reorg-zomboid.sh                    # план, ничего не меняет
#   bash reorg-zomboid.sh --apply            # выполнить
#   bash reorg-zomboid.sh --apply --repos    # + origin workspace-клонов -> GitHub
#   bash reorg-zomboid.sh --apply --repos --archive-home-repos
#                                            # + домашние репо в архив
#
# Откат: вернуть каталоги из ~/Zomboid-archive-<дата>/.
set -uo pipefail

WS="/home/j0schi/SteamLibrary/steamapps/common/ProjectZomboid"
H="/home/j0schi"
ARCH="$H/Zomboid-archive-$(date +%Y%m%d-%H%M)"
APPLY=0; REPOS=0; ARCH_HOME=0
for a in "$@"; do
  case "$a" in
    --apply) APPLY=1 ;;
    --repos) REPOS=1 ;;
    --archive-home-repos) ARCH_HOME=1 ;;
  esac
done

run() { printf '  %s\n' "$*"; if (( APPLY )); then "$@" || echo "    ! ошибка: $*"; fi; }
note() { printf '%s\n' "$*"; }
exists() { [[ -e "$1" ]]; }

note "== планирование (применение: $([[ $APPLY == 1 ]] && echo ДА || echo НЕТ)) =="
note "архив: $ARCH"
if (( APPLY )); then mkdir -p "$ARCH" || { echo "не удалось создать $ARCH"; exit 1; }; fi

note
note "[1] кэш игры внутри workspace"
if (( APPLY )); then mkdir -p "$WS/work/pz-cache" && note "  создан $WS/work/pz-cache"; else note "  будет создан $WS/work/pz-cache"; fi

note
note "[2] мусор workspace -> архив"
for d in gradle.zip gradle-9.8.0 zb-build pk-db-build .javader .javader-project; do
  if exists "$WS/$d"; then run mv "$WS/$d" "$ARCH/"; fi
done
for f in SeedDump.java SeedDump.class TraitProbe.java TraitProbe.class; do
  if exists "$WS/work/$f"; then run mv "$WS/work/$f" "$ARCH/"; fi
done
for d in apply-test-pk apply-test-pwg; do
  if exists "$WS/work/$d"; then run mv "$WS/work/$d" "$ARCH/"; fi
done

note
note "[3] старые копии в ~/Zomboid -> архив (кроме *-dev)"
shopt -s nullglob
for d in "$H"/Zomboid/PersonalKnox-*; do
  case "$d" in *-dev) continue ;; esac
  run mv "$d" "$ARCH/"
done
shopt -u nullglob

note
note "[4] кэши ~/Zomboid-dev -> архив"
if [[ -d "$H/Zomboid-dev" ]]; then
  for d in "$H"/Zomboid-dev/*; do
    if exists "$d"; then run mv "$d" "$ARCH/"; fi
  done
  if (( APPLY )); then rmdir "$H/Zomboid-dev" 2>/dev/null || true; fi
fi

note
note "[5] origin workspace-клонов"
KN="$WS/work/PersonalKnox-dev"
WG="$WS/work/PersonalWorldGen-dev"
note "  Npc:  $(git -C "$KN" remote get-url origin 2>/dev/null || echo нет)"
note "  World: $(git -C "$WG" remote get-url origin 2>/dev/null || echo нет)"
if (( REPOS )); then
  run git -C "$KN" remote set-url origin https://github.com/j0schihatake/Npc_ProjectZomboid.git
  run git -C "$WG" remote set-url origin https://github.com/j0schihatake/WorldGen_ProjectZomboid.git
fi

note
note "[6] домашние исходники -> архив (только с --archive-home-repos)"
if (( ARCH_HOME )); then
  for d in "$H/Zomboid/PersonalKnox-dev" "$H/Zomboid/PersonalWorldGen-dev"; do
    if exists "$d"; then run mv "$d" "$ARCH/"; fi
  done
else
  note "  пропущено (добавьте --archive-home-repos, когда убедитесь, что всё запушено)"
fi

note
note "Готово. Дальше:"
note "  cp ~/Program/Strata/tools/MAP-project-zomboid.md \"$WS/MAP.md\""
note "  запуск: --source $KN --cache-dir $WS/work/pz-cache --build"
note "  откат: mv из $ARCH обратно"
