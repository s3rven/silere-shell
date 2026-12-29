#!/usr/bin/env bash
set -euo pipefail
# the shell this script may restart gets the caller's own LC_ALL back, not the C it parses under
[ -n "${SILERE_CALLER_LC_ALL_SET+x}" ] || export SILERE_CALLER_LC_ALL_SET="${LC_ALL+x}" SILERE_CALLER_LC_ALL="${LC_ALL-}"
export LC_ALL=C

REPO_URL="https://github.com/s3rven/silere-shell.git"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]:-}")" && pwd)"
# a piped installer needs a checkout, but the config-path queries only need the local helpers
if [ ! -f "$SCRIPT_DIR/lib/xdg.sh" ] || [ ! -f "$SCRIPT_DIR/../shell.qml" ]; then
    case "${1:-}" in
        --hypr-config-path|--niri-config-path)
            [ -f "$SCRIPT_DIR/lib/xdg.sh" ] || exit 1
            ;;
        *)
            # drain the remaining script so curl can finish writing
            [ -t 0 ] || cat >/dev/null
            command -v git >/dev/null 2>&1 || { printf 'silere: git is required to install\n' >&2; exit 1; }
            _bootstrap_dir="$(mktemp -d "${TMPDIR:-/tmp}/silere-install.XXXXXX")" || exit 1
            trap 'rm -rf -- "$_bootstrap_dir"' EXIT
            printf 'Fetching the Silere installer...\n'
            GIT_TERMINAL_PROMPT=0 git clone --quiet --depth 1 "$REPO_URL" "$_bootstrap_dir/silere-shell" </dev/null \
                || { printf 'silere: could not download Silere, check your connection\n' >&2; exit 1; }
            SILERE_INSTALL_PIPED=1 bash "$_bootstrap_dir/silere-shell/scripts/install.sh" "$@" </dev/null
            exit
            ;;
    esac
fi
source "$SCRIPT_DIR/lib/xdg.sh"
_silere_refuse_elevated silere
source "$SCRIPT_DIR/lib/completions.sh"
source "$SCRIPT_DIR/lib/compositor.sh"
CONFIG_HOME="$(_silere_xdg_home "${XDG_CONFIG_HOME:-}" .config)" || {
    printf 'silere: HOME must be an absolute path\n' >&2
    exit 1
}
CONFIG_HOME="$(readlink -m -- "$CONFIG_HOME")" || {
    printf 'silere: could not resolve config directory\n' >&2
    exit 1
}
STATE_HOME="$(_silere_xdg_home "${XDG_STATE_HOME:-}" .local/state)" || {
    printf 'silere: HOME must be an absolute path\n' >&2
    exit 1
}
DEFAULT_DIR="$(readlink -m -- "$CONFIG_HOME/silere-shell")" || {
    printf 'silere: could not resolve default install directory\n' >&2
    exit 1
}
# what the path question offers: the default, or the checkout the last install used (set before the question)
_proposed_dir="$DEFAULT_DIR"

source "$SCRIPT_DIR/lib/ui.sh"
source "$SCRIPT_DIR/lib/instances.sh"
TTY_HINT="interactive install requires a TTY — run it from a terminal, or pass --yes to accept the defaults"

_reject_unsafe_path() {
    if [[ $1 == *[[:cntrl:]]* ]]; then
        _die "install path may not contain control characters or newlines: $1"
    fi
}

_normalized_install_path() {
    local path source_root home_root config_root
    _reject_unsafe_path "$1"
    path="$(readlink -m -- "$1" 2>/dev/null)" || _die "could not resolve install path: $1"
    home_root="$(readlink -m -- "$HOME" 2>/dev/null)" || _die "could not resolve home directory"
    config_root="$(readlink -m -- "$CONFIG_HOME" 2>/dev/null)" || _die "could not resolve config directory"
    case "$path" in
        /|/bin|/boot|/dev|/etc|/home|/lib|/lib64|/media|/mnt|/opt|/proc|/root|/run|/sbin|/srv|/sys|/tmp|/usr|/var|"$home_root"|"$config_root")
            _die "refusing unsafe install path: $path"
            ;;
    esac
    source_root="$(readlink -m -- "$SCRIPT_DIR/..")"
    if [ "$path" != "$source_root" ]; then
        case "$source_root/" in
            "$path/"*) _die "install path may not contain the running installer: $path" ;;
        esac
    fi
    printf '%s\n' "$path"
}

_move_aside_path() {
    local source="$1" stamp candidate suffix=0
    stamp="$(date -u +%Y%m%dT%H%M%SZ)"
    candidate="${source}.silere-backup-$stamp"
    while [ -e "$candidate" ] || [ -L "$candidate" ]; do
        suffix=$((suffix + 1))
        candidate="${source}.silere-backup-$stamp-$suffix"
    done
    mv -- "$source" "$candidate" || return 1
    printf '%s\n' "$candidate"
}

_secure_fresh_default_install() {
    [ "$1" = "$DEFAULT_DIR" ] || return 0
    chmod 0700 "$1" || _warn "could not restrict permissions on $1"
}

# the shell runs code from inside it, so no other account may rename entries there;
# an existing directory keeps the read access the user gave it
_secure_config_home() {
    (umask 077 && mkdir -p "$1") || return 1
    chmod go-w "$1"
}

_is_silere_checkout() {
    local path="$1"
    [ -f "$path/shell.qml" ] \
        && [ -f "$path/services/qmldir" ] \
        && [ -f "$path/scripts/update.sh" ]
}

_matugen_table_present() {
    [ -f "$1" ] && grep -Eq '^[[:space:]]*\[templates\.silere-shell\][[:space:]]*(#.*)?$' "$1"
}

readonly -a SILERE_FONT_FILES=(
    JetBrainsMonoNerdFont-Regular.ttf
    JetBrainsMonoNerdFont-Medium.ttf
    JetBrainsMonoNerdFont-SemiBold.ttf
    JetBrainsMonoNerdFont-Bold.ttf
)

_extract_silere_fonts() {
    local archive="$1" destination="$2"
    tar -xJ -f "$archive" -C "$destination" \
        --no-same-owner --no-same-permissions --no-overwrite-dir \
        --wildcards --no-anchored "${SILERE_FONT_FILES[@]}"
}

_shell_printf_bytes() {
    local LC_ALL=C s="$1" out="" ch oct i
    for ((i = 0; i < ${#s}; i++)); do
        ch="${s:i:1}"
        printf -v oct '%03o' "'$ch"
        out+="\\$oct"
    done
    printf '%s' "$out"
}

# A write-ahead install ledger owns rollback for this invocation and becomes the
# durable receipt when the transaction commits. Paths are octal-escaped so one
# record remains one line even under an unusual but valid home directory.
TXN_ACTIVE=0
TXN_COMMITTED=0
TXN_DIR=""
TXN_JOURNAL=""
INSTALL_STATE_DIR="$STATE_HOME/silere-shell"
INSTALL_RECEIPT="$INSTALL_STATE_DIR/install-receipt"
declare -A _TXN_FILES=()
TXN_FILE_COUNT=0
install_mode=development
receipt_compositor=unknown
receipt_autostart=""
receipt_keybind=""
receipt_layers=""
receipt_motion=""

_txn_escape() { _shell_printf_bytes "$1"; }
_txn_unescape() { printf '%b' "$1"; }

_txn_append() {
    [ "$TXN_ACTIVE" = 1 ] || return 0
    printf '%s\n' "$*" >> "$TXN_JOURNAL"
}

# every transaction directory holds pre-images of the files that run touched, so
# the ledger would otherwise grow with each install
_txn_prune_old() {
    local dir="$INSTALL_STATE_DIR/install-transactions" old
    [ -d "$dir" ] && [ ! -L "$dir" ] || return 0
    while IFS= read -r old; do
        [[ "$old" =~ ^[0-9]{8}T[0-9]{6}Z-[0-9]+(-[0-9]+)?$ ]] || continue
        [ -L "${dir:?}/$old" ] || rm -rf -- "${dir:?}/$old"
    done < <(ls -1t "$dir" 2>/dev/null | tail -n +6)
}

_txn_begin() {
    [ "${_dry_run:-0}" = 0 ] || return 0
    local id base suffix=0
    id="$(date -u +%Y%m%dT%H%M%SZ)-$$"
    [ ! -L "$INSTALL_STATE_DIR" ] || _die "refusing symlinked install state directory"
    (umask 077 && mkdir -p "$INSTALL_STATE_DIR/install-transactions") \
        || _die "could not create install transaction state"
    chmod 0700 "$INSTALL_STATE_DIR" "$INSTALL_STATE_DIR/install-transactions" \
        || _die "could not secure install transaction state"
    base="$id"
    while [ -e "$INSTALL_STATE_DIR/install-transactions/$id" ]; do
        suffix=$((suffix + 1))
        id="$base-$suffix"
    done
    TXN_DIR="$INSTALL_STATE_DIR/install-transactions/$id"
    (umask 077 && mkdir "$TXN_DIR") || _die "could not start install transaction"
    _txn_prune_old
    TXN_JOURNAL="$TXN_DIR/journal"
    (umask 077 && printf 'version=1\nstatus=active\ntransaction=%s\n' "$id" \
        > "$TXN_JOURNAL") || _die "could not write install transaction"
    chmod 0600 "$TXN_JOURNAL"
    _TXN_FILES=()
    TXN_FILE_COUNT=0
    TXN_COMMITTED=0
    TXN_ACTIVE=1
}

_txn_before_file() {
    local requested="$1" path="$1" key backup existed=0
    [ "$TXN_ACTIVE" = 1 ] || return 0
    if [ -L "$path" ]; then
        path="$(readlink -f -- "$path" 2>/dev/null)" || return 1
    fi
    [ -n "$path" ] || return 1
    key="$path"
    [ -z "${_TXN_FILES[$key]:-}" ] || return 0
    _TXN_FILES[$key]=1
    TXN_FILE_COUNT=$((TXN_FILE_COUNT + 1))
    backup="file-$TXN_FILE_COUNT"
    if [ -e "$path" ] || [ -L "$path" ]; then
        [ ! -d "$path" ] || return 1
        cp -a --no-dereference -- "$path" "$TXN_DIR/$backup" || return 1
        existed=1
    else
        backup="-"
    fi
    _txn_append $'file\t'"$(_txn_escape "$path")"$'\t'"$existed"$'\t'"$backup"$'\t'"$(_txn_escape "$requested")"
}

_txn_before_mode() {
    local path="$1" mode
    [ "$TXN_ACTIVE" = 1 ] || return 0
    [ -e "$path" ] || return 0
    mode="$(stat -c '%a' -- "$path" 2>/dev/null)" || return 1
    _txn_append $'mode\t'"$(_txn_escape "$path")"$'\t'"$mode"
}

_txn_tree_created() {
    [ "$TXN_ACTIVE" = 1 ] || return 0
    _txn_append $'tree-created\t'"$(_txn_escape "$1")"
}

_txn_tree_replaced() {
    [ "$TXN_ACTIVE" = 1 ] || return 0
    _txn_append $'tree-replaced\t'"$(_txn_escape "$1")"$'\t'"$(_txn_escape "$2")"
}

_txn_timer_state() {
    local enabled=0
    [ "$TXN_ACTIVE" = 1 ] || return 0
    command -v systemctl >/dev/null 2>&1 \
        && systemctl --user is-enabled --quiet silere-update.timer 2>/dev/null \
        && enabled=1
    _txn_append $'timer\t'"$enabled"
}

_txn_remove_created_tree() {
    local path="$1"
    # Only normalized installer targets recorded by this process reach here.
    [ -n "$path" ] && [ "$path" != / ] && [ "$path" != "$HOME" ] \
        && [ "$path" != "$CONFIG_HOME" ] || return 1
    rm -rf -- "$path"
}

_txn_rollback() {
    local -a records=()
    local i kind a b c requested path backup
    [ "$TXN_ACTIVE" = 1 ] && [ "$TXN_COMMITTED" = 0 ] || return 0
    mapfile -t records < "$TXN_JOURNAL" || return 1
    _warn "install failed; rolling back transaction ${TXN_DIR##*/}"
    for ((i=${#records[@]} - 1; i >= 0; i--)); do
        IFS=$'\t' read -r kind a b c requested <<< "${records[i]}"
        case "$kind" in
            file)
                path="$(_txn_unescape "$a")"
                if [ "$b" = 1 ]; then
                    backup="$TXN_DIR/$c"
                    mkdir -p "${path%/*}" || continue
                    rm -f -- "$path"
                    cp -a --no-dereference -- "$backup" "$path" || true
                else
                    [ -d "$path" ] || rm -f -- "$path"
                fi
                ;;
            mode)
                path="$(_txn_unescape "$a")"
                [ ! -e "$path" ] || chmod "$b" -- "$path" 2>/dev/null || true
                ;;
            tree-created)
                _txn_remove_created_tree "$(_txn_unescape "$a")" || true
                ;;
            tree-replaced)
                path="$(_txn_unescape "$a")"
                backup="$(_txn_unescape "$b")"
                # a caller may already have restored the backup by hand before dying;
                # a missing backup here means path already holds the right content
                if [ -e "$backup" ]; then
                    _txn_remove_created_tree "$path" || true
                    mv -- "$backup" "$path" || true
                fi
                ;;
            timer)
                if [ "$a" = 0 ] && command -v systemctl >/dev/null 2>&1; then
                    systemctl --user disable --now silere-update.timer >/dev/null 2>&1 || true
                    systemctl --user daemon-reload >/dev/null 2>&1 || true
                fi
                ;;
        esac
    done
    printf 'status=rolled-back\n' >> "$TXN_JOURNAL"
    TXN_ACTIVE=0
}

_txn_commit() {
    local tmp
    [ "$TXN_ACTIVE" = 1 ] || return 0
    tmp="$(mktemp "$INSTALL_STATE_DIR/.install-receipt.XXXXXX")" || return 1
    chmod 0600 "$tmp" || { rm -f -- "$tmp"; return 1; }
    if ! printf '%s\n' \
            version=1 \
            "transaction=${TXN_DIR##*/}" \
            "installMode=$install_mode" \
            "checkoutPath=$(_txn_escape "$ROOT")" \
            "compositor=$receipt_compositor" \
            "autostartPath=$(_txn_escape "$receipt_autostart")" \
            "keybindPath=$(_txn_escape "$receipt_keybind")" \
            "layersPath=$(_txn_escape "$receipt_layers")" \
            "motionPath=$(_txn_escape "$receipt_motion")" \
            "fontInstalled=$($did_font && printf 1 || printf 0)" \
            "cliInstalled=$($did_cli && printf 1 || printf 0)" \
            "matugenTemplate=$($did_tmpl && printf 1 || printf 0)" \
            "matugenConfig=$($did_toml && printf 1 || printf 0)" \
            "updateTimer=$($did_update && printf 1 || printf 0)" \
            "journal=$(_txn_escape "$TXN_JOURNAL")" > "$tmp" \
            || ! mv -- "$tmp" "$INSTALL_RECEIPT"; then
        rm -f -- "$tmp"
        return 1
    fi
    printf 'status=committed\n' >> "$TXN_JOURNAL" || return 1
    TXN_COMMITTED=1
    return 0
}

_lua_string() {
    local s="$1"
    s="${s//\\/\\\\}"
    s="${s//\"/\\\"}"
    printf '"%s"' "$s"
}

_niri_combo() { # $1 = hyprland-style modifiers, $2 = key
    local u="${1^^}" out=""
    case "$u" in *SUPER*|*WIN*|*LOGO*|*MOD4*|*META*) out+="Mod+" ;; esac
    case "$u" in *CTRL*|*CONTROL*) out+="Ctrl+" ;; esac
    case "$u" in *ALT*|*MOD1*) out+="Alt+" ;; esac
    case "$u" in *SHIFT*) out+="Shift+" ;; esac
    printf '%s%s' "$out" "${2^}"
}

