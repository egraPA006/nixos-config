{ python3Packages, fetchPypi }:

python3Packages.buildPythonApplication rec {
  pname = "twelvetake-reaper-mcp";
  version = "1.13.0";
  pyproject = true;

  src = fetchPypi {
    pname = "twelvetake_reaper_mcp";
    inherit version;
    hash = "sha256-9vClB7jZhnvfOsXH8DS7LvPOn4BVDdVPyWe7P9ihmW8=";
  };
  build-system = [ python3Packages.hatchling ];
  dependencies = [ python3Packages.mcp_1 ];

  postInstall = ''
    mkdir -p "$out/share/reaper-mcp"
    for file in reaper_mcp_bridge.lua twelvetake_mcp_analyzer.jsfx; do
      ln -s "$out/${python3Packages.python.sitePackages}/$file" "$out/share/reaper-mcp/$file"
    done
  '';
}
