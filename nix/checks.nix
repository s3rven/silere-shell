# nix flake check: through the launcher's own PATH and QML lines, Quickshell is new enough and every module the
# preview, doctor and installer check for is found; the user unit is one the CLI treats as owning the shell; the
# Home Manager module sets what it should; and every QML file type-checks against nixpkgs' Quickshell and Qt.
{ pkgs, self }:
let
  silere = self.packages.${pkgs.stdenv.hostPlatform.system}.default;
  root = "${silere}/share/silere-shell";
  releaseVersion = (pkgs.lib.importJSON ../release.json).version;
  # the export lines the package put under the launcher's shebang
  launcherEnv = ''eval "$(sed -n '2,3{/^export /p}' ${root}/scripts/silere)"'';
in
{
  package = pkgs.runCommand "silere-package-check" { } ''
    export HOME="$TMPDIR"
    launcher=${root}/scripts/silere
    [ "$(readlink -f ${silere}/bin/silere)" = "$launcher" ]
    ${silere}/bin/silere help >/dev/null
    test -s ${root}/docs/releases/${releaseVersion}.md

    (
      ${launcherEnv}
      [ -n "$SILERE_QML_IMPORT_PATH" ]
      source ${root}/scripts/lib/qml-modules.sh
      have="$(_silere_quickshell_version)"
      echo "Quickshell $have through the launcher's PATH"
      _silere_version_at_least "$have" "$SILERE_MIN_QUICKSHELL"
      for module in "''${SILERE_REQUIRED_QML_MODULES[@]}"; do
        _qml_module_available "$module" || { echo "QML module $module not found" >&2; exit 1; }
      done
      _qt_floor_met
    )

    # systemd shows ExecStart as "{ path=... ; argv[]=... ; ... }"; feed the unit's own line to the CLI's check (a name
    # of its own: unit.sh's functions hold a local exec_start, which the stub would read instead)
    unit_exec="$(sed -n 's/^ExecStart=//p' ${silere}/lib/systemd/user/silere-shell.service)"
    [ "$unit_exec" = "$launcher run" ]
    systemctl() { printf '{ path=%s ; argv[]=%s ; ignore_errors=no }\n' "''${unit_exec%% *}" "$unit_exec"; }
    source ${root}/scripts/lib/unit.sh
    _silere_unit_runs_checkout ${root}
    [ "$(_silere_unit_checkout)" = ${root} ]
    touch "$out"
  '';

  # nix flake check never evaluates homeModules, so this does: the module against stand-ins for the three options
  # it sets, as Home Manager declares them
  home-manager =
    let
      inherit (pkgs) lib;
      eval = lib.evalModules {
        specialArgs = { inherit pkgs; };
        modules = [
          self.homeModules.default
          {
            options = {
              home.packages = lib.mkOption {
                type = lib.types.listOf lib.types.package;
                default = [ ];
              };
              fonts.fontconfig.enable = lib.mkOption {
                type = lib.types.bool;
                default = false;
              };
              xdg.configFile = lib.mkOption {
                type = lib.types.attrsOf (lib.types.submodule { options.source = lib.mkOption { type = lib.types.path; }; });
                default = { };
              };
            };
            config.programs.silere-shell = {
              enable = true;
              settings.barFloating = false;
            };
          }
        ];
      };
      files = eval.config.xdg.configFile;
      unit = "${silere}/lib/systemd/user/silere-shell.service";
    in
    assert files."systemd/user/silere-shell.service".source == unit;
    assert files."systemd/user/graphical-session.target.wants/silere-shell.service".source == unit;
    assert builtins.elem silere eval.config.home.packages;
    assert eval.config.fonts.fontconfig.enable;
    assert files ? "silere-shell/defaults.json";
    pkgs.runCommand "silere-home-manager-check" { } "touch $out";

  qml = pkgs.runCommand "silere-qml-check" { } ''
    export HOME="$TMPDIR" PATH="${pkgs.qt6.qtdeclarative}/libexec:${pkgs.qt6.qtdeclarative}/bin:$PATH"
    ${launcherEnv}
    SILERE_REQUIRE_QML_TOOLS=1 bash ${self}/scripts/test-qml-headless.sh
    touch "$out"
  '';
}