_toml_basic_string() {
    local s="$1"
    s="${s//\\/\\\\}"
    s="${s//\"/\\\"}"
    printf '"%s"' "$s"
}

source "$SCRIPT_DIR/lib/qml-modules.sh"

# Resolve the compositor process that owns this shell session. Prefer an ancestor
# (Quickshell and terminals are normally descendants of their compositor), then
# accept a same-user process only when it is the sole candidate. Never guess
# between multiple sessions.
_PROC_ROOT="${SILERE_PROC_ROOT:-/proc}"

_proc_ppid() {
    local pid="$1" stat rest
    stat="$(cat "$_PROC_ROOT/$pid/stat" 2>/dev/null)" || return 1
    rest="${stat##*) }"
    [ "$rest" != "$stat" ] || return 1
    rest="${rest#* }"
    printf '%s\n' "${rest%% *}"
}

_same_user_process() {
    [ "$(stat -c '%u' "$_PROC_ROOT/$1" 2>/dev/null)" = "$(id -u)" ]
}

_find_compositor_pid() {
    local want="$1" pid="${SILERE_PARENT_PID:-$PPID}" parent comm name candidate="" count=0

    while [[ "$pid" =~ ^[0-9]+$ ]] && [ "$pid" -gt 1 ]; do
        if _same_user_process "$pid"; then
            comm=""
            IFS= read -r comm 2>/dev/null < "$_PROC_ROOT/$pid/comm" || true
            if [ "$comm" = "$want" ]; then
                printf '%s\n' "$pid"
                return 0
            fi
        fi
        parent="$(_proc_ppid "$pid" 2>/dev/null || true)"
        [[ "$parent" =~ ^[0-9]+$ ]] && [ "$parent" != "$pid" ] || break
        pid="$parent"
    done

    # read, not a cat per process: this walks every process on the machine
    for comm in "$_PROC_ROOT"/[0-9]*/comm; do
        name=""
        IFS= read -r name 2>/dev/null < "$comm" || [ -n "$name" ] || continue
        [ "$name" = "$want" ] || continue
        pid="${comm%/comm}"
        pid="${pid##*/}"
        _same_user_process "$pid" || continue
        candidate="$pid"
        count=$((count + 1))
    done
    [ "$count" -eq 1 ] || return 1
    printf '%s\n' "$candidate"
}

_normalize_config_path() {
    local path="$1" base="$2"
    path="${path/#\~/$HOME}"
    case "$path" in
        /*) ;;
        *) path="$base/$path" ;;
    esac
    readlink -m -- "$path" 2>/dev/null || printf '%s\n' "$path"
}

_compositor_config_for_pid() {
    local pid="$1" cwd raw="" i
    local -a args=()
    mapfile -d '' -t args 2>/dev/null < "$_PROC_ROOT/$pid/cmdline" || return 1
    for ((i = 0; i < ${#args[@]}; i++)); do
        if [ "${args[i]}" = "--config" ] || [ "${args[i]}" = "-c" ]; then
            ((i + 1 < ${#args[@]})) || return 1
            raw="${args[i + 1]}"
            break
        fi
    done
    [ -n "$raw" ] || return 1
    cwd="$(readlink -f -- "$_PROC_ROOT/$pid/cwd" 2>/dev/null)" || return 1
    _normalize_config_path "$raw" "$cwd"
}

_hypr_config_path() {
    local config pid
    if [ -n "${SILERE_HYPR_CONFIG:-}" ]; then
        _normalize_config_path "$SILERE_HYPR_CONFIG" "$PWD"
        return
    fi
    pid="$(_find_compositor_pid Hyprland 2>/dev/null || true)"
    if [ -n "$pid" ]; then
        config="$(_compositor_config_for_pid "$pid" 2>/dev/null || true)"
        if [ -n "$config" ]; then
            printf '%s\n' "$config"
            return
        fi
    fi
    if [ -f "$CONFIG_HOME/hypr/hyprland.lua" ]; then
        printf '%s\n' "$CONFIG_HOME/hypr/hyprland.lua"
    elif [ -f "$CONFIG_HOME/hypr/hyprland.conf" ]; then
        printf '%s\n' "$CONFIG_HOME/hypr/hyprland.conf"
    fi
}

_niri_config_path() {
    local config pid
    if [ -n "${SILERE_NIRI_CONFIG:-}" ]; then
        _normalize_config_path "$SILERE_NIRI_CONFIG" "$PWD"
        return
    fi
    # a running niri's --config beats NIRI_CONFIG, matching niri's own precedence
    pid="$(_find_compositor_pid niri 2>/dev/null || true)"
    if [ -n "$pid" ]; then
        config="$(_compositor_config_for_pid "$pid" 2>/dev/null || true)"
        if [ -n "$config" ]; then
            printf '%s\n' "$config"
            return
        fi
    fi
    _normalize_config_path "${NIRI_CONFIG:-$CONFIG_HOME/niri/config.kdl}" "$PWD"
}

# Side-effect-free helpers used by the runtime detector and focused tests.
case "${1:-}" in
    --hypr-config-path)
        _hypr_config_path
        exit 0
        ;;
    --niri-config-path)
        _niri_config_path
        exit 0
        ;;
esac
_answered_yes() {
    [[ "$1" =~ ^[Yy] ]]
}

_replace_matugen_block() {
    local file="$1" input="$2" output="$3" target tmp
    [ -f "$file" ] || return 1
    target="$file"
    if [ -L "$file" ]; then
        target="$(readlink -f -- "$file" 2>/dev/null)" || return 1
    fi
    if ! _silere_marker_pair_valid "$target" "# silere-shell begin" "# silere-shell end"; then
        _warn "silere-shell markers are malformed or ambiguous — left config.toml unchanged"
        return 1
    fi
    tmp="$(mktemp "$(dirname -- "$target")/.silere-matugen.XXXXXX")" || return 1
    if ! awk '
        $0 == "# silere-shell begin" { removing = 1; next }
        $0 == "# silere-shell end"   { removing = 0; next }
        !removing
    ' "$target" > "$tmp"; then
        rm -f "$tmp"
        return 1
    fi
    printf '\n# silere-shell begin\n[templates.silere-shell]\ninput_path  = %s\noutput_path = %s\n# silere-shell end\n' \
        "$input" "$output" >> "$tmp"
    chmod --reference="$target" "$tmp" 2>/dev/null || true
    if ! mv -- "$tmp" "$target"; then
        rm -f "$tmp"
        return 1
    fi
}

# Lua rejects any statement after a top-level return, so a module file cannot take an appended block
_lua_ends_in_return() {
    grep -qE '^return([^A-Za-z0-9_]|$)' "$1" 2>/dev/null
}

# a config Hyprland rejects starts it in emergency mode, with none of the user's settings, so a block that breaks a
# working config comes straight back out. A config already failing, or no Hyprland to ask, gets no verdict either way
_hypr_config_verifies() {
    command -v Hyprland >/dev/null 2>&1 || return 2
    env -u LC_ALL timeout 10 Hyprland --verify-config --config "$HYPR_CONFIG" >/dev/null 2>&1
}

_append_lua_block() { # $1 = file, $2 = begin marker, $3 = end marker, $4 = body
    local file="$1" saved checked=false
    saved="$(mktemp)" || return 1
    cp -p -- "$file" "$saved" || { rm -f "$saved"; return 1; }
    _hypr_config_verifies && checked=true
    if ! printf '\n%s\n%s\n%s\n' "$2" "$4" "$3" >> "$file"; then
        rm -f "$saved"
        return 1
    fi
    if $checked && ! _hypr_config_verifies; then
        # through a link when it is one, as the append went
        cat -- "$saved" > "$file"
        rm -f "$saved"
        return 1
    fi
    rm -f "$saved"
}

# niri reloads its config the moment it changes, so the edit is staged beside it, where its relative includes still
# resolve, and written only once niri accepts it. A config already failing says nothing about the block, as for Hyprland
_niri_validates() {
    command -v niri >/dev/null 2>&1 || return 2
    env -u LC_ALL timeout 10 niri validate --config "$1" >/dev/null 2>&1
}

# the order Settings.terminalPrefix tries: xdg-terminal-exec opens the user's own choice
_starter_terminal() {
    local term
    for term in xdg-terminal-exec kitty foot ghostty alacritty wezterm konsole; do
        if command -v "$term" >/dev/null 2>&1; then printf '%s\n' "$term"; return 0; fi
    done
    return 1
}

_create_starter_config() (
    local template="$1" config="$2" launcher="$3" text staged terminal
    local default_launcher='"$HOME/.config/silere-shell/scripts/silere"'
    text="$(cat -- "$template")" || exit 1
    # niri's own config suggests alacritty and Hyprland's kitty: the terminal key opens one this machine has
    if terminal="$(_starter_terminal)"; then
        text="${text//'local terminal    = "kitty"'/"local terminal    = \"$terminal\""}"
        text="${text//'{ spawn "kitty"; }'/"{ spawn \"$terminal\"; }"}"
    fi
    launcher="$(_lua_string "$(_silere_pasteable "$launcher")")"
    if [ "$_starter" = hyprland ]; then
        text="${text//\'$default_launcher\'/"$launcher"}"
    else
        default_launcher="$(_lua_string "$default_launcher")"
        text="${text//"${default_launcher:1:-1}"/"${launcher:1:-1}"}"
    fi
    mkdir -p -- "${config%/*}" || exit 1
    staged="$(mktemp --suffix=".${config##*.}" "${config%/*}/.silere-starter.XXXXXX")" || exit 1
    trap 'rm -f -- "$staged"' EXIT
    printf '%s\n' "$text" > "$staged" || exit 1
    if [ "$_starter" = hyprland ] && command -v Hyprland >/dev/null 2>&1; then
        HYPR_CONFIG="$staged" _hypr_config_verifies || exit 3
    elif [ "$_starter" = niri ] && command -v niri >/dev/null 2>&1; then
        _niri_validates "$staged" || exit 3
    fi
    ln -T -- "$staged" "$config"
)

_niri_append_checked() { # $1 = file, $2 = body between the silere-shell markers; 3 when niri rejects it
    local file="$1" target staged
    target="$file"
    if [ -L "$file" ]; then target="$(readlink -f -- "$file")" || return 1; fi
    staged="$(mktemp "$(dirname -- "$target")/.silere-niri.XXXXXX")" || return 1
    if ! { cat -- "$target" && printf '\n// silere-shell begin\n%s\n// silere-shell end\n' "$2"; } > "$staged"; then
        rm -f -- "$staged"
        return 1
    fi
    if _niri_validates "$target" && ! _niri_validates "$staged"; then
        rm -f -- "$staged"
        return 3
    fi
    # through a link when it is one, keeping the file's own mode
    cat -- "$staged" > "$target" || { rm -f -- "$staged"; return 1; }
    rm -f -- "$staged"
}

# a menu bind written outside the installer's own block, by the user or a starter config: Hyprland's global shortcut,
# the IPC call or the launcher's menu verb, on a line that is not a comment. $@ = files or folders to read
_menu_bound_elsewhere() {
    [ -n "$(grep -rhsE "silere:menu|call menu toggle|silere[\\\"']*[[:space:]]+menu([^[:alnum:]_-]|$)" -- "$@" 2>/dev/null \
        | grep -vE '^[[:space:]]*(#|//|--)')" ]
}

# binds in Lua are often data in another file, so a line naming both the modifiers and the key counts as taken
_lua_bind_taken() {
    local dir f
    dir="$(dirname -- "$HYPR_CONFIG")"
    [ -d "$dir" ] || return 1
    while IFS= read -r -d '' f; do
        awk -v mods="$MENU_BIND_MODS" -v key="$MENU_BIND_KEY" -v q="'" '
            BEGIN { n = split(tolower(mods), m, /[ +_-]+/); key = tolower(key) }
            /^[ \t]*--/ { next }
            {
                line = tolower($0)
                # the key closes a chord ("SUPER + R", mainMod .. " + R") or is a quoted value of its own (key = "R");
                # any line holding the letter matched before, and the stock "local mainMod" line holds most of them
                chord = line ~ ("\\+[ \t]*" key "[\"" q "]")
                if (!chord && line !~ ("[\"" q "]" key "[\"" q "]")) next
                named = 1
                for (i = 1; i <= n; i++) if (m[i] != "" && !index(line, m[i])) named = 0
                # a modifier held in a variable cannot be compared, so a chord built on one counts as taken
                if (named || (chord && index(line, ".."))) { found = 1; exit }
            }
            END { exit !found }
        ' "$f" && return 0
    done < <(find "$dir" -type f -name '*.lua' -print0 2>/dev/null)
    return 1
}

_owned_block_contains() {
    local file="$1" begin="$2" end="$3" needle="$4"
    [ -f "$file" ] || return 1
    _silere_marker_pair_valid "$file" "$begin" "$end" || return 1
    awk -v begin="$begin" -v end="$end" -v needle="$needle" '
        $0 == begin { inside = 1; next }
        $0 == end   { inside = 0; next }
        inside && index($0, needle) { found = 1 }
        END { exit !found }
    ' "$file"
}

_bind_taken() {
    local file="$1"
    [ -f "$file" ] || return 1
    awk -v mods="$MENU_BIND_MODS" -v key="$MENU_BIND_KEY" '
        function norm(s) { gsub(/[ \t]/, "", s); return tolower(s) }
        # hyprland reads a modifier by the names it contains, so WIN is SUPER and order is free
        function modset(s,   u, m) {
            u = toupper(s); m = ""
            if (u ~ /SHIFT/) m = m "s"
            if (u ~ /CAPS/) m = m "k"
            if (u ~ /CTRL|CONTROL/) m = m "c"
            if (u ~ /ALT|MOD1/) m = m "a"
            if (u ~ /MOD2/) m = m "2"
            if (u ~ /MOD3/) m = m "3"
            if (u ~ /SUPER|WIN|LOGO|MOD4|META/) m = m "w"
            if (u ~ /MOD5/) m = m "5"
            return m
        }
        {
            line = $0
            sub(/#.*/, "", line)
            if (line !~ /^[ \t]*bind[a-z]*[ \t]*=/) next
            sub(/^[ \t]*bind[a-z]*[ \t]*=[ \t]*/, "", line)
            n = split(line, f, ",")
            if (n < 2) next
            if (norm(f[2]) != norm(key)) next
            # $mainMod and friends cannot be compared literally, so a matching key
            # behind any variable modifier counts as taken
            if (modset(f[1]) == modset(mods) || f[1] ~ /\$/) found = 1
        }
        END { exit !found }
    ' "$file"
}

