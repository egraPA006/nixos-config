{
  stdenvNoCC,
  python3,
  wrapGAppsHook4,
  gobject-introspection,
  gtk4,
  libadwaita,
  poppler_gi,
}:

let
  python = python3.withPackages (ps: [
    ps.pygobject3
    ps.pycairo
    ps.pillow
    ps.img2pdf
    ps.pikepdf
  ]);
in
stdenvNoCC.mkDerivation {
  pname = "create-pdf";
  version = "1.0";
  dontUnpack = true;
  nativeBuildInputs = [
    wrapGAppsHook4
    gobject-introspection
  ];
  buildInputs = [
    gtk4
    libadwaita
    poppler_gi
  ];

  installPhase = ''
    runHook preInstall
    mkdir -p "$out/bin"
    {
      echo '#!${python}/bin/python3'
      cat ${./create-pdf.py}
    } > "$out/bin/create-pdf"
    chmod +x "$out/bin/create-pdf"
    runHook postInstall
  '';
}
