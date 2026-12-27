{ config, lib, pkgs, ... }: {
  services.calibre-web = {
    enable = true;
    # TEMP(flake-update): three of its Python dependencies (flask-principal,
    # flask-dance, comicapi) do not build in nixos-unstable since flit-core 4
    # and importlib-metadata 10; master has the fixes. Put back
    # `pkgs.calibre-web` once that builds.
    package = pkgs.master.calibre-web;
    listen.port = 8004;
    options = {
      enableBookUploading = true;
    };
    dataDir = "/persist/data/calibre-web/config";
  };
}
