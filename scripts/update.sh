#!/usr/bin/env bash
set -euo pipefail
# the shell this script may restart gets the caller's own LC_ALL back, not the C it parses under
[ -n "${SILERE_CALLER_LC_ALL_SET+x}" ] || export SILERE_CALLER_LC_ALL_SET="${LC_ALL+x}" SILERE_CALLER_LC_ALL="${LC_ALL-}"
export LC_ALL=C

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
source "$ROOT/scripts/lib/xdg.sh"
source "$ROOT/scripts/lib/compositor.sh"
_silere_refuse_elevated silere-update
source "$ROOT/scripts/lib/qml-modules.sh"
source "$ROOT/scripts/lib/unit.sh"
source "$ROOT/scripts/lib/instances.sh"

cd "$ROOT"

CACHE_HOME="$(_silere_xdg_home "${XDG_CACHE_HOME:-}" .cache)" || {
    printf 'silere-update: HOME must be an absolute path\n' >&2
    exit 1
}
CONFIG_HOME="$(_silere_xdg_home "${XDG_CONFIG_HOME:-}" .config)" || {
    printf 'silere-update: HOME must be an absolute path\n' >&2
    exit 1
}
STATE_HOME="$(_silere_xdg_home "${XDG_STATE_HOME:-}" .local/state)" || {
    printf 'silere-update: HOME must be an absolute path\n' >&2
    exit 1
}
CACHE_DIR="$CACHE_HOME/silere-shell"
FLAG="$CACHE_DIR/update-pending"
NOTIFIED="$CACHE_DIR/update-notified"
CHECKED="$CACHE_DIR/update-checked"
ERROR_FLAG="$CACHE_DIR/update-error"
RELEASE_NOTES="$CACHE_DIR/release-notes"
TIMER_UNIT="silere-update.timer"
SERVICE_UNIT="silere-update.service"
SYSTEMD_USER_DIR="$CONFIG_HOME/systemd/user"
TRUSTED_SIGNERS="$ROOT/security/update-signers"
REQUESTED_MODE="${1:-}"
# Keep transactions independent when a developer has more than one checkout.
# cksum only selects the filename; the lossless hex root inside the journal is
# also compared before recovery, so a collision can never reset another tree.
ROOT_HEX="$(printf '%s' "$ROOT" | od -An -tx1 | tr -d ' \n')"
ROOT_KEY="$(printf '%s' "$ROOT" | cksum | awk '{ print $1 "-" $2 }')"
STATE_DIR="$STATE_HOME/silere-shell"
APPLY_JOURNAL="$STATE_DIR/update-transaction-$ROOT_KEY"
APPLY_TRUSTED_SIGNERS="$STATE_DIR/update-transaction-$ROOT_KEY.signers"
# an update check prunes a tag withdrawn upstream and replaces a moved one; this pins the
# journal's own signed tag in the checkout so --rollback can still prove the release
APPLY_RELEASE_REF="refs/silere/update-transaction"
INSTALL_RECEIPT="$STATE_DIR/install-receipt"
STAGE_PARENT=""
STAGE_DIR=""
# a candidate check that cannot run is reported, never silently counted as a pass
CANDIDATE_GATE_NOTE=""

_notify() {
    command -v notify-send >/dev/null 2>&1 || return 0
    # Notifications are advisory. A missing/stale session bus must never turn a
    # successful update check or apply into a failed systemd unit.
    notify-send -a "Silere Shell" -i system-software-update "$@" >/dev/null 2>&1 || true
}

# The periodic pass runs unattended and its failures are routine (a laptop
# offline, a branch left diverged), so it exits quietly and lets the shell
# surface the reason. Only user-initiated work is worth a critical popup.
_quiet_fail() {
    case "$REQUESTED_MODE" in
        # --scheduled is the timer's check: the same check, so its failure is the shell's to show
        ""|--scheduled|--apply) _record_update_error "$1" || true ;;
    esac
    echo "silere-update: $1" >&2
    exit 1
}

_fail() {
    _notify -u critical "Silere update failed" "$1"
    _quiet_fail "$1"
}

_clear_flag() {
    rm -f "$FLAG" "$NOTIFIED" "$RELEASE_NOTES"
}

_ensure_cache_dir() {
    [ ! -L "$CACHE_DIR" ] || return 1
    (umask 077 && mkdir -p "$CACHE_DIR") || return 1
    chmod 0700 "$CACHE_DIR"
}

