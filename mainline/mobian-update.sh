#!/bin/bash
# Copy the newest kernel modules and the phone's own files into the running Mobian
R=$(cd "$(dirname "$0")/.." && pwd)
tar -C "$R/out/mainline/modroot/lib/modules" --owner=0 --group=0 --mode=go-w --exclude=build -cz . | "$R/mainline/mssh" 'sudo tar -C /usr/lib/modules -xz && sudo depmod && echo modules copied'
tar -C "$R/mainline/mobian/files" --owner=0 --group=0 --mode=go-w -cz . | "$R/mainline/mssh" 'sudo tar -C / --no-overwrite-dir -xz && sudo glib-compile-schemas /usr/share/glib-2.0/schemas && sync && echo files copied'
