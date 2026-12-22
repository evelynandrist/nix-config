# Agent workspace: T3 Code with Claude Code, run as the user `agent`.
#
# Reached as https://t3.internal.qwt.ch through nginx on packardserver (LAN
# and VPN only). Nothing else may connect: the port is open for
# packardserver alone. Every browser and phone pairs once, sessions last 30
# days (t3code 0.1.14).
#
# State, all in /home/agent (own btrfs subvolume: kept across reboots, not
# in the backup except where noted):
#   .t3/userdata/   T3's thread database, logs and secrets.
#                   settings.json and keybindings.json are in the nightly
#                   restic backup, nothing else (transcripts are not).
#   .claude/        Claude Code's login and settings. settings.json and
#                   skills/ are in the backup, except skills/synced/
#                   (downloaded by Claude Code).
#   .ssh/id_ed25519 the agent's own key, made by agent-ssh-key on first boot.
#                   Added to Evelyn's GitHub and Bitbucket: it can push
#                   branches to every repo she can reach, but not to
#                   nix-config main (changes only through a pull request,
#                   and merging one needs a GitHub login). It also logs in
#                   to the nixbook as Evelyn (home-manager/nixbook/ssh.nix).
#   repos/          clones.  worktrees/  T3's worktrees (set in T3 settings).
#                   repos/personal-finances and repos/rimon-hub are in
#                   the backup: they have no remote, every other clone can
#                   be fetched again.
#   .config/rimon-stack/
#                   settings and logins for the work stack's local servers,
#                   put there by Evelyn (repos/rimon-hub/stack). In the
#                   backup.
#   .t3/tools/      the headless Chrome behind T3's browser (the agent's
#                   preview_* tools). T3 downloads it itself, pinned by
#                   version and hash, so it only changes with t3code.
#   .t3/userdata/server-browser/profiles/
#                   that browser's cookies. A tab can be taken over from the
#                   T3 app: whatever is signed in to there, the agent has too.
#   .local/share/docker/
#                   images and containers of the agent's own Docker (below).
#                   Not in the backup: images can be pulled again.
#   .local/state/rice-vm/
#                   the nixpad VM's disk and screenshots (`rice-vm`,
#                   home-manager/dellserver/rice-vm.sh). Thrown away on
#                   every start.
#
# Containers: a rootless Docker daemon that runs as `agent`, for the work
# repos (rimon-api's PostgreSQL tests through Testcontainers, building the
# Dockerfiles). A container has the agent's rights and no more. Never the
# system Docker (configuration.nix): the docker group is root without a
# password, and root reads every secret this user is kept away from.
#
# iOS builds on the nixbook: `mac sync`, `mac run nix/build.sh`, `mac clean`
# (home-manager/dellserver/agent.nix). The agent logs in there as Evelyn and
# writes only under ~/t3.
#
# nixpad's look is worked on in a VM of it here (`rice-vm`, skill rice-vm
# in nix-config): the agent has no access to nixpad itself. The VM takes
# 4 GB of RAM and stops with every T3 restart.
#
# Commits are authored as Evelyn, unsigned (home-manager/dellserver/agent.nix).
# No GitHub token that can write to Evelyn's own account may ever be
# readable by this user: setting the test-deploy label and merging a pull
# request each need one. For the same reason GitHub Actions is switched off
# for nix-config and must stay off: a workflow on a pushed branch gets such
# a token (see flake-update.nix).
#
# The one GitHub token it has lets T3 show and open pull requests in the work
# repos: a fine-grained token whose resource owner is the work organisation
# (pull requests read/write; actions, contents and commit statuses
# read). Such a token cannot write outside that organisation, and without
# contents write it cannot merge there either. Evelyn pastes it in the T3
# app under Settings, Source control & issues; T3 keeps it in
# .t3/userdata/secrets/, which is not in the backup. T3 holds one token per
# host, so there is none for her own repos next to it. Never a classic
# token and never a `gh auth login`: both reach every repo Evelyn can,
# nix-config included.
#
# For the work repos on Bitbucket T3 has an Atlassian API token, entered in
# the same place (repository read, pull requests read/write, user and
# workspace read). On Bitbucket merging is part of pull request write, so
# this token can merge: only the agent's instructions keep it from doing so.
#
# For Jira T3 has a second Atlassian API token, with scopes (read:jira-work,
# write:jira-work, read:jira-user), entered in the same place. T3 itself
# sends Jira requests to the site, where only an unscoped token works, and
# that one reaches everything Evelyn's account can, Confluence included.
# The patch below sends them through Atlassian's gateway instead.
#
# T3 restarts with the nightly upgrade; a running turn waits for Resume.
#
# Two timers start threads by themselves, with `t3 thread start`: the weekly
# bump (flake-update.nix) and the check for failed units after the nightly
# upgrade (upgrade-check.nix).
#
# Manage:
#   ssh agent@dellserver
#   sudo systemctl restart t3code;  journalctl -u t3code
#   sudo -u agent claude auth login                       (once)
#   sudo -u agent cat /home/agent/.ssh/id_ed25519.pub     (for GitHub/Bitbucket)
#   sudo -u agent t3 auth pairing create --base-url https://t3.internal.qwt.ch
#   sudo -u agent t3 auth session list|revoke
#   sudo -u agent t3 connect link --publish-only --headless   (once, phone pushes)
#     then restart t3code; check with `t3 connect status`, turn publishing
#     on with `t3 connect publish`. Push notifications work this way.
#     The Android live activity widget does not (yet): the phone app links
#     through its own connection, and T3 signs that link proof only for
#     loopback requests without X-Forwarded-* headers, never through nginx.
#     Turning it on needs T3's managed tunnel or an upstream change.
#
# Connect settings in the web UI do not work: the nixpkgs web client is
# built without Connect's public configuration (the wrapper below only
# fixes the server and CLI). Use the CLI.
#
# Later:
#   - Test-deploying the weekly bump before the merge as the rule. Today
#     only when Evelyn asks for it in the bump's thread.
#   - Restart T3 only when idle, if the nightly restart interrupts real work.
#   - Skills (planning), Azure and database access.
#   - PRs for nix-config from the T3 app: needs a deploy approval that a
#     token cannot give, instead of the test-deploy label.
#   - If Claude turns fail without a user session, switch to a user unit with
#     linger, as upstream does.
{ pkgs, lib, inputs, ... }:
let
  port = 3773;
  uid = 1002;
  home = "/home/agent";
  userdata = "${home}/.t3/userdata";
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
  # TEMP(flake-update): Jira with a scoped API token (see the header). The
  # patch looks up the site's cloud id once and sends the API requests to
  # api.atlassian.com/ex/jira/<cloud id>. Delete it once t3code does that
  # itself.
  # TEMP(flake-update): T3's Jira filters know no status by name and cannot
  # leave out a label. With this patch a search that starts with `jql:` is
  # added to the query as JQL, e.g.
  #   jql: status = "Test" AND (labels IS EMPTY OR labels NOT IN ("X"))
  # TEMP(flake-update): since 0.1.14 the web app refuses a localhost link
  # from a remote environment ("port forwarding isn't available"), although
  # nixpad forwards 4300-4319 itself (home-manager/nixpad/t3-tunnel.nix).
  # With this patch it opens the link as written, as 0.1.12 did.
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
      ./t3code-jira-scoped-token.patch
      ./t3code-jira-jql-search.patch
      ./t3code-localhost-links.patch
      ./t3code-pr-multi-repo.patch
      ./t3code-real-ios-devices.patch
      ./t3code-real-ios-live-view.patch
      ./t3code-agent-device-path.patch
    ];
  });
  t3codeBase = t3codeNewest.override {
    t3code-unwrapped = t3codeUnwrapped;
    enableClaude = true;
    enableCodex = false;
    # T3 talks to GitHub itself with the token from its settings (see the
    # header) and does not need gh. Left out so that nobody logs gh in
    # through the browser, which would hand over Evelyn's whole account.
    enableGitHub = false;
  };
  # The nixpkgs build lacks T3 Connect's public configuration, which
  # upstream bakes into its releases; without it `t3 connect` does not exist
  # and nothing is pushed to the phone. The values are public by design
  # (Clerk publishable key, OAuth client id), copied from the official
  # linux-x64 release (checked for v0.1.17). Check them again when t3code
  # is updated.
  t3code = pkgs.symlinkJoin {
    name = "t3code-connect-${t3codeBase.version}";
    paths = [ t3codeBase ];
    nativeBuildInputs = [ pkgs.makeBinaryWrapper ];
    postBuild = ''
      wrapProgram $out/bin/t3 \
        --set-default T3CODE_RELAY_URL https://relay.t3.codes \
        --set-default T3CODE_CLERK_PUBLISHABLE_KEY pk_live_Y2xlcmsudDMuY29kZXMk \
        --set-default T3CODE_CLERK_CLI_OAUTH_CLIENT_ID hzxSgY2cH10sDU2r
    '';
  };

  # nixpad's tunnel key (home-manager/nixpad/t3-tunnel.nix): no shell, no
  # agent forwarding, only these ports on localhost.
  tunnelPorts = import ./t3-tunnel-ports.nix;
  tunnelKey = lib.concatStringsSep "," ([ "restrict" "port-forwarding" ]
    ++ map (p: ''permitopen="localhost:${toString p}"'')
      (lib.range tunnelPorts.first tunnelPorts.last))
    + " ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIFtSFnFms6gf/c3s4ksziPDpKD27AG2FcKzfCyzC5Z4V t3-tunnel";