_write_cache_file() {
    local target="$1" tmp
    shift
    _ensure_cache_dir || return 1
    tmp="$(mktemp "$CACHE_DIR/.${target##*/}.XXXXXX")" || return 1
    if ! printf '%s\n' "$@" > "$tmp" || ! mv -- "$tmp" "$target"; then
        rm -f -- "$tmp"
        return 1
    fi
}

_ensure_state_dir() {
    [ ! -L "$STATE_DIR" ] || return 1
    (umask 077 && mkdir -p "$STATE_DIR") || return 1
    chmod 0700 "$STATE_DIR"
}

_write_state_file() {
    local target="$1" tmp
    shift
    _ensure_state_dir || return 1
    tmp="$(mktemp "$STATE_DIR/.${target##*/}.XXXXXX")" || return 1
    chmod 0600 "$tmp" || { rm -f -- "$tmp"; return 1; }
    if ! printf '%s\n' "$@" > "$tmp" || ! mv -- "$tmp" "$target"; then
        rm -f -- "$tmp"
        return 1
    fi
}

_snapshot_trusted_signers() {
    local tmp
    [ -r "$TRUSTED_SIGNERS" ] || return 1
    _ensure_state_dir || return 1
    tmp="$(mktemp "$STATE_DIR/.update-signers.XXXXXX")" || return 1
    if ! cp -- "$TRUSTED_SIGNERS" "$tmp" || ! chmod 0600 "$tmp" \
            || ! mv -- "$tmp" "$APPLY_TRUSTED_SIGNERS"; then
        rm -f -- "$tmp"
        return 1
    fi
    if ! sync -f -- "$APPLY_TRUSTED_SIGNERS" 2>/dev/null \
            || ! sync -f -- "$STATE_DIR" 2>/dev/null; then
        rm -f -- "$APPLY_TRUSTED_SIGNERS"
        return 1
    fi
}

_write_apply_journal() {
    local phase="$1" old_rev="$2" new_rev="$3" tag="$4"
    [[ "$phase" =~ ^(prepared|merged|validated|restart-failed)$ ]] || return 1
    [[ "$old_rev" =~ ^[0-9a-f]{40,64}$ && "$new_rev" =~ ^[0-9a-f]{40,64}$ ]] || return 1
    [[ "$tag" =~ ^v[0-9]+\.[0-9]+\.[0-9]+$ ]] || return 1
    _write_state_file "$APPLY_JOURNAL" \
        version=1 "phase=$phase" "rootHex=$ROOT_HEX" \
        "from=$old_rev" "to=$new_rev" "tag=$tag" || return 1
    # recovery trusts a recorded phase, so both the file and its renamed directory
    # entry have to reach disk before the next step.
    sync -f -- "$APPLY_JOURNAL" 2>/dev/null \
        && sync -f -- "$STATE_DIR" 2>/dev/null
}

_start_apply_transaction() {
    local old_rev="$1" new_rev="$2" tag="$3"
    _snapshot_trusted_signers || return 1
    if ! _write_apply_journal prepared "$old_rev" "$new_rev" "$tag" \
            || ! git -C "$ROOT" update-ref "$APPLY_RELEASE_REF" "refs/tags/$tag" 2>/dev/null; then
        rm -f -- "$APPLY_JOURNAL" "$APPLY_TRUSTED_SIGNERS"
        return 1
    fi
}

_clear_apply_transaction() {
    # The signer snapshot must outlive the journal. If removing the journal
    # fails, retaining the key keeps the next recovery attempt authenticatable.
    rm -f -- "$APPLY_JOURNAL" || return 1
    rm -f -- "$APPLY_TRUSTED_SIGNERS" || return 1
    # a pin left behind proves nothing without its journal, and the next transaction replaces it
    git -C "$ROOT" update-ref -d "$APPLY_RELEASE_REF" >/dev/null 2>&1 || true
    sync -f -- "$STATE_DIR" 2>/dev/null
}

_quarantine_apply_transaction() {
    local quarantine
    _ensure_state_dir || return 1
    quarantine="$(mktemp -d "$STATE_DIR/update-quarantine-$ROOT_KEY.XXXXXX")" || return 1
    chmod 0700 "$quarantine" || return 1
    if [ -e "$APPLY_TRUSTED_SIGNERS" ] || [ -L "$APPLY_TRUSTED_SIGNERS" ]; then
        mv -- "$APPLY_TRUSTED_SIGNERS" "$quarantine/signers" || return 1
    fi
    mv -- "$APPLY_JOURNAL" "$quarantine/journal" || return 1
    sync -f -- "$quarantine" 2>/dev/null \
        && sync -f -- "$STATE_DIR" 2>/dev/null || return 1
    printf '%s\n' "$quarantine"
}

_cleanup_candidate_stage() {
    local stage="${STAGE_DIR:-}" parent="${STAGE_PARENT:-}"
    STAGE_DIR=""
    STAGE_PARENT=""
    if [ -n "$stage" ]; then
        git -C "$ROOT" worktree remove --force "$stage" >/dev/null 2>&1 || true
    fi
    if [ -n "$parent" ] && [ -d "$parent" ]; then
        rmdir -- "$parent" >/dev/null 2>&1 || true
    fi
}

_create_candidate_stage() {
    STAGE_PARENT="$(mktemp -d "${TMPDIR:-/tmp}/silere-stage.XXXXXX")" || return 1
    chmod 0700 "$STAGE_PARENT" || { _cleanup_candidate_stage; return 1; }
    STAGE_DIR="$STAGE_PARENT/tree"
    if ! git -C "$ROOT" worktree add --detach --quiet "$STAGE_DIR" "$release_rev"; then
        _cleanup_candidate_stage
        return 1
    fi
}

_read_apply_journal() {
    local -a lines=()
    mapfile -t lines < "$APPLY_JOURNAL" || return 1
    [ "${#lines[@]}" -eq 6 ] || return 1
    [ "${lines[0]}" = version=1 ] || return 1
    JOURNAL_PHASE="${lines[1]#phase=}"
    JOURNAL_ROOT_HEX="${lines[2]#rootHex=}"
    JOURNAL_FROM="${lines[3]#from=}"
    JOURNAL_TO="${lines[4]#to=}"
    JOURNAL_TAG="${lines[5]#tag=}"
    [ "${lines[1]}" = "phase=$JOURNAL_PHASE" ] \
        && [ "${lines[2]}" = "rootHex=$JOURNAL_ROOT_HEX" ] \
        && [ "${lines[3]}" = "from=$JOURNAL_FROM" ] \
        && [ "${lines[4]}" = "to=$JOURNAL_TO" ] \
        && [ "${lines[5]}" = "tag=$JOURNAL_TAG" ] \
        && [[ "$JOURNAL_PHASE" =~ ^(prepared|merged|validated|restart-failed)$ ]] \
        && [[ "$JOURNAL_ROOT_HEX" =~ ^[0-9a-f]+$ ]] \
        && [[ "$JOURNAL_FROM" =~ ^[0-9a-f]{40,64}$ ]] \
        && [[ "$JOURNAL_TO" =~ ^[0-9a-f]{40,64}$ ]] \
        && [[ "$JOURNAL_TAG" =~ ^v[0-9]+\.[0-9]+\.[0-9]+$ ]]
}

# $1 = a ref; true when it holds a tag signed by the snapshot's keys that peels to the journal's target
_journal_tag_proves() {
    [ "$(git -C "$ROOT" cat-file -t "$1" 2>/dev/null || true)" = tag ] || return 1
    git -C "$ROOT" -c gpg.format=ssh -c gpg.program=false -c gpg.x509.program=false \
        -c gpg.ssh.allowedSignersFile="$APPLY_TRUSTED_SIGNERS" \
        verify-tag "$1" >/dev/null 2>&1 || return 1
    [ "$(git -C "$ROOT" rev-parse "$1^{}" 2>/dev/null || true)" = "$JOURNAL_TO" ]
}

_journal_release_is_trusted() {
    [ "$JOURNAL_ROOT_HEX" = "$ROOT_HEX" ] || return 1
    [ -r "$APPLY_TRUSTED_SIGNERS" ] || return 1
    # the pin first: the tag itself can be gone or moved by now; a journal written before pins existed names only the tag
    _journal_tag_proves "$APPLY_RELEASE_REF" || _journal_tag_proves "refs/tags/$JOURNAL_TAG" || return 1
    git -C "$ROOT" cat-file -e "$JOURNAL_FROM^{commit}" 2>/dev/null || return 1
    git -C "$ROOT" merge-base --is-ancestor "$JOURNAL_FROM" "$JOURNAL_TO"
}

# Panels compile when first opened, so a shell left running would read this release's panels against the last
# one's services. Detached: this script can be the shell's own child, and the restart ends the shell. The lock
# stays behind, or the shell it starts would hold it for good and refuse every later check
_restart_unsupervised_shell() {
    [ -n "${WAYLAND_DISPLAY:-}" ] || return 1
    command -v qs >/dev/null 2>&1 && command -v setsid >/dev/null 2>&1 || return 1
    _unsupervised_shell_runs || return 1
    setsid -f bash "$ROOT/scripts/silere" restart </dev/null >/dev/null 2>&1 9>&-
}

_unsupervised_shell_runs() {
    _silere_shell_running "$ROOT/shell.qml"
}

# An active unit can still be running the old release. Ask its main process, or the instance for
# this checkout, for the revision it captured at launch. A timer can ask from outside the display.
_updated_shell_is_running() {
    local pid revision
    local -a instance=(-p "$ROOT/shell.qml")
    command -v qs >/dev/null 2>&1 && command -v timeout >/dev/null 2>&1 || return 1
    if _silere_unit_owns_shell "$ROOT"; then
        systemctl --user is-active --quiet silere-shell.service 2>/dev/null || return 1
        pid="$(systemctl --user show silere-shell.service -p MainPID --value 2>/dev/null)" || return 1
        [[ "$pid" =~ ^[1-9][0-9]*$ ]] || return 1
        instance=(--pid "$pid")
    fi
    revision="$(timeout -k 1 3 env -u LC_ALL qs ipc --any-display "${instance[@]}" call runtime launchRevision 2>/dev/null 9>&-)" \
        || return 1
    [ "$revision" = "$JOURNAL_TO" ]
}

# A SIGKILL or power loss can land after the fast-forward but before validation.
# Never infer success from HEAD alone: the last durable phase decides whether to
# keep the signed target or return to the known-good revision.
_recover_interrupted_apply() {
    local head quarantine
    if [ ! -e "$APPLY_JOURNAL" ]; then
        rm -f -- "$APPLY_TRUSTED_SIGNERS"
        return 0
    fi
    if ! _read_apply_journal; then
        quarantine="$(_quarantine_apply_transaction)" \
            || _quiet_fail "the interrupted-update journal is malformed and could not be quarantined — inspect $APPLY_JOURNAL"
        _quiet_fail "the malformed interrupted-update journal was preserved at $quarantine; inspect it before another update"
    fi
    if ! _journal_release_is_trusted; then
        quarantine="$(_quarantine_apply_transaction)" \
            || _quiet_fail "the interrupted-update journal could not be authenticated or quarantined — inspect $APPLY_JOURNAL"
        _quiet_fail "the unauthenticated interrupted-update journal was preserved at $quarantine; inspect it before another update"
    fi
    head="$(git -C "$ROOT" rev-parse HEAD 2>/dev/null || true)"
    if [ "$head" = "$JOURNAL_FROM" ]; then
        _has_local_changes \
            && _quiet_fail "local changes appeared during an interrupted update — run: bash $(_silere_pasteable "$ROOT/scripts/repair.sh") --apply"
        _clear_apply_transaction \
            || _quiet_fail "could not clear the completed update recovery journal"
        echo "silere-update: cleared an interrupted update that had not changed the checkout" >&2
        return 0
    fi
    if [ "$head" != "$JOURNAL_TO" ]; then
        # moved past a completed update by hand: --rollback refuses a moved checkout, so the record has nothing left to
        # do, and keeping it failed every later check and apply
        if [ "$JOURNAL_PHASE" = validated ] || [ "$JOURNAL_PHASE" = restart-failed ]; then
            _clear_apply_transaction \
                || _quiet_fail "could not clear the completed update recovery journal"
            echo "silere-update: the checkout moved after a completed update, so its rollback record was cleared" >&2
            return 0
        fi
        _quiet_fail "checkout moved during an interrupted update — inspect $APPLY_JOURNAL"
    fi
    if [ "$JOURNAL_PHASE" = validated ] || [ "$JOURNAL_PHASE" = restart-failed ]; then
        if _updated_shell_is_running; then
            # an update applied by an older updater (1.9 and before) left the service as it was; this release's first
            # run brings it up to date. On stderr: the shell reads a check's stdout
            bash "$ROOT/scripts/service.sh" refresh >&2 || true
            _clear_apply_transaction \
                || _quiet_fail "could not clear the completed update recovery journal"
            echo "silere-update: confirmed the shell is running the signed update" >&2
        elif [ "$JOURNAL_PHASE" = restart-failed ]; then
            echo "silere-update: the shell restart failed. Rollback remains available with silere update --rollback" >&2
        else
            echo "silere-update: could not confirm that the updated shell started. If it does not come back, silere update --rollback restores $JOURNAL_FROM" >&2
        fi
        return 0
    fi
    _has_local_changes \
        && _quiet_fail "local changes prevent recovery of an interrupted update — run: bash $(_silere_pasteable "$ROOT/scripts/repair.sh") --apply"
    _reset_preserving_user_files "$JOURNAL_FROM" \
        || _quiet_fail "could not restore the checkout after an interrupted update — reset to $JOURNAL_FROM manually"
    _clear_apply_transaction \
        || _quiet_fail "the checkout was restored but its update recovery journal could not be cleared"
    echo "silere-update: restored the previous revision after an interrupted update" >&2
}

# A release can pass the candidate smoke and still fail under the live session.
# This puts the checkout back on the revision the journal recorded; the user runs
# it from a working terminal when the shell no longer starts.
_rollback_applied_update() {
    [ -e "$APPLY_JOURNAL" ] \
        || _fail "nothing to roll back: an update's rollback ends once a later check finds it running"
    _read_apply_journal \
        || _fail "the update journal is malformed — inspect $APPLY_JOURNAL"
    _journal_release_is_trusted \
        || _fail "the update journal could not be authenticated — inspect $APPLY_JOURNAL"
    [[ "$JOURNAL_PHASE" =~ ^(validated|restart-failed)$ ]] \
        || _fail "the last update did not reach a validated state"
    [ "$(git -C "$ROOT" rev-parse HEAD 2>/dev/null || true)" = "$JOURNAL_TO" ] \
        || _fail "the checkout moved since the update — roll back manually"
    _has_local_changes \
        && _fail "local changes block the rollback — run: bash $(_silere_pasteable "$ROOT/scripts/repair.sh") --apply"
    _reset_preserving_user_files "$JOURNAL_FROM" \
        || _fail "could not restore $JOURNAL_FROM"
    _clear_apply_transaction \
        || _fail "the checkout was restored but the journal could not be cleared"
    # the pending release, failure and last-check time describe the revision just replaced
    _clear_flag
    _clear_update_error
    rm -f -- "$CHECKED"
    # the release restored here may predate refresh (1.9 and before), and its usage line would land mid-rollback
    if grep -q '^[[:space:]]*refresh)' "$ROOT/scripts/service.sh" 2>/dev/null; then
        bash "$ROOT/scripts/service.sh" refresh || true
    fi
    # Only restart a unit that actually runs this checkout; the test suite and a
    # throwaway checkout share one user manager, where being in use alone would
    # reach whatever shell is live.
    if _silere_unit_owns_shell "$ROOT"; then
        systemctl --user --no-block restart silere-shell.service || true
    else
        _restart_unsupervised_shell || true
    fi
    _notify "Silere Shell rolled back" "restored $(git -C "$ROOT" describe --tags --always "$JOURNAL_FROM" 2>/dev/null || printf '%.8s' "$JOURNAL_FROM")"
    printf 'silere-update: rolled back to %s\n' "$JOURNAL_FROM"
}

_record_update_error() {
    local message="${1//$'\n'/ }"
    _write_cache_file "$ERROR_FLAG" "$(date +%s)" "$message"
}

_clear_update_error() {
    rm -f -- "$ERROR_FLAG"
}

_has_local_changes() {
    # tracked only: an untracked file cannot block a fast-forward, and git refuses collisions itself
    [ -n "$(git -C "$ROOT" status --porcelain --untracked-files=no)" ]
}

# Checkout checks ignored files and file/directory collisions while it writes the tree.
# -B moves the current branch only after checkout succeeds. Recovery should not run checkout hooks.
_reset_preserving_user_files() {
    local target="$1" branch args=(--detach)
    branch="$(git -C "$ROOT" symbolic-ref --quiet HEAD)" || branch=""
    if [ -n "$branch" ]; then
        args=(-B "${branch#refs/heads/}")
    fi
    git -C "$ROOT" -c core.hooksPath=/dev/null checkout --quiet --no-overwrite-ignore "${args[@]}" "$target"
}

# A blackholed network keeps a fetch running past the shell's own check timeout,
# and the orphan inherits the update lock's fd — wedging every later run behind
# it. 9>&- is what closes that: a fetch nothing can signal any more still cannot
# hold the lock. --kill-after covers one that sits on SIGTERM.
_git_fetch() {
    local bound=()
    if _silere_timeout_kill_after_ok; then bound=(timeout --kill-after=5 90)
    elif command -v timeout >/dev/null 2>&1; then bound=(timeout 90)
    fi
    # the remote writes to our stderr, which the shell collects whole: only git's last words get through
    GIT_TERMINAL_PROMPT=0 "${bound[@]}" git fetch --quiet "$@" 9>&- 2>&1 >/dev/null | tail -c 2048 >&2 9>&-
}

_fetch_main() {
    local shallow
    shallow="$(git -C "$ROOT" rev-parse --is-shallow-repository 2>/dev/null || true)"
    # A release withdrawn upstream must stop being eligible here too. --prune-tags
    # does nothing beside an explicit refspec, so the tag refspec is spelled out;
    # its + lets a moved signed tag replace the local one.
    if [ "$shallow" = true ]; then
        # Older installer releases used --depth 1. Tags alone do not cross that
        # boundary, so git describe cannot recover the installed release until
        # the main-branch history is completed once.
        _git_fetch --unshallow --prune origin main '+refs/tags/v*:refs/tags/v*'
    else
        _git_fetch --prune origin main '+refs/tags/v*:refs/tags/v*'
    fi
}

_latest_release_tag() {
    local tag
    while IFS= read -r tag; do
        if [[ "$tag" =~ ^v[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
            printf '%s\n' "$tag"
            return 0
        fi
    done < <(git -C "$ROOT" tag --merged refs/remotes/origin/main --list 'v*' --sort=-v:refname)
    return 1
}

# a well-formed list, not a known one: this check only ever reads the newest release, so naming the compositors it
# knew would make an updater refuse every later release that adds one. Whether the running session is among them
# is asked separately
_manifest_compositors_valid() {
    # a here-string, not a pipe: grep -q stops at the match and printf's next line would die of SIGPIPE under pipefail
    grep -Eq '^[[:space:]]*"compositors"[[:space:]]*:[[:space:]]*\[[[:space:]]*"[a-z][a-z0-9_-]{0,31}"([[:space:]]*,[[:space:]]*"[a-z][a-z0-9_-]{0,31}")*[[:space:]]*\][[:space:]]*,?[[:space:]]*$' <<<"$1"
}

_release_fail() {
    local mode="$1" message="$2"
    if [ "$mode" = apply ]; then _fail "$message"; fi
    _clear_flag
    _quiet_fail "$message"
}

_manifest_string() {
    local key="$1"
    printf '%s\n' "$release_manifest" | sed -n \
        "s/^[[:space:]]*\"$key\"[[:space:]]*:[[:space:]]*\"\([^\"]*\)\"[[:space:]]*,\{0,1\}[[:space:]]*$/\1/p"
}

_manifest_number() {
    local key="$1"
    printf '%s\n' "$release_manifest" | sed -n \
        "s/^[[:space:]]*\"$key\"[[:space:]]*:[[:space:]]*\([0-9][0-9]*\)[[:space:]]*,\{0,1\}[[:space:]]*$/\1/p"
}

# Compatibility data is read only after the annotated tag has passed the
# installed trust root. Releases before the manifest existed remain installable;
# once a release carries one, malformed or contradictory data fails closed.
_check_release_manifest() {
    local mode="$1" manifest_version manifest_schema manifest_qs compositor="" qs_version
    if ! git -C "$ROOT" cat-file -e "$release_rev:release.json" 2>/dev/null; then
        return 0
    fi
    release_manifest="$(git -C "$ROOT" show "$release_rev:release.json" 2>/dev/null)" \
        || _release_fail "$mode" "$release_tag compatibility manifest could not be read"
    manifest_version="$(_manifest_string version)"
    manifest_schema="$(_manifest_number settingsSchema)"
    manifest_qs="$(_manifest_string quickshellMin)"
    [ "$manifest_version" = "${release_tag#v}" ] \
        || _release_fail "$mode" "$release_tag has a mismatched compatibility manifest"
    [[ "$manifest_schema" =~ ^[0-9]+$ ]] \
        || _release_fail "$mode" "$release_tag has an invalid settings schema"
    [[ "$manifest_qs" =~ ^[0-9]+(\.[0-9]+)*$ ]] \
        || _release_fail "$mode" "$release_tag has an invalid Quickshell requirement"
    _manifest_compositors_valid "$release_manifest" \
        || _release_fail "$mode" "$release_tag has an invalid compositor list"

    # a release names the backends it ships: hyprland, niri, and wayland for any other compositor on the standard
    # protocols. Releases before 1.11 name only the first two, and those never ran off Hyprland and niri
    compositor="$(_silere_compositor)"
    # a release from before Umbriel had a backend of its own runs there on the standard one, as this check then reads
    case "$compositor" in hyprland|niri|wayland) ;; umbriel) compositor=wayland ;; *) compositor="" ;; esac
    if [ -n "$compositor" ] && ! grep -Eq "\"compositors\"[^]]*\"$compositor\"" <<<"$release_manifest"; then
        _release_fail "$mode" "$release_tag does not support the active $compositor session"
    fi

    qs_version="$(_silere_quickshell_version || true)"
    if [ -z "$qs_version" ]; then
        # A fresh install may intentionally stage Silere before Quickshell is
        # installed. A running shell check/apply cannot use that exception.
        [ "$mode" = pin ] && return 0
        _release_fail "$mode" "$release_tag requires Quickshell $manifest_qs or newer; the installed version could not be read"
    fi
    _silere_version_at_least "$qs_version" "$manifest_qs" \
        || _release_fail "$mode" "$release_tag requires Quickshell $manifest_qs or newer; installed: $qs_version"
}

_release_note_rows() {
    local version="${release_tag#v}"
    git -C "$ROOT" show "$release_rev:docs/releases/$version.md" 2>/dev/null | awk '
        function trim(s) {
            sub(/^[[:space:]]+/, "", s)
            sub(/[[:space:]]+$/, "", s)
            return s
        }
        function emit() {
            if (category != "" && text != "" && count < 500) {
                gsub(/[\t\r\n]+/, " ", text)
                print category "\t" trim(text)
                count++
            }
            text = ""
        }
        /^## (Added|Changed|Fixed|Removed|Security)[[:space:]]*$/ {
            emit()
            category = substr($0, 4)
            next
        }
        /^## / { emit(); category = ""; next }
        /^### / { emit(); next }
        category != "" && /^- / { emit(); text = substr($0, 3); next }
        category != "" && text != "" && /^[[:space:]]+/ {
            line = trim($0)
            if (line != "") text = text " " line
            next
        }
        { emit() }
        END { emit() }
    '
}

_write_release_notes() {
    local rows
    rows="$(_release_note_rows || true)"
    if [ -n "$rows" ]; then
        _write_cache_file "$RELEASE_NOTES" "target $release_tag" "$rows"
    else
        rm -f -- "$RELEASE_NOTES"
    fi
}

# Verification uses the key shipped by the already-installed revision. The
# fetched tree cannot replace this trust root before its tag has been checked.
_resolve_trusted_release() {
    local mode="$1" kind
    release_tag="$(_latest_release_tag)" \
        || _release_fail "$mode" "origin/main has no stable Silere release"
    kind="$(git -C "$ROOT" cat-file -t "$release_tag" 2>/dev/null || true)"
    [ "$kind" = tag ] \
        || _release_fail "$mode" "$release_tag is not an annotated release tag"
    [ -r "$TRUSTED_SIGNERS" ] \
        || _release_fail "$mode" "the Silere release trust key is missing"
    command -v ssh-keygen >/dev/null 2>&1 \
        || _release_fail "$mode" "ssh-keygen is required to verify Silere releases"
    # gpg.format only picks how to sign: verify-tag follows the signature's own header, and gpg or gpgsm would
    # vouch for a tag from any key in the user's keyrings. Only ssh-keygen and the shipped key may answer here
    git -C "$ROOT" -c gpg.format=ssh -c gpg.program=false -c gpg.x509.program=false \
        -c gpg.ssh.allowedSignersFile="$TRUSTED_SIGNERS" \
        verify-tag "$release_tag" >/dev/null 2>&1 \
        || _release_fail "$mode" "$release_tag is not signed by the trusted Silere release key"
    # the signature covers the tag object, not the ref: an old signed tag pushed under a
    # newer name would otherwise pass and hold every install on that old release
    [ "$(git -C "$ROOT" cat-file tag "$release_tag" 2>/dev/null | sed -n '/^$/q; s/^tag //p')" = "$release_tag" ] \
        || _release_fail "$mode" "$release_tag carries the signature of a different release"
    release_rev="$(git -C "$ROOT" rev-parse "$release_tag^{}" 2>/dev/null)" \
        || _release_fail "$mode" "could not resolve $release_tag"
    git -C "$ROOT" merge-base --is-ancestor "$release_rev" refs/remotes/origin/main \
        || _release_fail "$mode" "$release_tag is not part of origin/main"
    _check_release_manifest "$mode"
}

# A failed load makes qs exit non-zero at once, and the service restarts it every
# few seconds forever — no bar, no menu, and no UI left to roll back from. Type-check
# a detached candidate tree first (~15s) and only activate it if it actually loads.
# Skipping the gate when the checker or qs is missing keeps the updater usable without them.
# The unit name is fixed, so a --apply run from a second checkout would otherwise
# restart whichever shell is live, not the one it just updated.
_unit_runs_this_checkout() {
    _silere_unit_runs_checkout "$ROOT"
}

# the type-check never loads shell.qml; skipped without a display, timeout or theme
_candidate_tree_starts() {
    local candidate_root="$1"
    _silere_timeout_kill_after_ok || { CANDIDATE_GATE_NOTE="startup check skipped (timeout --kill-after unsupported)"; return 0; }
    [ -n "${WAYLAND_DISPLAY:-}" ] || { CANDIDATE_GATE_NOTE="startup check skipped (no display)"; return 0; }
    [ -n "${XDG_RUNTIME_DIR:-}" ] && [ -d "$XDG_RUNTIME_DIR" ] || { CANDIDATE_GATE_NOTE="startup check skipped (no runtime directory)"; return 0; }
    [ -f "$candidate_root/config/MatugenPalette.qml" ] || { CANDIDATE_GATE_NOTE="startup check skipped (incomplete checkout)"; return 0; }
    local sandbox log code=0 verdict=0
    sandbox="$(mktemp -d "${TMPDIR:-/tmp}/silere-update-runtime.XXXXXX")" || return 1
    chmod 0700 "$sandbox" || { rmdir -- "$sandbox"; return 1; }
    mkdir -p "$sandbox/config/silere-shell" "$sandbox/cache" "$sandbox/state" \
        || { rm -rf -- "$sandbox"; return 1; }
    # Exercise the candidate against the user's current on-disk shape without
    # allowing a migration or startup write to touch the real configuration.
    if [ -f "$CONFIG_HOME/silere-shell/settings.json" ] \
            && [ ! -L "$CONFIG_HOME/silere-shell/settings.json" ]; then
        cp -- "$CONFIG_HOME/silere-shell/settings.json" \
            "$sandbox/config/silere-shell/settings.json" \
            || { rm -rf -- "$sandbox"; return 1; }
    fi
    log="$(mktemp "${TMPDIR:-/tmp}/silere-update-smoke.XXXXXX.log")" \
        || { rm -rf -- "$sandbox"; return 1; }
    {
        XDG_CONFIG_HOME="$sandbox/config" XDG_CACHE_HOME="$sandbox/cache" \
            XDG_STATE_HOME="$sandbox/state" SILERE_SMOKE_TEST=1 SILERE_SANDBOX=1 SILERE_WATCH_FILES=0 QML_DISABLE_DISK_CACHE=1 \
            timeout --kill-after=5 5s env -u LC_ALL qs -p "$candidate_root/shell.qml" --no-color 9>&- || code=$?
    } >"$log" 2>&1
    if grep -qE 'Failed to load configuration|Type [^ ]+ unavailable|module ".*" is not installed' "$log"; then
        verdict=1
    elif [ "$code" -ne 124 ]; then
        # Only a timeout demonstrates that the shell stayed up for the whole window.
        if [ "$code" -ne 0 ] && grep -qE 'Failed to create wl_display|could not connect to display' "$log"; then
            CANDIDATE_GATE_NOTE="startup check skipped (could not connect to display)"
        else
            verdict=1
        fi
    fi
    rm -f "$log"
    rm -rf -- "$sandbox"
    return "$verdict"
}

_candidate_tree_loads() {
    local candidate_root="$1"
    [ -r "$candidate_root/scripts/test-qml-headless.sh" ] \
        || { CANDIDATE_GATE_NOTE="load check skipped (candidate has no type-checker)"; return 0; }
    command -v qs >/dev/null 2>&1 \
        || { CANDIDATE_GATE_NOTE="load check skipped (qs is not on PATH)"; return 0; }
    # unbounded and holding the update lock's fd open is how a stuck qmllint
    # wedges every later run behind this one; same guard as _git_fetch
    local check_out type_note="" rc=0
    if _silere_timeout_kill_after_ok; then
        check_out="$(timeout --kill-after=5 60 bash "$candidate_root/scripts/test-qml-headless.sh" \
            2>&1 9>&-)" || return 1
    elif command -v timeout >/dev/null 2>&1; then
        check_out="$(timeout 60 bash "$candidate_root/scripts/test-qml-headless.sh" \
            2>&1 9>&-)" || return 1
    else
        check_out="$(bash "$candidate_root/scripts/test-qml-headless.sh" 2>&1 9>&-)" || return 1
    fi
    # the checker exits 0 when Qt's QML tools are missing; that is not a pass
    case "$check_out" in
        *"SKIP: "*) type_note="type-check skipped (Qt QML tools not installed)" ;;
    esac
    _candidate_tree_starts "$candidate_root" || rc=$?
    [ -z "$type_note" ] || CANDIDATE_GATE_NOTE="$type_note${CANDIDATE_GATE_NOTE:+; $CANDIDATE_GATE_NOTE}"
    return "$rc"
}

