#!/usr/bin/env bash
# Ждёт, пока оба шарда IQ2_XS докачаются, затем собирает pack и переключает Strata.
set -euo pipefail
F=/home/j0schi/Program/Strata/model/models/IQ2_XS
S1="$F/Qwen3.8-Flash-Next-GSQ-RCO-IQ2_XS-00001-of-00002.gguf"
S2="$F/Qwen3.8-Flash-Next-GSQ-RCO-IQ2_XS-00002-of-00002.gguf"
while :; do
  a=$(stat -c %s "$S1" 2>/dev/null || echo 0)
  b=$(stat -c %s "$S2" 2>/dev/null || echo 0)
  if [ "$a" -ge 39225954592 ] && [ "$b" -ge 28800138432 ]; then
    break
  fi
  sleep 60
done
exec /bin/bash /home/j0schi/Program/Strata/tools/switch-to-iq2xs.sh
