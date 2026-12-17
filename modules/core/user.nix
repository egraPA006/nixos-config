{ ... }:

let
  shellAliases = {
    ll  = "ls -la";
    la  = "ls -A";
    ".." = "cd ..";
    "..." = "cd ../..";
  };
in
{
  home.stateVersion = "25.05";
  programs.home-manager.enable = true;

  programs.bash = {
    enable = true;
    enableCompletion = true;
    inherit shellAliases;
  };

  programs.fish = {
    enable = true;
    inherit shellAliases;
  };
}
