# Dev servers the agent runs on dellserver, at the same port on nixpad's
# localhost: http://localhost:4300 and so on.
#
# dellserver's firewall lets none of these ports in, and dev servers mostly
# listen on localhost anyway, so this goes through ssh. Its own key, without
# a touch, so the tunnel can come back by itself after sleep; dellserver
# lets that key forward these ports and nothing else (nixos/dellserver/
# agent.nix). The key is made once on nixpad:
#   ssh-keygen -t ed25519 -N "" -C t3-tunnel -f ~/.ssh/t3-tunnel
{ config, lib, pkgs, ... }:
let
  ports = import ../../nixos/dellserver/t3-tunnel-ports.nix;
  knownHosts = pkgs.writeText "dellserver-known-hosts" ''
    dellserver.internal.qwt.ch ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIAay68SE2169vKMzJssyYpQXZ0J7lvj3GAQeYZYVyu8S
  '';
  forwards = lib.concatMapStringsSep " "
    (p: "-L ${toString p}:localhost:${toString p}")
    (lib.range ports.first ports.last);
in {
  systemd.user.services.t3-tunnel = {
    Unit.Description = "Forward the agent's dev server ports from dellserver";
    Service = {
      # ServerAlive notices a dead connection after sleep within 45 s.
      ExecStart = lib.concatStringsSep " " [
        "${pkgs.openssh}/bin/ssh -N -F none"
        "-i ${config.home.homeDirectory}/.ssh/t3-tunnel -o IdentitiesOnly=yes"
        "-o BatchMode=yes -o StrictHostKeyChecking=yes"
        "-o UserKnownHostsFile=${knownHosts}"
        "-o ServerAliveInterval=15 -o ServerAliveCountMax=3"
        forwards
        "agent@dellserver.internal.qwt.ch"
      ];
      Restart = "always";
      RestartSec = 10;
    };
    Install.WantedBy = [ "default.target" ];
  };
}
