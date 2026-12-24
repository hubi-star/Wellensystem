#!/usr/bin/env bash
# Wellensystem - Installer fuer Linux (Steam / Proton / Flatpak / Lutris)
# Benutzung:
#   Doppelklick (oeffnet automatisch ein Terminal-Fenster)
#   bash install.sh                  -> Titanfall 2 automatisch suchen
#   bash install.sh /pfad/zu/Titanfall2
#   bash install.sh --uninstall      -> Mod wieder entfernen
#   bash install.sh --offline        -> ohne Update-Pruefung (nur Version aus dem Archiv)
# Ist die Mod schon installiert, wird die alte Version automatisch
# geloescht und durch die neue ersetzt.

set -u

SELF="$(readlink -f "${BASH_SOURCE[0]}")"
SCRIPT_DIR="$(dirname "$SELF")"

# ---------------------------------------------------------------------
# Per Doppelklick gestartet (kein Terminal)? -> Terminal-Fenster oeffnen
# ---------------------------------------------------------------------
if [ ! -t 0 ] && [ -z "${WS_IN_TERMINAL:-}" ]; then
    export WS_IN_TERMINAL=1
    if [ -n "${DISPLAY:-}${WAYLAND_DISPLAY:-}" ]; then
        for term in x-terminal-emulator gnome-terminal kgx ptyxis konsole xfce4-terminal mate-terminal \
                    tilix terminator lxterminal qterminal deepin-terminal kitty alacritty wezterm foot xterm; do
            command -v "$term" >/dev/null 2>&1 || continue
            case "$term" in
                gnome-terminal|kgx|ptyxis) "$term" -- bash "$SELF" "$@" ;;
                xfce4-terminal|mate-terminal|terminator) "$term" -x bash "$SELF" "$@" ;;
                wezterm) wezterm start -- bash "$SELF" "$@" ;;
                kitty|foot) "$term" bash "$SELF" "$@" ;;
                *) "$term" -e bash "$SELF" "$@" ;;
            esac
            # Terminal konnte gestartet werden -> der Installer laeuft dort weiter
            [ $? -eq 0 ] && exit 0
        done 2>/dev/null
    fi
    # Kein Terminal moeglich: ohne Fenster weiterlaufen und am Ende eine Meldung zeigen
    export WS_GUI_ONLY=1
    WS_LOG="$(mktemp)"
    exec > "$WS_LOG" 2>&1
fi

finish() {
    local code=$?
    if [ -n "${WS_GUI_ONLY:-}" ]; then
        local title="Wellensystem-Installer"
        [ $code -eq 0 ] && title="$title: Fertig" || title="$title: Fehler"
        if command -v zenity >/dev/null 2>&1; then
            zenity --text-info --title="$title" --filename="$WS_LOG" --width=650 --height=450 2>/dev/null
        elif command -v kdialog >/dev/null 2>&1; then
            kdialog --title "$title" --textbox "$WS_LOG" 650 450 2>/dev/null
        elif command -v notify-send >/dev/null 2>&1; then
            notify-send "$title" "$(tail -n 6 "$WS_LOG")"
        fi
    elif [ -n "${WS_IN_TERMINAL:-}" ]; then
        echo
        read -r -p "Enter drücken zum Schließen ..." _
    fi
}
trap finish EXIT

MOD_NAME="Wellensystem"
MOD_SRC="$SCRIPT_DIR/mod/$MOD_NAME"

UNINSTALL=0
OFFLINE=0
GITHUB_REPO="hubi-star/Wellensystem"
GAME_DIR=""
for arg in "$@"; do
    case "$arg" in
        --uninstall|-u) UNINSTALL=1 ;;
        --offline) OFFLINE=1 ;;
        *) GAME_DIR="$arg" ;;
    esac
done

echo "=========================================="
echo "  Wellensystem - Titanfall 2 Northstar Mod"
echo "=========================================="

mod_version() {
    grep -oP '"Version"\s*:\s*"\K[^"]+' "$1/mod.json" 2>/dev/null | head -n1
}

is_tf2_dir() {
    [ -f "$1/Titanfall2.exe" ]
}

