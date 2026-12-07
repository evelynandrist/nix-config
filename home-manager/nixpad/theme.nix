# Wallpaper and colours, switched live: mod+shift+W opens a wofi grid of
# wallpaper thumbnails, searchable by file name although the names are
# hidden. It is a normal window, so it pops in like the launcher (mod+D).
# Picking one fades it in with awww, and matugen derives a palette from it
# that kitty, waybar, wofi, the notifications, the window borders and
# hyprlock pick up without a restart, and the T3 window restarts with
# them. GTK apps, zathura, vimiv, Zen and Teams get it when they next
# start.
#
# matugen and not the nix-colors/wpgtk palette this replaces: of the
# methods measured on the six wallpapers in ./wallpapers, it was the only one
# whose terminal colours all stayed readable and whose red and green stayed
# red and green. The six ANSI hues are fixed and only harmonised towards the
# wallpaper (custom_colors with blend). matugen's own base16 output is not
# used for the terminal: only about half its accents were readable.
#
# The scheme types besides tonal-spot that kept the ANSI hues are vibrant
# and rainbow; mod+shift+T steps through them. fidelity and content turn
# yellow white, expressive and fruit-salad turn red blue.
#
# Generated files live in ~/.local/state/theme, with the scheme type and a
# copy of the chosen wallpaper: logging in and restoring never touch the
# Share, so they work away from home too. Activation regenerates them from
# the current wallpaper, so a fresh home or a changed template is never left without.
#
# The cursor follows too: of the 28 dark Material Bibata themes
# (pkgs/material-bibata-cursor), the one nearest to the palette's primary
# colour. It is linked as Bibata-Material-Current in ~/.local/share/icons,
# the one name Hyprland, GTK and X apps are given. Hyprland draws the new
# one at once, and with it the cursor in kitty, Zen and Electron apps;
# GTK3 and X apps get it when they next start.
{ config, lib, pkgs, ... }:
let
  state = "${config.xdg.stateHome}/theme";

  # Searched in this order; a name found twice is shown once, from the
  # first directory. The Share (nixos/nixpad/configuration.nix) is mounted
  # on access; away from home it gives up after 5 s and the picker shows
  # only the wallpapers in the repo.
  wallpaperDirs = [
    "/mnt/neocortexshare/wallpapers"
    "${./wallpapers}"
  ];
  defaultWallpaper = ./wallpapers/sea-of-clouds.jpg;

  cursors = pkgs.material-bibata-cursor;
  cursorTheme = "Bibata-Material-Current";
  cursorSize = 24;

  templates = {
    kitty = "kitty.conf";
    colors = "colors.css";
    hyprland = "hyprland.lua";
    hyprlock = "hyprlock.conf";
    gtk = "gtk.css";
    zathura = "zathura";
    vimiv = "vimiv";
    teams = "teams.css";
  };

  # Both Zen profiles' userChrome.css: the see-through page area, then the
  # colours.
  zenTemplate = pkgs.writeText "zen.css"
    (import ./zen-transparent-content.nix + builtins.readFile ./theme/zen.css);

  t3Template = pkgs.writeText "t3.css" (import ./theme/t3.nix { inherit lib; });

  matugenConfig = (pkgs.formats.toml { }).generate "matugen.toml" {
    config.custom_colors = lib.mapAttrs (_: color: { inherit color; blend = true; }) {
      red = "#f44336";
      green = "#4caf50";
      yellow = "#ffeb3b";
      blue = "#2196f3";
      magenta = "#9c27b0";
      cyan = "#00bcd4";
    };
    templates = lib.mapAttrs (_: file: {
      input_path = "${./theme}/${file}";
      output_path = "${state}/${file}";
    }) templates // {
      zen = { input_path = "${zenTemplate}"; output_path = "${state}/zen.css"; };
      t3 = { input_path = "${t3Template}"; output_path = "${state}/t3.css"; };
    };
  };

  pickerStyle = pkgs.writeText "theme-switch.css" ''
    @import url("file://${state}/colors.css");

    * { font-family: "JetBrainsMono Nerd Font"; }
    window {
      background-color: alpha(@surface, 0.55);
      border-radius: 12px;
    }
    #outer-box { padding: 18px; }
    #input {
      margin: 0 6px 14px 6px;
      padding: 8px 14px;
      border-radius: 14px;
      border: none;
      background-color: alpha(@surface_container, 0.8);
      color: @on_surface;
      box-shadow: none;
      font-size: 15px;
    }
    #input image { color: @primary; }
    /* The highlight is drawn on the image: an entry is as wide as its
       column, wider than the image when only a few match. */
    #entry, #entry:selected {
      margin: 4px;
      padding: 0;
      border: none;
      background: transparent;
      box-shadow: none;
    }
    #img {
      border: 3px solid transparent;
      border-radius: 14px;
      padding: 2px;
    }
    #entry:selected #img {
      border-color: @primary;
      background-color: alpha(@primary, 0.25);
    }
    /* The names are only there for the search. */
    #text {
      font-size: 0;
      margin: 0;
      padding: 0;
      color: transparent;
    }
  '';

  schemes = [ "tonal-spot" "vibrant" "rainbow" ];

  theme-switch = pkgs.writeShellApplication {
    name = "theme-switch";
    runtimeInputs = with pkgs; [
      awww matugen wofi imagemagick procps coreutils findutils gawk jq
      swaynotificationcenter
      python3
      wayland-bongocat
      config.wayland.windowManager.hyprland.package
    ];
    text = ''
      state=${lib.escapeShellArg state}
      thumbs="''${XDG_CACHE_HOME:-$HOME/.cache}/theme-switch"
      dirs=(${lib.escapeShellArgs wallpaperDirs})

      current() {
        local w
        for w in "$state"/wallpaper.*; do
          [ -r "$w" ] && { echo "$w"; return; }
        done
        echo ${defaultWallpaper}
      }

      generate() {
        local scheme
        scheme=$(cat "$state/scheme" 2>/dev/null || echo tonal-spot)
        mkdir -p "$state"
        # Without --source-color-index matugen asks which colour to use.
        matugen image "$1" -c ${matugenConfig} -t "scheme-$scheme" -m dark \
          --source-color-index 0 -q
        cursor
      }

      # The cursor theme nearest to the new primary colour, linked under
      # the one name everything is given.
      cursor() {
        local primary key icons=${lib.escapeShellArg "${config.xdg.dataHome}/icons"}
        primary=$(sed -n 's/^@define-color primary \(#[0-9a-fA-F]\{6\}\);$/\1/p' "$state/colors.css")
        key=$(python3 -I ${cursors}/share/material-bibata-cursor/color_match.py \
                "$primary" ${cursors}/share/material-bibata-cursor/themes.json \
                --mode dark 2>/dev/null) || key=Classic
        [ -d "${cursors}/share/icons/Bibata-Material-$key" ] || key=Classic
        mkdir -p "$icons"
        ln -sfn "${cursors}/share/icons/Bibata-Material-$key" "$icons/${cursorTheme}"
        echo "Bibata-Material-$key" > "$state/cursor"
      }

      reload() {
        pkill -USR1 kitty || true
        pkill -USR2 waybar || true
        swaync-client -rs -sw >/dev/null 2>&1 || true
        hyprctl eval "dofile(\"$state/hyprland.lua\")" >/dev/null || true
        # By its own name: Hyprland does not reload a theme it already has.
        hyprctl setcursor "$(cat "$state/cursor")" ${toString cursorSize} >/dev/null || true
        # The cat in the bar (cat.nix) is pleased.
        bongocat --emote sparkle >/dev/null 2>&1 || true
        restart_t3
      }

      # Zen reads its colours only at start. The T3 window is restarted,
      # once its old process is gone (the profile is locked until then);
      # the main browser gets them at its next start.
      restart_t3() {
        local pid
        pid=$(hyprctl clients -j | jq -r '.[] | select(.class == "t3") | .pid' | head -n1)
        [ -n "$pid" ] || return 0
        kill "$pid" || true
        for _ in $(seq 100); do kill -0 "$pid" 2>/dev/null || break; sleep 0.1; done
        hyprctl dispatch ${lib.escapeShellArg "hl.dsp.exec_cmd(${lib.generators.toLua { } "${config.keymap.apps.t3} --stay"})"} >/dev/null
      }

      apply() {
        local w="$state/wallpaper.''${1##*.}"
        mkdir -p "$state"
        cp "$1" "$state/new"
        rm -f "$state"/wallpaper.*
        mv "$state/new" "$w"
        awww img "$w" --transition-type grow --transition-pos center \
          --transition-duration 1.2 --transition-fps 60 &
        generate "$w"
        reload
        wait
      }

      # Wallpapers as "name<TAB>path", the name being the file name up to
      # the first underscore (sea-of-clouds_wh-abc123.jpg is sea-of-clouds).
      wallpapers() {
        local d f name
        declare -A seen=()
        for d in "''${dirs[@]}"; do
          [ -d "$d" ] || continue
          while IFS= read -r -d "" f; do
            name=$(basename "$f"); name=''${name%.*}; name=''${name%%_*}
            [ -n "''${seen[$name]:-}" ] && continue
            seen[$name]=1
            printf '%s\t%s\n' "$name" "$f"
          done < <(find -L "$d" -maxdepth 1 -type f \( -iname '*.jpg' -o -iname '*.jpeg' \
                     -o -iname '*.png' -o -iname '*.webp' \) -print0 | sort -z)
        done
      }

      thumb() {
        printf '%s/%s.png' "$thumbs" "$(printf '%s' "$1" | sha1sum | cut -c1-16)"
      }

      pick() {
        mkdir -p "$thumbs"
        local list sel name f t
        list=$(wallpapers)
        # Missing or outdated thumbnails, made in parallel: the first
        # opening after adding many wallpapers is the slow one.
        # shellcheck disable=SC2016
        while IFS=$'\t' read -r name f; do
          t=$(thumb "$f")
          [ "$t" -nt "$f" ] || printf '%s\0%s\0' "$f" "$t"
        done <<< "$list" | xargs -0 -r -n2 -P "$(nproc)" sh -c \
          'magick "$0[0]" -thumbnail 384x240^ -gravity center -extent 384x240 "$1"'

        sel=$( {
          while IFS=$'\t' read -r name f; do
            printf 'img:%s:text:%s\n' "$(thumb "$f")" "$name"
          done <<< "$list"
        } | wofi --dmenu --normal-window --allow-images --insensitive --prompt "" \
              --style ${pickerStyle} --cache-file /dev/null \
              --columns 3 --width 1100 --height 600 \
              -D image_size=320 -D hide_scroll=true -D content_halign=center ) || exit 0

        name=''${sel##*:text:}
        f=$(awk -F '\t' -v n="$name" '$1 == n { print $2; exit }' <<< "$list")
        [ -n "$f" ] && apply "$f"
      }

      # The next scheme type, applied to the current wallpaper.
      style() {
        local cur s prev="" next="" first=""
        cur=$(cat "$state/scheme" 2>/dev/null || echo tonal-spot)
        for s in ${lib.escapeShellArgs schemes}; do
          [ -z "$first" ] && first=$s
          [ "$prev" = "$cur" ] && next=$s
          prev=$s
        done
        printf '%s\n' "''${next:-$first}" > "$state/scheme"
        generate "$(current)"
        reload
      }

      case "''${1:-pick}" in
        pick) pick ;;
        style) style ;;
        apply) apply "$(realpath "$2")" ;;
        # At activation: files for the current wallpaper, nothing reloaded.
        init) generate "$(current)" ;;
        # When awww's daemon starts: the current wallpaper, no transition.
        restore)
          for _ in $(seq 50); do awww query >/dev/null 2>&1 && break; sleep 0.1; done
          awww img "$(current)" --transition-type none ;;
        *) echo "usage: theme-switch [pick | style | apply <image> | init | restore]" >&2; exit 1 ;;
      esac
    '';
  };

  exec = cmd: "hl.dsp.exec_cmd(${lib.generators.toLua { } cmd})";
