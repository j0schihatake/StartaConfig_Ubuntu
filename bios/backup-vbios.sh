#!/usr/bin/env bash
# Read-only VBIOS backup. Run as the normal user: bash backup-vbios.sh /path/to/nvflash
set -euo pipefail
if [[ $# != 1 || ! -x "$1" ]]; then
  echo "Usage: bash $0 /absolute/path/to/Linux/nvflash" >&2
  exit 1
fi
if (( EUID == 0 )); then
  echo "Run as your normal user; sudo is used only for the two NVFlash reads." >&2
  exit 1
fi
NVFLASH=$(realpath -- "$1")
ROOT=$(cd -- "$(dirname -- "$0")" && pwd)
[[ $(cat /sys/class/dmi/id/product_name) == 'GT62VR 7RE' ]] || {
  echo "Unexpected laptop model; stop." >&2; exit 1;
}
[[ $(cat /sys/bus/pci/devices/0000:01:00.0/vendor) == 0x10de &&
   $(cat /sys/bus/pci/devices/0000:01:00.0/device) == 0x1be1 &&
   $(cat /sys/bus/pci/devices/0000:01:00.0/subsystem_vendor) == 0x1462 &&
   $(cat /sys/bus/pci/devices/0000:01:00.0/subsystem_device) == 0x11bc ]] || {
  echo "Unexpected GPU; stop." >&2; exit 1;
}
command -v python3 >/dev/null
sudo -v
DEST=$(mktemp -d "$ROOT/backups-XXXXXXXX")
echo "Reading GPU index 0 twice; firmware will not be written. Destination: $DEST"
sudo "$NVFLASH" --index=0 --save "$DEST/read1.partial"
sudo "$NVFLASH" --index=0 --save "$DEST/read2.partial"
# Redirect through the invoking user's shell so the checked files remain user-owned.
sudo cat "$DEST/read1.partial" > "$DEST/read1.checked"
sudo cat "$DEST/read2.partial" > "$DEST/read2.checked"
python3 - "$DEST" <<'PYTHON'
from pathlib import Path
import hashlib, json, re, sys
p=Path(sys.argv[1])
a=(p/'read1.checked').read_bytes(); b=(p/'read2.checked').read_bytes()
if a!=b:
    raise SystemExit('Reads differ; no verified backup created.')
if not 131072 <= len(a) <= 2097152 or a[:2]!=b'\x55\xaa':
    raise SystemExit('Invalid ROM header or unexpected length; no verified backup created.')
match=re.search(rb'Version ([0-9A-Fa-f.]+)', a)
if not match:
    raise SystemExit('Cannot identify VBIOS version; no verified backup created.')
version=match.group(1).decode('ascii')
out=p/f'current-vbios-{version}.rom'
out.write_bytes(a)
(p/'SHA256SUMS').write_text(hashlib.sha256(a).hexdigest()+'  '+out.name+'\n')
(p/'verification.json').write_text(json.dumps({
    'type':'VBIOS readback', 'version':version, 'bytes':len(a),
    'two_reads_identical':True, 'method':'NVFlash --index=0 --save',
    'limitation':'Two matching reads are not a tested hardware recovery procedure.'
},indent=2)+'\n')
print('Verified backup:',out)
PYTHON
rm -- "$DEST/read1.checked" "$DEST/read2.checked"
sudo rm -- "$DEST/read1.partial" "$DEST/read2.partial"
echo "No firmware was flashed. System BIOS is NOT backed up by this script."
echo "Send this backup directory for review before committing it."
