# The agent user on dellserver (nixos/dellserver/agent.nix). Not based on
# ../common/home.nix: that one signs commits with Evelyn's gpg key and logs
# gh in, neither of which the agent may have. Only the zsh setup is shared,
# so T3's terminal looks like Evelyn's.
{ pkgs, ... }:
let
  tunnelPorts = import ../../nixos/dellserver/t3-tunnel-ports.nix;

  # `mac` — build on the nixbook from a git worktree on dellserver.
  #
  # The agent logs in to the Mac as Evelyn (home-manager/nixbook/ssh.nix), so
  # the rules below are what keeps it out of her own repo folders there:
  # everything it writes is under ~/t3/<repo>/<branch>. Her folders may be
  # read (symlink videos, copy the extracted SDK from them), never written.
  #
  # Code travels by git, not rsync: ~/t3/<repo>/<branch> is a real repo that
  # the agent pushes to (updateInstead updates its files) and fetches results
  # and tags back from. Scripts there see the real commit, as reframe needs.
  # The Mac cannot reach GitHub; dellserver does that. No LFS: LFS files stay
  # pointer files on the Mac.
  mac = pkgs.writeShellApplication {
    name = "mac";
    runtimeInputs = with pkgs; [ openssh git coreutils ];
    text = ''
      set -euo pipefail

      HOST=nixbook
      BASE=t3

      # Names become paths on the Mac: allow nothing that could leave ~/t3.
      check_name() {
        case "$1" in
          ""|.|..|*[!A-Za-z0-9._-]*)
            echo "mac: bad name '$1'" >&2; exit 1 ;;
        esac
      }

      # Sets BRANCH and DIR=t3/<repo>/<branch> for the worktree we are in.
      # A slash in the branch name becomes a dash in DIR, so feat/x and feat-x
      # share one folder; the HEAD check in sync catches that.
      resolve() {
        git rev-parse --git-dir >/dev/null 2>&1 \
          || { echo "mac: not in a git repository" >&2; exit 1; }
        local common repo name
        common="$(git rev-parse --path-format=absolute --git-common-dir)"
        repo="$(basename "$(dirname "$common")")"
        BRANCH="$(git symbolic-ref --short -q HEAD \
          || basename "$(git rev-parse --show-toplevel)")"
        name="''${BRANCH//\//-}"
        check_name "$repo"; check_name "$name"
        DIR="$BASE/$repo/$name"
      }

      remote() {
        # shellcheck disable=SC2029
        ssh "$HOST" "$@"
      }

      case "''${1:-}" in
        sync)
          shift
          force=""
          [ "''${1:-}" = "-f" ] && force="+"
          resolve
          b="$(printf '%q' "$BRANCH")"
          # Every time, so an older folder gets the settings too. Signing is
          # off here only: Evelyn's key needs a YubiKey touch.
          remote "mkdir -p ~/$DIR && cd ~/$DIR \
            && { [ -d .git ] || git init -q -b $b; } \
            && git config receive.denyCurrentBranch updateInstead \
            && git config commit.gpgsign false \
            && git config tag.gpgsign false"
          git push -q --no-verify "$HOST:$DIR" "''${force}HEAD:refs/heads/$BRANCH"
          here="$(git rev-parse HEAD)"
          there="$(remote "git -C ~/$DIR rev-parse HEAD")"
          if [ "$here" != "$there" ]; then
            echo "mac: $HOST:~/$DIR is at $there, not $here." >&2
            echo "     Another branch with the same folder name? mac clean, then sync." >&2
            exit 1
          fi
          echo "$HOST:~/$DIR at $(git rev-parse --short HEAD)"
          ;;
        fetch)
          resolve
          git pull --ff-only --tags "$HOST:$DIR" "$BRANCH"
          ;;
        run)
          shift
          resolve
          [ "$#" -gt 0 ] || { echo "usage: mac run <command> [args]" >&2; exit 1; }
          # each argument reaches the Mac as one word
          cmd="$(printf '%q ' "$@")"
          remote "cd ~/$DIR && if [ -e flake.nix ]; then exec nix develop -c $cmd; else exec $cmd; fi"
          ;;
        ls)
          remote "cd ~/$BASE 2>/dev/null && find . -mindepth 2 -maxdepth 2 -type d | sed 's|^\./||' | sort || true"
          ;;
        clean)
          shift
          if [ "$#" -eq 0 ]; then
            resolve
          else
            arg="''${1%/}"
            case "$arg" in */*) ;; *) echo "usage: mac clean [repo/branch]" >&2; exit 1 ;; esac
            repo="''${arg%%/*}"; name="''${arg#*/}"
            check_name "$repo"; check_name "$name"
            DIR="$BASE/$repo/$name"
          fi
          # only the rmdir may fail: other branches may still be there
          remote "rm -rf ~/$DIR && { rmdir ~/''${DIR%/*} 2>/dev/null || true; }"
          echo "removed $HOST:~/$DIR"
          ;;
        *)
          cat >&2 <<'EOF'
      mac — build on the nixbook from a git worktree on dellserver

        mac sync [-f]         push this branch to ~/t3/<repo>/<branch> on the
                              Mac, a repo whose files follow the push. Only
                              commits travel: commit first. -f after an amend
                              or rebase.
        mac fetch             bring commits and tags made there back here
        mac run <command> [args]
                              run a command there, in the dev shell when the
                              repo has a flake.nix: mac run build. Arguments
                              arrive as given; for shell syntax use
                              mac run sh -c 'a && b'
        mac ls                list all agent folders on the Mac
        mac clean [repo/branch]
                              remove a folder (default: this branch's)

      A tracked file changed on the Mac (pod install, Xcode) blocks the next
      sync and reframe --run: mac run git checkout -- .

      LFS files arrive as pointers. docking-station-ios-app and walter-coach:
      copy the extracted SDK from Evelyn's Dock checkout, then bootstrap
      skips the zip:
        mac run sh -c '/bin/cp -c -R ~/repos/docking-station-ios-app/insta360-camera-x4-ios-sdk/iOS_v1.10.4 insta360-camera-x4-ios-sdk/'

      reframe: pass --no-open, reach videos through a symlink inside the
      folder (results land beside the input), commit the caches there, then
      mac fetch.

      Only ~/t3 on the Mac is the agent's. Evelyn's own repo folders there
      may be read, never written to.
      EOF
          exit 1
          ;;
      esac
    '';
  };

  # `rice-vm` — nixpad as a VM, to work on its look (rice-vm.sh says how).
  riceVm = pkgs.writeShellApplication {
    name = "rice-vm";
    runtimeInputs = with pkgs; [
      openssh git coreutils procps util-linux gawk findutils
      imagemagick python3 socat
    ];
    runtimeEnv = {
      NOVNC = "${pkgs.novnc}/share/webapps/novnc";
      # run inside the VM, which shares this store
      GRIM = "${pkgs.grim}/bin/grim";
    };
    text = builtins.readFile ./rice-vm.sh;
  };

  # `serve` — servers that outlive an agent's turn, as systemd user units
  # (serve.sh says why).
  serve = pkgs.writeShellApplication {
    name = "serve";
    runtimeInputs = with pkgs; [ systemd iproute2 git coreutils gnused gnugrep ];
    text = builtins.readFile ./serve.sh;
  };