find_game_dir() {
    local candidates=()
    local steam_roots=(
        "$HOME/.steam/steam"
        "$HOME/.steam/root"
        "$HOME/.local/share/Steam"
        "$HOME/.var/app/com.valvesoftware.Steam/.local/share/Steam"
        "$HOME/snap/steam/common/.local/share/Steam"
    )

    for root in "${steam_roots[@]}"; do
        [ -d "$root" ] || continue
        candidates+=("$root/steamapps/common/Titanfall2")
        local vdf="$root/steamapps/libraryfolders.vdf"
        if [ -f "$vdf" ]; then
            while IFS= read -r lib; do
                candidates+=("$lib/steamapps/common/Titanfall2")
            done < <(grep -oP '"path"\s*"\K[^"]+' "$vdf" 2>/dev/null)
        fi
    done

    for c in "${candidates[@]}"; do
        if is_tf2_dir "$c"; then
            echo "$c"
            return 0
        fi
    done

    # Lutris / EA App / Wine-Prefixe: begrenzte Suche
    for base in "$HOME/Games" "$HOME/.wine" "$HOME/.local/share/lutris" "$HOME/.local/share/bottles"; do
        [ -d "$base" ] || continue
        local hit
        hit="$(find "$base" -maxdepth 8 -iname 'Titanfall2.exe' -print -quit 2>/dev/null)"
        if [ -n "$hit" ]; then
            dirname "$hit"
            return 0
        fi
    done
    return 1
}

if [ -z "$GAME_DIR" ]; then
    echo "Suche Titanfall 2 ..."
    GAME_DIR="$(find_game_dir || true)"
fi

if [ -z "$GAME_DIR" ] || ! is_tf2_dir "$GAME_DIR"; then
    echo
    echo "Titanfall 2 wurde nicht automatisch gefunden."
    read -r -p "Bitte den Titanfall-2-Ordner eingeben (dort liegt Titanfall2.exe): " GAME_DIR || GAME_DIR=""
    GAME_DIR="${GAME_DIR/#\~/$HOME}"
    if ! is_tf2_dir "$GAME_DIR"; then
        echo "FEHLER: In '$GAME_DIR' liegt keine Titanfall2.exe."
        exit 1
    fi
fi

echo "Titanfall 2 gefunden: $GAME_DIR"

PROFILE_DIR="$GAME_DIR/R2Northstar"
MODS_DIR="$PROFILE_DIR/mods"

if [ ! -d "$PROFILE_DIR" ] || [ ! -f "$GAME_DIR/NorthstarLauncher.exe" ]; then
    echo
    echo "WARNUNG: Northstar scheint nicht installiert zu sein."
    echo "         Installiere zuerst Northstar (z. B. mit dem Mod-Manager 'FlightCore')."
    read -r -p "Trotzdem fortfahren? (j/N) " ans || ans=""
    case "$ans" in j|J|y|Y) ;; *) exit 1 ;; esac
fi

TARGET="$MODS_DIR/$MOD_NAME"