in {
  # The cursors by their own names too, for the switch (see reload).
  home.packages = [ theme-switch pkgs.awww pkgs.matugen cursors ];

  home.activation.theme = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    run ${theme-switch}/bin/theme-switch init
  '';

  keymap.binds = [
    { mods = [ "mod" "shift" ]; key = "W"; raw.hyprland = exec "theme-switch"; }
    { mods = [ "mod" "shift" ]; key = "T"; raw.hyprland = exec "theme-switch style"; }
  ];

  # The daemon keeps its own cache of the last image, but not across a
  # store path being collected; restore sets it from our state.
  systemd.user.services.awww = {
    Unit = {
      Description = "Wallpaper (awww)";
      PartOf = [ "graphical-session.target" ];
      After = [ "graphical-session.target" ];
      ConditionEnvironment = "WAYLAND_DISPLAY";
    };
    Service = {
      ExecStart = "${pkgs.awww}/bin/awww-daemon";
      ExecStartPost = "${theme-switch}/bin/theme-switch restore";
      Restart = "always";
      RestartSec = 5;
    };
    Install.WantedBy = [ "graphical-session.target" ];
  };

  programs.kitty.extraConfig = "include ${state}/kitty.conf";

  wayland.windowManager.hyprland.extraConfig = lib.mkAfter ''
    pcall(dofile, "${state}/hyprland.lua")
  '';

  programs.hyprlock.settings.source = [ "${state}/hyprlock.conf" ];

  # Links, not @imports: Zen does not follow an import to a file there.
  # Zen reads them when it starts; theme-switch restarts the T3 window.
  home.file = let
    zen = config.programs.zen-browser;
    chrome = profile: "${zen.profilesPath}/${zen.profiles.${profile}.path}/chrome";
    link = config.lib.file.mkOutOfStoreSymlink;
  in {
    "${chrome config.userConfig.username}/userChrome.css".source = link "${state}/zen.css";
    "${chrome "t3"}/userChrome.css".source = link "${state}/zen.css";
    "${chrome "t3"}/userContent.css".source = link "${state}/t3.css";
  };
  # Home Manager turns this on only for a userChrome or userContent set in
  # the profile, and these are links instead.
  programs.zen-browser.profiles = lib.genAttrs [ config.userConfig.username "t3" ] (_: {
    settings."toolkit.legacyUserProfileCustomizations.stylesheets" = true;
  });

  programs.zathura.extraConfig = "include ${state}/zathura";

  xdg.configFile."vimiv/styles/matugen".source =
    config.lib.file.mkOutOfStoreSymlink "${state}/vimiv";

  gtk = {
    enable = true;
    theme = {
      name = "adw-gtk3-dark";
      package = pkgs.adw-gtk3;
    };
    # libadwaita apps take only the colours from gtk.css below.
    gtk4.theme = null;
    gtk3.extraCss = ''@import url("file://${state}/gtk.css");'';
    gtk4.extraCss = ''@import url("file://${state}/gtk.css");'';
    cursorTheme = { name = cursorTheme; size = cursorSize; };
  };

  # Dark is also the preference apps ask the portal for. Without it they
  # see "no preference" and take light: Teams (which follows it, see
  # teams.nix) and Electron apps, libadwaita apps, websites in Zen.
  dconf.settings."org/gnome/desktop/interface".color-scheme = "prefer-dark";

  # For Hyprland (which uses XCursor themes, see hyprland.nix) and X apps.
  wayland.windowManager.hyprland.settings.env = [
    { _args = [ "XCURSOR_THEME" cursorTheme ]; }
    { _args = [ "XCURSOR_SIZE" (toString cursorSize) ]; }
  ];
}
