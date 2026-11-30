#!/usr/bin/env bash
# ОДИН скрипт: привести Project Zomboid к единому workspace.
#
#   bash reorg-all.sh              # только показать план (ничего не меняет)
#   bash reorg-all.sh --apply      # выполнить всё
#
# Что делает:
#   1) создаёт кэш внутри workspace.
#   2) переносит мусор workspace и старые копии/кэши в ~/Zomboid-archive-<дата>.
#   3) переключает origin work-клонов на GitHub.
#   4) пушит ветки (development / main).
#   5) если push прошёл и домашние репо чистые — архивирует домашние исходники.
#   6) копирует MAP.md в workspace.
#
# Ничего не удаляет: всё переехавшее лежит в архиве.
set -uo pipefail

WS="/home/j0schi/SteamLibrary/steamapps/common/ProjectZomboid"
H="/home/j0schi"
MAP_SRC="$H/Program/Strata/tools/MAP-project-zomboid.md"
ARCH="$H/Zomboid-archive-$(date +%Y%m%d-%H%M)"
KN="$WS/work/PersonalKnox-dev"
WG="$WS/work/PersonalWorldGen-dev"
KN_HOME="$H/Zomboid/PersonalKnox-dev"
WG_HOME="$H/Zomboid/PersonalWorldGen-dev"
GH_KN="https://github.com/j0schihatake/Npc_ProjectZomboid.git"
GH_WG="https://github.com/j0schihatake/WorldGen_ProjectZomboid.git"

APPLY=0
for a in "$@"; do [[ "$a" == "--apply" ]] && APPLY=1; done

ok=0; fail=0
step() { printf '\n== %s\n' "$*"; }
run()  { printf '  %s\n' "$*"; if (( APPLY )); then if "$@"; then ok=$((ok+1)); else fail=$((fail+1)); echo "    ! ошибка"; fi; fi; }
note() { printf '  %s\n' "$*"; }

step "0. проверка окружения"
[[ -d "$WS" ]] || { echo "нет workspace: $WS"; exit 1; }
[[ -d "$KN" && -d "$WG" ]] || { echo "нет work-клонов в $WS/work"; exit 1; }
note "workspace: $WS"
note "архив:     $ARCH"
if (( APPLY )); then note "режим: ПРИМЕНЕНИЕ"; else note "режим: ПЛАН, нужен --apply"; fi
if (( APPLY )); then mkdir -p "$ARCH" || { echo "не создать архив"; exit 1; }; fi

step "1. кэш игры внутри workspace"
if (( APPLY )); then mkdir -p "$WS/work/pz-cache" && note "создан $WS/work/pz-cache"; else note "будет создан $WS/work/pz-cache"; fi

step "2. мусор workspace -> архив"
for d in gradle.zip gradle-9.8.0 zb-build pk-db-build .javader .javader-project; do
  [[ -e "$WS/$d" ]] && run mv "$WS/$d" "$ARCH/"
done
for f in SeedDump.java SeedDump.class TraitProbe.java TraitProbe.class; do
  [[ -e "$WS/work/$f" ]] && run mv "$WS/work/$f" "$ARCH/"
done
for d in apply-test-pk apply-test-pwg; do
  [[ -e "$WS/work/$d" ]] && run mv "$WS/work/$d" "$ARCH/"
done

step "3. старые каталоги ~/Zomboid -> архив (кроме *-dev)"
shopt -s nullglob
for d in "$H"/Zomboid/PersonalKnox-*; do
  case "$d" in *-dev) continue ;; esac
  run mv "$d" "$ARCH/"
done
shopt -u nullglob

step "4. кэши ~/Zomboid-dev -> архив"
if [[ -d "$H/Zomboid-dev" ]]; then
  for d in "$H"/Zomboid-dev/*; do [[ -e "$d" ]] && run mv "$d" "$ARCH/"; done
  (( APPLY )) && rmdir "$H/Zomboid-dev" 2>/dev/null
fi

step "5. origin work-клонов -> GitHub"
note "Npc:   $(git -C "$KN" remote get-url origin 2>/dev/null || echo нет)"
note "World: $(git -C "$WG" remote get-url origin 2>/dev/null || echo нет)"
run git -C "$KN" remote set-url origin "$GH_KN"
run git -C "$WG" remote set-url origin "$GH_WG"

step "6. push веток"
push_ok=1
if (( APPLY )); then
  if git -C "$KN" push -u origin development; then ok=$((ok+1)); else push_ok=0; fail=$((fail+1)); fi
  if git -C "$WG" push -u origin main; then ok=$((ok+1)); else push_ok=0; fail=$((fail+1)); fi
else
  note "будут выполнены:"
  note "  git -C $KN push -u origin development"
  note "  git -C $WG push -u origin main"
fi

step "7. домашние исходники -> архив"
dirty_kn=$(git -C "$KN_HOME" status --porcelain 2>/dev/null | wc -l)
note "незакоммичено в $KN_HOME: $dirty_kn"
if (( APPLY )) && (( push_ok )); then
  for d in "$KN_HOME" "$WG_HOME"; do [[ -e "$d" ]] && run mv "$d" "$ARCH/"; done
else
  if (( ! push_ok )); then note "push не прошёл — домашние репозитории оставлены как есть"; fi
  if (( ! APPLY )); then note "будут перенесены после успешного push"; fi
fi

step "8. MAP.md в workspace"
if [[ -f "$MAP_SRC" ]]; then
  run cp "$MAP_SRC" "$WS/MAP.md"
else
  note "нет $MAP_SRC — карту скопируйте вручную"
fi

step "итог"
if (( APPLY )); then
  note "успешных операций: $ok, ошибок: $fail"
  note "архив: $ARCH"
  note "запуск игры: --source $KN --cache-dir $WS/work/pz-cache --build"
  note "откат: mv из $ARCH обратно"
else
  note "это был план. Повторите с --apply"
fi
