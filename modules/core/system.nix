{ config, pkgs, ... }:
let
  user = config.pino.user.name;
in
{
  zramSwap.enable = true;

  users.users.${user} = {
    extraGroups = [ "wheel" ];
    shell = pkgs.fish;
  };

  home-manager = {
    useGlobalPkgs = true;
    useUserPackages = true;
  };
}
