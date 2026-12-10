#!/usr/bin/env bash
# sudo calls this for AUR installs. The store writes the password with mode
# 600 for the duration of the action and removes it afterwards.
file="${TMPDIR:-/tmp}/cyan1de-store-askpass"
if [ -r "$file" ]; then
    head -n 1 "$file"
else
    printf '\n'
fi
