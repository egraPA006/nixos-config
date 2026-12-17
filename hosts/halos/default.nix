{ den, ... }:
{
  den.hosts.x86_64-linux.halos.users.vincent.classes = [ "homeManager" ];

  den.aspects.halos = {
    includes = with den.aspects; [
      server
      grub-bios

      server-vpn
      server-web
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
