#!/usr/bin/env bash
set -euo pipefail
# the shell this script may restart gets the caller's own LC_ALL back, not the C it parses under
[ -n "${SILERE_CALLER_LC_ALL_SET+x}" ] || export SILERE_CALLER_LC_ALL_SET="${LC_ALL+x}" SILERE_CALLER_LC_ALL="${LC_ALL-}"
export LC_ALL=C

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

# lib/xdg.sh's _silere_pasteable, copied: repair sources nothing, since what it repairs may be scripts/lib itself
_silere_pasteable() {
    local s="$1"
    printf "'%s'" "${s//\'/\'\\\'\'}"
}

_usage() {
    cat <<'EOF'
Usage:
  bash scripts/repair.sh             Preview local changes
  bash scripts/repair.sh --apply     Save local changes and restore shipped files
  bash scripts/repair.sh --undo      Restore the latest repair stash

Add --yes after --apply or --undo to skip the confirmation prompt.
EOF
}

_die() {
    printf 'silere-repair: %s\n' "$*" >&2
    exit 1
}

_changes() {
    git status --short --untracked-files=normal
}

_latest_repair_stash() {
    local line
    while IFS= read -r line; do
        case "$line" in
            # the whole label, so a stash whose message only mentions silere-repair is never popped
            *": silere-repair "[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]T[0-9][0-9]:[0-9][0-9]:[0-9][0-9]Z)
                printf '%s\n' "${line%%$'\t'*}"
                return 0
                ;;
        esac
    done < <(git stash list --format='%gd%x09%gs')
    return 1
}

_confirm() {
    local prompt="$1" reply
    if [ "${ASSUME_YES:-0}" = "1" ]; then
        return 0
    fi
    # -r succeeds with no controlling terminal; only opening it proves one exists
    { : </dev/tty; } 2>/dev/null \
        || _die "confirmation needs a terminal; add --yes to run non-interactively"
    printf '%s [y/N] ' "$prompt" >/dev/tty
    read -r reply </dev/tty
    [[ "$reply" =~ ^([Yy]|[Yy][Ee][Ss])$ ]]
}

git_root="$(git rev-parse --show-toplevel 2>/dev/null)" \
    || _die "not a Git checkout: $ROOT"
git_root="$(cd "$git_root" && pwd -P)"
[ "$git_root" = "$(pwd -P)" ] || _die "not a Git checkout: $ROOT"

[ "$#" -le 2 ] || { _usage; exit 2; }
action="${1:---preview}"
case "${2:-}" in
    "") ;;
    --yes) ASSUME_YES=1 ;;
    *) _usage; exit 2 ;;
esac

case "$action" in
    -h|--help)
        _usage
        ;;

    --preview)
        changes="$(_changes)"
        if [ -z "$changes" ]; then
            printf 'Silere files already match the installed revision.\n'
            if stash_ref="$(_latest_repair_stash 2>/dev/null)"; then
                printf 'Latest saved repair: %s (restore with --undo)\n' "$stash_ref"
            fi
            exit 0
        fi
        printf 'Local changes that would be saved:\n%s\n\n' "$changes"
        # quoted, so a checkout path with a space still pastes back as one command
        printf 'Nothing was changed. Run `bash %s --apply` to repair the checkout.\n' "$(_silere_pasteable "$ROOT/scripts/repair.sh")"
        ;;

    --apply)
        changes="$(_changes)"
        if [ -z "$changes" ]; then
            printf 'Silere files already match the installed revision.\n'
            exit 0
        fi
        printf 'Local changes to save:\n%s\n\n' "$changes"
        _confirm "Save these edits and restore the installed Silere files?" || {
            printf 'Cancelled; nothing was changed.\n'
            exit 0
        }

        label="silere-repair $(date -u +%Y-%m-%dT%H:%M:%SZ)"
        git stash push --include-untracked -m "$label" >/dev/null \
            || _die "could not save local changes"
        [ -z "$(_changes)" ] || _die "some local changes remain; inspect them with git status"

        stash_ref="$(_latest_repair_stash)" || _die "changes were saved, but the repair stash could not be located"
        printf 'Silere restored to the installed revision.\n'
        printf 'Your edits are safe in %s; restore them with `bash %s --undo`.\n' "$stash_ref" \
            "$(_silere_pasteable "$ROOT/scripts/repair.sh")"
        ;;

    --undo)
        [ -z "$(_changes)" ] || _die "the checkout has new local changes; save or remove them before restoring an older repair"
        stash_ref="$(_latest_repair_stash 2>/dev/null)" || _die "no repair stash found"
        _confirm "Restore edits from $stash_ref?" || {
            printf 'Cancelled; nothing was changed.\n'
            exit 0
        }

        if git stash pop "$stash_ref" >/dev/null; then
            printf 'Restored edits from %s.\n' "$stash_ref"
        else
            # the checkout was clean: back to it, or the shell would load files full of conflict markers
            git reset -q --hard && git clean -fdq
            _die "the edits conflict with this revision; Git kept $stash_ref so nothing is lost"
        fi
        ;;

    *)
        _usage
        exit 2
        ;;
esac
