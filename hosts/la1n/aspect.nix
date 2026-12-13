{ den, ... }:
let user = "egrapa";
in {
  den.hosts.x86_64-linux.la1n.users.${user}.classes = [ "homeManager" ];
  den.aspects.la1n = {
    includes = with den.aspects; [
      workstation
      gnome
      development
      vpn-client
      gaming-lite
      music-lite
      guitar-pro
    ];
    nixos = {
      imports = [ ./default.nix ];
      pino.user.name = user;
    };
  };
}
