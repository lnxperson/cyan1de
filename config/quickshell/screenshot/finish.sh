#!/usr/bin/env bash
set -uo pipefail

# Finishes a native ScreencopyView capture: crops regions, writes the saved
# file, copies it when requested, and reports the result. No external
# screenshot utility is involved.

script_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=../capture/common.sh
source "$script_dir/../capture/common.sh"

temp="${1:-}"
mode="${2:-}"
crop_x="${3:-0}"
crop_y="${4:-0}"
crop_w="${5:-0}"
crop_h="${6:-0}"
display_name="${7:-}"

shot_dir="$HOME/Pictures"
shot_format="png"
shot_copy=1
capture_read_settings || true

fail() {
    capture_notify "Screenshot failed" "$1" "critical"
    [[ -n "$temp" ]] && rm -f "$temp"
    exit 1
}

[[ -f "$temp" ]] || fail "The captured frame was not written."
[[ "$mode" == "clipboard" || "$mode" == "output" || "$mode" == "region" ]] \
    || fail "Unknown screenshot mode."
command -v ffmpeg >/dev/null 2>&1 || fail "ffmpeg is required to finish screenshots."

work_dir="$(mktemp -d "${XDG_RUNTIME_DIR:-/tmp}/cyan1de-shot.XXXXXX")" \
    || fail "Could not create a temporary folder."
trap 'rm -rf "$work_dir"' EXIT
full_png="$work_dir/full.png"
cp -- "$temp" "$full_png" || fail "Could not read the captured frame."
rm -f "$temp"
temp=""

final_png="$full_png"
if [[ "$mode" == "clipboard" || "$mode" == "region" ]]; then
    [[ "$crop_x" =~ ^[0-9]+$ && "$crop_y" =~ ^[0-9]+$ \
        && "$crop_w" =~ ^[0-9]+$ && "$crop_h" =~ ^[0-9]+$ ]] \
        || fail "Invalid region coordinates."
    (( crop_w > 0 && crop_h > 0 )) || fail "Invalid region size."

    final_png="$work_dir/region.png"
    ffmpeg -hide_banner -loglevel error -y -i "$full_png" \
        -vf "crop=${crop_w}:${crop_h}:${crop_x}:${crop_y}" \
        -frames:v 1 "$final_png" >/dev/null 2>&1 \
        || fail "Could not crop the captured frame."
fi

if [[ "$mode" == "clipboard" ]]; then
    if ! command -v wl-copy >/dev/null 2>&1; then
        fail "wl-copy is required to copy screenshots."
    fi
    wl-copy -t image/png < "$final_png" >/dev/null 2>&1 \
        || fail "Could not copy the screenshot to the clipboard."
    capture_notify "Screenshot copied" "Region selection is on the clipboard."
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
    ffmpeg -hide_banner -loglevel error -y -i "$final_png" \
        -q:v 3 "$final" >/dev/null 2>&1 || fail "Could not write the JPG screenshot."
else
    cp -- "$final_png" "$final" || fail "Could not write the screenshot."
fi

if [[ "$shot_copy" == "1" ]]; then
    if command -v wl-copy >/dev/null 2>&1; then
        mime="image/png"
        [[ "$extension" == "jpg" ]] && mime="image/jpeg"
        wl-copy -t "$mime" < "$final" >/dev/null 2>&1 || true
    fi
fi

capture_notify "Screenshot saved" "$final"
