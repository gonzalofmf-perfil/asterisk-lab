#!/bin/bash
set -euo pipefail
mountpoint=/opt/ollama
install -d -m 755 "$mountpoint"
cd "$mountpoint"
if [[ ! -x bin/ollama ]]; then
    curl -fsSL -C - --retry 5 --retry-all-errors --speed-time 45 --speed-limit 1000 https://ollama.com/download/ollama-linux-amd64.tar.zst -o /opt/ollama/ollama.tar.zst
    tar --zstd -xf /opt/ollama/ollama.tar.zst --exclude='*cuda*' --exclude='*rocm*' --exclude='*vulkan*' --exclude='*jetpack*'
    rm -f /opt/ollama/ollama.tar.zst
fi
ln -sf /opt/ollama/bin/ollama /usr/local/bin/ollama
if ! id ollama >/dev/null 2>&1; then useradd --system --home-dir /opt/ollama/data --shell /usr/sbin/nologin ollama; fi
install -d -o ollama -g ollama /opt/ollama/data
cat > /etc/systemd/system/ollama.service <<'EOF'
[Unit]
Description=Ollama para la centralita
After=network-online.target
RequiresMountsFor=/opt/ollama

[Service]
User=ollama
Group=ollama
Environment=HOME=/opt/ollama/data
Environment=OLLAMA_HOST=127.0.0.1:11434
Environment=OLLAMA_MODELS=/opt/ollama/data/models
Environment=OLLAMA_NUM_PARALLEL=1
Environment=OLLAMA_MAX_LOADED_MODELS=1
Environment=OLLAMA_CONTEXT_LENGTH=2048
ExecStart=/opt/ollama/bin/ollama serve
Restart=on-failure
RestartSec=5

[Install]
WantedBy=multi-user.target
EOF
systemctl daemon-reload
systemctl enable --now ollama
for attempt in {1..20}; do curl -fsS http://127.0.0.1:11434/api/version && break; sleep 1; done
export HOME=/root
ollama pull tinyllama
ollama pull phi3:mini
ollama list