_acquire_update_lock() {
    # util-linux is part of the normal Linux base. Keep the updater functional
    # on unusually minimal systems, but serialize check/apply whenever flock is
    # available so a timer run cannot race a manual install over refs/cache.
    command -v flock >/dev/null 2>&1 || return 0
    _ensure_cache_dir \
        || _quiet_fail "could not create the update cache directory"
    exec 9>>"$CACHE_DIR/update.lock" \
        || _quiet_fail "could not open the update lock"
    flock -n 9 \
        || _quiet_fail "another update check or install is already running"
}

_systemd_execstart() {
    local escaped="$ROOT/scripts/update.sh"
    escaped="${escaped//\\/\\\\}"
    escaped="${escaped//\"/\\\"}"
    # ExecStart expands ${NAME} even inside a quoted argument. A custom
    # checkout path may contain those bytes literally; systemd spells a
    # literal dollar as $$.
    escaped="${escaped//\$/\$\$}"
    escaped="${escaped//%/%%}"
    printf '/bin/sh -c '\''exec "$1" --scheduled'\'' silere-update "%s"\n' "$escaped"
}

_scheduled_update() {
    [ "$REQUESTED_MODE" = --scheduled ] && return 0
    # The unit installed by older versions execs this script with no argument.
    [ -z "$REQUESTED_MODE" ] && [ "${SYSTEMD_EXEC_PID:-}" = "$$" ] \
        && grep -q '/silere-update\.service$' "${1:-/proc/$$/cgroup}"
}

