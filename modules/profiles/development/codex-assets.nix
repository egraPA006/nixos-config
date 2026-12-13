{ lib, pkgs, ... }:
{
  # Copy these assets into CODEX_HOME so SKILL.md files are regular files.
  # Some discovery/search paths skip Home Manager's per-file symlinks.
  home.activation.codexAssets = lib.hm.dag.entryAfter [ "linkGeneration" ] ''
    sourceRoot=${../../../codex}
    destination="''${CODEX_HOME:-$HOME/.codex}"

    ${pkgs.findutils}/bin/find "$sourceRoot" -type f -print0 | while IFS= read -r -d "" source; do
      relative="''${source#"$sourceRoot"/}"
      target="$destination/$relative"
      $DRY_RUN_CMD ${pkgs.coreutils}/bin/mkdir -p "$(${pkgs.coreutils}/bin/dirname "$target")"
      if [ -L "$target" ]; then
        $DRY_RUN_CMD ${pkgs.coreutils}/bin/rm "$target"
      fi
      # Nix store files are read-only; install writable copies for later activations.
      $DRY_RUN_CMD ${pkgs.coreutils}/bin/install -m 644 "$source" "$target"
    done
  '';
}
