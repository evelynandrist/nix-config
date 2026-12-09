{ config, lib, pkgs, ... }:
let
  passwordFile = "${config.userConfig.secretsDir}/nixbook/build_keychain_password";

  # Code signing over ssh needs an unlocked keychain, which usually requires a GUI prompt.
  # Create a build keychain and store its password in sops (we don't want the macOS account
  # password in sops).
  ios-keychain = pkgs.writeShellApplication {
    name = "ios-keychain";
    text = ''
      set -euo pipefail

      KEYCHAIN="''${IOS_KEYCHAIN:-build.keychain}"
      PW_FILE="${passwordFile}"

      pw() {
        if [ ! -r "$PW_FILE" ]; then
          echo "ios-keychain: cannot read $PW_FILE" >&2
          echo "  (sops secret not materialised — check nix-config README)" >&2
          exit 1
        fi
        cat "$PW_FILE"
      }

      case "''${1:-}" in
        unlock)
          security unlock-keychain -p "$(pw)" "$KEYCHAIN"
          ;;

        create)
          # One-time setup. Takes the exported .p12 as its argument.
          p12="''${2:?usage: ios-keychain create <cert.p12>}"
          PW="$(pw)"

          # A failed import still leaves the keychain created, so the obvious
          # retry dies with "A keychain with the same name already exists" and
          # the half-built keychain is useless either way. Say so, rather than
          # letting security's message imply the setup already succeeded.
          if security show-keychain-info "$KEYCHAIN" >/dev/null 2>&1; then
            echo "ios-keychain: $KEYCHAIN already exists." >&2
            echo "  If a previous 'create' failed part way, discard it first:" >&2
            echo "    ios-keychain delete" >&2
            exit 1
          fi

          # Read the .p12 export passphrase here rather than letting `security`
          # ask for it. Without -P it opens a GUI dialog, which over ssh fails as
          # "SecKeychainItemImport: User interaction is not allowed" — the very
          # situation this keychain exists to avoid. Terminal input is fine; it
          # is the Security framework's own prompt that needs a window server.
          # An empty answer is valid and passes -P "" — an unprotected .p12
          # imports fine, it just must not be left to prompt.
          printf 'passphrase for %s: ' "$(basename "$p12")" >&2
          read -rs P12_PW
          printf '\n' >&2

          security create-keychain -p "$PW" "$KEYCHAIN"
          # create-keychain leaves the keychain unlocked, but be explicit: an
          # import into a locked keychain fails the same opaque way.
          security unlock-keychain -p "$PW" "$KEYCHAIN"
          security import "$p12" -k "$KEYCHAIN" -P "$P12_PW" \
            -T /usr/bin/codesign -T /usr/bin/security
          security list-keychains -d user -s "$KEYCHAIN" login.keychain-db
	  # without this codesign will still raise a GUI prompt even against an unlocked keychain
          security set-key-partition-list -S apple-tool:,apple: -k "$PW" "$KEYCHAIN"
          # No -t: disable the auto-relock timeout.
          security set-keychain-settings "$KEYCHAIN"
          ;;

        delete)
          # Only ever removes the dedicated build keychain, never login.keychain:
          # KEYCHAIN defaults to build.keychain and the signing identity is
          # re-importable from the .p12, so nothing unrecoverable is lost.
          security delete-keychain "$KEYCHAIN"
          echo "ios-keychain: removed $KEYCHAIN" >&2
          ;;

        status)
          security show-keychain-info "$KEYCHAIN"
          ;;

        *)
          echo "usage: ios-keychain unlock|create <cert.p12>|delete|status" >&2
          exit 1
          ;;
      esac
    '';
  };

  # The two programs T3's Device panel needs for a real iPad (see
  # nixos/dellserver/t3code-real-ios-live-view.patch). Both talk to the
  # device over Xcode's private CoreDevice connection and need Xcode 27 and
  # iOS 27. Pinned here by hash, so nothing is fetched from npm at runtime.
  #
  # The screen as H.264, the one codec T3's panel decodes. Simlock ships
  # this program prebuilt only; it reads the screen and sends no input.
  simlock-device-capture = pkgs.runCommand "simlock-device-capture-0.10.0" {
    src = pkgs.fetchurl {
      url = "https://registry.npmjs.org/simlock/-/simlock-0.10.0.tgz";
      hash = "sha256-8MXVaVGjxOJ/KmhSJ5y1m6tW9eVIFRoaPDO7F/GOX3I=";
    };
  } ''
    tar -xzf $src package/dist/bin/simlock-device-capture
    install -Dm755 package/dist/bin/simlock-device-capture $out/bin/simlock-device-capture
  '';

  # Touches, as a Node addon built from source. The patch takes out its
  # telemetry and adds one call that returns the interface orientation,
  # which T3 needs to turn the picture and the touches. Its own video is
  # HEVC, which the panel cannot decode, so only its input is used.
  ios-mirror = pkgs.rustPlatform.buildRustPackage {
    pname = "ios-mirror";
    version = "0-unstable-2026-10-28";
    src = pkgs.fetchFromGitHub {
      owner = "callstackincubator";
      repo = "mobile-dev";
      rev = "7ea9a42c713117464a36c2f4ebde424b13059bb7";
      hash = "sha256-J4hMJEUrDqMuI49aVoz6uMlrQLI1EDivgw/EP+etTKc=";
    };
    sourceRoot = "source/packages/native/ios-mirror";
    cargoPatches = [ ./ios-mirror.patch ];
    cargoHash = "sha256-vOd55KKYpvatcYEMiSf2SXJY4TWExMp0OoD75vwUtKA=";
    doCheck = false;
    dontStrip = true;
    installPhase = ''
      runHook preInstall
      install -Dm755 target/*/release/libmobile_dev_ios_mirror.dylib $out/lib/ios-mirror.node
      runHook postInstall
    '';
  };

  # agent-device calls xcodebuild by name. This one changes a single call,
  # the start of agent-device's runner on a real device, and hands every
  # other one to the real xcodebuild. The file says why. It is not in
  # home.packages: only agent-device's daemon finds it, see below.
  agent-device-xcodebuild = pkgs.writeScriptBin "xcodebuild"
    (builtins.readFile ./agent-device-xcodebuild.sh);
in
{
  # T3 on dellserver drives the iPads here through agent-device, which signs
  # its XCTest runner for a real device with this team. sessionVariables
  # reach the non-login ssh shell T3 starts it from. The id is public: it is
  # in the signature of every app the team ships.
  home.sessionVariables.AGENT_DEVICE_IOS_TEAM_ID = "8JRVL3S6KF";

  # Where T3's helper on this Mac finds the two programs above. Without
  # them the panel shows no live view of a real device.
  home.sessionVariables.T3CODE_IOS_DEVICE_CAPTURE = "${simlock-device-capture}/bin/simlock-device-capture";
  home.sessionVariables.T3CODE_IOS_DEVICE_INPUT = "${ios-mirror}/lib/ios-mirror.node";

  # T3 puts this folder first on PATH for agent-device's daemon and for
  # nothing else (nixos/dellserver/t3code-agent-device-path.patch), so
  # every other xcodebuild call on this Mac stays Apple's.
  home.sessionVariables.T3CODE_AGENT_DEVICE_PATH = "${agent-device-xcodebuild}/bin";

  home.packages = with pkgs; [
    ios-keychain

    xcbeautify
    ios-deploy
    libimobiledevice
    xcodes

    # creates the buildServer.json needed for the LSP on darwin
    xcode-build-server

    # macOS ships rsync 2.6.9 from 2006; `ios sync` needs a modern one on both
    # ends for the -ain dry-run output it parses.
    rsync
  ];
}
