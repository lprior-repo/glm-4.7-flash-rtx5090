# GLM-4.7-Flash on RTX 5090 (Single GPU, 128k Context)

Run [GLM-4.7-Flash](https://huggingface.co/unsloth/GLM-4.7-Flash-GGUF) entirely on an RTX 5090 with 128k context window using llama.cpp.

## Why This Guide?

- **`--split-mode none` is broken for MoE models** - the only reliable fix is `CUDA_VISIBLE_DEVICES`
- **High CPU usage bug** - fixed in llama.cpp build 7900+ ([issue #18948](https://github.com/ggml-org/llama.cpp/issues/18948))
- **128k context** fits in 32GB VRAM with the right settings

## Requirements

- NVIDIA RTX 5090 (32GB VRAM)
- llama.cpp **build 7900+** (critical for CPU fix)
- ~18GB for Q4_K_XL model + ~6GB for KV cache

## Quick Start

### 1. Build llama.cpp (RTX 5090 / Blackwell)

```bash
git clone https://github.com/ggml-org/llama.cpp
cd llama.cpp

cmake -B build \
    -DBUILD_SHARED_LIBS=OFF \
    -DGGML_CUDA=ON \
    -DCMAKE_CUDA_ARCHITECTURES="120" \
    -DCMAKE_BUILD_TYPE=Release

# Use -j4 to avoid OOM during CUDA compilation
cmake --build build --config Release -j4 --target llama-server
```

### 2. Download the Model

```bash
pip install -U huggingface_hub

huggingface-cli download unsloth/GLM-4.7-Flash-GGUF \
    --local-dir ~/models/GLM-4.7-Flash-GGUF \
    --include "*UD-Q4_K_XL*"
```

### 3. Create Startup Script

```bash
cat > ~/start-glm47-flash.sh << 'EOF'
#!/bin/bash
# GLM 4.7 Flash - RTX 5090 ONLY with 128k context
# Based on: https://unsloth.ai/docs/models/glm-4.7-flash

MODEL_PATH="$HOME/models/GLM-4.7-Flash-GGUF/GLM-4.7-Flash-UD-Q4_K_XL.gguf"
LLAMA_SERVER="$HOME/dev/ai/llama.cpp/build/bin/llama-server"

# CRITICAL: Hide other GPUs - split-mode none is BROKEN for MoE
export CUDA_VISIBLE_DEVICES=0

exec "$LLAMA_SERVER" \
  --model "$MODEL_PATH" \
  --alias "glm-4.7-flash" \
  --host 0.0.0.0 \
  --port 52080 \
  --ctx-size 131072 \
  --jinja \
  --fit on \
  --seed 3407 \
  --temp 0.7 \
  --top-p 1.0 \
  --min-p 0.01 \
  --repeat-penalty 1.0
EOF

chmod +x ~/start-glm47-flash.sh
```

### 4. Create Systemd User Service

```bash
mkdir -p ~/.config/systemd/user

cat > ~/.config/systemd/user/glm-4.7-flash.service << 'EOF'
[Unit]
Description=GLM-4.7-Flash LLM Server (RTX 5090)
After=network.target

[Service]
Type=simple
Environment="CUDA_VISIBLE_DEVICES=0"
ExecStart=%h/dev/ai/llama.cpp/build/bin/llama-server \
    --model %h/models/GLM-4.7-Flash-GGUF/GLM-4.7-Flash-UD-Q4_K_XL.gguf \
    --alias glm-4.7-flash \
    --host 0.0.0.0 \
    --port 52080 \
    --ctx-size 131072 \
    --jinja \
    --fit on \
    --seed 3407 \
    --temp 0.7 \
    --top-p 1.0 \
    --min-p 0.01 \
    --repeat-penalty 1.0
Restart=on-failure
RestartSec=10

[Install]
WantedBy=default.target
EOF

systemctl --user daemon-reload
systemctl --user enable glm-4.7-flash.service
systemctl --user start glm-4.7-flash.service
```

### 5. Verify

```bash
# Check service status
systemctl --user status glm-4.7-flash.service

# Test the API
curl -s http://localhost:52080/v1/chat/completions \
  -H "Content-Type: application/json" \
  -d '{"model":"glm-4.7-flash","messages":[{"role":"user","content":"Hello"}]}'
```

## Key Flags Explained

| Flag | Purpose |
|------|---------|
| `CUDA_VISIBLE_DEVICES=0` | **CRITICAL** - Hide other GPUs, forces single-GPU mode |
| `--ctx-size 131072` | 128k context window |
| `--jinja` | Required for correct chat template |
| `--fit on` | Auto-fit model to available VRAM |
| `--repeat-penalty 1.0` | Disabled per Unsloth docs |
| `--min-p 0.01` | Unsloth recommended (llama.cpp default is 0.05) |

## VRAM Usage

| Component | Size |
|-----------|------|
| Q4_K_XL model | ~17 GB |
| KV cache (128k, f16) | ~6.4 GB |
| Compute buffers | ~0.5 GB |
| **Total** | **~24 GB** |

Leaves ~8GB headroom on 32GB card.

## Performance (RTX 5090, build 7900)

| Metric | Value |
|--------|-------|
| Prompt processing | ~276 tokens/sec |
| Generation | ~192 tokens/sec |
| CPU usage (idle) | ~10-15% |
| Graph splits | 2 |

## Troubleshooting

### High CPU Usage (700%+)
**Solution**: Update llama.cpp to build 7900+. This was a known bug with GLM-4.7-Flash ([#18948](https://github.com/ggml-org/llama.cpp/issues/18948)).

```bash
cd llama.cpp
git pull origin master
cmake --build build --config Release -j4 --target llama-server
```

### Model Splitting Across GPUs
**Solution**: Use `CUDA_VISIBLE_DEVICES=0`. The `--split-mode none` flag is broken for MoE architectures.

### OOM During Build
**Solution**: Use `-j4` instead of `-j` to limit parallel compilation jobs.

### Context Too Large
Reduce to 96k if needed:
```bash
--ctx-size 98304
```

## OpenCode Integration

Add to `~/.config/opencode/opencode.json`:

```json
{
  "provider": {
    "glm-local": {
      "npm": "@ai-sdk/openai-compatible",
      "name": "GLM-4.7-Flash Local (128K)",
      "options": {
        "baseURL": "http://localhost:52080/v1"
      },
      "models": {
        "glm-4.7-flash": {
          "name": "GLM-4.7-Flash 30B MoE Q4_K_XL (RTX 5090)",
          "limit": {
            "context": 131072,
            "output": 32768
          }
        }
      }
    }
  }
}
```

Then run:
```bash
opencode run -m glm-local/glm-4.7-flash "Hello"
```

## References

- [Unsloth GLM-4.7-Flash Docs](https://unsloth.ai/docs/models/glm-4.7-flash)
- [Unsloth GLM-4.7-Flash-GGUF](https://huggingface.co/unsloth/GLM-4.7-Flash-GGUF)
- [llama.cpp CPU Issue #18948](https://github.com/ggml-org/llama.cpp/issues/18948)
- [HuggingFace Discussion](https://huggingface.co/unsloth/GLM-4.7-Flash-GGUF/discussions/1)

## License

MIT
