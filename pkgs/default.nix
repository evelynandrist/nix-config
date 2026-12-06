# Custom packages, that can be defined similarly to ones from nixpkgs
# You can build them using 'nix build .#example'
pkgs: {
  # example = pkgs.callPackage ./example { };
  terminal-magic = pkgs.pkgs.callPackage ./terminal-magic { };
  steamlink = pkgs.pkgs.callPackage ./steamlink { };
  extended-openai-conversation = pkgs.pkgs.callPackage ./extended-openai-conversation { };
  ios-remote = pkgs.pkgs.callPackage ./ios-remote { };
  xcode-build-server = pkgs.pkgs.callPackage ./xcode-build-server { };
  obsidian-headless = pkgs.pkgs.callPackage ./obsidian-headless { };
  briefing = pkgs.pkgs.callPackage ./briefing { };
  material-bibata-cursor = pkgs.pkgs.callPackage ./material-bibata-cursor { };
}
