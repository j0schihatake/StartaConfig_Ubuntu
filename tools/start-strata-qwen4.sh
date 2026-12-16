#!/usr/bin/env bash
set -euo pipefail
ROOT=$(cd -- "$(dirname -- "$0")/.." && pwd)
source "$ROOT/tools/strata-services.sh"
strata_launch user strata-qwen4.service "$ROOT/local/strata-qwen4-iq4_xs.json" "${1:-}"
