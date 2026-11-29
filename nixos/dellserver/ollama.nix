# ollama on the RTX 3060. Its model is pulled and checked by
# paperless-llm-ocr.nix, the only user so far.
#
# Listens on 127.0.0.1 only; no port is opened. Models and state live in
# /persist/data/ollama, in the nightly restic backup.
#
# The CUDA build of ollama is not on cache.nixos.org, only on the CUDA
# team's cache, which every host has in its nix.conf
# (../common/configuration.nix). A machine without it would compile
# ollama with CUDA for hours; for a fresh install see README.md.
#
# Check:  ollama list
#         journalctl -u ollama -b
{ pkgs, ... }:
let
  home = "/persist/data/ollama";
in {
  services.ollama = {
    enable = true;
    # TEMP(flake-update): from nixpkgs master. In nixpkgs 78cc855
    # (2026-11-27) ollama-cuda fails to build (nvml.h missing); master has
    # the fix and the CUDA cache has its build. Back to pkgs.ollama-cuda
    # once the cache has that one: compiling it here ran dellserver out
    # of memory.
    package = pkgs.master.ollama-cuda;
    # A fixed user, so the files in /persist keep their owner.
    user = "ollama";
    inherit home;
  };

  systemd.tmpfiles.rules = [ "d ${home} 0750 ollama ollama -" ];
  systemd.services.ollama.unitConfig.RequiresMountsFor = [ home ];
}
