# This is your home-manager configuration file
# Use this to configure your home environment (it replaces ~/.config/nixpkgs/home.nix)
{
  inputs,
  outputs,
  lib,
  config,
  pkgs,
  ...
}: let
  nix-colors-lib = inputs.nix-colors.lib.contrib { inherit pkgs; };
in {
  imports = [
    ../common/home.nix

    inputs.nix-colors.homeManagerModules.default

    ../../modules/video-paper

    ./hyprland.nix
    ./waybar.nix
    ./zsh.nix
    ./ssh.nix
    ./t3.nix
    ./devices.nix
    ./files.nix
    ./t3-tunnel.nix
    ./wofi.nix
    # ./firefox.nix
    ./zen-browser.nix
    ./latex.nix

    ../../nixos/nixpad/userconfig.nix
  ];

  moewalls = {
    # url = "https://moewalls.com/movies/rick-sanchez-in-the-field-rick-and-morty-live-wallpaper/";
    width = 3840;
    height = 2400;
    image = ./wallpapers/sea-of-clouds.jpg;
  };

  gtk = {
    enable = true;
    theme = {
      name = "${config.colorScheme.slug}";
      package = nix-colors-lib.gtkThemeFromScheme { scheme = config.colorScheme; };
    };
    gtk4.theme = config.gtk.theme;
  };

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
