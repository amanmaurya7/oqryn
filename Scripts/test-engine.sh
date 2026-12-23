#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
ROOT="$PWD"
BIN="$ROOT/.build/engine-integration"
mkdir -p "$BIN"
FIXTURE="$(mktemp -d "$BIN/models.XXXXXXXX")"
trap 'rm -rf "$FIXTURE"' EXIT
python3 - "$ROOT/Models" "$FIXTURE" <<'PY'
import json, pathlib, os, shutil, sys
source, target = map(pathlib.Path,sys.argv[1:])
original=source/"manifests/registry.ollama.ai/library/qwen3.5/4b-q4_K_M"
manifest=json.loads(original.read_text())
for layer in [manifest["config"],*manifest["layers"]]:
    name=layer["digest"].replace(":","-")
    destination=target/"blobs"/name
    destination.parent.mkdir(parents=True,exist_ok=True)
    if not destination.exists():
        os.link(source/"blobs"/name,destination)
for relative in ["qwen3.5/4b-q4_K_M","aura-test-alias/latest"]:
    dest=target/"manifests/registry.ollama.ai/library"/relative
    dest.parent.mkdir(parents=True,exist_ok=True)
    shutil.copyfile(original,dest)
PY
export CLANG_MODULE_CACHE_PATH="$ROOT/.build/clang-cache"
swiftc -module-cache-path "$CLANG_MODULE_CACHE_PATH" Sources/AURA/Inference.swift Sources/AURA/LocalModels.swift Tests/AURATests/EngineIntegration.swift -o "$BIN/EngineIntegration"
cp "$ROOT/dist/Oqryn.app/Contents/MacOS/OqrynEngine" "$BIN/OqrynEngine"
"$BIN/EngineIntegration" "$FIXTURE"