# Alle installierten Kopien der Mod finden (auch falls der Ordner anders heisst)
find_installed() {
    [ -d "$MODS_DIR" ] || return 0
    for d in "$MODS_DIR"/*/; do
        d="${d%/}"
        [ -f "$d/mod.json" ] || continue
        if grep -qE '"Name"[[:space:]]*:[[:space:]]*"'"$MOD_NAME"'"' "$d/mod.json"; then
            echo "$d"
        fi
    done
}

if [ "$UNINSTALL" -eq 1 ]; then
    found=0
    while IFS= read -r d; do
        [ -n "$d" ] || continue
        rm -rf "$d"
        echo "Mod entfernt: $d"
        found=1
    done < <(find_installed)
    [ $found -eq 1 ] || echo "Mod war nicht installiert."
    exit 0
fi

# ---------------------------------------------------------------------
# Neueste Version von GitHub holen (falls neuer als die im Archiv)
# ---------------------------------------------------------------------
version_gt() { # $1 > $2 ?
    [ "$1" != "$2" ] && [ "$(printf '%s\n%s\n' "$1" "$2" | sort -V | tail -n1)" = "$1" ]
}

check_online_update() {
    command -v curl >/dev/null 2>&1 || { echo "(curl fehlt - Update-Prüfung übersprungen)"; return; }
    echo "Prüfe auf neue Version (github.com/$GITHUB_REPO) ..."
    # Versionsnummer direkt aus der mod.json im Repository lesen
    local remote_json tag url
    remote_json="$(curl -fsSL --max-time 15 "https://raw.githubusercontent.com/$GITHUB_REPO/main/mod/$MOD_NAME/mod.json" 2>/dev/null)" || { echo "(GitHub nicht erreichbar)"; return; }
    tag="$(printf '%s' "$remote_json" | grep -oP '"Version"\s*:\s*"\K[^"]+' | head -n1)"
    local local_version
    local_version="$(mod_version "$MOD_SRC")"
    if [ -z "$tag" ]; then
        echo "(Keine Version auf GitHub gefunden)"
        return
    fi
    if ! version_gt "$tag" "${local_version:-0}"; then
        echo "Archiv ist aktuell (Version ${local_version:-?})."
        return
    fi
    echo "Neuere Version $tag gefunden (Archiv: ${local_version:-?}) - lade herunter ..."
    local tmp n=0 found v
    tmp="$(mktemp -d)"
    # mehrere Adressen, falls eine gerade nicht erreichbar ist
    for url in \
        "https://raw.githubusercontent.com/$GITHUB_REPO/main/dist/Wellensystem-Mod.zip" \
        "https://codeload.github.com/$GITHUB_REPO/zip/refs/heads/main" \
        "https://github.com/$GITHUB_REPO/archive/refs/heads/main.zip"; do
        n=$((n + 1))
        [ $n -gt 1 ] && echo "  ... versuche Ausweichadresse $n von 3"
        rm -rf "$tmp/mod.zip" "$tmp/x"
        curl -fsSL --connect-timeout 10 --max-time 120 --retry 2 --retry-delay 2 --retry-connrefused -o "$tmp/mod.zip" "$url" 2>/dev/null || continue
        if command -v unzip >/dev/null 2>&1; then
            unzip -q "$tmp/mod.zip" -d "$tmp/x" 2>/dev/null || continue
        elif command -v python3 >/dev/null 2>&1; then
            python3 -m zipfile -e "$tmp/mod.zip" "$tmp/x" 2>/dev/null || continue
        else
            echo "(unzip fehlt)"
            return
        fi
        found="$(find "$tmp/x" -path "*/mod/$MOD_NAME/mod.json" -print -quit)"
        [ -n "$found" ] || continue
        v="$(mod_version "$(dirname "$found")")"
        # veraltete Kopie (Zwischenspeicher)? -> naechste Adresse
        version_gt "$tag" "$v" && continue
        MOD_SRC="$(dirname "$found")"
        echo "Verwende Version $v von GitHub."
        return
    done
    echo "(Download fehlgeschlagen)"
}

if [ "$OFFLINE" -eq 0 ]; then
    check_online_update
fi

if [ ! -f "$MOD_SRC/mod.json" ]; then
    echo
    echo "FEHLER: Die Mod konnte nicht von GitHub geladen werden."
    echo "  - Besteht eine Internetverbindung?"
    echo "  - Oft hilft es, den Installer nach einer Minute nochmal zu starten."
    echo "Es wurde nichts verändert, eine schon installierte Version bleibt erhalten."
    exit 1
fi


NEW_VERSION="$(mod_version "$MOD_SRC")"

# Alte Version(en) entfernen
while IFS= read -r d; do
    [ -n "$d" ] || continue
    old="$(mod_version "$d")"
    echo "Alte Version ${old:-?} gefunden -> wird gelöscht: $d"
    rm -rf "$d"
done < <(find_installed)

mkdir -p "$MODS_DIR"
cp -r "$MOD_SRC" "$TARGET"

if [ ! -f "$TARGET/mod.json" ]; then
    echo "FEHLER: Kopieren fehlgeschlagen."
    exit 1
fi

# Mod in enabledmods.json aktivieren, falls sie dort deaktiviert ist
ENABLED="$PROFILE_DIR/enabledmods.json"
if [ -f "$ENABLED" ] && grep -q "\"$MOD_NAME\"" "$ENABLED"; then
    sed -i -E "s/(\"$MOD_NAME\"[[:space:]]*:[[:space:]]*)false/\1true/" "$ENABLED"
fi

echo
echo "Fertig! Version $NEW_VERSION installiert nach:"
echo "  $TARGET"
echo
echo "So spielst du:"
echo "  1. Titanfall 2 mit Northstar starten (bei einem Update: Spiel komplett neu starten)"
echo "  2. 'Private Match erstellen'"
echo "  3. Unter 'PvE' den Modus 'Wellensystem: Endlos' oder 'Wellensystem: 10 Wellen + Boss' waehlen"
echo "  4. Karte waehlen und starten"
