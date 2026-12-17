{
  config,
  lib,
  pkgs,
  ...
}:
let
  # Both screens stay plugged in. Omitting HDMI from the layout disables the TV.
  hp = "--logical-monitor --primary --scale 1 --monitor DP-3 --mode 2560x1440@59.951";
  tv = "--logical-monitor --x 2560 --y 234 --scale 2 --monitor HDMI-1 --mode 3840x2160@60.000";
  display = "${pkgs.mutter}/bin/gdctl set --layout-mode logical";
  user = config.pino.user.name;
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
      script = "exec ${display} ${hp} ${tv}";
    };
  };

  home-manager.users.${user}.systemd.user.services.monitor-default = {
    Unit.Description = "Apply default single-monitor profile";
    Unit.After = [ "graphical-session.target" ];
    Install.WantedBy = [ "graphical-session.target" ];
    Service = {
      Type = "oneshot";
      ExecStart = "${display} ${hp}";
      RemainAfterExit = false;
    };
  };
}