_render_update_service() {
    local line exec_start
    exec_start="$(_systemd_execstart)"
    while IFS= read -r line || [ -n "$line" ]; do
        if [ "$line" = 'ExecStart=__ROOT__/scripts/update.sh' ]; then
            printf 'ExecStart=%s\n' "$exec_start"
        else
            printf '%s\n' "$line"
        fi
    done < "$ROOT/scripts/$SERVICE_UNIT"
}

_timer_status() {
    if command -v systemctl >/dev/null 2>&1 && systemctl --user show-environment >/dev/null 2>&1; then
        echo supported=1
        if systemctl --user is-enabled --quiet "$TIMER_UNIT" 2>/dev/null; then
            echo enabled=1
            # without --timestamp=unix systemctl renders a locale date here; empty on
            # systemd older than 247, and empty whenever the timer is not scheduled
            local next
            next="$(systemctl --user show "$TIMER_UNIT" -p NextElapseUSecRealtime \
                --value --timestamp=unix 2>/dev/null || true)"
            printf 'next=%s\n' "${next#@}"
        else
            echo enabled=0
        fi
    else
        echo supported=0
        echo enabled=0
    fi
}

_version_info() {
    local head tag ahead=0 branch dirty=0 mode
    head="$(git -C "$ROOT" log -1 --format='%h %cs')"
    tag="$(git -C "$ROOT" describe --tags --abbrev=0 --match 'v[0-9]*' 2>/dev/null || true)"
    if [ -n "$tag" ]; then
        ahead="$(git -C "$ROOT" rev-list --count "$tag..HEAD" 2>/dev/null || echo 0)"
    fi
    branch="$(git -C "$ROOT" rev-parse --abbrev-ref HEAD 2>/dev/null || true)"
    if _has_local_changes; then dirty=1; fi
    mode="$(_installation_mode "$branch")"
    printf 'sha=%s\ndate=%s\ntag=%s\nahead=%s\nbranch=%s\ndirty=%s\nmode=%s\n' \
        "${head%% *}" "${head##* }" "$tag" "$ahead" "$branch" "$dirty" "$mode"
}

