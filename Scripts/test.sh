#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p .build/clang-cache
export CLANG_MODULE_CACHE_PATH="$PWD/.build/clang-cache"
swiftc -module-cache-path "$CLANG_MODULE_CACHE_PATH" -I Sources/CSQLite Sources/AURA/Storage.swift Sources/AURA/Documents.swift Tests/AURATests/StorageTests.swift -o .build/aura-storage-tests
.build/aura-storage-tests
swiftc Sources/AURA/LocalModels.swift Tests/AURATests/ModelCatalogTests.swift -o .build/aura-model-tests
.build/aura-model-tests
swiftc -module-cache-path "$CLANG_MODULE_CACHE_PATH" Sources/AURA/Theme.swift Sources/AURA/PromptEditor.swift Tests/AURATests/PromptKeyTests.swift -o .build/aura-key-tests
.build/aura-key-tests
