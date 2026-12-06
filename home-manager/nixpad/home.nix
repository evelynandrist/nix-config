# This is your home-manager configuration file
# Use this to configure your home environment (it replaces ~/.config/nixpkgs/home.nix)
{
  inputs,
  outputs,
  lib,
  config,
  pkgs,
  ...
}: {
  imports = [
    ../common/home.nix

    ./hyprland.nix
    ./theme.nix
    ./waybar.nix
    ./zsh.nix
    ./ssh.nix
    ./t3.nix
    ./devices.nix
    ./files.nix
    ./t3-tunnel.nix
    ./wofi.nix
    ./notifications.nix
    ./nightlight.nix
    ./music.nix
    # ./firefox.nix
    ./zen-browser.nix
    ./latex.nix

    ../../nixos/nixpad/userconfig.nix
  ];

  fonts.fontconfig.enable = true;
  home.packages = with pkgs; [
    nerd-fonts.fira-code
    nerd-fonts.fira-mono
    nerd-fonts.jetbrains-mono
    nil
    nodejs
    jq
    ios-remote # `ios` — remote iOS build loop against the MacBook
    # steamlink
    qmk
    unzip
    xdg-utils
  ];

  programs.direnv = {
    enable = true;
    nix-direnv.enable = true;
  };

  # home.pointerCursor = {
  #   name = "Catppuccin-Mocha-Dark-Cursors";
  #   package = pkgs.catppuccin-cursors.mochaDark;
  #   size = 128;
  #   x11.enable = true;
  #   gtk.enable = true;
  # };
}
