# T3 Code with our patches, one build for two hosts: the server on
# dellserver (nixos/dellserver/agent.nix) and the window on nixpad
# (home-manager/nixpad/t3.nix). A new version or patch reaches both, so
# the window always matches the server.
#
# Not in pkgs/default.nix: it needs the flake's inputs. What it returns
# takes the options of nixpkgs' t3code (enableClaude and so on) through
# `override`; those only change the wrapper, not the long build.
{ pkgs, lib, inputs }:
let
  # TEMP(flake-update): t3code from NixOS/nixpkgs#589125 while nixpkgs is
  # behind it. The newer of the two wins, so nixpkgs takes over by itself
  # once a flake update brings 0.1.17 or later. From then on this, the
  # 0.1.17 override below and the input nixpkgs-t3code in flake.nix are
  # unused: delete them.
  t3codePinned = (import inputs.nixpkgs-t3code {
    system = pkgs.stdenv.hostPlatform.system;
    config.allowUnfree = true;
  }).t3code;
  t3codeNewest =
    if lib.versionOlder pkgs.t3code.version t3codePinned.version
    then t3codePinned else pkgs.t3code;
  # TEMP(flake-update): t3code 0.1.17 on top of the pull request's 0.1.16,
  # and only on an older t3code. 0.1.17 opens pull requests whose checks a
  # fine-grained token cannot read (pingdotgg/t3code#22987), so that patch
  # is gone, and the patches below are rebased on it. Its Rust lockfiles
  # are the 0.1.16 ones, so only these two hashes change.
  # TEMP(flake-update): Jira with a scoped API token (see the header of
  # nixos/dellserver/agent.nix). The patch looks up the site's cloud id
  # once and sends the API requests to
  # api.atlassian.com/ex/jira/<cloud id>. Delete it once t3code does that
  # itself.
  # TEMP(flake-update): T3's Jira filters know no status by name and cannot
  # leave out a label. With this patch a search that starts with `jql:` is
  # added to the query as JQL, e.g.
  #   jql: status = "Test" AND (labels IS EMPTY OR labels NOT IN ("X"))
  # TEMP(flake-update): since 0.1.14 the web app refuses a localhost link
  # from a remote environment ("port forwarding isn't available"), although
  # nixpad forwards 4300-4319 itself (home-manager/nixpad/t3-tunnel.nix).
  # With this patch it opens the link as written, as 0.1.12 did. The desktop
  # app does not need it: it forwards the port itself.
  # TEMP(flake-update): a project whose folder is not a repository but
  # holds several lets no agent open a pull request ("cannot tell which
  # one"), and the tools that read one want a host such a project has not.
  # With this patch pull_request_create takes `repository`, the folder's
  # name, and pull_request_read, _update, _respond, _review, _merge,
  # ci_logs and ci_rerun take `url`. pingdotgg/t3code#49929 picks the
  # repository by `head` instead, which fails when several have a branch of
  # that name: once it is merged, keep only what is still needed here.
  # TEMP(flake-update): T3's device hub lists simulators only. With this
  # patch an ssh or local device host also lists the iPhones and iPads it
  # has paired and reaches now (devicectl), so an agent can open one and
  # drive it with agent-device. device_screenshot refuses it, and closing
  # never powers it off. Delete it once t3code lists real iOS devices
  # itself.
  # TEMP(flake-update): the live view of such a device in the panel, and
  # taps from it. On an ssh host T3 starts one more helper on the Mac and
  # sends the stream and input requests for a real device to it. The helper
  # runs the two programs home-manager/nixbook/ios.nix installs and names
  # in T3CODE_IOS_DEVICE_CAPTURE and T3CODE_IOS_DEVICE_INPUT; without them
  # it is not started. Rotate in the panel turns the device with devicectl.
  # There is no keyboard or hardware button. Delete it
  # together with the patch above.
  # TEMP(flake-update): on an ssh host agent-device's daemon gets the folder
  # in T3CODE_AGENT_DEVICE_PATH first on its PATH. home-manager/nixbook/ios.nix
  # puts a wrapper around xcodebuild there, which only the daemon should
  # see. Delete it once agent-device starts its runner on a real device
  # without installing it again, and delete the wrapper with it.
  # The desktop app loads the CSS file named in T3CODE_DESKTOP_USER_CSS and
  # loads it again when it changes: the wallpaper's colours on nixpad
  # (home-manager/nixpad/theme/t3.nix). T3's own themes cannot do this: the
  # app takes them only from a T3 server on the same machine.
  t3codeUnwrapped = t3codeNewest.unwrapped.overrideAttrs (old:
    lib.optionalAttrs (lib.versionOlder old.version "0.1.17") {
      version = "0.1.17";
      src = old.src.override {
        tag = "v0.1.17";
        hash = "sha256-S9Rq49GulW3bryT66IfT1wvAtw5zswnT8JvfPwgxazM=";
      };
      pnpmDeps = old.pnpmDeps.overrideAttrs {
        outputHash = "sha256-/OnlJ15FHNm53qjSpTW5l8007olKp5cAuJ18dk6VAzI=";
      };
    } // {
    patches = (old.patches or [ ]) ++ [
      ./jira-scoped-token.patch
      ./jira-jql-search.patch
      ./localhost-links.patch
      ./pr-multi-repo.patch
      ./real-ios-devices.patch
      ./real-ios-live-view.patch
      ./agent-device-path.patch
      ./desktop-user-css.patch
    ];
  });
in t3codeNewest.override { t3code-unwrapped = t3codeUnwrapped; }
