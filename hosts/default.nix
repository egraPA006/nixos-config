{ lib, ... }:
let
  hosts = lib.filterAttrs (
    name: kind: kind == "directory" && builtins.pathExists (./. + "/${name}/default.nix")
  ) (builtins.readDir ./.);
in
{
  imports = map (name: ./. + "/${name}") (builtins.attrNames hosts);
  den.schema.user.classes = lib.mkDefault [ "homeManager" ];
}
