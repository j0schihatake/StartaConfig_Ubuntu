#!/usr/bin/env bash
# Замер скорости Strata: фиксированный промпт, N токенов ответа.
# usage: bench-strata.sh [label] [max_tokens] [port]
set -euo pipefail
exec python3 "$(dirname -- "$0")/bench-strata.py" "$@"
