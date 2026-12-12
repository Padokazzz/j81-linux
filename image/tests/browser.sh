#!/bin/sh
# SPDX-License-Identifier: GPL-2.0-only
set -eu
work=$(mktemp -d)
server=''
cleanup() {
    if [ -n "$server" ]; then
        kill "$server" 2>/dev/null || true
    fi
    rm -rf -- "$work"
}
trap cleanup EXIT
chmod 0755 "$work"
install -d -o j81 -g j81 -m 0700 "$work/profile" "$work/output"

python3 -u -m http.server 8080 --bind 127.0.0.1 --directory /usr/local/share/j81 \
    > "$work/http.log" 2>&1 &
server=$!

ready=false
for attempt in 1 2 3 4 5; do
    if wget -qO /dev/null http://127.0.0.1:8080/index.html; then
        ready=true
        break
    fi
    sleep 1
done
test "$ready" = true

timeout 90 su -s /bin/sh j81 -c "j81-browser --headless --no-remote \
    --profile '$work/profile' --screenshot '$work/output/page.png' \
    http://127.0.0.1:8080/"

grep -F 'GET / HTTP/1.' "$work/http.log"
python3 - "$work/output/page.png" <<'PY'
from pathlib import Path
import struct
import sys

image = Path(sys.argv[1]).read_bytes()
assert image[:16] == b"\x89PNG\r\n\x1a\n\x00\x00\x00\x0dIHDR"
width, height = struct.unpack(">II", image[16:24])
assert width >= 640 and height >= 480
print(f"J81_FIREFOX_RENDER_OK {width}x{height}")
PY
