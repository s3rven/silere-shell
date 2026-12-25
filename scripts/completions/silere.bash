# shellcheck shell=bash

# ipc targets, functions and settings come from the running shell, so they match its version; Settings pages are
# SettingsTree.js's sections, which ci-lint holds this list to
_silere_pages=(clock devices history interface keybinds media osd popups separators surface theme underline
    updates warnings widgets workspaces)

_silere() {
    local cur="${COMP_WORDS[COMP_CWORD]}" words=() line target current=""
    COMPREPLY=()
    if [ "$COMP_CWORD" -eq 1 ]; then
        words=(try reset run stop restart use status log doctor ipc link update repair service version uninstall help
            menu calendar quick tray toggle volume mic brightness dismiss lock media osd theme look indicator get set settings)
    else
        case "${COMP_WORDS[1]}" in
            menu)
                if [ "$COMP_CWORD" -eq 2 ]; then words=(home settings notifications playing power close "${_silere_pages[@]}")
                elif [ "$COMP_CWORD" -eq 3 ] && [ "${COMP_WORDS[2]}" = settings ]; then words=("${_silere_pages[@]}")
                fi ;;
            calendar|quick|tray) [ "$COMP_CWORD" -eq 2 ] && words=(close) ;;
            # as for use: readline quotes names with spaces and adds a slash to folders
            theme) [ "$COMP_CWORD" -eq 2 ] && { compopt -o filenames 2>/dev/null || true
                mapfile -t COMPREPLY < <(compgen -f -- "$cur"); return; } ;;
            look)
                [ "$COMP_CWORD" -eq 2 ] && words=(save remove)
                if [ "$COMP_CWORD" -eq 2 ] || { [ "$COMP_CWORD" -eq 3 ] && [ "${COMP_WORDS[2]}" = remove ]; }; then
                    while IFS= read -r line; do words+=("${line% (on)}"); done \
                        < <(command silere ipc looks list 2>/dev/null)
                fi ;;
            indicator) [ "$COMP_CWORD" -eq 2 ] && words=(set clear list) ;;
            volume|mic) [ "$COMP_CWORD" -eq 2 ] && words=(up down mute next) ;;
            dismiss) [ "$COMP_CWORD" -eq 2 ] && words=(all) ;;
            lock) [ "$COMP_CWORD" -eq 2 ] && words=(sleep) ;;
            media) [ "$COMP_CWORD" -eq 2 ] && words=(play-pause pause next previous) ;;
            brightness) [ "$COMP_CWORD" -eq 2 ] && words=(up down) ;;
            settings) [ "$COMP_CWORD" -eq 2 ] && words=(--changed export import "${_silere_pages[@]}")
                case "$COMP_CWORD:${COMP_WORDS[2]}" in
                    3:export|3:import) compopt -o filenames 2>/dev/null || true
                        mapfile -t COMPREPLY < <(compgen -f -- "$cur"); return ;;
                    4:import) words=(--apply) ;;
                esac ;;
            toggle|get|set)
                [ "$COMP_CWORD" -eq 2 ] && words=(wifi bluetooth airplane night-light keep-awake presentation power-mode)
                [ "$COMP_CWORD" -eq 2 ] && [ "${COMP_WORDS[1]}" = toggle ] && words+=(dnd)
                case "$COMP_CWORD:${COMP_WORDS[1]}:${COMP_WORDS[2]}" in
                    3:set:power-mode) words=(power-saver balanced performance) ;;
                    3:set:wifi|3:set:bluetooth|3:set:airplane|3:set:night-light|3:set:keep-awake|3:set:presentation)
                        words=(on off) ;;
                esac
                if [ "$COMP_CWORD" -eq 2 ] || { [ "$COMP_CWORD" -eq 3 ] && [ "${COMP_WORDS[1]}" = set ]; }; then
                    while IFS= read -r line; do
                        if [ "$COMP_CWORD" -eq 3 ]; then
                            [ "${line%%=*}" = "${COMP_WORDS[2]}" ] && [[ "$line" =~ \ \ \[([^/][^]]*[|][^]]*)\]$ ]] \
                                && IFS='|' read -r -a words <<< "${BASH_REMATCH[1]}"
                        elif [ "${COMP_WORDS[1]}" != toggle ] || [[ "$line" == *"  [true|false]" ]]; then
                            words+=("${line%%=*}")
                        fi
                    done < <(command silere ipc settings list '' 2>/dev/null)
                fi ;;
            # the two flags go in either order, each once
            run) for flag in --startup --supervised; do
                    [[ " ${COMP_WORDS[*]:2:COMP_CWORD-2} " == *" $flag "* ]] || words+=("$flag")
                done ;;
            use)
                words=(--dry-run)
                # readline adds directories and quotes names containing spaces
                compopt -o plusdirs -o filenames 2>/dev/null || true
                ;;
            log) [ "$COMP_CWORD" -eq 2 ] && words=(--follow) ;;
            doctor) [ "$COMP_CWORD" -eq 2 ] && words=(--json --help) ;;
            update) [ "$COMP_CWORD" -eq 2 ] && words=(--apply --rollback) ;;
            # --yes only confirms an --apply or --undo, and only after it
            repair) if [ "$COMP_CWORD" -eq 2 ]; then words=(--apply --undo)
                elif [ "$COMP_CWORD" -eq 3 ] && [[ "${COMP_WORDS[2]}" == --apply || "${COMP_WORDS[2]}" == --undo ]]; then
                    words=(--yes)
                fi ;;
            reset) words=(--apply --undo --history --yes) ;;
            service)
                # one of its words, then --dry-run only after install
                if [ "$COMP_CWORD" -eq 2 ]; then words=(install status remove)
                elif [ "$COMP_CWORD" -eq 3 ] && [ "${COMP_WORDS[2]}" = install ]; then words=(--dry-run)
                fi ;;
            ipc)
                if [ "$COMP_CWORD" -eq 2 ]; then
                    while IFS= read -r line; do
                        [[ "$line" =~ ^target\ ([^[:space:]]+)$ ]] && words+=("${BASH_REMATCH[1]}")
                    done < <(command silere ipc show 2>/dev/null)
                elif [ "$COMP_CWORD" -eq 3 ]; then
                    target="${COMP_WORDS[2]}"
                    while IFS= read -r line; do
                        if [[ "$line" =~ ^target\ ([^[:space:]]+)$ ]]; then
                            current="${BASH_REMATCH[1]}"
                        elif [ "$current" = "$target" ] \
                                && [[ "$line" =~ ^[[:space:]]+function\ ([A-Za-z0-9_]+)\( ]]; then
                            words+=("${BASH_REMATCH[1]}")
                        fi
                    done < <(command silere ipc show 2>/dev/null)
                elif [ "${COMP_WORDS[2]}" = settings ]; then
                    while IFS= read -r line; do
                        if [ "$COMP_CWORD" -eq 4 ]; then
                            case "${COMP_WORDS[3]}:$line" in
                                get:*|set:*|toggle:*"  [true|false]") words+=("${line%%=*}") ;;
                            esac
                        elif [ "$COMP_CWORD" -eq 5 ] && [ "${COMP_WORDS[3]}" = set ] \
                                && [ "${line%%=*}" = "${COMP_WORDS[4]}" ] \
                                && [[ "$line" =~ \ \ \[([^/][^]]*[|][^]]*)\]$ ]]; then
                            IFS='|' read -r -a words <<< "${BASH_REMATCH[1]}"
                        fi
                    done < <(command silere ipc settings list '' 2>/dev/null)
                fi
                ;;
        esac
    fi
    mapfile -t COMPREPLY < <(compgen -W "${words[*]}" -- "$cur")
}
complete -F _silere silere
