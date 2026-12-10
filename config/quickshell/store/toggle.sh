#!/usr/bin/env bash
# Toggle the cyan1de store, starting the daemon on first use.
if qs ipc -c store call store toggle >/dev/null 2>&1; then
    exit 0
fi

qs -c store -d >/dev/null 2>&1

for _ in 1 2 3 4 5 6 7 8 9 10; do
    sleep 0.05
    if qs ipc -c store call store toggle >/dev/null 2>&1; then
        exit 0
    fi
done

exit 1
