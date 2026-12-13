{ ... }:
{
  den.aspects = {
    workstation.nixos = ./desktop/workstation.nix;
    gnome = {
      nixos = ./desktop/gnome;
      provides.to-users.homeManager = ./desktop/gnome/home.nix;
    };
    gaming-lite.nixos = ./desktop/gaming-lite.nix;
    gaming-full.nixos = ./desktop/gaming-full.nix;
    assetto-corsa.nixos = ./desktop/assetto-corsa.nix;
    music-lite.nixos = ./desktop/music-lite.nix;
    music-full.nixos = ./desktop/music-full.nix;
    guitar-pro.nixos = ./desktop/guitar-pro.nix;
    torrent.nixos = ./desktop/torrent.nix;
    vpn-client.nixos = ./desktop/services/vpn.nix;
    development.provides.to-users.homeManager = ./development;
    latex.nixos = ./development/latex.nix;
    server-web.nixos = ./server/web.nix;
    server-vpn.nixos = ./server/vpn.nix;
    server-galene.nixos = ./server/galene.nix;
    server-xray.nixos = ./server/xray.nix;
    server-telemt.nixos = ./server/telemt.nix;
  };
}
