"""Synchronise a Strata profile with its native GGUF before starting the service."""
import json
from pathlib import Path
import subprocess
import sys
import tempfile

ROOT = Path(__file__).resolve().parents[1]
SYSTEM = Path("/etc/strata/iq2-xs-performance.json")


def native_limit(args):
    control = ROOT / "local/components/control"
    active = json.loads((control / "active.json").read_text())
    sys.path.insert(0, str(control / active["folder"] / "tools"))
    from gguf_reader import GGUFFile

    metadata = GGUFFile(Path(args[args.index("--native") + 1])).metadata
    limit = metadata[metadata["general.architecture"] + ".context_length"]
    if type(limit) is not int or limit <= 0:
        raise ValueError(f"Invalid GGUF context_length: {limit!r}")
    return limit


def sync(path, apply):
    raw = path.read_bytes()
    profile = json.loads(raw)
    limit = native_limit(profile["args"])
    changed = False
    for key in ("args", "args_written"):
        if key not in profile:
            continue
        args = profile[key]
        if args.count("--max-context") != 1:
            raise ValueError(f"{key}: expected one --max-context")
        i = args.index("--max-context") + 1
        int(args[i])
        if args[i] != str(limit):
            args[i] = str(limit)
            changed = True
    if changed and apply:
        if path.is_symlink() or path.read_bytes() != raw:
            raise ValueError(f"Profile changed or symlinked: {path}")
        system = path == SYSTEM
        with tempfile.TemporaryDirectory(dir=None if system else path.parent) as tmp:
            new = Path(tmp) / path.name
            new.write_text(json.dumps(profile, indent=2, ensure_ascii=False) + "\n")
            if system:
                subprocess.run(["sudo", "install", "-m", "644", "-b", str(new), str(SYSTEM)], check=True)
            else:
                new.chmod(path.stat().st_mode & 0o777)
                new.replace(path)
    print(profile["model_name"], limit, int(changed))


if __name__ == "__main__":
    try:
        sync(Path(sys.argv[1]), sys.argv[2:] == ["--apply"])
    except (OSError, ImportError, ValueError, KeyError, IndexError, TypeError, subprocess.CalledProcessError) as e:
        sys.exit(f"Strata context: {e}")