_menu_bind_taken() {
    local dir f
    _bind_taken "$HYPR_CONFIG" && return 0
    dir="$(dirname -- "$HYPR_CONFIG")"
    [ -d "$dir" ] || return 1
    while IFS= read -r -d '' f; do
        _bind_taken "$f" && return 0
    done < <(find "$dir" -type f -name '*.conf' -print0 2>/dev/null)
    return 1
}

# any layer rule naming Silere's namespace and an animation is the user's call, whether it turns them off or picks one
_silere_layer_anim_set() {
    local dir f
    dir="$(dirname -- "$HYPR_CONFIG")"
    while IFS= read -r -d '' f; do
        awk '
            /^[ \t]*(--|#)/ { next }
            /layer_?rule/ { inrule = 1; buf = "" }
            inrule { buf = buf " " tolower($0) }
            inrule && (/\)/ || /^[ \t]*layerrule[ \t]*=/) {
                if (buf ~ /silere/ && buf ~ /anim/) found = 1
                inrule = 0
            }
            END { exit !found }
        ' "$f" && return 0
    done < <({ printf '%s\0' "$HYPR_CONFIG"
        [ -d "$dir" ] && find "$dir" -type f \( -name '*.lua' -o -name '*.conf' \) -print0; } 2>/dev/null)
    return 1
}

_replace_owned_block() {
    local file="$1" begin="$2" end="$3" body="$4" target tmp line removing=false
    [ -f "$file" ] || return 1
    target="$file"
    if [ -L "$file" ]; then
        target="$(readlink -f -- "$file" 2>/dev/null)" || return 1
    fi
    if ! _silere_marker_pair_valid "$target" "$begin" "$end"; then
        _warn "silere-shell markers are malformed or ambiguous in $file — left untouched"
        return 1
    fi
    tmp="$(mktemp "$(dirname -- "$target")/.silere-autostart.XXXXXX")" || return 1
    while IFS= read -r line || [ -n "$line" ]; do
        if [ "$line" = "$begin" ]; then
            printf '%s\n%s\n%s\n' "$begin" "$body" "$end"
            removing=true
        elif $removing; then
            [ "$line" = "$end" ] && removing=false
        else
            printf '%s\n' "$line"
        fi
    done < "$target" > "$tmp"
    chmod --reference="$target" "$tmp" 2>/dev/null || true
    if ! mv -- "$tmp" "$target"; then
        rm -f -- "$tmp"
        return 1
    fi
}

# Always read from /dev/tty so curl | bash works
# an assumed yes never overrides a refusal: the [y/N] prompts guard an unsupported
# compositor and an opt-in timer, so they stay no
# a dry run reports the plan the assumed-yes answers would produce, so the two
# share one answer path and only the writes are gated
_dry_run=0
_cli_yes=0
_no_start=0
_install_path_override=""
_dry() { [ "$_dry_run" = "1" ]; }
# shellcheck disable=SC2059
_would() { printf "    ${CYAN}dry${R}     %s\n" "$*"; }
_assume_yes() { [ "$_cli_yes" = 1 ] || [ "${SILERE_ASSUME_YES:-0}" = "1" ] || _dry; }
# one yes up front stands for the default answer to each question after it, which is still printed as it is made
_recommended=0
_auto_answer() { _assume_yes || [ "$_recommended" = 1 ]; }

_ask() {
    local reply
    if _auto_answer; then
        printf "  ${CYAN}::${R}  %s ${DIM}[Y/n]${R} yes\n" "$1"
        return 0
    fi
    _need_tty "$TTY_HINT"
    printf "  ${CYAN}::${R}  %s ${DIM}[Y/n]${R} " "$1"
    read -r reply </dev/tty
    [[ ! "$reply" =~ ^[Nn] ]]
}

_ask_no() {
    local reply
    if _auto_answer; then
        printf "  ${CYAN}::${R}  %s ${DIM}[y/N]${R} no\n" "$1"
        return 1
    fi
    _need_tty "$TTY_HINT"
    printf "  ${CYAN}::${R}  %s ${DIM}[y/N]${R} " "$1"
    read -r reply </dev/tty
    _answered_yes "$reply"
}

_ask_path() {
    local reply
    if [ -n "$_install_path_override" ]; then
        printf '%s' "$_install_path_override"
        return 0
    fi
    if _auto_answer; then
        printf '%s' "$_proposed_dir"
        return 0
    fi
    _need_tty "$TTY_HINT"
    printf "  ${CYAN}::${R}  Use a different install path? ${DIM}[y/N]${R} " >&2
    read -r reply </dev/tty
    if [[ "$reply" =~ ^[Yy] ]]; then
        printf "  ${CYAN}::${R}  Install to: " >&2
        read -r reply </dev/tty
        reply="${reply/#\~/$HOME}"
        [[ "$reply" =~ ^[[:space:]]*$ ]] && reply=""
        printf '%s' "${reply:-$_proposed_dir}"
    else
        printf '%s' "$_proposed_dir"
    fi
}

_install_checked_release() {
    local checkout="$1" cache_home
    cache_home="$(_silere_xdg_home "${XDG_CACHE_HOME:-}" .cache)" || return 1
    GIT_TERMINAL_PROMPT=0 bash "$checkout/scripts/update.sh" >/dev/null || return 1
    if [ -e "$cache_home/silere-shell/update-pending" ]; then
        GIT_TERMINAL_PROMPT=0 bash "$checkout/scripts/update.sh" --apply >/dev/null || return 1
    fi
}

if [ "${SILERE_SCRIPT_LIB_ONLY:-0}" = "1" ]; then
    return 0 2>/dev/null || exit 0
fi

_usage() {
    cat <<'EOF'
Usage:
  bash scripts/install.sh [options]
                                Install Silere Shell (interactive by default)
  bash scripts/install.sh --help Show this message

  --yes, -y                     Accept the default answers without a terminal
  --dir PATH                    Choose the install directory (spaces are supported)
  --no-start                    Install without offering to start or restart Silere
  --starter hyprland|niri       Set up a fresh compositor config before first login

  Combine these options, for example:
    bash scripts/install.sh --yes --dir "$HOME/.config/silere-shell" --no-start

  bash scripts/install.sh --dry-run
        Report every file the install would create or edit, and the autostart,
        keybind and layer rule lines it would add, then exit without writing anything.
        Answers the prompts the way SILERE_ASSUME_YES=1 does, so it shows the
        fullest plan.

  bash scripts/install.sh --check
        Run focused, read-only installation diagnostics. This does not install,
        update, or edit anything. The installed `silere doctor` command runs the
        same check.

  bash scripts/install.sh --font
        Download JetBrainsMono Nerd Font, a pinned release checked against a
        known SHA-256, into ~/.local/share/fonts, and nothing else. For a
        package install where the distribution packages no Nerd Font.

  bash scripts/install.sh --repair-matugen
        Rewire Matugen without reinstalling. Writes only Silere's own template
        and its marked block in config.toml, and refuses an entry it does not
        own. This is what Settings › Overview runs.

Silere sets up its start on Hyprland and niri, and prints the line for any
other Wayland compositor. The installer asks before it writes anything and
backs up every file it edits.

Environment:
  SILERE_HYPR_CONFIG   Hyprland config to wire autostart into
  SILERE_NIRI_CONFIG   niri config to wire autostart into
  SILERE_MENU_BIND_MODS
                       Modifiers for the menu keybind, default SUPER
  SILERE_MENU_BIND_KEY Key for the menu keybind, default slash
  SILERE_ASSUME_YES=1  Answer the [Y/n] prompts yes and install to the default
                       path, for dotfiles bootstraps and containers. Files are
                       still backed up before editing, and the [y/N] prompts
                       still answer no, so an install with no Wayland session
                       still stops.
EOF
}

# parse every option before touching files; preview and install share the same path
_repair_matugen=0
_font_only=0
_check_only=0
_starter=""
install_option_count=$#
while [ "$#" -gt 0 ]; do
    case "$1" in
        -h|--help) _usage; exit 0 ;;
        -y|--yes) _cli_yes=1 ;;
        --no-start) _no_start=1 ;;
        --repair-matugen) _repair_matugen=1 ;;
        --font) _font_only=1 ;;
        --dry-run) _dry_run=1 ;;
        --check) _check_only=1 ;;
        --starter)
            [ -z "$_starter" ] || _die "--starter may only be specified once"
            case "${2:-}" in
                hyprland|niri) _starter="$2"; shift ;;
                *) _die "--starter needs hyprland or niri" ;;
            esac
            ;;
        --dir|--dir=*)
            if [ -n "$_install_path_override" ]; then
                _err "--dir may only be specified once"
                exit 2
            fi
            if [ "$1" = --dir ]; then
                if [ "$#" -lt 2 ] || [ -z "$2" ] || [[ "$2" = -* ]]; then
                    _err "--dir needs an install directory"
                    exit 2
                fi
                _install_path_override="$2"
                shift
            else
                _install_path_override="${1#--dir=}"
                [ -n "$_install_path_override" ] || { _err "--dir needs an install directory"; exit 2; }
            fi
            ;;
        *) _err "unknown option: $1"; _usage >&2; exit 2 ;;
    esac
    shift
done
if [ "$install_option_count" -gt 1 ] && { [ "$_repair_matugen" = 1 ] || [ "$_font_only" = 1 ] || [ "$_check_only" = 1 ]; }; then
    _err "--check, --font and --repair-matugen must be used alone"
    _usage >&2
    exit 2
fi
if [ -n "$_install_path_override" ]; then
    _install_path_override="$(_normalized_install_path "$_install_path_override")"
fi

if [ "$_check_only" = "1" ]; then
    exec bash "$SCRIPT_DIR/doctor.sh"
fi

_backup() {
    local file="$1"
    if [ -f "$file" ]; then
        if _dry && [ ! -f "${file}.bak" ]; then
            _would "back up $file → ${file##*/}.bak"
            return 0
        fi
        _txn_before_file "$file" || _die "could not journal $file"
        if [ ! -f "${file}.bak" ]; then
            _txn_before_file "${file}.bak" || _die "could not journal ${file}.bak"
            cp -p "$file" "${file}.bak"
            _ok "backed up ${file##*/} → ${file##*/}.bak"
        fi
    fi
}

# Copy src→dst after asking; backs up an existing file first.
# Returns 0 when it writes, 2 when a copy is already in place, 1 when skipped.
_install_file() {
    local label="$1" src="$2" dst="$3"
    # a reinstall would otherwise ask, then back up Silere's own file as if it were the user's
    if _silere_same_text "$src" "$dst"; then
        _ok "already current"
        return 2
    elif [ -r "$dst" ]; then
        # not a skip: the question that follows decides
        _info "$dst differs from this version's copy"
        _ask "Overwrite?" || return 2
        _backup "$dst"
        if _dry; then _would "overwrite $dst"; return 0; fi
        cp "$src" "$dst" || _die "could not write $dst"
        _ok "updated"
    else
        _ask "Install $label?" || { _skip "skipped"; return 1; }
        if _dry; then _would "create $dst"; return 0; fi
        _txn_before_file "$dst" || _die "could not journal $dst"
        mkdir -p "${dst%/*}" || _die "could not create ${dst%/*}"
        cp "$src" "$dst" || _die "could not write $dst"
        _ok "installed"
    fi
}

# ── font ─────────────────────────────────────────────────────────────────────────
# grep -q exits on the first match and SIGPIPEs fc-list, which pipefail then reports
# as a failure — so a font that is installed reads as missing. Let grep drain it all.
_font_installed() {
    command -v fc-list >/dev/null 2>&1 || return 1
    fc-list : family 2>/dev/null | grep -i "JetBrainsMono Nerd" >/dev/null
}

# pinned release, not "latest": the hash below is only meaningful against a fixed artifact
FONT_VERSION="v3.4.0"
FONT_SHA256="ef552a3e638f25125c6ad4c51176a6adcdce295ab1d2ffacf0db060caf8c1582"
FONT_URL="https://github.com/ryanoasis/nerd-fonts/releases/download/$FONT_VERSION/JetBrainsMono.tar.xz"

_font_download_tools_ready() {
    local -a missing=()
    command -v curl >/dev/null 2>&1 || missing+=("curl")
    command -v tar  >/dev/null 2>&1 || missing+=("tar")
    # the release artifact is .tar.xz and tar shells out to xz to read it, so a
    # missing xz otherwise surfaces as "extract failed" after a 30 MB download
    command -v xz   >/dev/null 2>&1 || missing+=("xz")
    command -v sha256sum >/dev/null 2>&1 || command -v shasum >/dev/null 2>&1 || missing+=("sha256sum")
    if [ "${#missing[@]}" -eq 0 ]; then
        return 0
    fi
    _warn "font auto-install needs: ${missing[*]}"
    _warn "install those tools or install JetBrainsMono Nerd Font manually"
    return 1
}

_font_sha256() {
    if command -v sha256sum >/dev/null 2>&1; then
        sha256sum -- "$1" | awk '{print $1}'
    else
        shasum -a 256 -- "$1" | awk '{print $1}'
    fi
}

FONT_DIR="$HOME/.local/share/fonts/JetBrainsMono"

