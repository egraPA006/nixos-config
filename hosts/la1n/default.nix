{ den, ... }:
{
  den.hosts.x86_64-linux.la1n.users.egrapa.classes = [ "homeManager" ];

  den.aspects.la1n = {
    includes = with den.aspects; [
      # System
      desktop
      intel-laptop
      gnome

      # Development
      development

      # Applications
      vpn-client

      # Gaming
      gaming-lite

      # Music
      music-lite
      guitar-pro
    ];

    nixos.imports = [
      ./configuration.nix
      ./hardware.nix
      ./storage.nix
    ];
  };
}
