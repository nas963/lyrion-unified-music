#!/usr/bin/env bash
# Copies the plugin and the tests into ~/unifiedmusic-test on the server and runs them.
# The live plugin and Lyrion are not touched.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
REMOTE=unifiedmusic-test

ssh -o BatchMode=yes lyrion "rm -rf ~/$REMOTE && mkdir -p ~/$REMOTE/lib/Plugins ~/$REMOTE/t"
if [ -d "$ROOT/src/UnifiedMusic" ]; then
    scp -q -r "$ROOT/src/UnifiedMusic" "lyrion:$REMOTE/lib/Plugins/"
fi
scp -q "$ROOT"/tests/perl/*.t "lyrion:$REMOTE/t/"
scp -q -r "$ROOT/tests/fixtures" "lyrion:$REMOTE/t/"
scp -q -r "$ROOT/packaging" "lyrion:$REMOTE/"
ssh -o BatchMode=yes lyrion "cd ~/$REMOTE && prove -r -I lib ${1:-t}"
