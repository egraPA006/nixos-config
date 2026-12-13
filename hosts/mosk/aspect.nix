{ den, ... }:
let user = "vincent";
in {
  den.hosts.x86_64-linux.mosk.users.${user}.classes = [ "homeManager" ];
  den.aspects.mosk = {
    includes = with den.aspects; [
      server-vpn
      server-web
      server-galene
      server-xray
      server-telemt
    ];
    nixos = {
      imports = [ ./default.nix ];
      pino.user.name = user;
    };
  };
}