_receipt_install_mode() {
    local mode encoded checkout
    [ -r "$INSTALL_RECEIPT" ] && [ ! -L "$INSTALL_RECEIPT" ] || return 1
    mode="$(sed -n 's/^installMode=//p' "$INSTALL_RECEIPT")"
    encoded="$(sed -n 's/^checkoutPath=//p' "$INSTALL_RECEIPT")"
    [[ "$mode" =~ ^(managed|development)$ ]] || return 1
    [[ "$encoded" =~ ^(\\[0-7]{3})+$ ]] || return 1
    checkout="$(printf '%b' "$encoded")"
    [ "$checkout" = "$ROOT" ] || return 1
    printf '%s\n' "$mode"
}

# Ownership, not blockers. The installer's receipt is authoritative; without one,
# a branch the user drives is the only signal that this checkout is theirs. Local
# changes are deliberately not part of it — a dirty tree is a state the apply path
# already refuses by name, and demoting the whole installation over it would leave
# the Updates page inert every time a file is edited.
_installation_mode() {
    local branch="${1:-$(git -C "$ROOT" rev-parse --abbrev-ref HEAD 2>/dev/null || true)}"
    local mode
    mode="$(_receipt_install_mode 2>/dev/null || true)"
    if [ -n "$mode" ]; then printf '%s\n' "$mode"; return 0; fi
    [ "$branch" = main ] || { printf 'development\n'; return 0; }
    printf 'managed\n'
}

