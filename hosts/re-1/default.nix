{ den, inputs, ... }:
{
  den.hosts.x86_64-linux.re-1.users.egrapa.classes = [ "homeManager" ];

  den.aspects.re-1 = {
    includes = with den.aspects; [
      # System
      desktop
      nvidia
      gnome

      # Development
      development
      latex

      # Applications
      vpn-client
      torrent

      # Gaming
      gaming-full
      assetto-corsa

      # Music
      music-full
      guitar-pro
    ];

    nixos.imports = [
      ./configuration.nix
      ./hardware.nix
      ./storage.nix
      ./monitors.nix
      (import ./openrgb.nix inputs.nixpkgs-openrgb)
      ./music-plugins.nix
      ./assetto-corsa.nix
    ];
  };
}
