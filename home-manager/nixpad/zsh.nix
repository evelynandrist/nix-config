{ config, lib, pkgs, inputs, ... }: {
  home.packages = with pkgs; [
    terminal-magic
  ];

  programs.zsh.initContent = lib.mkAfter ''
# needed for UbiqueInnovation terminal-magic-cli
source ~/.terminal-magic/env
  '';
}
