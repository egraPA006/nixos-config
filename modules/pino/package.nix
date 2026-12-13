{ config, ... }:
{
  # Keep packages from the former "os package install" command accessible.
  programs.fish.shellInit = ''
    fish_add_path --path --append "$HOME/.local/share/pino-pkgs/bin"
  '';

  pino.subcommands.package = {
    description = "Open a temporary shell with packages from nixpkgs";
    usage = "<package> [package ...]";
    script = ''
      if [ "$#" -eq 0 ]; then
        echo "Usage: pino package <package> [package ...]" >&2
        exit 1
      fi
      packages=()
      for package in "$@"; do
        packages+=("nixpkgs#$package")
      done
      exec ${config.nix.package}/bin/nix shell "''${packages[@]}"
    '';
  };
}
