#!/usr/bin/env python3
"""Copy prepared Qwen4 runtime weights to the repository SSD; keep source downloads intact."""
import argparse
import hashlib
import json
from pathlib import Path
import shutil


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("source_config", type=Path)
    p.add_argument("--source-root", type=Path, default=Path("/mnt/D/Strata/Qwen4"))
    a = p.parse_args()
    root = Path(__file__).resolve().parents[1]
    source = a.source_root.resolve()
    dest = root / "model"
    model_dest = dest / "models/Qwen4_IQ4_XS"
    pack_dest = dest / "packs/qwen4-iq4_xs"
    cfg = json.loads(a.source_config.read_text())
    if "qwen4" not in str(cfg.get("model_name", "")).lower():
        p.error("source config is not Qwen4")
    cfg.pop("api_key", None)
    args = cfg.get("args", [])
    pack_source = Path(args[args.index("--pack") + 1]) if "--pack" in args else None
    model_source = source / "models/qwen4-35b-a3b"
    def destination(path):
        if pack_source is not None and path.is_relative_to(pack_source):
            return pack_dest / path.relative_to(pack_source)
        if path.is_relative_to(model_source):
            return model_dest / path.relative_to(model_source)
        return dest / "qwen4-support" / path.relative_to(source)
    paths = []
    for value in [*cfg.get("args", []), cfg.get("tokenizer", ""), *cfg.get("lib_dirs", [])]:
        if isinstance(value, str) and value.startswith(str(source) + "/"):
            path = Path(value)
            if not path.exists():
                raise SystemExit(f"Required runtime input is missing: {path}")
            paths.append(path)
    exe = cfg.get("exe", "")
    if isinstance(exe, str) and exe.startswith(str(source) + "/"):
        paths.append(Path(exe).parent)
    tops = []
    for path in sorted(set(paths), key=lambda x: len(x.parts)):
        if not any(path == parent or path.is_relative_to(parent) for parent in tops):
            tops.append(path)
    files = sorted({f for path in tops for f in (path.rglob("*") if path.is_dir() else [path]) if f.is_file()})
    total = sum(f.stat().st_size for f in files)
    probe = dest if dest.exists() else root / "model"
    need = sum(f.stat().st_size for f in files if not (destination(f)).exists())
    if shutil.disk_usage(probe).free < need + 2 * 1024**3:
        raise SystemExit(f"SSD needs at least {need / 1e9 + 2.15:.1f} GB free")
    print(f"Copying {len(files)} runtime files, {total / 1e9:.2f} GB to {dest}", flush=True)
    result = []
    for src in files:
        target = destination(src)
        target.parent.mkdir(parents=True, exist_ok=True)
        if target.is_file() and src.samefile(target):
            with target.open("rb") as inp:
                digest = hashlib.file_digest(inp, "sha256").hexdigest()
            result.append({"path": str(target), "bytes": target.stat().st_size, "sha256": digest})
            print(f"Already on SSD: {target.name}", flush=True)
            continue
        if target.is_file() and target.stat().st_size == src.stat().st_size:
            with src.open("rb") as inp, target.open("rb") as old:
                source_sha = hashlib.file_digest(inp, "sha256").hexdigest()
                target_sha = hashlib.file_digest(old, "sha256").hexdigest()
            if source_sha == target_sha:
                result.append({"path": str(target), "bytes": target.stat().st_size, "sha256": source_sha})
                print(f"Already verified: {target.name}", flush=True)
                continue
        if shutil.disk_usage(target.parent).free < src.stat().st_size + 2 * 1024**3:
            raise SystemExit(f"Not enough SSD space to copy {src.name}; existing files kept")
        digest = hashlib.sha256()
        temporary = target.with_name(target.name + ".copying")
        print(f"Copying {src.name} ({src.stat().st_size / 1e9:.2f} GB)", flush=True)
        with src.open("rb") as inp, temporary.open("wb") as out:
            while block := inp.read(8 * 1024**2):
                digest.update(block)
                out.write(block)
        shutil.copystat(src, temporary)
        temporary.replace(target)
        result.append({"path": str(target), "bytes": target.stat().st_size, "sha256": digest.hexdigest()})
    def move(value):
        return str(destination(Path(value))) if isinstance(value, str) and value.startswith(str(source) + "/") else value
    cfg["args"] = [move(v) for v in cfg.get("args", [])]
    cfg["args_written"] = list(cfg["args"])
    cfg["thinking"] = "off"
    cfg["effort"] = "off"
    cfg["exe"] = move(cfg["exe"])
    cfg["tokenizer"] = move(cfg["tokenizer"])
    cfg["lib_dirs"] = [move(v) for v in cfg.get("lib_dirs", [])]
    cfg.update(cwd=str(root / "local/terminal"), log=str(root / "local/qwen4-engine.log"), host="127.0.0.1", port=8081,
               lazy_load=True, idle_unload_s=300, open_browser=False)
    out = root / "local/strata-qwen4-iq4_xs.json"
    out.write_text(json.dumps(cfg, ensure_ascii=False, indent=2) + "\n")
    (model_dest / "runtime-SHA256.json").write_text(json.dumps(result, indent=2) + "\n")
    print(f"Prepared {out}; archives retained at {source}", flush=True)


if __name__ == "__main__":
    main()
