#!/usr/bin/env bash
# Baut dist/Wellensystem-Mod.zip (wird vom Installer ueber raw.githubusercontent.com geladen).
# Bei jeder neuen Version ausfuehren!
set -e
cd "$(dirname "$0")/.."
mkdir -p dist && rm -f dist/Wellensystem-Mod.zip
zip -qrX dist/Wellensystem-Mod.zip mod
unzip -p dist/Wellensystem-Mod.zip mod/Wellensystem/mod.json | grep '"Version"'
