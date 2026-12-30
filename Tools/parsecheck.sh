#!/bin/bash
set -euo pipefail

cd "$(dirname "$0")/.."
OUT="${TMPDIR:-/tmp}/arrayvision-parsecheck"
swiftc -O -o "$OUT" \
  ArrayVision/Core/Models.swift \
  ArrayVision/Core/Crypto.swift \
  ArrayVision/Core/XMLNode.swift \
  ArrayVision/Core/SoundvisionParser.swift \
  ArrayVision/Core/ArrayCalcParser.swift \
  ArrayVision/Core/SpeakerBoxDatabase.swift \
  ArrayVision/Core/RiggingFrameDatabase.swift \
  ArrayVision/Core/SoundVisionMeshDatabase.swift \
  ArrayVision/Core/CSVExport.swift \
  Tools/ParseCheck/main.swift \
  -lsqlite3
"$OUT" "$@"