_write_update_units() {
    local service_tmp timer_tmp
    service_tmp="$(mktemp "$SYSTEMD_USER_DIR/.silere-update.service.XXXXXX")" || return 1
    timer_tmp="$(mktemp "$SYSTEMD_USER_DIR/.silere-update.timer.XXXXXX")" || {
        rm -f "$service_tmp"
        return 1
    }

    if ! _render_update_service > "$service_tmp" \
        || ! cp "$ROOT/scripts/$TIMER_UNIT" "$timer_tmp"; then
        rm -f "$service_tmp" "$timer_tmp"
        return 1
    fi
    chmod --reference="$ROOT/scripts/$SERVICE_UNIT" "$service_tmp" 2>/dev/null || true
    chmod --reference="$ROOT/scripts/$TIMER_UNIT" "$timer_tmp" 2>/dev/null || true

    if ! mv -- "$service_tmp" "$SYSTEMD_USER_DIR/$SERVICE_UNIT"; then
        rm -f "$service_tmp" "$timer_tmp"
        return 1
    fi
    service_tmp=""
    if ! mv -- "$timer_tmp" "$SYSTEMD_USER_DIR/$TIMER_UNIT"; then
        rm -f "$timer_tmp"
        return 1
    fi
}

_set_timer() {
    local want="$1"
    command -v systemctl >/dev/null 2>&1 || _fail "systemctl not found"
    if [ "$want" = "1" ]; then
        mkdir -p "$SYSTEMD_USER_DIR"
        _write_update_units || _fail "failed to install systemd user units"
        systemctl --user daemon-reload || _fail "systemctl daemon-reload failed"
        systemctl --user enable --now "$TIMER_UNIT" >/dev/null \
            || _fail "could not enable $TIMER_UNIT"
    else
        systemctl --user disable --now "$TIMER_UNIT" >/dev/null 2>&1 \
            || _fail "could not disable $TIMER_UNIT"
        systemctl --user daemon-reload || _fail "systemctl daemon-reload failed"
    fi
}

# Exits 0 (clearing the pending-update flag) when local is already at or ahead
# of remote. Exits 1 when the branches have diverged; the periodic pass also
# clears the flag there so a non-actionable badge doesn't linger, while an
# --apply retry keeps showing pending until the divergence is resolved.
_exit_if_not_behind() {
    local local_rev="$1" remote_rev="$2" periodic="$3"
    if git merge-base --is-ancestor "$remote_rev" "$local_rev"; then
        _clear_flag
        _clear_update_error
        exit 0
    fi
    if ! git merge-base --is-ancestor "$local_rev" "$remote_rev"; then
        if [ "$periodic" = "1" ]; then
            _clear_flag
            _quiet_fail "local branch has diverged from origin/main — update manually"
        fi
        _fail "local branch has diverged from origin/main — update manually"
    fi
}

if [ "${SILERE_SCRIPT_LIB_ONLY:-0}" = "1" ]; then
    return 0 2>/dev/null || exit 0
fi