# one step of the install, and all of --font: a package install on a distribution that packages no Nerd Font
_font_step() {
    did_font=false
    had_font=false
    if _font_installed; then
        _ok "already installed"
        had_font=true
    else
        _warn "JetBrainsMono Nerd Font not found"
        if _dry; then
            if _font_download_tools_ready; then
                _would "download JetBrainsMono $FONT_VERSION and install 4 faces to $FONT_DIR"
            fi
        elif _font_download_tools_ready && _ask "Download and install it now?"; then
            for font_file in "${SILERE_FONT_FILES[@]}"; do
                _txn_before_file "$FONT_DIR/$font_file" \
                    || _die "could not journal $FONT_DIR/$font_file"
            done
            mkdir -p "$FONT_DIR"
            font_tmp="$(mktemp "${TMPDIR:-/tmp}/silere-font.XXXXXX.tar.xz")"
            spin_start "downloading..."
            if ! curl -fsSL --proto '=https' --tlsv1.2 \
                    --connect-timeout 10 --max-time 60 -o "$font_tmp" "$FONT_URL"; then
                spin_stop
                rm -f "$font_tmp"
                _warn "download failed — install JetBrainsMono Nerd Font manually"
            elif [ "$(_font_sha256 "$font_tmp")" != "$FONT_SHA256" ]; then
                spin_stop
                rm -f "$font_tmp"
                # fail closed: a hash mismatch means the artifact is not the reviewed one
                _warn "checksum mismatch on the font download — refusing to install it"
                _warn "expected $FONT_SHA256"
                _warn "install JetBrainsMono Nerd Font manually, or report this if it persists"
            elif _extract_silere_fonts "$font_tmp" "$FONT_DIR" 2>/dev/null; then
                spin_stop
                rm -f "$font_tmp"
                fc-cache -f "$FONT_DIR" 2>/dev/null || true
                if ! command -v fc-list >/dev/null 2>&1 || _font_installed; then
                    _ok "installed $FONT_VERSION to $FONT_DIR"
                    did_font=true
                else
                    _warn "wrote $FONT_VERSION to $FONT_DIR but fontconfig does not list it"
                    _warn "run fc-cache -fr, then re-check with fc-match monospace"
                fi
            else
                spin_stop
                rm -f "$font_tmp"
                _warn "extract failed — install JetBrainsMono Nerd Font manually"
            fi
        else
            _skip "skipped — install a Nerd Font manually before launching silere"
        fi
    fi
}

# ── matugen repair ───────────────────────────────────────────────────────────────
# Reached from the shell's health card, so it cannot prompt. It takes only the
# steps the installer would take unprompted and refuses the same configs the
# installer refuses, which keeps one set of rules for one job.
if [ "$_repair_matugen" = "1" ]; then
    command -v matugen >/dev/null 2>&1 || _die "matugen is not installed"
    ROOT="$(cd -- "$SCRIPT_DIR/.." && pwd)"
    MATUGEN_CFG="$CONFIG_HOME/matugen/config.toml"
    MATUGEN_OUTPUT_TOML="$(_toml_basic_string "$CONFIG_HOME/matugen/silere-shell.json")"
    MATUGEN_INPUT_TOML="$(_toml_basic_string "$CONFIG_HOME/matugen/templates/silere-shell/Theme.json")"
    TMPL_SRC="$ROOT/assets/matugen-theme.json"
    TMPL_DST="$CONFIG_HOME/matugen/templates/silere-shell/Theme.json"

    [ -r "$TMPL_SRC" ] || _die "template missing at $TMPL_SRC"
    managed_matugen=false
    if [ -f "$MATUGEN_CFG" ] && grep -qF '# silere-shell begin' "$MATUGEN_CFG"; then
        _silere_marker_pair_valid "$MATUGEN_CFG" '# silere-shell begin' '# silere-shell end' \
            || _die "silere-shell markers are malformed or ambiguous in $MATUGEN_CFG"
        managed_matugen=true
    elif _matugen_table_present "$MATUGEN_CFG"; then
        _die "an unmanaged [templates.silere-shell] entry exists; edit $MATUGEN_CFG by hand"
    fi

    if _silere_same_text "$TMPL_SRC" "$TMPL_DST"; then
        _ok "template already current"
    else
        mkdir -p "${TMPL_DST%/*}" || _die "could not create ${TMPL_DST%/*}"
        _backup "$TMPL_DST"
        cp "$TMPL_SRC" "$TMPL_DST" || _die "could not write $TMPL_DST"
        _ok "template written"
    fi

    if $managed_matugen; then
        managed_block="$(awk '
            $0 == "# silere-shell end" { exit }
            inside { print }
            $0 == "# silere-shell begin" { inside = 1 }
        ' "$MATUGEN_CFG")"
        if grep -qxF "input_path  = $MATUGEN_INPUT_TOML" <<< "$managed_block" \
                && grep -qxF "output_path = $MATUGEN_OUTPUT_TOML" <<< "$managed_block"; then
            _ok "entry already correct"
        else
            _backup "$MATUGEN_CFG"
            _replace_matugen_block "$MATUGEN_CFG" "$MATUGEN_INPUT_TOML" "$MATUGEN_OUTPUT_TOML" \
                || _die "could not update $MATUGEN_CFG"
            _ok "entry updated"
        fi
    else
        mkdir -p "${MATUGEN_CFG%/*}" || _die "could not create ${MATUGEN_CFG%/*}"
        if [ -f "$MATUGEN_CFG" ]; then
            _backup "$MATUGEN_CFG"
        else
            printf '[config]\nversion_check = false\n' > "$MATUGEN_CFG"
        fi
        cat >> "$MATUGEN_CFG" <<EOF

# silere-shell begin
[templates.silere-shell]
input_path  = $MATUGEN_INPUT_TOML
output_path = $MATUGEN_OUTPUT_TOML
# silere-shell end
EOF
        _ok "entry added"
    fi
    # matugen writes the palette on its next run, so colours follow the next wallpaper change
    printf 'repaired\n'
    exit 0
fi

# ── spinner ──────────────────────────────────────────────────────────────────────
_spin_pid=""
font_tmp=""

spin_start() {
    local chars='⠋⠙⠹⠸⠼⠴⠦⠧⠇⠏' msg="$1"
    if [ ! -t 1 ]; then
        printf "  %s\n" "$msg"
        return
    fi
    ( local i=0
      while true; do
          printf "\r  ${CYAN}%s${R}  %s " "${chars:$((i % ${#chars})):1}" "$msg"
          sleep 0.08
          ((i++)) || true
      done
    ) &
    _spin_pid=$!
}

spin_stop() {
    [ -z "$_spin_pid" ] && return
    kill "$_spin_pid" 2>/dev/null || true
    wait "$_spin_pid" 2>/dev/null || true
    printf "\r\033[K"
    _spin_pid=""
}

_cleanup() {
    local code=$?
    spin_stop
    [ -n "$font_tmp" ] && rm -f "$font_tmp"
    if [ "$code" -ne 0 ]; then _txn_rollback || true; fi
    return "$code"
}
trap '_cleanup' EXIT
trap '_cleanup; exit 130' INT TERM

# ── font only ───────────────────────────────────────────────────────────────────
if [ "$_font_only" = 1 ]; then
    _cli_yes=1
    _section "JetBrainsMono Nerd Font"
    _font_step
    $had_font || $did_font || exit 1
    exit 0
fi

# ── header ───────────────────────────────────────────────────────────────────────
printf "\n${BOLD}:: silere-shell installer${R}\n"

# ── dependencies ─────────────────────────────────────────────────────────────────
_section "checking dependencies"

command -v git >/dev/null 2>&1 || _die "git is required — install it and re-run"
_ok "git"

has_qs=true
qs_too_old=false
if command -v qs >/dev/null 2>&1; then
    qs_version="$(_silere_quickshell_version || true)"
    if [ -n "$qs_version" ] && ! _silere_version_at_least "$qs_version" "$SILERE_MIN_QUICKSHELL"; then
        _warn "quickshell $qs_version is older than the required $SILERE_MIN_QUICKSHELL"
        qs_too_old=true
    else
        _ok "quickshell${qs_version:+ $qs_version}"
    fi
else
    _warn "quickshell not found — install it before launching silere: $(_silere_quickshell_install_hint)"
    has_qs=false
fi

qs_modules_ok=true
module_packages=""
if $has_qs; then
    for module in "${SILERE_REQUIRED_QML_MODULES[@]}"; do
        if ! _qml_module_available "$module"; then
            _warn "required QML module missing: $module"
            qs_modules_ok=false
            package="$(_silere_qml_module_package "$module")" || continue
            [[ " $module_packages " == *" $package "* ]] || module_packages+="${module_packages:+ }$package"
        fi
    done
    qt_floor=0
    _qt_floor_met || qt_floor=$?
    if [ "$qt_floor" -eq 1 ]; then
        _warn "Qt is older than $SILERE_MIN_QT — the menu, notifications and popups cannot load"
        qs_modules_ok=false
    fi
    if $qs_modules_ok; then :
    elif [ -n "$module_packages" ] && [ "$qt_floor" -ne 1 ]; then _warn "install them: sudo apt install $module_packages"
    else _warn "this Quickshell build cannot load Silere; install the full current package"
    fi
fi

has_matugen=true
if command -v matugen >/dev/null 2>&1; then
    _ok "matugen"
else
    _warn "matugen not found — wallpaper theming skipped, neutral theme is used"
    has_matugen=false
fi

# ── optional tools ─────────────────────────────────────────────────────────────────
# Each one lights up a single feature; a missing tool just hides it.
_section "optional tools"

_optdeps_found=0
_optdeps_missing=0
# the command each missing row names, for one line that installs them all; of several that would do, the first
# this distribution packages
_optdeps_missing_tools=()
_optdeps_family="$(_silere_package_family)"
_optdep_result() {
    if [ "$1" = found ]; then
        _optdeps_found=$((_optdeps_found + 1))
    else
        _optdeps_missing=$((_optdeps_missing + 1))
        printf "    ${DIM}–       %-28s %s${R}\n" "$2" "$3"
    fi
}

_optdep() {
    if command -v "$1" >/dev/null 2>&1; then _optdep_result found "$1" "$2"
    elif [ "$1" = powerprofilesctl ] && _silere_power_profiles_on_bus; then _optdep_result found "$1" "$2"
    else _optdeps_missing_tools+=("$1"); _optdep_result missing "$1" "$2"
    fi
}

_optdep_any() {
    local label="$1" desc="$2" tool
    shift 2
    for tool in "$@"; do
        if command -v "$tool" >/dev/null 2>&1; then
            _optdep_result found "$label" "$desc"
            return 0
        fi
    done
    for tool in "$@"; do
        if _silere_package_for "$_optdeps_family" "$tool" >/dev/null 2>&1; then _optdeps_missing_tools+=("$tool"); break; fi
    done
    _optdep_result missing "$label" "$desc"
}

if _qml_module_available Quickshell.Services.Pipewire; then
    _optdep_result found "pipewire" "volume + sound popup"
else
    _optdep_result missing "pipewire" "volume + sound popup"
fi
_optdep fc-list       "font picker + font checks"
# nothing for brightnessctl to drive without a backlight, or for blueman to pair without an adapter
[ -z "$(compgen -G '/sys/class/backlight/*')" ] || _optdep brightnessctl "brightness control + popup"
[ "$(_silere_compositor)" = niri ] || _optdep inotifywait "screenshot flash + Hyprland restart recovery"
# the README's capture features; Quick actions hides each one whose tool is missing, so name them here as the doctor does
_optdep grim          "Screenshot and Copy Text in Quick actions"
_optdep slurp         "region picker for screenshots, recording and Copy Text"
_optdep wf-recorder   "Record Screen and Record with Sound"
_optdep hyprpicker    "Pick Color in Quick actions"
_optdep tesseract     "Copy Text in Quick actions (also needs a language pack)"
_optdep wl-copy       "copy screenshots, colors and text to the clipboard"
_optdep khal          "your events in the clock's calendar"
_optdep nmcli         "VPN indicator + saved VPN controls + hidden Wi-Fi"
[ ! -d /var/lib/iwd ] || _optdep iwctl "Wi-Fi controls where iwd runs without NetworkManager"
[ -z "$(compgen -G '/sys/class/bluetooth/hci*')" ] || _optdep blueman-manager "PIN and passkey pairing"
# the shell takes either, nmtui in a terminal
_optdep_any "network settings" "advanced Wi-Fi + VPN settings" nm-connection-editor nmtui
_optdep_any "terminal" "terminal tools such as nmtui" xdg-terminal-exec kitty foot ghostty alacritty wezterm konsole
_optdep ddcutil       "optional external monitor brightness"
_optdep cava          "audio visualizer (auto-configured at runtime)"
_optdep_any "updates" "update count" checkupdates apt dnf zypper xbps-install
[ "$(_silere_package_family)" != pacman ] || _optdep_any "AUR helper" "AUR update count" paru yay
_optdep busctl        "notification daemon check"
_optdep upower        "battery percentage + warnings"
# hyprsunset needs a Hyprland-only protocol, so any other session is offered wlsunset alone, as the doctor does
_night_session="$(_silere_compositor)"
case "$_night_session" in wayland|umbriel) _night_session=niri ;; esac
[ "$_night_session" = niri ] || _optdep_any "night light" "night light toggle" hyprsunset wlsunset
[ "$_night_session" != niri ] || _optdep_any "night light" "night light toggle" wlsunset
_optdep pgrep         "optional night light external state check and stop"
_optdep powerprofilesctl "power profile selector"
_optdep_any "lock screen" "lock action" hyprlock swaylock gtklock
_optdep_any "sound settings" "per-app routing hand-off" pwvucontrol pavucontrol
_optdep wpctl         "headset modes"
_optdep pw-dump       "headset modes"
_optdep curl          "web cover art + installer downloads"
_optdep xdg-open      "network sign-in page, default apps"
_optdep_any "power actions" "suspend / reboot / shutdown" systemctl loginctl
_optdep notify-send   "update alerts (the shell's own alerts also go through busctl)"
_optdep timeout       "bounded update checks"
_optdep ssh-keygen    "signed shell updates"
if [ "$_optdeps_missing" -eq 0 ]; then
    printf "    ${GREEN}ok${R}      all %d found\n" "$_optdeps_found"
else
    printf "    ${GREEN}ok${R}      %d others found; each missing tool only hides its feature\n" "$_optdeps_found"
    # the doctor's package names: a row of eighteen dashes on a fresh system told no one what to type
    _optdeps_packages=""
    for _optdeps_tool in "${_optdeps_missing_tools[@]}"; do
        _optdeps_package="$(_silere_package_for "$_optdeps_family" "$_optdeps_tool")" || continue
        [ -n "$_optdeps_package" ] || continue
        [[ " $_optdeps_packages " == *" $_optdeps_package "* ]] || _optdeps_packages+="${_optdeps_packages:+ }$_optdeps_package"
    done
    # shellcheck disable=SC2086 # one word per package
    if [ -n "$_optdeps_packages" ] && _optdeps_line="$(_silere_install_command "$_optdeps_family" $_optdeps_packages)"; then
        printf "    ${DIM}add${R}     %s\n" "$_optdeps_line"
    fi
fi

# ── compositor ───────────────────────────────────────────────────────────────────
# The whole install can succeed on a session Silere cannot run on: every step
# writes its own files, and only the autostart step notices, where it reads as a
# missing Hyprland config rather than an unsupported compositor. A config on disk
# counts, so installing from a TTY or over SSH before the compositor is up works.
_section "compositor"

