{ config, inputs, ... }:
{
  imports = [ inputs.treefmt-nix.flakeModule ];
  systems = [ "x86_64-linux" ];

  perSystem = { pkgs, inputs', ... }: {
    packages = {
      clashmi = pkgs.callPackage ./clashmi { };
      server-secrets = pkgs.callPackage ./server-secrets.nix { };
      kexec-installer = inputs'.nixos-images.packages.kexec-installer-nixos-unstable-noninteractive;
      kexec-installer-small = import ./kexec-installer-small.nix { inherit (inputs) nixos-images; };
    };

    devShells.cpp = import ./cpp.nix { inherit pkgs; };
    treefmt = import ../treefmt.nix;
    checks = builtins.mapAttrs (
      _: host: host.config.system.build.toplevel
    ) config.flake.nixosConfigurations;
  };
}
