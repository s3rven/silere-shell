# Silere as an RPM: the files the AUR and Nix packages ship, in /usr/share/silere-shell, with the silere command and
# its completions. .copr/Makefile builds it from a checkout and sets Version from release.json; dev/ci-lint.sh holds
# the copy step to the other packages' list.

Name:           silere-shell
Version:        0
Release:        1%{?dist}
Summary:        Quiet desktop shell for Hyprland, niri and Sway, built on Quickshell
License:        MIT
URL:            https://github.com/s3rven/silere-shell
Source0:        %{name}-%{version}.tar.gz
BuildArch:      noarch

# Fedora's own Quickshell is older; this one comes from the errornointernet/quickshell COPR
Requires:       quickshell >= 0.3.2
Requires:       bash
Recommends:     fontconfig
Recommends:     NetworkManager
Recommends:     bluez
Recommends:     upower
Recommends:     pipewire-utils
Recommends:     wireplumber
Recommends:     brightnessctl
Recommends:     libnotify
Recommends:     xdg-utils
Recommends:     curl
Suggests:       cava
Suggests:       ddcutil
Suggests:       inotify-tools
Suggests:       wlsunset
Suggests:       swaylock
Suggests:       blueman
Suggests:       pavucontrol
Suggests:       nm-connection-editor
Suggests:       grim
Suggests:       slurp
Suggests:       wf-recorder
Suggests:       wl-clipboard
Suggests:       tesseract
Suggests:       khal

%description
Silere is a desktop shell for tiling Wayland compositors: a bar, notifications, an on-screen display, a menu with
quick controls, a calendar and a tray, in one Quickshell process. It is set up in its own Settings, not in config
files. This package updates through dnf; Silere's own updater stays out of the way.

%prep
%autosetup -n %{name}

%install
dest="%{buildroot}%{_datadir}/%{name}"
install -dm755 "$dest"
cp -a shell.qml release.json config modules services hyprland "$dest/"
printf '%s\n' '%{version}' > "$dest/package-version"
release_version="$(sed -n 's/^[[:space:]]*"version"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p' release.json)"
install -Dm644 "docs/releases/$release_version.md" "$dest/docs/releases/$release_version.md"

# only the scripts the shell itself runs; tests, probes and linters are developer tooling, and uninstall.sh would
# tear down an install that rpm owns
install -dm755 "$dest/scripts"
cp -a \
    scripts/install.sh scripts/update.sh scripts/repair.sh scripts/reset.sh scripts/try.sh scripts/doctor.sh scripts/doctor-json.sh \
    scripts/session.sh scripts/display-brightness.sh scripts/keyboard-brightness.sh scripts/battery-limit.sh scripts/iwd.sh scripts/service.sh \
    scripts/silere scripts/bluetooth-unblock.sh \
    scripts/silere-update.service scripts/silere-update.timer scripts/silere-shell.service \
    scripts/lib "$dest/scripts/"
install -Dm644 assets/matugen-theme.json "$dest/assets/matugen-theme.json"

find "$dest" -type d -exec chmod 755 {} +
find "$dest" -type f -exec chmod 644 {} +
find "$dest/scripts" -type f -name '*.sh' -exec chmod 755 {} +
chmod 755 "$dest/scripts/silere"

install -dm755 "%{buildroot}%{_bindir}"
ln -s "../share/%{name}/scripts/silere" "%{buildroot}%{_bindir}/silere-shell"
ln -s "../share/%{name}/scripts/silere" "%{buildroot}%{_bindir}/silere"
install -Dm644 scripts/completions/silere.fish "%{buildroot}%{_datadir}/fish/vendor_completions.d/silere.fish"
install -Dm644 scripts/completions/silere.bash "%{buildroot}%{_datadir}/bash-completion/completions/silere"

%files
%license LICENSE
%doc README.md CHANGELOG.md docs/install.md docs/usage.md
%{_bindir}/silere
%{_bindir}/silere-shell
%{_datadir}/%{name}/
%dir %{_datadir}/fish
%dir %{_datadir}/fish/vendor_completions.d
%{_datadir}/fish/vendor_completions.d/silere.fish
%{_datadir}/bash-completion/completions/silere

# .copr/Makefile adds the entry for the version it builds
%changelog
