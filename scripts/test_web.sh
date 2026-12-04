#!/usr/bin/env bash
# Runs the integration tests in a web export, in headless Chrome. Like scripts/test.sh, they need
# ULTRAVOX_API_KEY (which may be provided in a .env file at the repo root); without it, nothing runs.
#
# Requires Godot with its web export templates, google-chrome (or CHROME=...), and python3. The
# unit tests don't run here, since their fake server needs TCPServer, which web exports lack.
#
# Usage: scripts/test_web.sh
set -euo pipefail

cd "$(dirname "$0")/.."
GODOT="${GODOT:-godot}"
CHROME="${CHROME:-google-chrome}"
PORT="${WEB_TEST_PORT:-8060}"
TIMEOUT_SEC="${WEB_TEST_TIMEOUT:-300}"
EXPORT_DIR="build/web-test"
if [[ -f .env ]]; then
  set -a
  source .env
  set +a
fi

if [[ -z "${ULTRAVOX_API_KEY:-}" ]]; then
  echo "ULTRAVOX_API_KEY is not set, so there are no web tests to run."
  exit 0
fi

work_dir="$(mktemp -d)"
server_pid=""
chrome_pid=""
wrote_presets=false
cleanup() {
  [[ -n "$server_pid" ]] && kill "$server_pid" 2>/dev/null || true
  if [[ -n "$chrome_pid" ]]; then
    kill "$chrome_pid" 2>/dev/null || true
    wait "$chrome_pid" 2>/dev/null || true
  fi
  # The test preset temporarily replaces the developer's own export presets.
  if [[ "$wrote_presets" == true ]]; then
    if [[ -f "$work_dir/export_presets.cfg" ]]; then
      mv -f "$work_dir/export_presets.cfg" export_presets.cfg
    else
      rm -f export_presets.cfg
    fi
  fi
  # Chrome's child processes can still be writing to its profile for a moment after it exits.
  for _ in 1 2 3 4 5; do
    rm -rf "$work_dir" 2>/dev/null && return
    sleep 1
  done
  echo "Couldn't delete $work_dir."
}
trap cleanup EXIT
trap 'exit 130' INT TERM

if [[ -f export_presets.cfg ]]; then
  cp export_presets.cfg "$work_dir/export_presets.cfg"
fi
wrote_presets=true
cat > export_presets.cfg <<'EOF'
[preset.0]

name="Web Test"
platform="Web"
runnable=true
export_filter="all_resources"
include_filter="*.json,*.txt"
exclude_filter="build/*"
export_path=""
script_export_mode=0

[preset.0.options]

variant/extensions_support=true
variant/thread_support=false
vram_texture_compression/for_desktop=true
html/export_icon=false
progressive_web_app/enabled=false
EOF

echo "Exporting the web test build..."
# Cleared first so that a failed export can't leave an earlier build to be tested.
rm -rf "$EXPORT_DIR"
mkdir -p "$EXPORT_DIR"
# Importing registers GDExtensions and global script classes, which a fresh checkout lacks.
"$GODOT" --headless --import >/dev/null 2>&1 || true
if ! "$GODOT" --headless --export-release "Web Test" "$EXPORT_DIR/index.html" >"$work_dir/export.log" 2>&1; then
  tail -20 "$work_dir/export.log"
  echo "The web export failed. Are Godot's web export templates installed?"
  exit 1
fi
# GUT finds tests by path, so scripts are exported as text (script_export_mode=0) rather than
# tokenized. Godot runs a scene passed as an argument instead of the main scene.
sed -i.bak 's|"args":\[\]|"args":["res://test/web/web_runner.tscn"]|' "$EXPORT_DIR/index.html"
rm -f "$EXPORT_DIR/index.html.bak"

query="$(python3 -c 'import os, urllib.parse; print(urllib.parse.urlencode({"dir": "res://test/integration", "ULTRAVOX_API_KEY": os.environ["ULTRAVOX_API_KEY"]}))')"
python3 -m http.server "$PORT" --bind 127.0.0.1 --directory "$EXPORT_DIR" >/dev/null 2>&1 &
server_pid=$!
sleep 1

echo "Running the tests in headless Chrome..."
log_file="$work_dir/chrome.log"
# Software WebGL (Godot requires WebGL 2) and fake media devices. DISPLAY is unset so Chrome
# doesn't try to use an X server that may not be reachable.
env -u DISPLAY -u WAYLAND_DISPLAY "$CHROME" --headless=new --no-sandbox --user-data-dir="$work_dir/profile" \
  --enable-logging=stderr --v=0 --ozone-platform=headless --use-angle=swiftshader --enable-unsafe-swiftshader \
  --autoplay-policy=no-user-gesture-required --use-fake-ui-for-media-stream --use-fake-device-for-media-stream \
  "http://127.0.0.1:$PORT/index.html?$query" >"$log_file" 2>&1 &
chrome_pid=$!

deadline=$((SECONDS + TIMEOUT_SEC))
result=""
while ((SECONDS < deadline)); do
  result="$(grep -ao 'GUT_WEB_RESULT[^"]*' "$log_file" | head -1 || true)"
  [[ -n "$result" ]] && break
  kill -0 "$chrome_pid" 2>/dev/null || break
  sleep 1
done

# The page's console output (GUT's report), without Chrome's own logging or source URLs.
grep -a 'CONSOLE' "$log_file" | sed -E 's/^.*CONSOLE[^]]*\] "//; s/", source: .*$//' || true

if [[ -z "$result" ]]; then
  echo "The web tests didn't finish within ${TIMEOUT_SEC}s."
  exit 1
fi
echo "$result"
failing="$(sed -E 's/.*failing=([0-9]+).*/\1/' <<<"$result")"
ran="$(sed -E 's/.*tests=([0-9]+).*/\1/' <<<"$result")"
if [[ "$failing" != "0" || "$ran" == "0" ]]; then
  echo "The web tests failed."
  exit 1
fi