# any other word, a typo of --apply or a --help, would run a plain check as if nothing had been asked. Refused before
# the checkout is read: a package install answered a typo with "not a git checkout", as did a checkout git will not
# open for another owner
case "${1:-}" in
    ""|--apply|--rollback|--pin-release|--scheduled|--version|--transaction-status|--recent|--timer-status \
        |--timer-enable|--timer-disable) ;;
    *) printf 'silere-update: unknown option %s; silere update checks, --apply installs, --rollback undoes\n' "$1" >&2
        exit 2 ;;
esac

trap _cleanup_candidate_stage EXIT
trap 'exit 130' INT TERM

# a distro package ships no .git, which is a supported install shape and not a
# failure — answer the read-only queries and never raise a critical popup for it
if ! git -C "$ROOT" rev-parse --git-dir >/dev/null 2>&1; then
    case "${1:-}" in
        --version)
            release_version=""
            if [ -r "$ROOT/release.json" ]; then
                release_version="$(sed -n 's/^[[:space:]]*"version"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p' \
                    "$ROOT/release.json" 2>/dev/null | head -n 1)"
            fi
            # only a distro package writes package-version; use the manifest version for its release notes
            if [ -r "$ROOT/package-version" ]; then
                packaged_version="$(head -n 1 "$ROOT/package-version")"
                packaged_mode=package
            else
                packaged_version="$release_version"
                packaged_mode=copy
            fi
            printf 'packaged=1\nversion=%s\nmode=%s\nrelease=%s\n' "$packaged_version" "$packaged_mode" "$release_version"
            exit 0
            ;;
        --transaction-status) printf 'pending=0\n'; exit 0 ;;
        --recent|--timer-status) exit 0 ;;
    esac
    [ -r "$ROOT/package-version" ] \
        || _quiet_fail "$ROOT is not a git checkout — reinstall with scripts/install.sh to get updates"
    _quiet_fail "$ROOT is not a git checkout — update it through your package manager"
fi

case "${1:-}" in
    --version)
        _version_info
        exit 0
        ;;
    # read-only, so it runs outside the update lock like --version does
    --recent)
        git -C "$ROOT" log -10 --format='%h %<(200,trunc)%s' HEAD 2>/dev/null || true
        exit 0
        ;;
    --timer-status)
        _timer_status
        exit 0
        ;;
    --transaction-status)
        if [ ! -e "$APPLY_JOURNAL" ]; then
            for quarantine in "$STATE_DIR"/update-quarantine-"$ROOT_KEY".*; do
                if [ -f "$quarantine/journal" ]; then
                    printf 'pending=0\nquarantined=1\npath=%s\n' "$quarantine"
                    exit 0
                fi
            done
            printf 'pending=0\n'
            exit 0
        fi
        if _read_apply_journal && _journal_release_is_trusted; then
            printf 'pending=1\nauthenticated=1\nphase=%s\nfrom=%s\nto=%s\ntag=%s\n' \
                "$JOURNAL_PHASE" "$JOURNAL_FROM" "$JOURNAL_TO" "$JOURNAL_TAG"
            exit 0
        fi
        printf 'pending=1\nauthenticated=0\nphase=unknown\n'
        exit 1
        ;;
    --timer-enable)
        _set_timer 1
        exit $?
        ;;
    --timer-disable)
        _set_timer 0
        exit $?
        ;;
esac

_acquire_update_lock

if [ "${1:-}" = "--rollback" ]; then
    _rollback_applied_update
    exit 0
fi
_recover_interrupted_apply

if [ "${1:-}" != --pin-release ] && [ "$(_installation_mode)" = development ]; then
    if [ "${1:-}" = --apply ]; then
        _fail "development checkout — updates are managed with Git"
    fi
    _clear_flag
    _clear_update_error
    printf 'silere-update: development checkout; updates are managed with Git\n'
    exit 0
fi

# --pin-release: land a fresh clone exactly on the newest signed release. --apply
# cannot do this: main carries commits past the tag, so the fast-forward path sees
# the clone as already ahead and returns without moving it.
if [ "${1:-}" = "--pin-release" ]; then
    pin_branch="$(git symbolic-ref --quiet --short HEAD 2>/dev/null || true)"
    [ "$pin_branch" = main ] \
        || _fail "checkout is on ${pin_branch:-a detached HEAD} — switch to main before pinning a release"
    if _has_local_changes; then
        _fail "local changes block pinning a release — run: bash $(_silere_pasteable "$ROOT/scripts/repair.sh") --apply"
    fi
    _fetch_main || _fail "git fetch failed (check network / connectivity)"
    _resolve_trusted_release pin
    if [ "$(git rev-parse HEAD)" != "$release_rev" ]; then
        _reset_preserving_user_files "$release_rev" \
            || _fail "could not move the checkout to $release_tag"
    fi
    _clear_flag
    _clear_update_error
    printf 'silere-update: pinned to %s\n' "$release_tag"
    exit 0
fi