in {
  imports = [ ../common/zsh.nix ];

  home.username = "agent";
  home.homeDirectory = "/home/agent";
  home.stateVersion = "26.11";

  # jq: reading GitHub API replies (.claude/skills/deploy). The rest are
  # tools agents reached for and found missing: python3 in 193 threads of a
  # month, then strings, ffprobe, unzip, sqlite3.
  home.packages = [
    mac riceVm serve pkgs.jq
    (pkgs.python3.withPackages (ps: [ ps.numpy ]))
    pkgs.binutils pkgs.ffmpeg pkgs.unzip pkgs.sqlite
  ];

  # Agents' commands run in bash (CLAUDE_CODE_SHELL, nixos/dellserver/agent.nix).
  # Claude Code copies the functions of ~/.bashrc into every command, but only
  # those above its interactive guard: bashrcExtra, not initExtra.
  # -A leaves out pgrep's own ancestors. Without it, `pgrep -f X` and
  # `pkill -f X` match the agent's own shell, whose command line holds X:
  # checks always said "running", waits never ended, pkill killed itself.
  programs.bash = {
    enable = true;
    bashrcExtra = ''
      pgrep() { command pgrep -A "$@"; }
      pkill() { command pkill -A "$@"; }
    '';
  };

  # Read by every Claude session of this user, in every repo. Only what a
  # session cannot see for itself and would otherwise learn by failing;
  # repo rules belong in that repo's CLAUDE.md.
  home.file.".claude/CLAUDE.md".text = ''
    # The agent on dellserver

    - T3 has tokens for the work repos only, on GitHub and on Bitbucket: open
      pull requests there yourself with T3's pull request tools, and never
      merge one. There is no gh.
    - For nix-config and Evelyn's own repos there is no login: push the branch
      and give Evelyn the link that opens the pull request filled in:
      https://github.com/<owner>/<repo>/compare/<base>...<branch>?quick_pull=1&title=<title>&body=<body>
      Encode title and body with `jq -rn --arg s "<text>" '$s|@uri'`, never by
      hand. Write them above the link as plain text too: the phone app ignores
      the link.
    - A pull request body says why, where the diff does not show it. Apply
      the skill `unslop` to it. No headings, test plan or footer.
    - No sudo password. If something needs root or a secret, give Evelyn the
      exact command.
    - iOS and macOS builds run on the Mac: `mac` prints the help. Only `~/t3`
      there is yours.
    - Run a dev server Evelyn should open with `serve` (it prints the help),
      on a free port from ${toString tunnelPorts.first} to ${toString tunnelPorts.last}: her laptop forwards those, so
      she opens http://localhost:<port>. Other ports do not reach her. A
      server you start yourself, even with `setsid` or `nohup`, dies with your
      turn or after 2 h. Stop it with `serve stop` when its work is done.
    - A tool that is missing: `nix shell nixpkgs#<package> -c <command>`.
    - `pgrep` and `pkill` here add `-A`, so they skip your own shell. On other
      hosts, add `-A` yourself.
    - Wait for a job's exit, not for a process name or a guessed text: run the
      job itself in the background, or wait on its PID or an exit-code file.
      Give a poll on UI or log text a deadline, then look.
    - On precisionserver, `~/bulk` is a second, slightly slower SSD with
      about 475 GB, for large files that aren't used much (datasets,
      archives, old build output). Builds, repos and anything that runs
      belong in `~`.
    - The logins for the music stack are in `/run/secrets/music/`: Navidrome
      (user `agent`), Lidarr, slskd. Never print them. Before using them,
      read the rules in
      `~/repos/personal-sidequests/2026-12-28_spotify-to-navidrome/README.md`.
  '';

  programs.git = {
    enable = true;
    settings.user = {
      email = "evelyn@andrist.dev";
      name = "Evelyn Andrist";
    };
    # the agent has no signing key; main is protected by requiring a pull
    # request, not by signatures
    signing.signByDefault = false;
  };

  programs.ssh = {
    enable = true;
    enableDefaultConfig = false;
    settings.nixbook = {
      HostName = "nixbook.internal.qwt.ch";
      User = "evelyn";
      # one login for sync and the build that follows
      ControlMaster = "auto";
      ControlPath = "~/.ssh/cm-%r@%h:%p";
      ControlPersist = "10m";
      # keep a build alive across a short network blip, as on nixpad
      ServerAliveInterval = 30;
      ServerAliveCountMax = 6;
    };
  };
}