_supported_compositor() { # prints what it found
    case "$(_silere_compositor)" in
        niri) echo "niri is running"; return ;;
        hyprland) echo "Hyprland is running"; return ;;
    esac
    if _find_compositor_pid Hyprland >/dev/null 2>&1; then echo "Hyprland is running"
    elif _find_compositor_pid niri >/dev/null 2>&1; then echo "niri is running"
    # inside Sway or labwc, a config left from trying Hyprland or niri once is not the session to start in
    # but a GNOME one can only be where someone installs from
    elif [[ "$(_silere_compositor)" =~ ^(wayland|umbriel)$ ]] && ! _silere_gnome \
            && [ -z "${SILERE_HYPR_CONFIG:-}${SILERE_NIRI_CONFIG:-}" ]; then return 1
    elif [ -n "$(_hypr_config_path)" ]; then echo "Hyprland config found"
    elif [ -f "$(_niri_config_path)" ]; then echo "niri config found"
    else return 1
    fi
}

_other_session=""
starter_config=""
case "$_starter" in
    hyprland)
        starter_example="hyprland/hyprland.lua"
        starter_config="$CONFIG_HOME/hypr/hyprland.lua"
        existing_config="$(_hypr_config_path)"
        [ -n "$existing_config" ] || existing_config="$CONFIG_HOME/hypr/hyprland.conf"
        ;;
    niri)
        starter_example="niri/config.kdl"
        starter_config="$CONFIG_HOME/niri/config.kdl"
        existing_config="$(_niri_config_path)"
        ;;
esac
if [ -n "$starter_config" ]; then
    if [ -e "$starter_config" ] || [ -L "$starter_config" ] \
        || [ -e "$existing_config" ] || [ -L "$existing_config" ]; then
        _die "a $_starter config already exists — run without --starter to wire Silere into it"
    fi
    if [ "$existing_config" != "$starter_config" ] \
        && { [ "$_starter" = niri ] || [ -n "${SILERE_HYPR_CONFIG:-}" ]; }; then
        _die "--starter writes $starter_config; remove your config path override to use it"
    fi
    _ok "setting up a fresh $_starter config"
elif compositor_found="$(_supported_compositor)"; then
    _ok "$compositor_found"
elif [ -n "${WAYLAND_DISPLAY:-}" ] && ! _silere_gnome; then
    # Sway, labwc, Mango and the rest: what the standard protocols give, and a start line the user places
    # Sway started from a TTY names itself only through its socket
    _other_session="${XDG_CURRENT_DESKTOP:-${DESKTOP_SESSION:-${SWAYSOCK:+sway}}}"
    _other_session="${_other_session:-this compositor}"
    if [ "$(_silere_compositor)" = umbriel ]; then
        _other_session=Umbriel
        _ok "Umbriel is running; you add Silere's start line to its config yourself"
    else
        _warn "$_other_session is not Hyprland or niri, so Silere runs here with less: workspaces only if it"
        _warn "supports the ext-workspace protocol, no app icons on them, and you add its start line yourself"
    fi
    if ! _ask "Install for $_other_session?"; then
        printf "\n  nothing was written\n\n"
        exit 0
    fi
else
    _session="${XDG_CURRENT_DESKTOP:-${DESKTOP_SESSION:-unknown}}"
    if _silere_gnome; then _warn "GNOME cannot show Silere, and no Hyprland or niri config was found"
    else _warn "no Wayland session, Hyprland or niri found — this session reports \"$_session\""
    fi
    _warn "Silere sets up its start on Hyprland and niri. It will install here, but"
    _warn "nothing starts the bar until you add its start line to your compositor."
    if ! _ask_no "Install anyway?"; then
        printf "\n  nothing was written\n"
        printf "  before first login, pass --starter hyprland or --starter niri\n"
        printf "  to use an existing config, pass SILERE_HYPR_CONFIG or SILERE_NIRI_CONFIG\n\n"
        exit 0
    fi
fi

_txn_begin

if ! _assume_yes; then
    _section "setup"
    _info "The recommended setup takes the default answer to each question below and shows each one."
    # a piped run's clone is gone afterwards, and a relative path fails from the README's folder
    if [ "${SILERE_INSTALL_PIPED:-}" = 1 ]; then _dry_hint="curl -fsSL https://raw.githubusercontent.com/s3rven/silere-shell/main/scripts/install.sh | bash -s -- --dry-run"
    else _dry_hint="bash $(_silere_pasteable "$SCRIPT_DIR/install.sh") --dry-run"; fi
    _info "Every file it edits is backed up first; $_dry_hint lists them all."
    if _ask "Use the recommended setup? (n asks at each step)"; then _recommended=1; fi
fi

# ── font ─────────────────────────────────────────────────────────────────────────
_section "JetBrainsMono Nerd Font"

_font_step

# ── clone ────────────────────────────────────────────────────────────────────────
_section "silere-shell"

# a rerun proposes the checkout the last install used, where a --dir install lives, not a second clone at the default
if [ -r "$INSTALL_RECEIPT" ] && [ ! -L "$INSTALL_RECEIPT" ]; then
    _last_checkout="$(_txn_unescape "$(sed -n '/^checkoutPath=/{s///;p;q;}' "$INSTALL_RECEIPT")")"
    [ -n "$_last_checkout" ] && [ -d "$_last_checkout/.git" ] && _is_silere_checkout "$_last_checkout" \
        && _proposed_dir="$_last_checkout"
fi
printf "  ${CYAN}::${R}  Install to: ${CYAN}%s${R}\n" "${_install_path_override:-$_proposed_dir}"
INSTALL_DIR="$(_ask_path)"
INSTALL_DIR="$(_normalized_install_path "$INSTALL_DIR")"
fresh_clone=false

if [ "$INSTALL_DIR" = "$DEFAULT_DIR" ] && _dry; then
    if [ ! -d "$CONFIG_HOME" ]; then
        _would "create $CONFIG_HOME with mode 0700"
    elif [ -n "$(find "$CONFIG_HOME" -maxdepth 0 -perm /022 2>/dev/null)" ]; then
        _would "remove group and other write access from $CONFIG_HOME"
    fi
elif [ "$INSTALL_DIR" = "$DEFAULT_DIR" ]; then
    # -m with -p only applies to the deepest directory, so any parent this
    # creates would land at the umask default; clamp it for the whole path.
    _txn_before_mode "$CONFIG_HOME" || _die "could not journal permissions for $CONFIG_HOME"
    _secure_config_home "$CONFIG_HOME" || _die "could not secure $CONFIG_HOME"
fi

if [ -d "$INSTALL_DIR/.git" ]; then
    _is_silere_checkout "$INSTALL_DIR" \
        || _die "$INSTALL_DIR is a Git repository but not a Silere checkout — choose another path"
    _ok "already cloned at $INSTALL_DIR"
    # a rerun keeps a managed install managed, whatever it answers below: development mode turns self-update off
    [ "$(bash "$INSTALL_DIR/scripts/update.sh" --version 2>/dev/null | sed -n 's/^mode=//p')" != managed ] \
        || install_mode=managed
    install_has_changes=false
    if [ -n "$(git -C "$INSTALL_DIR" status --porcelain --untracked-files=normal)" ]; then
        install_has_changes=true
        _warn "local Silere edits detected; the installer will not remove them"
        [ -x "$INSTALL_DIR/scripts/repair.sh" ] \
            && _warn "preview a safe restore with: bash $(_silere_pasteable "$INSTALL_DIR/scripts/repair.sh")"
    fi
    if _dry; then
        _would "update $INSTALL_DIR to the latest signed release"
    elif ! command -v ssh-keygen >/dev/null 2>&1; then
        _skip "using existing clone: ssh-keygen verifies signed releases, see optional tools above"
    # the release names the Quickshell it needs, and the updater refuses it with an older one or none
    elif ! $has_qs || $qs_too_old; then
        _skip "using existing clone: the signed release needs Quickshell $SILERE_MIN_QUICKSHELL or newer, see above"
    elif _ask "Install the latest signed release?"; then
        spin_start "checking release..."
        if ! _install_checked_release "$INSTALL_DIR"; then
            spin_stop
            if $install_has_changes; then
                _die "the signed update could not preserve the local edits — repair or stash them, then retry"
            fi
            _die "signed release update failed — the reason is above; update manually once it is fixed"
        fi
        install_mode=managed
        spin_stop
        # the updater never moves a checkout back, so one already past the release stays where it is
        if [ -n "$(git -C "$INSTALL_DIR" tag --points-at HEAD 'v*' 2>/dev/null)" ]; then
            _ok "up to date"
        else
            _ok "up to date: this checkout is past the latest signed release"
        fi
    else
        _skip "using existing clone"
    fi
elif [ -e "$INSTALL_DIR" ] || [ -L "$INSTALL_DIR" ]; then
    if _dry; then
        _would "move $INSTALL_DIR aside and clone $REPO_URL in its place"
        # resolved, as INSTALL_DIR is: a stow-linked config folder is still the default one
        [ "$INSTALL_DIR" != "$DEFAULT_DIR" ] \
            || _would "carry settings, notification history and hooks into the clone"
        fresh_clone=true
    elif _ask "Path exists but is not a git repo. Move it aside and clone fresh?"; then
        install_backup="$(_move_aside_path "$INSTALL_DIR")" \
            || _die "could not preserve existing path: $INSTALL_DIR"
        _txn_tree_replaced "$INSTALL_DIR" "$install_backup" \
            || _die "could not journal checkout replacement"
        _ok "preserved existing path at $install_backup"
        spin_start "cloning..."
        if ! GIT_TERMINAL_PROMPT=0 git clone --single-branch --quiet "$REPO_URL" "$INSTALL_DIR"; then
            spin_stop
            if [ ! -e "$INSTALL_DIR" ] && [ ! -L "$INSTALL_DIR" ] \
                    && mv -- "$install_backup" "$INSTALL_DIR"; then
                _warn "clone failed; restored the original path"
            else
                _warn "clone failed; the original remains at $install_backup"
            fi
            _die "git clone failed — check your connection"
        fi
        fresh_clone=true
        spin_stop; _ok "cloned to $INSTALL_DIR"
        if [ "$INSTALL_DIR" = "$DEFAULT_DIR" ]; then
            for _data in settings.json looks.json defaults.json calendar-marks.json notifications.json hooks; do
                [ -e "$install_backup/$_data" ] || continue
                if cp -a -- "$install_backup/$_data" "$INSTALL_DIR/"; then
                    _ok "kept $_data"
                else
                    _warn "could not carry $_data over; it remains in $install_backup"
                fi
            done
        fi
    else
        _die "$INSTALL_DIR exists but is not a git repo — pick a different path or clean it up manually"
    fi
elif _dry; then
    _would "clone $REPO_URL → $INSTALL_DIR"
    fresh_clone=true
else
    _txn_tree_created "$INSTALL_DIR" || _die "could not journal checkout creation"
    spin_start "cloning..."
    if ! GIT_TERMINAL_PROMPT=0 git clone --single-branch --quiet "$REPO_URL" "$INSTALL_DIR"; then
        spin_stop; _die "git clone failed — check your connection"
    fi
    fresh_clone=true
    spin_stop; _ok "cloned to $INSTALL_DIR"
fi

if $fresh_clone && _dry; then
    _would "check out the latest signed release in $INSTALL_DIR"
elif $fresh_clone; then
    _secure_fresh_default_install "$INSTALL_DIR"
    # a clone this installer made is Silere's to update either way; declining the
    # pin only chooses main over the tag, and main still moves on signed releases
    install_mode=managed
    # the release is checked with ssh-keygen, which git does not pull in on every distro; without it the
    # pin would fail after the clone, blaming the connection
    if ! command -v ssh-keygen >/dev/null 2>&1; then
        _skip "tracking main: ssh-keygen verifies signed releases, see optional tools above"
    elif $qs_too_old; then
        _skip "tracking main: the signed release needs Quickshell $SILERE_MIN_QUICKSHELL or newer, see above"
    elif _ask "Install the latest signed release?"; then
        spin_start "checking release..."
        if ! GIT_TERMINAL_PROMPT=0 bash "$INSTALL_DIR/scripts/update.sh" --pin-release >/dev/null; then
            spin_stop
            _die "signed release checkout failed — the reason is above; update manually once it is fixed"
        fi
        spin_stop; _ok "on the latest signed release"
    else
        _skip "tracking main"
    fi
fi

ROOT="$INSTALL_DIR"
did_tmpl=false did_toml=false did_autostart=false did_update=false did_cli=false
did_keybind=false did_layers=false did_motion=false
# set up by an earlier run and left as it was; the summary reports these as in place, not skipped
had_tmpl=false had_toml=false had_update=false had_cli=false had_keybind=false had_layers=false had_motion=false
bound_elsewhere=false
cli_planned=false
autostart_ready=false
ROOT_PRINTF_BYTES="$(_silere_pasteable "$(_shell_printf_bytes "$ROOT")")"
# compositor lines spell out an ordinary path; one holding anything hyprlang or sh would reinterpret (#, $, quotes, spaces) is written byte-encoded
if [[ "$ROOT" =~ ^[A-Za-z0-9/._-]+$ ]]; then
    ROOT_EXEC="\"$ROOT"
else
    ROOT_EXEC="\"\$(printf '%b' $ROOT_PRINTF_BYTES)"
fi
MATUGEN_OUTPUT_TOML="$(_toml_basic_string "$CONFIG_HOME/matugen/silere-shell.json")"
MATUGEN_INPUT_TOML="$(_toml_basic_string "$CONFIG_HOME/matugen/templates/silere-shell/Theme.json")"

# ── maintenance command ──────────────────────────────────────────────────────────
_section "maintenance command"
CLI_DIR="$HOME/.local/bin"
CLI_LINK="$CLI_DIR/silere"
CLI_TARGET="$ROOT/scripts/silere"
if [ ! -x "$CLI_TARGET" ] && ! _dry; then
    _warn "maintenance command is missing from $ROOT"
elif [ -L "$CLI_LINK" ] \
        && [ "$(readlink -f -- "$CLI_LINK" 2>/dev/null || true)" = "$CLI_TARGET" ]; then
    _ok "already available at $CLI_LINK"
    had_cli=true
elif [ -e "$CLI_LINK" ] || [ -L "$CLI_LINK" ]; then
    _warn "$CLI_LINK already exists and is not owned by this Silere install"
    _skip "left it untouched; run $(_silere_pasteable "$CLI_TARGET") directly"
elif _ask "Install the silere command (menu, toggle, volume, status, update and more)?"; then
    if _dry; then
        _would "create $CLI_LINK → $CLI_TARGET"
        cli_planned=true
    else
        (umask 077 && mkdir -p "$CLI_DIR") || _die "could not create $CLI_DIR"
        _txn_before_file "$CLI_LINK" || _die "could not journal $CLI_LINK"
        ln -s -- "$CLI_TARGET" "$CLI_LINK" || _die "could not create $CLI_LINK"
        _ok "installed at $CLI_LINK"
        did_cli=true
    fi
else
    _skip "run it directly, or add it later with: $(_silere_pasteable "$CLI_TARGET") link"
