# The Mac's side of the WireGuard overlay (nixos/common/overlay.nix has the
# why). It opens the tunnels to the servers itself and keeps them open, so
# they need not know its LAN address.
#
# Not nix-darwin's wg-quick module: its daemon ends once the tunnel is up, so
# it never applies a changed config and never repairs anything. Here
# wireguard-go stays in the foreground, and launchd restarts the whole thing
# when it dies or the config changes.
#
# Log: /var/log/overlay.log    Status: sudo wg show
{ inputs, config, lib, pkgs, ... }:
let
  net = import ../../nixos/common/overlay-peers.nix {
    inherit lib;
    name = config.networking.hostName;
  };
  key = config.sops.secrets."overlay/private_key".path;
  peers = pkgs.writeText "overlay-peers.conf" (lib.concatMapStrings (peer: ''
    [Peer]
    PublicKey = ${peer.publicKey}
    AllowedIPs = ${lib.concatStringsSep ", " peer.allowedIPs}
    Endpoint = ${peer.endpoint}
    PersistentKeepalive = 25
  '') net.peers);
in {
  imports = [ inputs.sops-nix.darwinModules.sops ];

  # The same age key as the home-manager secrets (home-manager/nixbook/sops.nix),
  # here for a secret that root needs at boot.
  sops = {
    age.keyFile = "/Users/${config.userConfig.username}/.config/sops/age/keys.txt";
    age.sshKeyPaths = [ ];
    gnupg.sshKeyPaths = [ ];
    secrets."overlay/private_key" = {
      sopsFile = ../../secrets/overlay/nixbook.yaml;
      key = "private_key";
    };
  };

  environment.systemPackages = [ pkgs.wireguard-tools ];

  launchd.daemons.overlay = {
    script = ''
      set -e
      # at boot the secret may come a moment later
      until [ -s ${key} ]; do sleep 1; done

      mkdir -p /var/run/wireguard
      export WG_TUN_NAME_FILE=/var/run/wireguard/overlay.name
      rm -f "$WG_TUN_NAME_FILE"
      wireguard-go -f utun &
      tunnel=$!
      trap 'kill $tunnel 2>/dev/null' EXIT
      trap 'exit 0' TERM INT

      until [ -s "$WG_TUN_NAME_FILE" ] && [ -S "/var/run/wireguard/$(cat "$WG_TUN_NAME_FILE").sock" ]; do
        kill -0 $tunnel
        sleep 1
      done
      port=$(cat "$WG_TUN_NAME_FILE")

      wg addconf "$port" ${peers}
      wg set "$port" private-key ${key}
      ifconfig "$port" inet ${net.address}/32 ${net.address} alias
      ifconfig "$port" mtu 1420 up
      route -q -n add -inet ${net.range} -interface "$port"
      echo "$(date '+%F %T') up on $port"
      wait $tunnel
    '';
    path = [ pkgs.wireguard-go pkgs.wireguard-tools "/usr/bin" "/bin" "/usr/sbin" "/sbin" ];
    serviceConfig = {
      RunAtLoad = true;
      KeepAlive = true;
      StandardOutPath = "/var/log/overlay.log";
      StandardErrorPath = "/var/log/overlay.log";
    };
  };
}
