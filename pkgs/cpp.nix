{ pkgs }:
pkgs.mkShell {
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
}
