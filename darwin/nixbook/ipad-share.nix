# Internet for the dock's iPad over its USB cable. There is no Wi-Fi in the
# basement, and Apple's Internet Sharing cannot be switched on from the
# command line on macOS 26.
#
# The daemon checks every 5 seconds and repairs what is missing. A replugged
# iPad, a new network adapter, a changed DNS record or a system service that
# reloads pf need nothing else.
#
# The iPad belongs to the company, so it reaches the internet but nothing
# private except nginx on packardserver (the rimon* sites) and the router's
# DNS. The address of packardserver comes from the DNS the iPad uses, and the
# NAT follows the Mac's own route to it, so it works on the plain network and
# through a WireGuard tunnel alike.
#
# Log: /var/log/ipad-share.log
{ lib, pkgs, ... }:
let
  net = "192.168.2";
  dns = "192.168.1.1";
  front = "packardserver.internal.qwt.ch";

  bootpdConfig = pkgs.writeText "ipad-share-bootpd.plist" (lib.generators.toPlist { escape = true; } {
    bootp_enabled = false;
    # The daemon limits bootpd to the iPad's port with -i.
    dhcp_enabled = true;
    Subnets = [{
      name = "ipad-usb";
      net_address = "${net}.0";
      net_mask = "255.255.255.0";
      net_range = [ "${net}.2" "${net}.20" ];
      allocate = true;
      lease_max = 3600;
      dhcp_router = "${net}.1";
      dhcp_domain_name_server = [ dns ];
    }];
  });
in {
  launchd.daemons.ipad-share = {
    script = ''
      # The system pf.conf evaluates every anchor under com.apple/.
      anchor=com.apple/ipad-share
      port="" bootpd="" token="" front="" loaded=""

      # The iPad brings two network ports. macOS marks the one it keeps for
      # itself as hidden, the other one is for sharing.
      ipad_port() {
        ioreg -w0 -r -n iPad -l | awk '
          /<class AppleUSBNCMData/ { hidden = 0 }
          /"HiddenInterface" = Yes/ { hidden = 1 }
          /"BSD Name"/ && !hidden { gsub(/"/, "", $NF); print $NF; exit }'
      }

      stop_bootpd() {
        if [ -n "$bootpd" ]; then
          kill "$bootpd" 2>/dev/null
          wait "$bootpd" 2>/dev/null
          bootpd=
        fi
      }

      rules() {
        for target in default ${dns} $front; do
          route -n get "$target" 2>/dev/null | awk '/interface:/ { print $2 }'
        done | sort -u | while read -r out; do
          echo "nat on $out inet from ${net}.0/24 to any -> ($out)"
        done
        echo "pass in quick on $port inet proto { tcp, udp } from any to ${dns} port 53"
        if [ -n "$front" ]; then
          echo "pass in quick on $port inet proto tcp from any to $front port 443"
        fi
        echo "pass in quick on $port inet from any to ${net}.1"
        echo "block in quick on $port inet from any to { 10.0.0.0/8, 100.64.0.0/10, 172.16.0.0/12, 192.168.0.0/16 }"
      }

      cleanup() {
        sysctl -w net.inet.ip.forwarding=0
        stop_bootpd
        pfctl -a "$anchor" -F all
        [ -n "$token" ] && pfctl -X "$token"
        [ -n "$port" ] && ifconfig "$port" inet ${net}.1 -alias
        exit 0
      }
      trap cleanup TERM INT

      while true; do
        found=$(ipad_port)
        if [ -n "$found" ]; then
          if [ "$found" != "$port" ]; then
            echo "$(date '+%F %T') iPad on $found"
            stop_bootpd
            port=$found
          fi

          # A failed lookup keeps the last address.
          answer=$(dig +short +time=1 +tries=1 ${front} @${dns} | grep -E '^[0-9.]+$' | head -1)
          front=''${answer:-$front}

          wanted=$(rules)
          if [ "$wanted" != "$loaded" ] || ! pfctl -a "$anchor" -s rules 2>/dev/null | grep -q block; then
            echo "$(date '+%F %T') loading rules:"
            echo "$wanted"
            if echo "$wanted" | pfctl -a "$anchor" -f -; then
              loaded=$wanted
            else
              loaded=
            fi
          fi
          if ! pfctl -s info 2>/dev/null | grep -q 'Status: Enabled'; then
            token=$(pfctl -E 2>&1 | awk '/Token/ { print $3 }')
          fi

          # Forwarding comes last: nothing passes before the rules are in.
          if [ -n "$loaded" ] && [ "$(sysctl -n net.inet.ip.forwarding)" != 1 ]; then
            sysctl -w net.inet.ip.forwarding=1
          fi

          # A replugged iPad is a new port to bootpd, even under the old name.
          if ! ifconfig "$port" | grep -q 'inet ${net}\.1 '; then
            stop_bootpd
            ifconfig "$port" inet ${net}.1 netmask 255.255.255.0 alias
          fi
          if [ -z "$bootpd" ] || ! kill -0 "$bootpd" 2>/dev/null; then
            /usr/libexec/bootpd -D -d -f ${bootpdConfig} -i "$port" &
            bootpd=$!
          fi
        fi
        sleep 5
      done
    '';
    # The script is written for the tools of macOS.
    path = [ "/usr/bin" "/bin" "/usr/sbin" "/sbin" ];
    serviceConfig = {
      RunAtLoad = true;
      KeepAlive = true;
      StandardOutPath = "/var/log/ipad-share.log";
      StandardErrorPath = "/var/log/ipad-share.log";
    };
  };
}
