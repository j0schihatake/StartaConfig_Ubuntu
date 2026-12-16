#!/usr/bin/env bash
set -euo pipefail
ROOT=${STRATA_ROOT:-/home/j0schi/Program/Strata}
source "$ROOT/tools/strata-services.sh"
strata_launch system strata.service /etc/strata/iq2-xs-performance.json "${1:-}"
