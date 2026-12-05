{ config, lib, pkgs, ... }: {
  programs.texlive = {
    enable = true;
    extraPackages = tpkgs: { inherit (tpkgs) scheme-full; };
  };
  # Colours from theme.nix.
  programs.zathura.enable = true;
}
