#!/usr/bin/env bash
set -uo pipefail

# Completes an edited screenshot. The QML editor has already cropped and drawn
# on a PNG in XDG_RUNTIME_DIR; this helper only copies or saves that file.

script_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=../capture/common.sh
source "$script_dir/../capture/common.sh"

image="${1:-}"
mode="${2:-copy}"

shot_dir="$HOME/Pictures"
shot_format="png"
shot_copy=1
capture_read_settings || true

fail() {
    capture_notify "Screenshot failed" "$1" "critical"
    exit 1
}

[[ -f "$image" ]] || fail "The edited screenshot was not written."
[[ "$mode" == "copy" || "$mode" == "save" ]] || fail "Unknown screenshot action."
trap 'rm -f -- "$image"' EXIT

if [[ "$mode" == "copy" ]]; then
    command -v wl-copy >/dev/null 2>&1 || fail "wl-copy is required to copy screenshots."
    wl-copy -t image/png < "$image" >/dev/null 2>&1 \
        || fail "Could not copy the screenshot to the clipboard."
    capture_notify "Screenshot copied" "The edited screenshot is on the clipboard."
    exit 0
fi

mkdir -p "$shot_dir" || fail "Cannot create screenshot directory: $shot_dir"

stamp="$(date +%Y-%m-%d_%H-%M-%S)"
base="cyan1de-$stamp"
extension="png"
[[ "$shot_format" == "jpg" ]] && extension="jpg"

final="$shot_dir/$base.$extension"
suffix=0
while [[ -e "$final" ]]; do
    suffix=$((suffix + 1))
    final="$shot_dir/$base-$suffix.$extension"
done

if [[ "$extension" == "jpg" ]]; then
    command -v ffmpeg >/dev/null 2>&1 || fail "ffmpeg is required for JPG screenshots."
    ffmpeg -hide_banner -loglevel error -y -i "$image" \
        -q:v 3 "$final" >/dev/null 2>&1 || fail "Could not write the JPG screenshot."
else
    cp -- "$image" "$final" || fail "Could not write the screenshot."
fi

if [[ "$shot_copy" == "1" ]] && command -v wl-copy >/dev/null 2>&1; then
    mime="image/png"
    [[ "$extension" == "jpg" ]] && mime="image/jpeg"
    wl-copy -t "$mime" < "$final" >/dev/null 2>&1 || true
fi

capture_notify "Screenshot saved" "$final"
