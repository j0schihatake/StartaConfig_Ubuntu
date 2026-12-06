#!/usr/bin/env python3
"""Combine the prepared Strata Qwen4 trunk and its PLE tensor without requantization."""
import argparse
import hashlib
import json
from pathlib import Path
import shutil
import sys


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("--trunk", required=True, type=Path)
    p.add_argument("--ple", required=True, type=Path)
    p.add_argument("--output", required=True, type=Path)
    p.add_argument("--report", required=True, type=Path)
    a = p.parse_args()
    root = Path(__file__).resolve().parents[1]
    controls = root / "local/components/control"
    active = json.loads((controls / "active.json").read_text())
    control = controls / active["folder"]
    sys.path.insert(0, str(control / "tools"))
    from _paths import gguf_lib
    gguf = gguf_lib()
    trunk = gguf.GGUFReader(str(a.trunk))
    ple = gguf.GGUFReader(str(a.ple))
    architecture = trunk.fields["general.architecture"].contents()
    if architecture != "qwen4exp" or int(trunk.fields["qwen4exp.block_count"].contents()) != 40:
        raise SystemExit("Expected a prepared 40-layer Qwen4 trunk")
    extra = [t for t in ple.tensors if t.name == "per_layer_token_embd.weight"]
    if len(extra) != 1 or any(t.name == extra[0].name for t in trunk.tensors):
        raise SystemExit("Expected exactly one new PLE tensor")
    tensors = list(trunk.tensors) + extra
    expected_bytes = sum(t.data.nbytes for t in tensors)
    a.output.parent.mkdir(parents=True, exist_ok=True)
    if shutil.disk_usage(a.output.parent).free < expected_bytes + 2 * 1024**3:
        raise SystemExit("Not enough SSD space for the merged GGUF and 2 GiB reserve")
    partial = a.output.with_name(a.output.name + ".building")
    if a.output.exists() or partial.exists():
        raise SystemExit("Output or unfinished output already exists; inspect before replacing")
    writer = gguf.GGUFWriter(str(partial), arch=architecture)
    writer.data_alignment = trunk.alignment
    for key, field in trunk.fields.items():
        if key.startswith("GGUF.") or key == "general.architecture" or key.startswith("split."):
            continue
        subtype = gguf.GGUFValueType(field.types[1]) if len(field.types) > 1 else None
        writer.add_key_value(key, field.contents(), gguf.GGUFValueType(field.types[0]), subtype)
    expected = {}
    for i, t in enumerate(tensors):
        digest = hashlib.sha256(memoryview(t.data).cast("B")).hexdigest()
        expected[t.name] = (int(t.tensor_type), tuple(int(v) for v in t.shape), digest)
        writer.add_tensor(t.name, t.data, raw_dtype=t.tensor_type)
        if i % 128 == 0 or i + 1 == len(tensors):
            print(f"Read original tensor bytes: {i + 1}/{len(tensors)}", flush=True)
    print(f"Writing one GGUF, {expected_bytes / 1e9:.2f} GB tensor payload", flush=True)
    writer.write_header_to_file()
    writer.write_kv_data_to_file()
    writer.write_tensors_to_file()
    writer.close()
    merged = gguf.GGUFReader(str(partial))
    if len(merged.tensors) != len(expected):
        raise SystemExit("Merged tensor count mismatch")
    for i, t in enumerate(merged.tensors):
        actual = (int(t.tensor_type), tuple(int(v) for v in t.shape), hashlib.sha256(memoryview(t.data).cast("B")).hexdigest())
        if expected.get(t.name) != actual:
            raise SystemExit(f"Tensor data changed: {t.name}")
        if i % 128 == 0 or i + 1 == len(merged.tensors):
            print(f"Verified unchanged tensors: {i + 1}/{len(merged.tensors)}", flush=True)
    with partial.open("rb") as f:
        digest = hashlib.file_digest(f, "sha256").hexdigest()
    partial.replace(a.output)
    report = {"file": str(a.output), "bytes": a.output.stat().st_size, "sha256": digest,
              "architecture": architecture, "trunk_layers": 40, "tensor_count": len(expected),
              "tensor_bytes_unchanged": True, "requantized": False,
              "purpose": "prepared Strata GGUF; pack and tokenizer required separately"}
    a.report.write_text(json.dumps(report, indent=2) + "\n")
    print(json.dumps(report), flush=True)


if __name__ == "__main__":
    main()
