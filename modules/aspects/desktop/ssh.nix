{ config, ... }:
{
  pino.provision.sshKeys = [
    {
      item = "pino-ssh-${config.networking.hostName}-github";
      target = "${config.pino.user.home}/.ssh/github";
    }
    {
      item = "pino-ssh-server-mosk";
      target = "${config.pino.user.home}/.ssh/mosk";
    }
    {
      item = "pino-ssh-server-halos";
      target = "${config.pino.user.home}/.ssh/halos";
    }
  ];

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
}
