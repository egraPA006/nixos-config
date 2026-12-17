{
  den,
  inputs,
  withSystem,
  lib,
  ...
}:
{
  imports = [ inputs.den.flakeModule ];
  den.schema.user.classes = lib.mkDefault [ "homeManager" ];

  den.default.includes = [
    den.batteries.hostname
    den.batteries.define-user
  ];

  den.schema.host.includes = [
    den.aspects.core
    den.aspects.pino
  ];

  den.aspects = {
    core = {
      nixos = ../core;
      provides.to-users.homeManager = ../core/user.nix;
    };

    # Never choose an administrator by sorting multiple accounts.
    pino = {
      nixos = ../pino;
      includes = [
        ({ host, ... }: {
          nixos._module.args.pinoPackages = withSystem host.system ({ config, ... }: config.packages);
          nixos.pino.user.name = lib.mkDefault (
            let
              users = builtins.attrValues host.users;
            in
            if builtins.length users == 1 then
              (builtins.head users).userName
            else
              throw "Set pino.user.name explicitly on ${host.name} unless exactly one Den user is declared"
          );
        })
      ];
    };

    desktop = {
      includes = [ den.aspects.audio ];
      nixos = ./desktop;
    };
    server.nixos = ./server;

    nvidia.nixos = ../core/hardware/nvidia.nix;
    intel-laptop.nixos = ../core/hardware/intel-laptop.nix;
    grub-bios.nixos = ../core/boot/grub-bios.nix;
    audio.nixos = ./desktop/audio.nix;

    gnome = {
      nixos = ./gnome;
      provides.to-users.homeManager = ./gnome/home.nix;
    };
    development.provides.to-users.homeManager = ./development;
    latex = {
      nixos = { pkgs, ... }: { environment.systemPackages = [ pkgs.texliveFull ]; };
      provides.to-users.homeManager = ./development/latex.nix;
    };

    gaming-lite.nixos = ./gaming/lite.nix;
    gaming-full = {
      includes = [ den.aspects.gaming-lite ];
      nixos = ./gaming/full.nix;
    };
    simracing = {
      includes = [ den.aspects.gaming-full ];
      nixos = ./simracing;
    };
    assetto-corsa = {
      includes = [ den.aspects.gaming-full ];
      nixos = ./assetto-corsa;
    };

    music-base = {
      includes = [ den.aspects.audio ];
      nixos = ./music/base.nix;
    };
    music-lite = {
      includes = [ den.aspects.music-base ];
      nixos = ./music/lite.nix;
    };
    music-full = {
      includes = [ den.aspects.music-base ];
      nixos = {
        imports = [ ./music/full.nix ];
        _module.args.wrapperLib = inputs.wrappers.lib;
      };
    };
    guitar-pro.nixos = ./guitar-pro;
    torrent.nixos = ./torrent;
    vpn-client.nixos = ./vpn;

    server-web.nixos = ./server/web.nix;
    server-vpn.nixos = ./server/vpn.nix;
    server-galene.nixos = ./server/galene.nix;
    server-xray.nixos = ./server/xray.nix;
    server-telemt.nixos = ./server/telemt.nix;
  };
}
