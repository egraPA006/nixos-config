{ den, ... }:
let user = "vincent";
in {
  den.hosts.x86_64-linux.halos.users.${user}.classes = [ "homeManager" ];
  den.aspects.halos = {
    includes = with den.aspects; [
      server-vpn
      server-web
      server-xray
      server-telemt
    ];
    nixos = {
      imports = [ ./default.nix ];
      pino.user.name = user;
    };
  };
}
