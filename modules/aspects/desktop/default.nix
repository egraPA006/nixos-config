{ config, ... }:
{
  pino.bootstrap.enable = true;

  imports = [
    ../../pino/host
    ./apps.nix
    ./bluetooth.nix
    ./networking.nix
    ./ssh.nix
    ../../core/boot/systemd-boot.nix
  ];

  users.users.${config.pino.user.name}.extraGroups = [
    "networkmanager"
    "video"
  ];

  nixpkgs.overlays = [
    (_: prev: {
      neural-amp-modeler-lv2 = prev.neural-amp-modeler-lv2.overrideAttrs (_: {
        version = "0.2.0";
        src = prev.fetchFromGitHub {
          owner = "mikeoliphant";
          repo = "neural-amp-modeler-lv2";
          tag = "v0.2.0";
          fetchSubmodules = true;
          hash = "sha256-rwh4OGAIw/cLP8Q3kx8mqxUBM2FzLNf9blMgmkwnWpI=";
        };
      });
    })
  ];
}
