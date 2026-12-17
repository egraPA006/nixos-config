openrgbPkgs:
{ config, pkgs, ... }:
{
  services.hardware.openrgb = {
    enable = true;
    package = openrgbPkgs.legacyPackages.${pkgs.stdenv.hostPlatform.system}.openrgb;
  };

  home-manager.users.${config.pino.user.name}.systemd.user.services.openrgb-init = {
    Unit.Description = "Set OpenRGB default colors";
    Unit.After = [ "graphical-session.target" ];
    Install.WantedBy = [ "graphical-session.target" ];
    Service = {
      Type = "oneshot";
      ExecStart = "${config.services.hardware.openrgb.package}/bin/openrgb --color FF70AB";
      RemainAfterExit = false;
    };
  };
}
