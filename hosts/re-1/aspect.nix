{ den, ... }:
let user = "egrapa";
in {
  den.hosts.x86_64-linux.re-1.users.${user}.classes = [ "homeManager" ];
  den.aspects.re-1 = {
    includes = with den.aspects; [
      workstation
      gnome
      development
      vpn-client
      gaming-full
      assetto-corsa
      torrent
      music-full
      guitar-pro
      latex
    ];
    nixos = {
      imports = [ ./default.nix ];
      pino.user.name = user;
    };
  };
}
