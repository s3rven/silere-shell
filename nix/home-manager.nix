# Home Manager module: programs.silere-shell. flake.nix passes itself in, so the default package is its own.
self:
{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.programs.silere-shell;
  unit = "${cfg.package}/lib/systemd/user/silere-shell.service";
  json = pkgs.formats.json { };
in
{
  options.programs.silere-shell = {
    enable = lib.mkEnableOption "Silere, a desktop shell built on Quickshell";

    package = lib.mkOption {
      type = lib.types.package;
      default = self.packages.${pkgs.stdenv.hostPlatform.system}.default;
      defaultText = lib.literalExpression "silere-shell.packages.\${pkgs.stdenv.hostPlatform.system}.default";
      description = "The Silere package to use.";
    };

    settings = lib.mkOption {
      inherit (json) type;
      default = { };
      example = {
        barFloating = false;
        clockShowWeather = true;
      };
      description = ''
        Silere's defaults, by the keys `silere settings` lists, written to
        `~/.config/silere-shell/defaults.json`. What you change in Silere's Settings still wins and is saved in its
        own settings.json; a reset goes back to these. They apply at Silere's next start.
      '';
    };

    systemd = {
      enable = lib.mkOption {
        type = lib.types.bool;
        default = true;
        description = ''
          Start Silere with the graphical session through its user service, which restarts it after a crash.
          Turn this off to start it from your compositor's config with `silere run --startup` instead.
        '';
      };

      target = lib.mkOption {
        type = lib.types.str;
        default = config.wayland.systemd.target or "graphical-session.target";
        defaultText = lib.literalExpression "config.wayland.systemd.target";
        description = "The systemd target that starts Silere.";
      };
    };
  };

  config = lib.mkIf cfg.enable (
    lib.mkMerge [
      {
        home.packages = [
          cfg.package
          pkgs.nerd-fonts.jetbrains-mono
        ];
        # the font above is Silere's default, and fontconfig sees fonts in the profile only with this on
        fonts.fontconfig.enable = lib.mkDefault true;
      }
      (lib.mkIf (cfg.settings != { }) {
        xdg.configFile."silere-shell/defaults.json".source = json.generate "silere-shell-defaults.json" cfg.settings;
      })
      # Silere's own unit, as the package renders it: silere service leaves a linked unit alone, and silere stop,
      # restart and run --supervised go through this one
      (lib.mkIf cfg.systemd.enable {
        xdg.configFile."systemd/user/silere-shell.service".source = unit;
        xdg.configFile."systemd/user/${cfg.systemd.target}.wants/silere-shell.service".source = unit;
      })
    ]
  );
}
