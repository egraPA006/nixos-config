{
  config,
  lib,
  pkgs,
  ...
}:

{
  programs.vscode.profiles.default = lib.mkIf config.programs.vscode.enable {
    extensions = [ pkgs.vscode-extensions.james-yu.latex-workshop ];
    userSettings = {
      "latex-workshop.latex.autoBuild.run" = "onSave";
      "latex-workshop.latex.recipe.default" = "lastUsed";
      "latex-workshop.view.pdf.viewer" = "tab";
    };
  };
}
