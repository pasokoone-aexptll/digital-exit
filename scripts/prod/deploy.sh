#!/bin/bash
# bash -x でも入力する秘密を shell 変数に持たない。
set +x
set -euo pipefail
exec python3 -B "$(dirname "$0")/deploy.py" "$@"
