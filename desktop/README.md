# Strata 0.2.41: Qwen4 + Nano Compact (Ubuntu)

Deployment for j0schihatake. Signed control, Qwen4 and Nano engines are 0.1.93 (CUDA12, Pascal sm_61). Model binaries, engine archives, logs and credentials are not versioned.

- Qwen4: native GGUF profile `local/strata-qwen4-iq4_xs.json`; API context 1,048,576.
- Nano: `local/strata-nano-compact.json`; existing verified Compact weights; configured API context 1,048,576. The signed engine actually started with elastic BF16 KV despite the planner's memory warning for 1M. Its maximum elastic cache is 10 GiB, greater than the physical GPU's free VRAM, so an API-advertised 1M is not proof of full 1M token capacity. The verified 524,288 fallback is `local/strata-nano-compact-512k.json`. Use the fallback if a long request fails. Neither profile is a full-context stress test.
- Nano source: https://huggingface.co/strata-engine/NemoChonk-Nano-95B-A7B-Preview-Strata/resolve/d0bfcb0caf0f74feb6537c84bc82a1efff98fb36/NemoChonk-Nano-95B-A7B-Compact.strata
- Nano file: `model/nemochonk-data/models/nemochonk/NemoChonk-Nano-95B-A7B-Compact.strata`, 38,153,666,560 bytes, SHA-256 `27d479070590101277acbeed0efdc0c525b0ee06bbc5b14d464e208560a60812`. Both models use read-only weights (0444).
- The retired IQ2_XS profile is removed. Historical scripts and records are retained; do not invoke the retired profile.
- Only localhost:8080, one model at a time; the launcher does not stop unrelated processes.

## Installation on the existing laptop
Run from the canonical checkout after reviewing these files. Existing profiles and model data must already be present. No sudo.

```bash
cd "$HOME/Program/Strata"
install -Dm755 tools/strata-bt-model.sh "$HOME/.local/bin/strata-bt-model.sh"
install -Dm644 systemd/strata-qwen4.service "$HOME/.config/systemd/user/strata-qwen4.service"
install -Dm644 systemd/strata-nano.service "$HOME/.config/systemd/user/strata-nano.service"
for name in strata-qwen4 strata-nano strata-stop; do
  install -Dm644 "desktop/$name.desktop" "$HOME/Desktop/$name.desktop"
  desktop-file-validate "$HOME/Desktop/$name.desktop"
done
systemctl --user daemon-reload
```

The desktop entries are the two model launchers and the stop-both launcher. The user units are not enabled at login. When the verified weights, tokenizer and signed engine are already installed, use the desktop entries or `~/.local/bin/strata-bt-model.sh nano --no-open` (or `qwen4`, `stop`).

## Acceptance (2026-12-25)

- Qwen4 returned OK, short generation ~23.1 tok/s, 7,443 MiB VRAM.
- Nano with 524,288 API context returned 4 for 2+2, short generation ~13 tok/s; the user service repeated the test at ~12.6 tok/s. A separate 1,048,576 elastic KV launch also returned 4, short generation ~10.7 tok/s. Both configurations are preserved.
- Both user services stopped, port 8080 free, VRAM back to 511 MiB.
- Nano exact file size and publisher SHA-256 checked, permissions 0444. No full-context stress test performed.
