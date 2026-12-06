#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
python3 scripts/prepare.py
cd obs-studio
cmake --preset macos -DCMAKE_OSX_ARCHITECTURES=arm64 \
  -DCMAKE_C_COMPILER=/usr/bin/clang -DCMAKE_CXX_COMPILER=/usr/bin/clang++ \
  -DCMAKE_Swift_COMPILER=/usr/bin/swiftc \
  -DOBS_VERSION_OVERRIDE=33.0.1-tapemydesk.6b65810 -DSPARKLE_APPCAST_URL= \
  -DENABLE_VIRTUALCAM=ON
cmake --build build_macos --config RelWithDebInfo --target obs-studio --parallel "${BUILD_JOBS:-4}"
echo "Built $(pwd)/build_macos/frontend/RelWithDebInfo/TapeMyDesk.app"
