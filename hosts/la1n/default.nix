{ config, ... }:
{
  imports = [
    ./hardware.nix
    ./storage.nix
    ../../configurations/desktop
    ../../modules/hardware/intel-laptop.nix
  ];

  networking.hostName = "la1n";

  pino = {
    vpn.connections = [ "mosk" "halos" ];
    musicLite.localDir = "${config.pino.user.home}/music-lite";
  };

  programs.ssh.extraConfig = ''
    Host github.com
      IdentityAgent none
      IdentityFile ${config.pino.user.home}/.ssh/github
      IdentitiesOnly yes

    Host mosk
      HostName mosk.egrapa.com
      User vincent
      IdentityAgent none
      IdentityFile ${config.pino.user.home}/.ssh/mosk
      IdentitiesOnly yes

    Host halos
      HostName halos.egrapa.com
      User vincent
      IdentityAgent none
      IdentityFile ${config.pino.user.home}/.ssh/halos
      IdentitiesOnly yes
  '';

  system.stateVersion = "25.05";
}
