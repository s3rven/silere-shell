#!/usr/bin/env bash
# iwd over its bus service, for a computer without NetworkManager. Asking must never start a daemon that is off, hence
# --auto-start=no; a password never comes through here, where it would show in the process list
set -euo pipefail
export LC_ALL=C

iwd=net.connman.iwd
bus() { busctl --system --auto-start=no --timeout=5 "$@" 2>/dev/null; }
valid_path() { [[ "$1" =~ ^/net/connman/iwd(/[A-Za-z0-9_]+)+$ ]]; }

# iwd says nothing of cables, and a docked laptop is not offline
wired() {
    local dir type state speed
    for dir in /sys/class/net/*; do
        [ -e "$dir/device" ] && [ ! -e "$dir/phy80211" ] || continue
        { read -r type < "$dir/type" && read -r state < "$dir/operstate"; } 2>/dev/null || continue
        [ "$type" = 1 ] || continue
        { read -r speed < "$dir/speed"; } 2>/dev/null || speed=0
        printf 'wired\t%s\t%s\t%s\n' "${dir##*/}" "$state" "$speed"
    done
}

case "${1:-}" in
    list)
        objects="$(bus --json=short call "$iwd" / org.freedesktop.DBus.ObjectManager GetManagedObjects)" || exit 1
        printf 'objects\t%s\n' "$objects"
        while read -r card; do
            range="$(bus --json=short call "$iwd" "$card" "$iwd.Station" GetOrderedNetworks)" || continue
            printf 'range\t%s\n' "$range"
            # the scan's figure for the network in use is as old as the scan
            now="$(bus --json=short call "$iwd" "$card" "$iwd.StationDiagnostic" GetDiagnostics)" || continue
            printf 'now\t%s\t%s\n' "$card" "$now"
        done < <(grep -oE '"/net/connman/iwd/[0-9]+/[0-9]+"' <<< "$objects" | tr -d '"' | sort -u)
        wired
        ;;
    scan|disconnect|forget)
        [ "$#" -eq 2 ] && valid_path "$2" || exit 2
        case "$1" in
            scan) bus call "$iwd" "$2" "$iwd.Station" Scan ;;
            disconnect) bus call "$iwd" "$2" "$iwd.Station" Disconnect ;;
            forget) bus call "$iwd" "$2" "$iwd.KnownNetwork" Forget ;;
        esac >/dev/null
        ;;
    power)
        [ "$#" -ge 3 ] && [[ "$2" = true || "$2" = false ]] || exit 2
        want="$2"; shift 2
        # the adapter is the radio itself, as rfkill has it; its interface has to come up after it
        for path in "$@"; do
            valid_path "$path" || exit 2
            case "$path" in
                */*/*/*/*/*) [ "$want" = false ] || bus set-property "$iwd" "$path" "$iwd.Device" Powered b true ;;
                *) bus set-property "$iwd" "$path" "$iwd.Adapter" Powered b "$want" ;;
            esac
        done
        ;;
    *) exit 2 ;;
esac
