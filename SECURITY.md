# Security

## Reporting

Report a vulnerability privately through
[GitHub Security Advisories](https://github.com/s3rven/silere-shell/security/advisories/new).
Please don't open a public issue for anything exploitable.

Expect a first reply within a week. Fixes ship in the next patch release, credited
unless you'd rather not be.

## Scope

Silere runs as the user's own session, with their permissions. It has no daemon,
no network listener, and no privileged helper. What's in scope:

- Notification content reaching the shell over D-Bus, including icon and image paths.
- Anything the shell passes to a process it spawns.
- Files the shell reads or writes under `$XDG_CONFIG_HOME`, `$XDG_STATE_HOME` and
  `$XDG_CACHE_HOME`, and the `~/.local` paths the installer creates (the `silere`
  command and the bundled font).
- The installer and updater scripts under `scripts/`.
- Responses to the optional weather lookup, which is off by default and asks Open-Meteo
  over HTTPS for a forecast, and for a city when you search for one in Settings.

Out of scope: Quickshell, the compositor, and anything requiring an attacker who
already runs code as the user. That includes a program that plants a named pipe or
swaps a file where the shell reads one: such a program could stop the shell outright.

Notification icons and images accept Quickshell's in-memory image provider, icon names
from the installed icon theme, and files under `/usr/share`, `/usr/lib`, `/usr/lib64`, the
icon folders in `/usr/local/share`, the Flatpak icon exports and NixOS's system profile,
which only root can write to. The Nix store is not among them, since any user can add a
path there. Any other file a sender names as a notification's image (a browser's site icon,
a screenshot tool's shot) is shown only as Silere's own copy: a time-limited script copies it
into Silere's cache if it is a regular file of at most 10 MB, as it does a player's local
cover, so Qt never opens the sender's path. Its icon field is held to the folders above.

## Update trust

Updates are verified: `scripts/update.sh` fast-forwards to an annotated tag signed by
a key in `security/update-signers`, using the copy of that key already in the installed
checkout, and only when the tag belongs to `origin/main`. Only an SSH signature counts:
gpg and gpgsm are switched off for the check, so no key in your own keyrings can stand in
for the release key. Rolling back a completed
update (`--rollback`) and recovering an interrupted one also reset to a revision the
signed transaction journal names.
After signature verification and confirmation, the update gate runs the candidate
release's QML checker and starts its shell in smoke mode before switching revisions.

Remote cover art is optional. Enabling it sends requests to image hosts named by
players, which can reveal what you are playing. Player metadata is untrusted input:
any app on the session bus can set a cover url. The shell never fetches it itself;
`curl` downloads it over HTTPS only, capped at 10 MB and 10 seconds, into
`~/.cache/silere-shell/art`, and the shell shows the saved file. Turning the setting
off deletes that folder. A local cover a player names, or one beside its track, is shown
from Silere's own copy in `~/.cache/silere-shell/copies`, made only from a readable
regular file, so a music folder on a network mount that stops answering cannot stall
the shell's images.

The first install is a different matter. `git clone` followed by
`scripts/install.sh` runs code from `main` before any signature has been checked,
and a repository that shipped a tampered `install.sh` would also ship a tampered
signer list. Nothing inside the repository can close that gap — verifying a clone
needs a trust anchor obtained separately from it. Treat the initial clone as the
point where you decide to trust the source, and prefer a distribution package
where one is available.