# --apply: refresh the release refs before trusting a confirmation. A tag can be
# withdrawn after the check; local tags alone cannot reveal that while offline.
# Validate the signed release outside the live checkout, then fast-forward and restart.
if [ "${1:-}" = "--apply" ]; then
    # the menu supplies the target it displayed; the CLI can use the most recent check
    [ "$#" -eq 1 ] || [ "$#" -eq 3 ] \
        || _fail "the reviewed release requires both its tag and revision — check for updates again"
    apply_branch="$(git symbolic-ref --quiet --short HEAD 2>/dev/null || true)"
    [ -n "$apply_branch" ] \
        || _fail "checkout is on a detached HEAD — switch to main before applying"
    [ "$apply_branch" = main ] \
        || _fail "checkout is on branch $apply_branch — switch to main before applying"
    local_rev="$(git rev-parse HEAD)"
    _fetch_main || _fail "could not verify the release is still published upstream — check connectivity"
    git rev-parse --verify --quiet refs/remotes/origin/main >/dev/null 2>&1 \
        || _fail "origin/main is unavailable — check for updates again"
    cached_target="$(sed -n '2p' "$FLAG" 2>/dev/null || true)"
    if [[ ! "$cached_target" =~ ^target\ ([0-9a-f]{40}|[0-9a-f]{64})\ (v[0-9]+\.[0-9]+\.[0-9]+)\ verified$ ]]; then
        _fail "the confirmed release is missing or malformed — check for updates again"
    fi
    cached_rev="${BASH_REMATCH[1]}"
    cached_tag="${BASH_REMATCH[2]}"
    if [ "$#" -eq 3 ] && { [ "$2" != "$cached_tag" ] || [ "$3" != "$cached_rev" ]; }; then
        _fail "the release changed since it was reviewed — check for updates again"
    fi
    git -C "$ROOT" show-ref --verify --quiet "refs/tags/$cached_tag" \
        || _fail "$cached_tag was withdrawn upstream — check for updates again"
    _resolve_trusted_release apply
    remote_rev="$release_rev"
    _exit_if_not_behind "$local_rev" "$remote_rev" 0
    # The confirm screen names one release. A newer signed tag landing between the check
    # and the press is still trusted, but it is not what was agreed to — send it back
    # through a check rather than installing something the user never saw.
    if [ "$cached_tag" != "$release_tag" ] || [ "$cached_rev" != "$release_rev" ]; then
        _fail "$release_tag is not the release that was confirmed ($cached_tag) — check for updates again"
    fi
    if _has_local_changes; then
        _fail "local changes block the update — run: bash $(_silere_pasteable "$ROOT/scripts/repair.sh") --apply"
    fi
    # after a Qt upgrade qs can fail to start, and the gate below would blame the release
    if command -v qs >/dev/null 2>&1 && ! env -u LC_ALL qs --version >/dev/null 2>&1; then
        _fail "Quickshell cannot start; update or reinstall it, then apply the update again"
    fi
    _create_candidate_stage \
        || _fail "could not create a detached staging worktree for $release_tag"
    if ! _candidate_tree_loads "$STAGE_DIR"; then
        _cleanup_candidate_stage
        _fail "the staged update does not load; the live installation was not changed"
    fi
    _cleanup_candidate_stage
    if [ -n "$CANDIDATE_GATE_NOTE" ]; then
        echo "silere-update: $CANDIDATE_GATE_NOTE" >&2
    fi

    # Validation takes long enough for an editor or a separate Git command to
    # change this checkout. The updater lock serializes Silere, not the user.
    [ "$(git symbolic-ref --quiet --short HEAD 2>/dev/null || true)" = main ] \
        || _fail "the checkout branch changed during staging — check for updates again"
    [ "$(git rev-parse HEAD 2>/dev/null || true)" = "$local_rev" ] \
        || _fail "the checkout revision changed during staging — check for updates again"
    if _has_local_changes; then
        _fail "local changes appeared during staging — review them before updating"
    fi
    _start_apply_transaction "$local_rev" "$remote_rev" "$release_tag" \
        || _fail "could not create the durable update recovery journal"
    # The candidate has already passed its gate. Recording that fact before the
    # fast-forward means an interruption after HEAD moves retains the proven tree;
    # an interruption while HEAD is still old simply clears the transaction.
    if ! _write_apply_journal validated "$local_rev" "$remote_rev" "$release_tag"; then
        _clear_apply_transaction || true
        _fail "could not record staged validation; the checkout was not changed"
    fi
    # git names the real reason here; "diverged" would point at the wrong thing
    # --no-overwrite-ignore: settings, history and hooks sit ignored in this checkout, and a release adding a
    # file at one of their paths must stop here rather than replace it, as the rollback already refuses to
    if ! merge_err="$(git -C "$ROOT" merge --ff-only --no-overwrite-ignore "$remote_rev" 2>&1)"; then
        # A normal fast-forward refusal leaves HEAD unchanged. Clear the journal
        # only when that is actually true; an unusual partial failure is safer
        # with recovery state retained.
        if [ "$(git -C "$ROOT" rev-parse HEAD 2>/dev/null || true)" = "$local_rev" ]; then
            _clear_apply_transaction || true
        fi
        # awk stops on the first match itself: past a pipe buffer of paths, head would leave sed to die of SIGPIPE
        merge_line="$(awk 'sub(/^(error|fatal): /, "") { print; exit }' <<<"$merge_err")"
        [ -z "$merge_line" ] \
            && _fail "fast-forward merge failed — local branch diverged"
        # git lists offending paths tab-indented on the next lines
        merge_file="$(awk 'sub(/^\t/, "") { print; exit }' <<<"$merge_err")"
        _fail "$merge_line${merge_file:+ $merge_file} — bash $(_silere_pasteable "$ROOT/scripts/repair.sh") --apply clears blocking files"
    fi
    # Retain the validated recovery journal until the moved checkout reaches
    # stable storage; otherwise a failed sync can erase the only rollback path.
    sync -f -- "$ROOT" 2>/dev/null \
        || _fail "could not sync the updated checkout; recovery journal was retained"
    _clear_flag
    _clear_update_error
    new_rev="$(git rev-parse HEAD)"
    count="$(git rev-list --count "${local_rev}..${new_rev}")"
    plural="change"; [ "$count" -ne 1 ] && plural="changes"
    note_suffix=""
    [ -n "$CANDIDATE_GATE_NOTE" ] && note_suffix=" (${CANDIDATE_GATE_NOTE})"
    bash "$ROOT/scripts/service.sh" refresh || true
    if systemctl --user is-active --quiet silere-shell.service 2>/dev/null \
            && _unit_runs_this_checkout; then
        # Do not wait inside the shell's own process tree for systemd to stop that tree.
        # The journal stays until a later run sees the shell up on the new revision, so
        # a release that fails to come back can be restored with --rollback.
        if systemctl --user --no-block restart silere-shell.service; then
            printf 'silere-update: the shell was restarted; if it does not come back, run: bash %s --rollback\n' \
                "$(_silere_pasteable "$ROOT/scripts/update.sh")" >&2
        else
            _write_apply_journal restart-failed "$local_rev" "$remote_rev" "$release_tag" \
                || _fail "$release_tag was installed, but the restart failed and its recovery state could not be updated — run silere update --rollback"
            _fail "$release_tag was installed, but Silere could not be restarted — run silere restart or silere update --rollback"
        fi
    # no unit: the journal stays here too, or a release that fails to start could never be rolled back. The next
    # run of this script clears it
    elif _restart_unsupervised_shell; then
        # the restarted shell names the release itself: a notice sent now would reach the shell that is stopping
        printf 'silere-update: the shell is restarting; if it does not come back, run: bash %s --rollback\n' \
            "$(_silere_pasteable "$ROOT/scripts/update.sh")" >&2
    else
        _notify "Silere Shell updated" "$count new $plural$note_suffix — restart the shell to use it"
    fi
    exit 0
fi

# Default (check): fetch and flag a pending update; never restarts on its own, so
# the shell can surface an indicator instead of vanishing mid-session.

if _scheduled_update; then
    source "$ROOT/scripts/lib/network.sh"
    if _silere_network_metered; then
        printf 'silere-update: scheduled check paused on a metered connection\n'
        exit 0
    fi
fi

_fetch_main || _quiet_fail "git fetch failed (check network / connectivity)"

# Records a successful check whatever its outcome, so the shell can report when
# it last reached origin even after a restart or an unattended timer run.
local_rev="$(git rev-parse HEAD)"
_resolve_trusted_release check
remote_rev="$release_rev"

_write_cache_file "$CHECKED" "$(date +%s)" \
    || echo "silere-update: could not record the update check time" >&2

_exit_if_not_behind "$local_rev" "$remote_rev" 1

count="$(git rev-list --count "${local_rev}..${remote_rev}")"
summary="$(git log -5 --oneline --no-decorate "${local_rev}..${remote_rev}")"
target_tag="$release_tag"

_write_cache_file "$FLAG" "$count" \
    "target $remote_rev $target_tag verified" "$summary" \
    || _quiet_fail "failed to write update status"

_write_release_notes \
    || echo "silere-update: could not cache release notes; commit details remain available" >&2

_clear_update_error

# The badge is the persistent reminder. Notify once per pending revision, or a
# daily timer re-announces the same commits until they are installed.
if [ "$(cat "$NOTIFIED" 2>/dev/null || true)" != "$remote_rev" ]; then
    plural="change"; [ "$count" -ne 1 ] && plural="changes"
    _notify -h string:x-silere-click:updates "Silere Shell $target_tag ready" \
        "$count $plural · release signature verified — click to review and install"
    # If this bookkeeping write fails, keep the successful update check and
    # simply allow the next periodic pass to retry the advisory notification.
    _write_cache_file "$NOTIFIED" "$remote_rev" \
        || echo "silere-update: could not record update notification" >&2
fi