fi
# a dry run only plans the command link, and the completions follow it
if $cli_planned || { [ -L "$CLI_LINK" ] \
        && [ "$(readlink -f -- "$CLI_LINK" 2>/dev/null || true)" = "$CLI_TARGET" ]; }; then
    while IFS=$'\t' read -r comp_src comp_dest; do
        if [ -L "$comp_dest" ] \
                && [ "$(readlink -f -- "$comp_dest" 2>/dev/null || true)" = "$comp_src" ]; then
            continue
        elif [ -e "$comp_dest" ] || [ -L "$comp_dest" ]; then
            _skip "left $comp_dest alone; it is not Silere's"
        elif _dry; then
            _would "create $comp_dest → $comp_src"
        else
            (umask 077 && mkdir -p -- "${comp_dest%/*}") || _die "could not create ${comp_dest%/*}"
            _txn_before_file "$comp_dest" || _die "could not journal $comp_dest"
            ln -s -- "$comp_src" "$comp_dest" || _die "could not create $comp_dest"
            _ok "shell completions at $comp_dest"
        fi
    done < <(_silere_completion_links "$ROOT")
fi
cli_on_path=false
case ":$PATH:" in *":$CLI_DIR:"*) cli_on_path=true ;; esac
if { $did_cli || $had_cli || $cli_planned; } && ! $cli_on_path; then
    _warn "$CLI_DIR is not on your PATH, so silere only runs by its full path; $(_silere_path_advice "$CLI_DIR")"
fi

# ── matugen template ─────────────────────────────────────────────────────────────
# without matugen both matugen steps stay quiet: the dependency check already said so, and the summary lists them
! $has_matugen || _section "matugen template"
TMPL_SRC="$ROOT/assets/matugen-theme.json"
TMPL_DST="$CONFIG_HOME/matugen/templates/silere-shell/Theme.json"
if ! $has_matugen; then
    :
else
    tmpl_rc=0
    _install_file "matugen template" "$TMPL_SRC" "$TMPL_DST" || tmpl_rc=$?
    case "$tmpl_rc" in 0) did_tmpl=true ;; 2) had_tmpl=true ;; esac
fi

# ── matugen config.toml ──────────────────────────────────────────────────────────
! $has_matugen || _section "matugen config.toml"
MATUGEN_CFG="$CONFIG_HOME/matugen/config.toml"

if ! $has_matugen; then
    :
elif [ -f "$MATUGEN_CFG" ] && grep -q '# silere-shell begin' "$MATUGEN_CFG"; then
    if grep -qF "input_path  = $MATUGEN_INPUT_TOML" "$MATUGEN_CFG" \
            && grep -qF "output_path = $MATUGEN_OUTPUT_TOML" "$MATUGEN_CFG"; then
        _ok "entry already present"
        had_toml=true
    elif _dry; then
        _would "rewrite the silere-shell block in $MATUGEN_CFG"
    elif _ask "Update the existing Silere entry for this install?"; then
        _backup "$MATUGEN_CFG"
        if _replace_matugen_block "$MATUGEN_CFG" "$MATUGEN_INPUT_TOML" "$MATUGEN_OUTPUT_TOML"; then
            _ok "entry updated"; did_toml=true
        else
            _warn "could not update $MATUGEN_CFG"
        fi
    else
        _skip "existing entry left unchanged"
    fi
elif _matugen_table_present "$MATUGEN_CFG"; then
    _warn "an unmanaged [templates.silere-shell] entry already exists"
    _skip "left $MATUGEN_CFG unchanged"
else
    if _dry; then
        _would "add a silere-shell block to $MATUGEN_CFG"
    elif _ask "Add entry to $MATUGEN_CFG?"; then
        cfg_existed=false
        [ -f "$MATUGEN_CFG" ] && cfg_existed=true
        _txn_before_file "$MATUGEN_CFG" || _die "could not journal $MATUGEN_CFG"
        mkdir -p "${MATUGEN_CFG%/*}"
        [ ! -f "$MATUGEN_CFG" ] && printf '[config]\nversion_check = false\n' > "$MATUGEN_CFG"
        $cfg_existed && _backup "$MATUGEN_CFG"
        cat >> "$MATUGEN_CFG" <<EOF

# silere-shell begin
[templates.silere-shell]
input_path  = $MATUGEN_INPUT_TOML
output_path = $MATUGEN_OUTPUT_TOML
# silere-shell end
EOF
        _ok "entry added"; did_toml=true
    else
        _skip "skipped"
    fi
fi

# ── Hyprland autostart ───────────────────────────────────────────────────────────
_section "autostart"
HYPR_CONF="$CONFIG_HOME/hypr/hyprland.conf"
HYPR_LUA="$CONFIG_HOME/hypr/hyprland.lua"

# A compositor launched with `Hyprland --config /custom/path` does not expose
# that choice through XDG_CONFIG_HOME. Prefer an explicit installer override,
# then inspect the current same-user Hyprland session, and only then use the
# standard roots. Relative process arguments are resolved via /proc/PID/cwd.
HYPR_CONFIG=""
[ -n "$_other_session" ] || HYPR_CONFIG="$(_hypr_config_path)"
if [ -n "$HYPR_CONFIG" ]; then
    _reject_unsafe_path "$HYPR_CONFIG"
    # warn rather than die, the way the niri branch already does: the clone, font and
    # matugen wiring are done by now, so a bad SILERE_HYPR_CONFIG must drop to the
    # manual-autostart path instead of aborting on top of a half-finished install
    if [ ! -f "$HYPR_CONFIG" ]; then
        _warn "Hyprland config not found: $HYPR_CONFIG"
        HYPR_CONFIG=""
    else
        case "$HYPR_CONFIG" in
            *.lua|*.conf) ;;
            *) _warn "Hyprland config must end in .lua or .conf: $HYPR_CONFIG"
               HYPR_CONFIG="" ;;
        esac
    fi
fi
# `silere run` owns allocator/image/GPU defaults and execs Quickshell with its
# duplicate guard. Keeping compositor config this small means a later update can
# improve startup without rewriting the user's Hyprland or niri file.
# --startup retains the one-second Wayland-socket grace needed at compositor boot.
LAUNCH_CMD="exec $ROOT_EXEC/scripts/silere\" run --startup"
LAUNCH_CMD_LUA="$(_lua_string "$LAUNCH_CMD")"
# a line printed for someone to copy always uses a plain quoted path
LAUNCH_SHOWN="exec $(_silere_pasteable "$ROOT/scripts/silere") run --startup"
LAUNCH_SHOWN_LUA="$(_lua_string "$LAUNCH_SHOWN")"
# where that line goes, for the summary to say again when nothing was written
start_where="" start_line=""

_already_present() { grep -qF 'silere-shell begin' "$1" 2>/dev/null; }