in {
  # The user itself, its key on the other hosts and its sudo rules:
  # ../common/agent-access.nix
  users.users.agent = {
    inherit home uid;
    shell = pkgs.zsh;
    # starts the user's Docker daemon at boot, without a login
    linger = true;
    openssh.authorizedKeys.keys = [
      "sk-ssh-ed25519@openssh.com AAAAGnNrLXNzaC1lZDI1NTE5QG9wZW5zc2guY29tAAAAIOmZZyhqDHkirDFXCoT9sw008Mj0GwlD9qv9M51MONQKAAAAC3NzaDp5dWJpa2V5 yubikey-main"
      tunnelKey
    ];
    # claude-code too: t3code puts it only on its own wrapper's PATH, and
    # `claude auth login` is run in a shell
    packages = [ t3code pkgs.claude-code ];
  };

  # The login of Evelyn's Actual Budget server (nixserver/actual-budget.nix),
  # for the MCP server in repos/personal-finances. The one secret this user
  # can read: Actual has no narrower login, so only that MCP server's
  # read-only switch keeps a session from writing to the budget.
  sops.secrets."actual_mcp/server_password".owner = "agent";

  # A user unit for every user with a session, which only `agent` has from
  # boot. setSocketVariable stays off: it would point Evelyn's `docker` at
  # a daemon of her own instead of telling her to use sudo.
  virtualisation.docker.rootless.enable = true;

  home-manager.users.agent = import ../../home-manager/dellserver/agent.nix;

  # The agent pushes without anyone answering a host key prompt.
  programs.ssh.knownHosts = {
    "github.com".publicKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIOMqqnkVzrm0SdG6UOoqKLsabgH5C9okWi0dh2l9GKJl";
    "bitbucket.org".publicKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIIazEu89wgQZ4bqs3d63QSMzYVa0MuJ2e2gKTKqu+UUO";
    # the name Bitbucket is moving ssh to; same key
    "ssh.bitbucket.org".publicKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIIazEu89wgQZ4bqs3d63QSMzYVa0MuJ2e2gKTKqu+UUO";
    "gitlab.com".publicKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIAfuCHKVTjquxvt6CM6tdG4SLp1Btn/nOeHHE5UOzRdf";
    # for test deploys (../common/agent-access.nix)
    "packardserver".publicKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIC+DM5/muda4czqL7luaLqVfuS67fb9sYZiw6bXbHp+V";
    "nixserver.qwt.ch".publicKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAINeSBKfQ3vO2GZbGQFMzFC5G5HVf2D5E04eQmkaoPgUs";
    "cranium".publicKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIDDDeyIdgE+Hu3kqu3vLosZnyVtB2Qe6PXozu4IjDfKW";
    "precisionserver".publicKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIL9lRd+845DWrgJKOjtYGTSjP551LeQDeEpIKXnmMIiL";
    # iOS builds (`mac`, home-manager/dellserver/agent.nix)
    "nixbook.internal.qwt.ch".publicKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIN9UeWoyTfsPkpgv8dyCF5icOLdac7+I528tlLxQkCkp";
  };

  systemd.services.agent-ssh-key = {
    description = "Make the agent's ssh key if it has none";
    wantedBy = [ "multi-user.target" ];
    path = [ pkgs.openssh ];
    serviceConfig = {
      Type = "oneshot";
      RemainAfterExit = true;
      User = "agent";
      Group = "agent";
    };
    script = ''
      if [ ! -e ${home}/.ssh/id_ed25519 ]; then
        mkdir -p -m 700 ${home}/.ssh
        ssh-keygen -t ed25519 -N "" -C agent@dellserver -f ${home}/.ssh/id_ed25519
      fi
    '';
  };

  # A system service, not a user unit: without XDG_RUNTIME_DIR T3 does not
  # wrap agents in systemd-run --user scopes, which fail silently without a
  # user session.
  systemd.services.t3code = {
    description = "T3 Code server";
    wantedBy = [ "multi-user.target" ];
    after = [ "network-online.target" "agent-ssh-key.service" ];
    wants = [ "network-online.target" "agent-ssh-key.service" ];
    # nix, ssh, rsync and sudo for the agent's tools. npm because T3
    # installs agent-device with it at the first device_open.
    path = [ "/run/wrappers" "/run/current-system/sw" pkgs.nodejs ];
    environment = {
      HOME = home;
      # T3's terminal; systemd does not set SHELL for system services
      SHELL = "${pkgs.zsh}/bin/zsh";
      # The agents' own commands run in bash. In zsh a glob that matches
      # nothing (grep --include=*.cs) skips the whole command and the line
      # still exits 0: 377 silently wrong results in 171 threads of a month.
      CLAUDE_CODE_SHELL = "${pkgs.bashInteractive}/bin/bash";
      T3CODE_TELEMETRY_ENABLED = "false";
      # The agent's own Docker. Only this variable: with XDG_RUNTIME_DIR
      # T3 would wrap agents in scopes again (see above).
      DOCKER_HOST = "unix:///run/user/${toString uid}/docker.sock";
    };
    serviceConfig = {
      User = "agent";
      Group = "agent";
      WorkingDirectory = home;
      ExecStart = "${t3code}/bin/t3 serve --host 0.0.0.0 --port ${toString port}";
      Restart = "on-failure";
      # A ceiling for T3 and everything the agents start. On 2026-12-21 one
      # agent's script grew to 12 GB of the machine's 15. The kernel kills
      # only when memory and the 24 GB of swap are both full, so instead the
      # script pushed every other process out to the swap file: ssh and the
      # console waited on the disk for each page and only the power button
      # was left. With the ceiling the kernel kills the largest process in
      # this service as soon as the service passes it. 13 GB leaves 2 GB to
      # everything else, which uses about 1 GB.
      MemoryMax = "13G";
      # Without this the service would swap its way past the ceiling.
      MemorySwapMax = "1G";
      # Only that process dies. The default (stop) ends T3 and every agent
      # with it after any such kill.
      OOMPolicy = "continue";
    };
  };

  # T3's browser: its Chrome is a plain Linux binary and finds these through
  # nix-ld (`t3 browser setup`, which the journal suggests, only knows apt).
  # Chrome's own sandbox works as it is; never set
  # T3CODE_SERVER_BROWSER_SANDBOX=0.
  programs.nix-ld.libraries = with pkgs; [
    glib nspr nss at-spi2-core dbus expat alsa-lib libgbm libxkbcommon
    libx11 libxcb libxcomposite libxdamage libxext libxfixes libxrandr
  ];
  # Without fonts every page renders in one fallback face.
  fonts.enableDefaultPackages = true;

  # The settings files, the skills written by hand, the two folders in
  # repos/ without a remote and what Evelyn put into .config/rimon-stack by
  # hand. Listed only when they exist: a missing path makes restic fail the
  # whole run.
  services.restic.backups.cranium.dynamicFilesFrom = ''
    for f in ${userdata}/settings.json ${userdata}/keybindings.json ${home}/.claude/settings.json ${home}/.claude/skills/* ${home}/repos/personal-finances ${home}/repos/rimon-hub ${home}/.config/rimon-stack; do
      case "$f" in */synced) continue ;; esac
      [ -e "$f" ] && echo "$f"
    done
    true
  '';

  # allowedTCPPorts cannot restrict by source, as in paperless.nix. T3
  # itself, and the dev servers that nginx on packardserver serves: 3000 to
  # 3002 as rimon, rimon2 and rimon3.internal.qwt.ch, 3010 to 3012 as their
  # -api and 3020 to 3022 as their -walter names.
  networking.firewall.extraCommands = lib.concatMapStrings (p: ''
    iptables -A nixos-fw -p tcp -s packardserver.internal.qwt.ch --dport ${toString p} -j nixos-fw-accept
  '') [ port 3000 3001 3002 3010 3011 3012 3020 3021 3022 ];
}
