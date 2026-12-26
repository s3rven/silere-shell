# Silere as a Nix package: the files the AUR package ships, in share/silere-shell, with the silere command, its
# completions and the user unit. dev/ci-lint.sh holds this list and the PKGBUILD's to the same scripts.
{
  lib,
  stdenvNoCC,
  bash,
  qt6,
  quickshell,
  rev ? null,
}:
let
  release = lib.importJSON ../release.json;
  releaseNotes = ../docs/releases + "/${release.version}.md";
in
assert lib.assertMsg (lib.versionAtLeast quickshell.version release.quickshellMin)
  "Silere needs Quickshell ${release.quickshellMin} or newer, and this nixpkgs has ${quickshell.version}";
stdenvNoCC.mkDerivation {
  pname = "silere-shell";
  # main runs ahead of the last release, so a build names its commit
  version = release.version + lib.optionalString (rev != null) "-g${rev}";

  src = lib.fileset.toSource {
    root = ../.;
    fileset = lib.fileset.unions [
      ../shell.qml
      ../release.json
      ../config
      ../modules
      ../services
      ../hyprland
      ../scripts
      ../assets/matugen-theme.json
      releaseNotes
    ];
  };

  # the fixup's patchShebangs points each script at this bash
  buildInputs = [ bash ];

  dontConfigure = true;
  dontBuild = true;

  installPhase = ''
    runHook preInstall

    dest="$out/share/silere-shell"
    mkdir -p "$dest/scripts" "$dest/assets"
    cp -r shell.qml release.json config modules services hyprland "$dest/"
    # with this file and no .git, the updater steps aside and Settings says the package manager updates Silere
    printf '%s\n' "$version" > "$dest/package-version"
    cp -r \
      scripts/install.sh scripts/update.sh scripts/repair.sh scripts/reset.sh scripts/try.sh scripts/doctor.sh scripts/doctor-json.sh \
      scripts/session.sh scripts/display-brightness.sh scripts/keyboard-brightness.sh scripts/battery-limit.sh scripts/iwd.sh scripts/service.sh \
      scripts/silere scripts/bluetooth-unblock.sh \
      scripts/silere-update.service scripts/silere-update.timer scripts/silere-shell.service \
      scripts/lib "$dest/scripts/"
    cp assets/matugen-theme.json "$dest/assets/"
    install -Dm644 docs/releases/${release.version}.md "$dest/docs/releases/${release.version}.md"

    # nixpkgs' Quickshell ahead of your PATH, and its QML folders for the module checks in try, doctor and the
    # installer, set in the script itself: the user unit starts this file, and the unit check in scripts/lib/unit.sh
    # reads its path, which a wrapper in front of it would hide
    launcher="$dest/scripts/silere"
    { head -n 1 "$launcher"
      printf '%s\n' 'export PATH="${lib.makeBinPath [ quickshell ]}''${PATH:+:$PATH}"' \
        'export SILERE_QML_IMPORT_PATH="${quickshell}/${qt6.qtbase.qtQmlPrefix}:${qt6.qtdeclarative}/${qt6.qtbase.qtQmlPrefix}"'
      tail -n +2 "$launcher"; } > "$launcher.new"
    mv "$launcher.new" "$launcher"
    chmod 755 "$launcher"

    mkdir -p "$out/bin" "$out/lib/systemd/user"
    ln -s "$launcher" "$out/bin/silere"
    ln -s "$launcher" "$out/bin/silere-shell"
    unit="$out/lib/systemd/user/silere-shell.service"
    sed "s|^ExecStart=@SILERE_LAUNCHER@ run$|ExecStart=$launcher run|" scripts/silere-shell.service > "$unit"
    grep -qx "ExecStart=$launcher run" "$unit"

    install -Dm644 scripts/completions/silere.fish "$out/share/fish/vendor_completions.d/silere.fish"
    install -Dm644 scripts/completions/silere.bash "$out/share/bash-completion/completions/silere"

    runHook postInstall
  '';

  passthru = { inherit quickshell; };

  meta = {
    description = "Quiet desktop shell for Hyprland, niri and Sway, built on Quickshell";
    homepage = "https://github.com/s3rven/silere-shell";
    changelog = "https://github.com/s3rven/silere-shell/blob/main/CHANGELOG.md";
    license = lib.licenses.mit;
    platforms = lib.platforms.linux;
    mainProgram = "silere";
  };
}
