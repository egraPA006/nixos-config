{
  config,
  lib,
  pkgs,
  ...
}:
let
  # Both screens stay plugged in. Omitting HDMI from the layout disables the TV.
  hp = "--logical-monitor --primary --scale 1 --monitor DP-3 --mode 2560x1440@59.951";
  tv = "--scale 2 --monitor HDMI-1 --mode 3840x2160@60.000";
  display = "${pkgs.mutter}/bin/gdctl set --layout-mode logical";
  user = config.pino.user.name;
  mediaKeys = "org/gnome/settings-daemon/plugins/media-keys";
  shortcut = mode: "${mediaKeys}/custom-keybindings/pino-${mode}";
  binding = key: mode: {
    name = "Pino monitor ${mode}";
    command = "/run/current-system/sw/bin/pino monitor ${mode}";
    binding = "<Super><Control>${key}";
  };
in
lib.mkIf config.services.desktopManager.gnome.enable {
  pino.subcommands.monitor = {
    description = "Switch the HP monitor and Samsung TV";
    commands.single = {
      description = "Use only the HP monitor";
      script = "exec ${display} ${hp}";
    };
    commands.dual = {
      description = "Enable the Samsung TV to the right";
      script = "exec ${display} ${hp} --logical-monitor --x 2560 --y 234 ${tv}";
    };
    commands.tv = {
      description = "Use only the Samsung TV";
      script = "exec ${display} --logical-monitor --primary ${tv}";
    };
  };

  home-manager.users.${user} = { lib, ... }: {
    xdg.dataFile."gnome-shell/extensions/pull-window@pino".source = ./pull-window;
    dconf.settings = {
      "org/gnome/shell".enabled-extensions = [ "pull-window@pino" ];
      "org/gnome/mutter/keybindings".switch-monitor = [ "XF86Display" ];
      "org/gnome/shell/keybindings" = lib.genAttrs [
        "open-new-window-application-1"
        "open-new-window-application-2"
        "open-new-window-application-3"
      ] (_: lib.hm.gvariant.mkEmptyArray lib.hm.gvariant.type.string);
      "${mediaKeys}".custom-keybindings = map (mode: "/${shortcut mode}/") [
        "single"
        "dual"
        "tv"
      ];
      "${shortcut "single"}" = binding "1" "single";
      "${shortcut "dual"}" = binding "2" "dual";
      "${shortcut "tv"}" = binding "3" "tv";
    };

    systemd.user.services.monitor-default = {
      Unit.Description = "Apply default single-monitor profile";
      Unit.After = [ "graphical-session.target" ];
      Install.WantedBy = [ "graphical-session.target" ];
      Service = {
        Type = "oneshot";
        ExecStart = "${display} ${hp}";
        RemainAfterExit = false;
      };
    };
  };
}
