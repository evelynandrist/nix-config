#!/usr/bin/env bash
#
# Makes the WireGuard keys of the overlay (nixos/common/overlay.nix). Run it
# on nixpad, in a checkout of this repo:
#
#   ./overlay-keys.sh            keys for every member that has none yet
#   ./overlay-keys.sh phone ...  new keys for these, the old ones stop working
#
# A machine's private key goes, encrypted, to secrets/overlay/<host>.yaml.
# The phone and the iPad get theirs as a QR code in the terminal and it is
# kept nowhere: a lost one is replaced with a new key.
# All public keys go to nixos/common/overlay-keys.json. Commit both.
set -euo pipefail
cd "$(dirname "$0")"

if [ -z "${IN_OVERLAY_KEYS:-}" ]; then
  IN_OVERLAY_KEYS=1 exec nix shell nixpkgs#{wireguard-tools,qrencode,jq,sops} -c "./$(basename "$0")" "$@"
fi

public=nixos/common/overlay-keys.json
[ -e "$public" ] || echo '{}' > "$public"

config=$(nix eval --json --file nixos/common/machines.nix)
members=$(jq '.machines | with_entries(select(.value.overlay))' <<<"$config")
setting() { jq -r --arg n "$1" '.overlay[$n]' <<<"$config"; }

if [ $# -eq 0 ]; then
  mapfile -t names < <(jq -r --slurpfile have "$public" \
    'keys[] | select($have[0][.] == null)' <<<"$members")
else
  names=("$@")
fi

# first the machines: the QR codes need the hub's key
mobile=()
for name in "${names[@]}"; do
  if ! jq -e --arg n "$name" 'has($n)' <<<"$members" >/dev/null; then
    echo "$name is not in nixos/common/machines.nix" >&2
    exit 1
  fi
  case "$name" in phone | ipad) mobile+=("$name"); continue ;; esac

  key=$(wg genkey)
  mkdir -p secrets/overlay
  file=secrets/overlay/$name.yaml
  printf 'private_key: %s\n' "$key" \
    | sops encrypt --filename-override "$file" --input-type yaml --output-type yaml /dev/stdin > "$file.new"
  mv "$file.new" "$file"
  new=$(jq --arg n "$name" --arg k "$(wg pubkey <<<"$key")" '.[$n] = $k' "$public")
  printf '%s\n' "$new" > "$public"
  echo "$name: done"
done

for name in "${mobile[@]}"; do
  key=$(wg genkey)
  # DNS: the resolvers of some networks (every Fritzbox) drop answers with
  # private addresses, which is what the internal names have.
  qrencode -t ansiutf8 <<CONF
[Interface]
PrivateKey = $key
Address = $(jq -r --arg n "$name" '.[$n].overlay' <<<"$members")/32
DNS = 1.1.1.1

[Peer]
PublicKey = $(jq -r --arg n "$(setting hub)" '.[$n]' "$public")
AllowedIPs = $(setting range)
Endpoint = $(setting entry):$(setting port)
CONF
  new=$(jq --arg n "$name" --arg k "$(wg pubkey <<<"$key")" '.[$n] = $k' "$public")
  printf '%s\n' "$new" > "$public"
  read -rp "$name: scan this in the WireGuard app, then press Enter. "
  clear || true
done
echo "Now commit secrets/overlay and $public."
