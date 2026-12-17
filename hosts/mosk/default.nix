{ den, ... }:
{
  den.hosts.x86_64-linux.mosk.users.vincent.classes = [ "homeManager" ];

  den.aspects.mosk = {
    includes = with den.aspects; [
      server
      grub-bios

      server-vpn
      server-web
      server-galene
      server-xray
      server-telemt
    ];

    nixos.imports = [
      ./configuration.nix
      ./hardware.nix
      ./storage.nix
    ];
  };
}
