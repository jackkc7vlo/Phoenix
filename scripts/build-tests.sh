#!/usr/bin/env bash

set -euo pipefail

PROJECT_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$PROJECT_ROOT"

JOBS="${BUILD_JOBS:-4}"

echo "=== Configuring unit tests ==="

cmake -S code/test \
      -B code/test/build \
      -DCMAKE_BUILD_TYPE=Debug \
      -DCMAKE_EXPORT_COMPILE_COMMANDS=ON

echo "=== Building unit tests ==="

cmake --build code/test/build --parallel "$JOBS"

echo "=== Running unit tests ==="

ctest --test-dir code/test/build --output-on-failure

echo "=== Unit tests complete ==="
