{
  projectRootFile = "flake.nix";
  programs = {
    nixfmt.enable = true;
    shfmt = {
      enable = true;
      indent_size = 2;
    };
    ruff-format.enable = true;
  };

  settings.excludes = [
    ".aws/**"
    ".codex/**"
    ".agents/**"
    "modules/pino/os/pino-art.sh"
  ];
}
