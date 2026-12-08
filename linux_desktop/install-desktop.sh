#!/bin/sh
# Aeloxis (Linux): install the icon + file type for the current user (no root).   remove:  sh install-desktop.sh --remove
# An ELF program cannot carry an icon inside itself (Linux has no such thing), so the icon is attached to the
# FILE TYPE (*.axis, *.axl) and to a menu entry, exactly like other languages do.
set -e
H="$(cd "$(dirname "$0")" && pwd)"; D="${XDG_DATA_HOME:-$HOME/.local/share}"
if [ "$1" = "--remove" ]; then
  for s in 16 32 48 256; do rm -f "$D/icons/hicolor/${s}x${s}/apps/aeloxis.png" "$D/icons/hicolor/${s}x${s}/mimetypes/text-x-aeloxis.png" "$D/icons/hicolor/${s}x${s}/apps/aeloxislibc.png" "$D/icons/hicolor/${s}x${s}/mimetypes/text-x-aeloxislibc.png"; done
  rm -f "$D/applications/aeloxis.desktop" "$D/mime/packages/application-x-aeloxis.xml"
else
  for s in 16 32 48 256; do
    mkdir -p "$D/icons/hicolor/${s}x${s}/apps" "$D/icons/hicolor/${s}x${s}/mimetypes"
    cp "$H/icons/aeloxis-$s.png" "$D/icons/hicolor/${s}x${s}/apps/aeloxis.png"
    cp "$H/icons/aeloxis-$s.png" "$D/icons/hicolor/${s}x${s}/mimetypes/text-x-aeloxis.png"
    cp "$H/icons/aeloxislibc-$s.png" "$D/icons/hicolor/${s}x${s}/apps/aeloxislibc.png"
    cp "$H/icons/aeloxislibc-$s.png" "$D/icons/hicolor/${s}x${s}/mimetypes/text-x-aeloxislibc.png"
  done
  mkdir -p "$D/applications" "$D/mime/packages"
  cp "$H/aeloxis.desktop" "$D/applications/"; cp "$H/application-x-aeloxis.xml" "$D/mime/packages/"
fi
command -v update-mime-database >/dev/null && update-mime-database "$D/mime" >/dev/null 2>&1 || true
command -v update-desktop-database >/dev/null && update-desktop-database "$D/applications" >/dev/null 2>&1 || true
command -v gtk-update-icon-cache >/dev/null && gtk-update-icon-cache -q -t "$D/icons/hicolor" >/dev/null 2>&1 || true
echo "done: $D  (log out/in or restart the file manager if the icon does not show yet)"
