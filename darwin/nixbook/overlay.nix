# The Mac's side of the WireGuard overlay (nixos/common/overlay.nix has the
# why). It opens the tunnels to the servers itself and keeps them open, so
# they need not know its LAN address.
#
# Not nix-darwin's wg-quick module: its daemon ends once the tunnel is up, so
# it never applies a changed config and never repairs anything. Here
# wireguard-go stays in the foreground, and launchd restarts the whole thing
# when it dies or the config changes.
#
# It also closes the ports of Ollama (ollama.nix) and Sunshine
# (home-manager/nixbook/sunshine.nix) to everything but the overlay and the
# Mac itself. macOS's own firewall only knows programs, not networks, so this
# is pf.
#
# Log: /var/log/overlay.log    Status: sudo wg show
#                                      sudo pfctl -a com.apple/homelab -s rules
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

  # Ollama, and all of Sunshine's, TCP and UDP
  overlayOnly = "proto { tcp, udp } from any to any port { 11434, 47984:48010 }";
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

      # The system pf.conf evaluates every anchor under com.apple/, in
      # alphabetical order: this one before ipad-share, which lets the iPad
      # reach the Mac. A failure here must not take the tunnel down. A system
      # service that reloads pf drops the rules, hence the loop.
      anchor=com.apple/homelab
      while kill -0 $tunnel 2>/dev/null; do
        if ! pfctl -a "$anchor" -s rules 2>/dev/null | grep -q "on $port "; then
          echo "$(date '+%F %T') loading the firewall rules"
          pfctl -a "$anchor" -f - <<RULES || true
      pass in quick on { lo0, $port } ${overlayOnly}
      block in quick ${overlayOnly}
      RULES
        fi
        if ! pfctl -s info 2>/dev/null | grep -q 'Status: Enabled'; then
          pfctl -E || true
        fi
        sleep 5
      done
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
