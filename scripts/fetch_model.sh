#!/usr/bin/env bash
# Download the qwen2.5:7b Q4_K_M GGUF (official Qwen repo, split into 2 shards)
# into the macOS bundle Resources dir, verifying sha256. Idempotent.
#
# llama.cpp loads the split model automatically when pointed at shard 1
# (qwen2.5-7b-instruct-q4_k_m-00001-of-00002.gguf); both shards must sit
# side-by-side in the same directory.
set -euo pipefail

DEST_DIR="macos/Runner/Resources"
BASE_URL="https://huggingface.co/Qwen/Qwen2.5-7B-Instruct-GGUF/resolve/main"

# "<filename> <sha256>"
FILES=(
  "qwen2.5-7b-instruct-q4_k_m-00001-of-00002.gguf dfce12e3862a5283ccfb88221b48480e58745165de856439950d0f22590580db"
  "qwen2.5-7b-instruct-q4_k_m-00002-of-00002.gguf 539cf93f78e887edea1c04e2d7d8cdaca9d01dae9c9025bcb8accbe29df3d72a"
)

mkdir -p "$DEST_DIR"
for entry in "${FILES[@]}"; do
  name="${entry%% *}"
  sha="${entry##* }"
  dest="$DEST_DIR/$name"
  if [[ -f "$dest" ]] && echo "$sha  $dest" | shasum -a 256 -c - >/dev/null 2>&1; then
    echo "✓ $name present and verified"
    continue
  fi
  echo "↓ downloading $name …"
  curl -L --fail --progress-bar -o "$dest" "$BASE_URL/$name?download=true"
  echo "  verifying sha256 …"
  echo "$sha  $dest" | shasum -a 256 -c -
done
echo "✓ model ready in $DEST_DIR (2 shards; point llama.cpp at shard 1)"
