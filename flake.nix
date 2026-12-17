{
  description = "Pino NixOS configurations";

  inputs = {
    den.url = "github:denful/den";
    wrappers = {
      url = "github:nix-community/nix-wrapper-modules";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
    nixpkgs-openrgb.url = "github:NixOS/nixpkgs/148bab9c1c3c53136ecb44a6ea356a0ed5b39b06";
    home-manager = {
      url = "github:nix-community/home-manager";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    nixos-images.url = "github:nix-community/nixos-images";
  };

  outputs = inputs@{ nixpkgs, nixos-images, ... }:
  let
    pkgs = nixpkgs.legacyPackages.x86_64-linux;

    hostConfigurations = (nixpkgs.lib.evalModules {
      specialArgs = { inherit inputs; };
      modules = [
        inputs.den.flakeModule
        ./modules/aspects
        ./hosts/re-1
        ./hosts/la1n
        ./hosts/mosk
        ./hosts/halos
      ];
    }).config.flake.nixosConfigurations;
  in {
    packages.x86_64-linux.clashmi = pkgs.callPackage ./pkgs/clashmi { };
    packages.x86_64-linux.server-secrets = pkgs.writeShellApplication {
      name = "pino-server-secrets";
      runtimeInputs = [ pkgs.amneziawg-tools pkgs.git pkgs.bitwarden-cli ];
      text = ''
        export PINO_PROXY_SETTINGS=${./hosts/mosk/proxies.json}
        export PINO_HALOS_PROXY_SETTINGS=${./hosts/halos/proxies.json}
        export PINO_VPN_CLIENT=${./modules/aspects/vpn/scripts/vpn-client.py}
        export PINO_SERVER_SECRETS=${./modules/aspects/server/scripts/server-secrets.py}
        exec ${pkgs.python3.withPackages (p: [ p.bcrypt ])}/bin/python3 ${./modules/aspects/server/scripts/server-secrets.py} "$@"
      '';
    };
    packages.x86_64-linux.kexec-installer =
      nixos-images.packages.x86_64-linux.kexec-installer-nixos-unstable-noninteractive;
    packages.x86_64-linux.kexec-installer-small = import ./pkgs/kexec-installer-small.nix { inherit nixos-images; };

    devShells.x86_64-linux.cpp = pkgs.mkShell {
      packages = with pkgs; [
        gcc
        clang
        clang-tools
        meson
        ninja
        pkg-config
        gdb
        cmake
      ];
    };

    nixosConfigurations = hostConfigurations;

    checks.x86_64-linux = builtins.mapAttrs
      (_: host: host.config.system.build.toplevel) hostConfigurations;
  };
}
