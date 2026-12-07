# Bibata in 28 Material colours (plus Classic), the dark set only: nixpad's
# palette is always dark. Built offline from the Bibata source vendored in
# the repo. Its colour matcher and the colour table are installed too:
# theme-switch picks the theme nearest to the wallpaper's primary colour.
{ lib, stdenvNoCC, fetchFromGitHub, python3, librsvg, xcursorgen }:
stdenvNoCC.mkDerivation {
  pname = "material-bibata-cursor";
  version = "0-unstable-2026-12-06";

  src = fetchFromGitHub {
    owner = "SakibShahariar";
    repo = "material-bibata-cursor";
    rev = "e5aed729e3168df07036cfd78f081a4f93f62cbf";
    hash = "sha256-sVxX3kwYhosZW8CnttVTLknGzlrWYmQRDMV7HYOqBxA=";
  };

  nativeBuildInputs = [ (python3.withPackages (p: [ p.pillow ])) librsvg xcursorgen ];

  # The build runs its renderer through its #! line.
  postPatch = "patchShebangs scripts";

  buildPhase = ''
    runHook preBuild
    export HOME=$TMPDIR
    python3 scripts/build_linux.py --only-dark --jobs $NIX_BUILD_CORES \
      --install-dir $out/share/icons --scalable-dir $TMPDIR/scalable
    runHook postBuild
  '';

  installPhase = ''
    runHook preInstall
    install -Dm644 themes.json $out/share/material-bibata-cursor/themes.json
    install -Dm644 scripts/color_match.py $out/share/material-bibata-cursor/color_match.py
    runHook postInstall
  '';

  meta = {
    description = "Bibata cursors in Material Design 3 colours";
    homepage = "https://github.com/SakibShahariar/material-bibata-cursor";
    license = with lib.licenses; [ mit gpl3Plus ];
    platforms = lib.platforms.linux;
  };
}