# autostart targets sit several levels deep and there can be more than one
# execs.lua candidate, so every prompt below names the file it will append to
_tilde() {
    case "$1" in
        "$HOME"/*) printf '~%s' "${1#"$HOME"}" ;;
        *) printf '%s' "$1" ;;
    esac
}

# niri documents NIRI_CONFIG as its own config override; SILERE_NIRI_CONFIG wins over it
# niri's own NIRI_CONFIG only counts outside a live Hyprland session; one exported globally sent autostart to niri
NIRI_CONFIG_OVERRIDE="${SILERE_NIRI_CONFIG:-}"
[ -n "$NIRI_CONFIG_OVERRIDE$_other_session" ] || [ "$(_silere_compositor)" = hyprland ] || NIRI_CONFIG_OVERRIDE="${NIRI_CONFIG:-}"
NIRI_CONFIG="$(_niri_config_path)"
_autostart_done=false

if [ -n "$starter_config" ]; then
    if _dry; then
        _would "create $starter_config with Silere autostart and shortcuts for $ROOT"
    else
        starter_status=0
        _create_starter_config "$ROOT/examples/$starter_example" "$starter_config" "$ROOT/scripts/silere" \
            || starter_status=$?
        case "$starter_status" in
            0) ;;
            3) _die "$_starter rejected the starter config" ;;
            *) _die "could not create $starter_config" ;;
        esac
        # Record the creation only after the exclusive link succeeds, so rollback cannot remove a config created during install.
        if ! _txn_append $'file\t'"$(_txn_escape "$starter_config")"$'\t0\t-\t'"$(_txn_escape "$starter_config")"; then
            rm -f -- "$starter_config"
            _die "could not journal $starter_config"
        fi
        _ok "created $(_tilde "$starter_config")"
        _starter_terminal >/dev/null || _warn "no terminal found: the starter's terminal key opens kitty once it is installed"
        did_autostart=true did_keybind=true
    fi
    receipt_compositor="$_starter"
    receipt_autostart="$starter_config"
    autostart_ready=true _autostart_done=true
    if [ "$_starter" = hyprland ]; then
        HYPR_CONFIG="$starter_config"
        receipt_keybind="$starter_config"
        receipt_layers="$starter_config"
        if ! _dry; then did_layers=true; fi
    fi
fi

# niri session wins; fall back to a niri config only when no Hyprland session is live
if ! $_autostart_done && { [ "$(_silere_compositor)" = niri ] || [ "${XDG_CURRENT_DESKTOP:-}" = "niri" ] \
    || [ -n "$NIRI_CONFIG_OVERRIDE" ] \
    || { [ -z "$HYPR_CONFIG$_other_session" ] && [ -f "$NIRI_CONFIG" ]; }; }; then
    NIRI_SPAWN="spawn-at-startup \"sh\" \"-c\" $(_lua_string "$LAUNCH_CMD")"
    receipt_compositor=niri
    receipt_autostart="$NIRI_CONFIG"
    if [ ! -f "$NIRI_CONFIG" ]; then
        _warn "no niri config at $(_tilde "$NIRI_CONFIG")"
        _warn "add manually: spawn-at-startup \"sh\" \"-c\" $(_lua_string "$LAUNCH_SHOWN")"
    else
        _ok "found niri config at $(_tilde "$NIRI_CONFIG")"
        if _already_present "$NIRI_CONFIG"; then
            # the shared launcher in any spelling: silere service install asks for silere run --supervised --startup
            if _owned_block_contains "$NIRI_CONFIG" '// silere-shell begin' \
                    '// silere-shell end' ' --startup'; then
                _ok "already present in $(_tilde "$NIRI_CONFIG")"
            elif _dry; then
                _would "migrate the Silere block in $NIRI_CONFIG to the shared launcher"
            elif _ask "Update the existing Silere autostart command in $(_tilde "$NIRI_CONFIG")?"; then
                _backup "$NIRI_CONFIG"
                _replace_owned_block "$NIRI_CONFIG" '// silere-shell begin' \
                    '// silere-shell end' "$NIRI_SPAWN" \
                    || _die "could not update $NIRI_CONFIG"
                _ok "autostart command updated"; did_autostart=true
            else
                _skip "kept the existing Silere autostart command"
            fi
            autostart_ready=true
        elif _dry; then
            _would "append to $NIRI_CONFIG: $NIRI_SPAWN"
        elif _ask "Add spawn-at-startup to $(_tilde "$NIRI_CONFIG")?"; then
            _reject_unsafe_path "$NIRI_CONFIG"
            _backup "$NIRI_CONFIG"
            niri_status=0
            _niri_append_checked "$NIRI_CONFIG" "$NIRI_SPAWN" || niri_status=$?
            if [ "$niri_status" = 0 ]; then
                _ok "added to $(_tilde "$NIRI_CONFIG")"; did_autostart=true autostart_ready=true
            elif [ "$niri_status" = 3 ]; then
                _warn "niri rejected $(_tilde "$NIRI_CONFIG") with this added, so it was left as it was. Add it where it fits:"
                _warn "  spawn-at-startup \"sh\" \"-c\" $(_lua_string "$LAUNCH_SHOWN")"
            else
                _die "could not write $NIRI_CONFIG"
            fi
        else
            _skip "skipped — add manually: spawn-at-startup \"sh\" \"-c\" $(_lua_string "$LAUNCH_SHOWN")"
        fi
    fi
    _autostart_done=true
fi

# every other compositor keeps its startup commands its own way, so the line is shown rather than written
if ! $_autostart_done && [ -z "$HYPR_CONFIG" ] && [ -n "$_other_session" ]; then
    case "${_other_session,,}" in
        *sway*)
            start_where="$(_tilde "$HOME/.config/sway/config")" start_line="$LAUNCH_SHOWN"
            _info "add to $start_where: $start_line"
            _info "and remove its bar { } block, or swaybar draws beside Silere's bar" ;;
        umbriel)
            start_where="[general] in $(_tilde "$CONFIG_HOME/umbriel/config.toml")"
            start_line="autostart = [$(_lua_string "${LAUNCH_SHOWN#exec }")]"
            _info "add to $start_where: $start_line" ;;
        *labwc*)
            start_where="$(_tilde "$HOME/.config/labwc/autostart")" start_line="${LAUNCH_SHOWN#exec } &"
            _info "add to $start_where: $start_line" ;;
        *)
            start_where="$_other_session's startup" start_line="${LAUNCH_SHOWN#exec }"
            _info "add to $start_where: $start_line" ;;
    esac
    _autostart_done=true
fi

if ! $_autostart_done; then
receipt_compositor=hyprland
HYPR_DIR="$(dirname -- "${HYPR_CONFIG:-$CONFIG_HOME/hypr/hyprland.conf}")"

if [ "$HYPR_CONFIG" = "$HYPR_LUA" ] && [ -f "$HYPR_CONF" ]; then
    _warn "both hyprland.lua and hyprland.conf found; Lua takes priority"
fi

if [[ "$HYPR_CONFIG" == *.lua ]]; then
    LUA_EXEC_FILE=""
    for candidate in \
        "$HYPR_DIR/custom/execs.lua" \
        "$HYPR_DIR/hyprland/execs.lua" \
        "$HYPR_DIR/execs.lua"
    do
        [ -f "$candidate" ] && { LUA_EXEC_FILE="$candidate"; break; }
    done
    # a stock config has no execs.lua, so the main file takes the block; one ending in a return is refused below
    [ -n "$LUA_EXEC_FILE" ] || LUA_EXEC_FILE="$HYPR_CONFIG"

    _ok "found Hyprland Lua config at $(_tilde "$HYPR_CONFIG")"

    if _already_present "$LUA_EXEC_FILE"; then
        receipt_autostart="$LUA_EXEC_FILE"
        LUA_AUTOSTART_BODY="$(printf 'hl.on(\"hyprland.start\", function()\n    hl.exec_cmd(%s)\nend)' "$LAUNCH_CMD_LUA")"
        if _owned_block_contains "$LUA_EXEC_FILE" '-- silere-shell begin' \
                '-- silere-shell end' ' --startup'; then
            _ok "already present in $(_tilde "$LUA_EXEC_FILE")"
        elif _dry; then
            _would "migrate the Silere block in $LUA_EXEC_FILE to the shared launcher"
        elif _ask "Update the existing Silere autostart command in $(_tilde "$LUA_EXEC_FILE")?"; then
            _backup "$LUA_EXEC_FILE"
            _replace_owned_block "$LUA_EXEC_FILE" '-- silere-shell begin' \
                '-- silere-shell end' "$LUA_AUTOSTART_BODY" \
                || _die "could not update $LUA_EXEC_FILE"
            _ok "autostart command updated"; did_autostart=true
        else
            _skip "kept the existing Silere autostart command"
        fi
        autostart_ready=true
    elif _lua_ends_in_return "$LUA_EXEC_FILE"; then
        _warn "$(_tilde "$LUA_EXEC_FILE") ends in a return, so a block appended after it would break the config"
        _warn "add this before its return:"
        _warn "  hl.on(\"hyprland.start\", function() hl.exec_cmd($LAUNCH_SHOWN_LUA) end)"
    elif _dry; then
        _would "append to $LUA_EXEC_FILE: hl.on(\"hyprland.start\", function() hl.exec_cmd($LAUNCH_CMD_LUA) end)"
    else
        receipt_autostart="$LUA_EXEC_FILE"
        if _ask "Add autostart to $(_tilde "$LUA_EXEC_FILE")?"; then
            _backup "$LUA_EXEC_FILE"
            if _append_lua_block "$LUA_EXEC_FILE" '-- silere-shell begin' '-- silere-shell end' \
                    "$(printf 'hl.on("hyprland.start", function()\n    hl.exec_cmd(%s)\nend)' "$LAUNCH_CMD_LUA")"; then
                _ok "added to $(_tilde "$LUA_EXEC_FILE")"; did_autostart=true autostart_ready=true
            else
                _warn "Hyprland rejected $(_tilde "$LUA_EXEC_FILE") with this added, so it was put back. Add it where it fits:"
                _warn "  hl.on(\"hyprland.start\", function() hl.exec_cmd($LAUNCH_SHOWN_LUA) end)"
            fi
        else
            # a bare exec_cmd at the top runs again on every config reload; hyprland.start runs it once, as written above
            _skip "skipped — add manually: hl.on(\"hyprland.start\", function() hl.exec_cmd($LAUNCH_SHOWN_LUA) end)"
        fi
    fi

elif [[ "$HYPR_CONFIG" == *.conf ]]; then
    receipt_autostart="$HYPR_CONFIG"
    _ok "found Hyprland config at $(_tilde "$HYPR_CONFIG")"
    # 0.57 dropped hyprlang: this file does nothing until the config moves to hyprland.lua
    if [[ "$(Hyprland --version 2>/dev/null | head -n 1)" =~ ^Hyprland\ 0\.(5[7-9]|[6-9][0-9]) ]]; then
        _warn "this Hyprland only reads hyprland.lua, so a line added here takes effect only on an older one"
    fi
    if _already_present "$HYPR_CONFIG"; then
        if _owned_block_contains "$HYPR_CONFIG" '# silere-shell begin' \
                '# silere-shell end' ' --startup'; then
            _ok "already present in $(_tilde "$HYPR_CONFIG")"
        elif _dry; then
            _would "migrate the Silere block in $HYPR_CONFIG to the shared launcher"
        elif _ask "Update the existing Silere autostart command in $(_tilde "$HYPR_CONFIG")?"; then
            _backup "$HYPR_CONFIG"
            _replace_owned_block "$HYPR_CONFIG" '# silere-shell begin' \
                '# silere-shell end' "exec-once = $LAUNCH_CMD" \
                || _die "could not update $HYPR_CONFIG"
            _ok "autostart command updated"; did_autostart=true
        else
            _skip "kept the existing Silere autostart command"
        fi
        autostart_ready=true
    elif _dry; then
        _would "append to $HYPR_CONFIG: exec-once = $LAUNCH_CMD"
    else
        if _ask "Add exec-once to $(_tilde "$HYPR_CONFIG")?"; then
            _backup "$HYPR_CONFIG"
            cat >> "$HYPR_CONFIG" <<EOF

# silere-shell begin
exec-once = $LAUNCH_CMD
# silere-shell end
EOF
            _ok "added"; did_autostart=true autostart_ready=true
        else
            _skip "skipped — add manually: exec-once = $LAUNCH_SHOWN"
        fi
    fi
else
    _warn "no Hyprland config found"
    _warn "add manually: exec-once = $LAUNCH_SHOWN"
fi
fi

# switching from another bar: its start line stays, and it comes back beside Silere at the next login
while IFS=$'\t' read -r other_start other_where; do
    [ -n "$other_start" ] || continue
    _warn "$(_tilde "$other_where") still starts $other_start at login, beside Silere: remove that line"
done < <(_silere_config_autostarts \
    "$CONFIG_HOME/hypr" "$CONFIG_HOME/niri" "$CONFIG_HOME/sway" "$CONFIG_HOME/umbriel" ${HYPR_CONFIG:+"$(dirname -- "$HYPR_CONFIG")"} \
    ${NIRI_CONFIG:+"$(dirname -- "$NIRI_CONFIG")"} | sort -u)
while IFS= read -r other_unit; do
    [ -n "$other_unit" ] && _warn "$other_unit starts it at login, beside Silere: systemctl --user disable --now $other_unit"
done < <(_silere_bar_units)
# with its start line gone, mako, dunst or swaync still start themselves when an app notifies before Silere is up
while IFS=$'\t' read -r notif_daemon notif_unit; do
    [ -n "$notif_daemon" ] || continue
    if [ -n "$notif_unit" ]; then
        _warn "$notif_daemon can start itself before Silere: systemctl --user mask $notif_unit"
    else
        _warn "$notif_daemon can start itself before Silere: uninstall it to keep Silere's notifications"
    fi
done < <(_silere_notification_autostarters)

# ── menu keybind ────────────────────────────────────────────────────────────────
_section "menu keybind"

MENU_BIND_MODS="${SILERE_MENU_BIND_MODS:-SUPER}"
MENU_BIND_KEY="${SILERE_MENU_BIND_KEY:-slash}"
[[ "$MENU_BIND_MODS" =~ ^[A-Za-z0-9_+\ -]+$ ]] \
    || _die "menu keybind modifiers contain unsupported characters"
[[ "$MENU_BIND_KEY" =~ ^[A-Za-z0-9_:-]+$ ]] \
    || _die "menu keybind key contains unsupported characters"
MENU_BIND_SHOWN="qs ipc -p $(_silere_pasteable "$ROOT/shell.qml") call menu toggle"
# the shell silere run starts answers this global shortcut, so a press starts no qs process; niri has none
HYPR_BIND="bind = $MENU_BIND_MODS, $MENU_BIND_KEY, global, silere:menu"
shot_bind=false
# a Lua bind lists no arguments in hyprctl, so only its description names it on the Keybinds page
LUA_BIND_SHOWN="hl.bind($(_lua_string "$MENU_BIND_MODS + $MENU_BIND_KEY"), hl.dsp.global(\"silere:menu\"), { description = \"Open or close the Silere menu\" })"
NIRI_BIND_SHOWN="$(_niri_combo "$MENU_BIND_MODS" "$MENU_BIND_KEY") { spawn \"sh\" \"-c\" $(_lua_string "$MENU_BIND_SHOWN"); }"
# Print for a screenshot goes in with the menu bind while grim and slurp are installed and nothing holds the key;
# niri binds Print to its own screenshot
SHOT_BIND_CMD="qs ipc -p $(_silere_pasteable "$ROOT/shell.qml") call capture screenshot"
HYPR_SHOT_BIND="bind = , Print, exec, $SHOT_BIND_CMD"
LUA_SHOT_BIND="hl.bind(\"Print\", hl.dsp.exec_cmd($(_lua_string "$SHOT_BIND_CMD")), { description = \"Take a screenshot\" })"
MENU_BIND_ASK="Bind $MENU_BIND_MODS + $MENU_BIND_KEY to open the Silere menu?"
if [ -n "$HYPR_CONFIG" ] && command -v grim >/dev/null 2>&1 && command -v slurp >/dev/null 2>&1; then
    if [[ "$HYPR_CONFIG" == *.lua ]]; then MENU_BIND_MODS="" MENU_BIND_KEY=Print _lua_bind_taken || shot_bind=true
    else MENU_BIND_MODS="" MENU_BIND_KEY=Print _menu_bind_taken || shot_bind=true
    fi
fi
HYPR_BIND_BLOCK="$HYPR_BIND" LUA_BIND_BLOCK="$LUA_BIND_SHOWN"
if $shot_bind; then
    MENU_BIND_ASK="Bind $MENU_BIND_MODS + $MENU_BIND_KEY to open the Silere menu and Print to take a screenshot?"
    HYPR_BIND_BLOCK+=$'\n'"$HYPR_SHOT_BIND"
    LUA_BIND_BLOCK+=$'\n'"$LUA_SHOT_BIND"
fi

if [ -n "$starter_config" ]; then
    _info "included in the starter config"
elif [ "$receipt_compositor" = niri ] && _menu_bound_elsewhere "$(dirname -- "${NIRI_CONFIG:-.}")"; then
    _ok "already bound in $(_tilde "$(dirname -- "$NIRI_CONFIG")")"
    bound_elsewhere=true
elif [ "$receipt_compositor" = niri ]; then
    # niri takes one binds block, so a second one appended at the top level is a
    # config error rather than a merge
    _skip "niri keeps every bind in one block — add inside yours:"
    _info "  $NIRI_BIND_SHOWN"
elif [[ "$HYPR_CONFIG" == *.lua ]] && _owned_block_contains "$HYPR_CONFIG" '-- silere-shell keybind begin' \
        '-- silere-shell keybind end' 'menu'; then
    _ok "already present in $(_tilde "$HYPR_CONFIG")"
    had_keybind=true
    receipt_keybind="$HYPR_CONFIG"
elif [[ "$HYPR_CONFIG" == *.lua ]] && _menu_bound_elsewhere "$(dirname -- "$HYPR_CONFIG")"; then
    _ok "already bound in $(_tilde "$(dirname -- "$HYPR_CONFIG")")"
    bound_elsewhere=true
elif [[ "$HYPR_CONFIG" == *.lua ]] && _lua_ends_in_return "$HYPR_CONFIG"; then
    _skip "$(_tilde "$HYPR_CONFIG") ends in a return — add this where your config declares its binds:"
    _info "  $LUA_BIND_SHOWN"
elif [[ "$HYPR_CONFIG" == *.lua ]] && _lua_bind_taken; then
    _warn "$MENU_BIND_MODS + $MENU_BIND_KEY looks taken in your Hyprland config"
    _warn "re-run with SILERE_MENU_BIND_KEY set to a free key, or add manually:"
    _warn "  $LUA_BIND_SHOWN"
elif [[ "$HYPR_CONFIG" == *.lua ]] && _dry; then
    _would "append to $HYPR_CONFIG: $LUA_BIND_SHOWN"
    $shot_bind && _would "append to $HYPR_CONFIG: $LUA_SHOT_BIND"
elif [[ "$HYPR_CONFIG" == *.lua ]]; then
    if _ask "$MENU_BIND_ASK"; then
        _backup "$HYPR_CONFIG"
        if _append_lua_block "$HYPR_CONFIG" '-- silere-shell keybind begin' '-- silere-shell keybind end' "$LUA_BIND_BLOCK"; then
            _ok "$MENU_BIND_MODS + $MENU_BIND_KEY opens the menu"
            $shot_bind && _ok "Print takes a screenshot"
            did_keybind=true
            receipt_keybind="$HYPR_CONFIG"
        else
            _warn "Hyprland rejected the config with this added, so it was put back: $LUA_BIND_SHOWN"
        fi
    else
        _skip "skipped — add manually: $LUA_BIND_SHOWN"
        $shot_bind && _info "  $LUA_SHOT_BIND"
    fi
elif [ -z "$HYPR_CONFIG" ] && [ -n "$_other_session" ]; then
    if [ "$_other_session" = Umbriel ]; then
        MENU_BIND_SHOWN="\"$(_niri_combo "$MENU_BIND_MODS" "$MENU_BIND_KEY")\" = $(_lua_string "spawn $MENU_BIND_SHOWN")"
        _skip "bind a key under [keybinds] in $(_tilde "$CONFIG_HOME/umbriel/config.toml"):"
    else _skip "bind a key in $_other_session to:"
    fi
    _info "  $MENU_BIND_SHOWN"
elif [ -z "$HYPR_CONFIG" ]; then
    _skip "no Hyprland config found — add manually:"
    _info "  $HYPR_BIND"
elif _owned_block_contains "$HYPR_CONFIG" '# silere-shell keybind begin' \
        '# silere-shell keybind end' 'menu'; then
    _ok "already present in $(_tilde "$HYPR_CONFIG")"
    had_keybind=true
    receipt_keybind="$HYPR_CONFIG"
elif _menu_bound_elsewhere "$(dirname -- "$HYPR_CONFIG")"; then
    _ok "already bound in $(_tilde "$(dirname -- "$HYPR_CONFIG")")"
    bound_elsewhere=true
elif _menu_bind_taken; then
    _warn "$MENU_BIND_MODS + $MENU_BIND_KEY is already bound in your Hyprland config"
    _warn "re-run with SILERE_MENU_BIND_KEY set to a free key, or add manually:"
    _warn "  $HYPR_BIND"
elif _dry; then
    _would "append to $HYPR_CONFIG: $HYPR_BIND"
    $shot_bind && _would "append to $HYPR_CONFIG: $HYPR_SHOT_BIND"
elif _ask "$MENU_BIND_ASK"; then
    _reject_unsafe_path "$HYPR_CONFIG"
    _backup "$HYPR_CONFIG"
    printf '\n# silere-shell keybind begin\n%s\n# silere-shell keybind end\n' \
        "$HYPR_BIND_BLOCK" >> "$HYPR_CONFIG" || _die "could not write $HYPR_CONFIG"
    _ok "$MENU_BIND_MODS + $MENU_BIND_KEY opens the menu"
    $shot_bind && _ok "Print takes a screenshot"
    did_keybind=true
    receipt_keybind="$HYPR_CONFIG"
else
    _skip "skipped — add manually: $HYPR_BIND"
    $shot_bind && _info "  $HYPR_SHOT_BIND"
fi

# ── layer animations ───────────────────────────────────────────────────────────
_section "layer animations"

LAYER_RULE_LUA='hl.layer_rule({ name = "silere-no-anim", match = { namespace = "^silere-.*$" }, no_anim = true })'
# 0.53 rewrote the rule syntax
if [[ "$(Hyprland --version 2>/dev/null | head -n 1)" =~ ^Hyprland\ 0\.([0-9]+)\. ]] && [ "${BASH_REMATCH[1]}" -lt 53 ]; then
    LAYER_RULE_CONF='layerrule = noanim, ^silere-.*$'
else
    LAYER_RULE_CONF='layerrule = no_anim on, match:namespace ^silere-.*$'
fi
LAYERS_ASK="Turn off Hyprland's fade for Silere's popups? They animate themselves, and the two play on top of each other"

if [ "$_starter" = hyprland ]; then
    _info "included in the starter config"
elif [ "$receipt_compositor" = niri ] || { [ -n "$_other_session" ] && [ -z "$HYPR_CONFIG" ]; }; then
    _skip "Hyprland only"
elif [ -z "$HYPR_CONFIG" ] || [ ! -f "$HYPR_CONFIG" ]; then
    _skip "no Hyprland config found — add manually:"
    _info "  $LAYER_RULE_LUA"
elif [[ "$HYPR_CONFIG" == *.lua ]] && _owned_block_contains "$HYPR_CONFIG" '-- silere-shell layers begin' \
        '-- silere-shell layers end' 'silere-no-anim'; then
    _ok "already present in $(_tilde "$HYPR_CONFIG")"
    had_layers=true
    receipt_layers="$HYPR_CONFIG"
elif [[ "$HYPR_CONFIG" != *.lua ]] && _owned_block_contains "$HYPR_CONFIG" '# silere-shell layers begin' \
        '# silere-shell layers end' 'silere-'; then
    _ok "already present in $(_tilde "$HYPR_CONFIG")"
    had_layers=true
    receipt_layers="$HYPR_CONFIG"
elif _silere_layer_anim_set; then
    _ok "your Hyprland config already sets how Silere's layers animate"
    had_layers=true
elif [[ "$HYPR_CONFIG" == *.lua ]] && _lua_ends_in_return "$HYPR_CONFIG"; then
    _skip "$(_tilde "$HYPR_CONFIG") ends in a return — add this where your config declares its rules:"
    _info "  $LAYER_RULE_LUA"
elif _dry; then
    if [[ "$HYPR_CONFIG" == *.lua ]]; then _would "append to $HYPR_CONFIG: $LAYER_RULE_LUA"
    else _would "append to $HYPR_CONFIG: $LAYER_RULE_CONF"; fi
elif [[ "$HYPR_CONFIG" == *.lua ]]; then
    if _ask "$LAYERS_ASK"; then
        _backup "$HYPR_CONFIG"
        if _append_lua_block "$HYPR_CONFIG" '-- silere-shell layers begin' '-- silere-shell layers end' "$LAYER_RULE_LUA"; then
            _ok "Silere's popups keep only their own animation"
            did_layers=true
            receipt_layers="$HYPR_CONFIG"
        else
            _warn "Hyprland rejected the config with this added, so it was put back: $LAYER_RULE_LUA"
        fi
    else
        _skip "skipped — add manually: $LAYER_RULE_LUA"
    fi
elif _ask "$LAYERS_ASK"; then
    _reject_unsafe_path "$HYPR_CONFIG"
    _backup "$HYPR_CONFIG"
    # a .conf gets the same check and roll-back as Lua, where this Hyprland can still read one
    if _append_lua_block "$HYPR_CONFIG" '# silere-shell layers begin' '# silere-shell layers end' "$LAYER_RULE_CONF"; then
        _ok "Silere's popups keep only their own animation"
        did_layers=true
        receipt_layers="$HYPR_CONFIG"
    else
        _warn "Hyprland rejected the config with this added, so it was put back: $LAYER_RULE_CONF"
    fi
else
    _skip "skipped — add manually: $LAYER_RULE_CONF"
fi

# ── window motion ─────────────────────────────────────────────────────────────────
_section "window motion"

# opt in, default no: it replaces how the user's windows animate, which is taste, not a fix
MOTION_LUA="dofile($(_lua_string "$ROOT/hyprland/silere-motion.lua"))"
MOTION_ASK="Move Hyprland's windows at Silere's pace? It replaces your window, workspace and focus animations; what your config sets after it still wins"

if [ "$_starter" = hyprland ] && _dry; then
    _skip "the starter config leaves Hyprland's window animations enabled"
elif [ "$receipt_compositor" = niri ] || { [ -n "$_other_session" ] && [ -z "$HYPR_CONFIG" ]; }; then
    _skip "Hyprland only"
elif [ -z "$HYPR_CONFIG" ] || [ ! -f "$HYPR_CONFIG" ]; then
    _skip "no Hyprland config found — to opt in, add to hyprland.lua:"
    _info "  $MOTION_LUA"
elif [[ "$HYPR_CONFIG" != *.lua ]]; then
    _skip "needs a Lua config (Hyprland 0.55 and later)"
elif _owned_block_contains "$HYPR_CONFIG" '-- silere-shell motion begin' '-- silere-shell motion end' 'silere-motion.lua'; then
    _ok "already present in $(_tilde "$HYPR_CONFIG")"
    had_motion=true
    receipt_motion="$HYPR_CONFIG"
elif _lua_ends_in_return "$HYPR_CONFIG"; then
    _skip "$(_tilde "$HYPR_CONFIG") ends in a return — to opt in, add this before it: $MOTION_LUA"
elif _dry; then
    _would "offer to append to $HYPR_CONFIG: $MOTION_LUA"
elif _ask_no "$MOTION_ASK"; then
    _backup "$HYPR_CONFIG"
    if _append_lua_block "$HYPR_CONFIG" '-- silere-shell motion begin' '-- silere-shell motion end' "$MOTION_LUA"; then
        _ok "windows, workspaces and focus move at Silere's pace"
        did_motion=true
        receipt_motion="$HYPR_CONFIG"
    else
        _warn "Hyprland rejected the config with this added, so it was put back: $MOTION_LUA"
    fi
else
    _skip "skipped — to opt in later, add: $MOTION_LUA"
fi

# ── update-check timer ──────────────────────────────────────────────────────────────
_section "update-check timer"

if ! command -v systemctl >/dev/null 2>&1; then
    _skip "systemctl not found"
elif systemctl --user is-enabled --quiet silere-update.timer 2>/dev/null \
        && grep -qF "$ROOT/scripts/update.sh" "$CONFIG_HOME/systemd/user/silere-update.service" 2>/dev/null; then
    # asked again, the [y/N] default would read as turning it off
    _ok "already enabled"
    had_update=true
elif _ask_no "Check for new Silere releases once a day (marks one on the bar, never installs on its own)?"; then
    _txn_timer_state || _die "could not journal update timer state"
    _txn_before_file "$CONFIG_HOME/systemd/user/silere-update.service" \
        || _die "could not journal silere-update.service"
    _txn_before_file "$CONFIG_HOME/systemd/user/silere-update.timer" \
        || _die "could not journal silere-update.timer"
    if bash "$ROOT/scripts/update.sh" --timer-enable 2>/dev/null; then
        _ok "enabled — checks for Silere updates and shows a bar badge when one is ready"
        did_update=true
    else
        _warn "units installed but enable failed — run: systemctl --user enable --now silere-update.timer"
    fi
else
    _skip "skipped — turn it on later with Daily shell update check in Settings › Overview, or: $(_silere_pasteable "$ROOT/scripts/update.sh") --timer-enable"
fi

# ── summary ──────────────────────────────────────────────────────────────────────
if _dry; then
    printf "\n${BOLD}==> dry run${R}\n"
    printf "    ${DIM}nothing was written${R}\n"
    printf "\n  re-run without --dry-run to apply this plan\n\n"
    exit 0
fi

_txn_commit || _die "could not commit the install receipt; the install was rolled back"

# shellcheck disable=SC2059
_done_row() { # $1 = label, $2 = written by this run, $3 = already in place
    if $2; then printf "    ${GREEN}ok${R}      %s\n" "$1"
    elif $3; then printf "    ${GREEN}ok${R}      %-28s ${DIM}already set up${R}\n" "$1"
    else printf "    ${DIM}skip${R}    %s\n" "$1"
    fi
}
printf "\n${BOLD}==> done${R}\n"
printf "    ${GREEN}ok${R}      installed at %s\n" "$ROOT"
_done_row "JetBrainsMono Nerd Font" "$did_font" "$had_font"
_done_row "matugen template" "$did_tmpl" "$had_tmpl"
_done_row "matugen toml" "$did_toml" "$had_toml"
_done_row "autostart" "$did_autostart" "$autostart_ready"
_done_row "menu keybind" "$did_keybind" "$had_keybind"
_done_row "layer animation rule" "$did_layers" "$had_layers"
_done_row "window motion" "$did_motion" "$had_motion"
_done_row "update-check timer" "$did_update" "$had_update"
_done_row "silere maintenance command" "$did_cli" "$had_cli"
# the hints below name the command the way the user can type it
if { $did_cli || $had_cli; } && $cli_on_path; then
    SILERE_CMD=silere
elif [[ "$CLI_TARGET" =~ ^[A-Za-z0-9/._-]+$ ]]; then
    SILERE_CMD="$CLI_TARGET"
else
    SILERE_CMD="$(_silere_pasteable "$CLI_TARGET")"
fi
# a missing runtime and an unwired autostart are independent, so report them
# separately — chaining them tells a user to restart into a shell nothing launches
printf '\n'
if ! $has_qs; then
    printf "  ${YELLOW}install Quickshell${R}: %s\n" "$(_silere_quickshell_install_hint)"
elif $qs_too_old; then
    printf "  ${YELLOW}update Quickshell to %s or newer${R}: %s\n" "$SILERE_MIN_QUICKSHELL" "$(_silere_quickshell_install_hint)"
elif ! $qs_modules_ok; then
    printf "  ${YELLOW}install a complete current Quickshell build${R}\n"
fi
started=false
# an older Quickshell would start a shell that fails to load
if $has_qs && ! $qs_too_old && $qs_modules_ok && [ -n "${WAYLAND_DISPLAY:-}" ] && ! _silere_gnome && [ -f "$ROOT/scripts/silere" ] \
        && [ "$_no_start" = 0 ] && ! _assume_yes && [ "${SILERE_SANDBOX:-0}" != "1" ]; then
    # another quickshell config (an older silere elsewhere, or another shell) would end up beside this one
    qs_configs="$(_silere_running_configs)"
    other_configs="$(printf '%s\n' "$qs_configs" | grep -Fxv -e "$ROOT/shell.qml" -e '')" || other_configs=""
    # whether or not Silere starts here, these draw beside it at the next login; silere restart runs detached and its
    # own note about them never reaches this terminal. Another whole shell (Noctalia, Dux, Omarchy) is one
    # a program that only does what Silere takes over goes as Silere starts, in one question
    stoppable=()
    while IFS= read -r bar; do
        if [ -z "$bar" ]; then continue
        elif [ -z "$other_configs" ] && _silere_stoppable "$bar"; then stoppable+=("$bar")
        else _warn "$bar is still running and will draw beside Silere: stop it first"
        fi
    done < <(_silere_other_bars)
    if command -v busctl >/dev/null 2>&1; then
        _silere_notification_owner
        # shellcheck disable=SC2154 # set by _silere_notification_owner
        case "$notif_comm:$notif_cmd" in
            ':'*|qs:*"$ROOT/shell.qml"*) ;;
            qs:*) _warn "another Quickshell shell holds notifications, so Silere's stay off until it stops" ;;
            *) if [ -z "$other_configs" ] && _silere_stoppable "$notif_comm"; then stoppable+=("$notif_comm")
               else _warn "$notif_comm holds notifications, so Silere's stay off until it stops"
               fi ;;
        esac
    fi
    if [ -z "$other_configs" ]; then
        start_prompt="Start Silere now?"
        [ -n "$qs_configs" ] && start_prompt="Restart Silere now to load this version?"
        old="${stoppable[*]}" old="${old// / and }"
        [ -z "$old" ] || start_prompt="Stop $old, and ${start_prompt,}"
        _recommended=0
        if _ask "$start_prompt"; then
            for bar in "${stoppable[@]}"; do pkill -u "$(id -u)" -x "$bar" || true; done
            bash "$ROOT/scripts/silere" restart && started=true
        elif [ -n "$old" ]; then
            _warn "stop $old before you start Silere, or they get in its way"
        fi
        printf '\n'
    else
        _skip "not starting Silere beside another Quickshell config ($(printf '%s' "$other_configs" | head -n 1)); stop it, then run: $SILERE_CMD restart"
        printf '\n'
    fi
fi
if [ -z "$start_line" ]; then
    case "$receipt_compositor:$HYPR_CONFIG" in
        niri:*) start_line="spawn-at-startup \"sh\" \"-c\" $(_lua_string "$LAUNCH_SHOWN")" ;;
        *.lua) start_line="hl.on(\"hyprland.start\", function() hl.exec_cmd($LAUNCH_SHOWN_LUA) end)" ;;
        *) start_line="exec-once = $LAUNCH_SHOWN" ;;
    esac
    start_where="your compositor's config"
fi
if $autostart_ready; then
    $started || printf "  Silere starts at your next login, or now with: ${DIM}%s restart${R}\n" "$SILERE_CMD"
elif $started; then
    printf "  ${YELLOW}autostart is not set up${R} — to have Silere at every login, add to %s:\n    ${DIM}%s${R}\n" "$start_where" "$start_line"
else
    printf "  ${YELLOW}autostart is not set up${R} — to have Silere at every login, add to %s:\n    ${DIM}%s${R}\n" "$start_where" "$start_line"
    _silere_gnome || printf "  or start it now: ${DIM}%s restart${R}\n" "$SILERE_CMD"
fi
printf "  if a surface does not appear: ${DIM}%s doctor${R}\n" "$SILERE_CMD"
if $did_keybind || $had_keybind; then
    printf "  press ${DIM}%s + %s${R} or click the active workspace to open the menu; right-click it for quick actions\n" \
        "$MENU_BIND_MODS" "$MENU_BIND_KEY"
elif $bound_elsewhere; then
    printf "  press your menu key or click the active workspace to open the menu; right-click it for quick actions\n"
else
    printf "  click the active workspace to open the menu and settings; right-click it for quick actions\n"
    case "$receipt_compositor:$HYPR_CONFIG" in
        # niri's goes inside its binds block; the bare command pasted there is a config error
        niri:*) bind_hint="$NIRI_BIND_SHOWN" ;;
        *:) bind_hint="$MENU_BIND_SHOWN" ;;
        *.lua) bind_hint="$LUA_BIND_SHOWN" ;;
        *) bind_hint="$HYPR_BIND" ;;
    esac
    printf "  or bind it: ${DIM}%s${R}\n" "$bind_hint"
fi
# a packaged install ships no uninstall.sh: pointing at it there sends the user
# to a path that does not exist and would fight their package manager if it did
if [ -f "$ROOT/scripts/uninstall.sh" ]; then
    printf "  to uninstall: ${DIM}%s uninstall${R}\n" "$SILERE_CMD"
fi
printf "\n"
