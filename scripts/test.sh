#!/bin/zsh
# Builds and runs the checks in Tests/main.swift, in a home folder of their own.
#
#   scripts/test.sh                                 run the checks
#   scripts/test.sh --pictures <folder> [presets…]  draw presets (the Trending Edits by default) to look at
#   scripts/test.sh --lyrics <title> <artist> <seconds>   search the real lyrics services
set -e
cd "$(dirname "$0")/.."
OUT=$PWD/build/tests
mkdir -p "$OUT/objects"
SOURCES=(Sources/*.swift(N) Tests/*.swift)
SOURCES=(${SOURCES:#Sources/main.swift})

# Keeping the pieces means a second run only compiles what changed.
{
  echo "{ \"\": { \"swift-dependencies\": \"$OUT/objects/all.swiftdeps\" }"
  for f in $SOURCES; do
    n=${${f:t:r}/#main/tests}
    echo ", \"$f\": { \"object\": \"$OUT/objects/$n.o\", \"swift-dependencies\": \"$OUT/objects/$n.swiftdeps\" }"
  done
  echo "}"
} > "$OUT/map.json"
swiftc -Onone -incremental -output-file-map "$OUT/map.json" -D TESTING -swift-version 5 -module-name CadenceTests \
  -target "$(uname -m)-apple-macos14.0" $SOURCES -o "$OUT/CadenceTests" 2> "$OUT/build.log" \
  || { grep -A6 "error:" "$OUT/build.log" || cat "$OUT/build.log"; exit 1; }

HOME_DIR=$(mktemp -d "${TMPDIR:-/tmp}/cadence-tests.XXXXXX")
trap 'rm -rf "$HOME_DIR"' EXIT
export CFFIXED_USER_HOME=$HOME_DIR
"$OUT/CadenceTests" "$@"
[[ "$1" == --* ]] || "$OUT/CadenceTests" --again
