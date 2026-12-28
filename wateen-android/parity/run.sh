#!/bin/bash
# Runs the same made-up days through the Swift and Kotlin cores and compares them.
# Needs Swift (GitHub's Ubuntu runners have it). KOTLIN_ONLY=1 skips Swift.
set -euo pipefail
here=$(cd "$(dirname "$0")/.." && pwd)
for zone in Asia/Riyadh America/New_York; do
  export TZ=$zone WATEEN_PARITY_DIR=$here/build/parity/$zone
  mkdir -p "$WATEEN_PARITY_DIR"
  python3 "$here/parity/make_input.py" "$WATEEN_PARITY_DIR/input.json"
  (cd "$here" && ${GRADLE:-./gradlew} -q :shared:jvmTest --tests '*ParityTest*')
  if [ -z "${KOTLIN_ONLY:-}" ]; then
    swift test --package-path "$here/../Packages/WateenCore" --filter AndroidParityTests
    python3 "$here/parity/compare.py" "$WATEEN_PARITY_DIR" "$zone"
  fi
done
