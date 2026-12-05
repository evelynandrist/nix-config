# Wallpaper and colours, switched live: mod+shift+W opens a wofi with a
# thumbnail of every wallpaper, searchable by name. Picking one fades it in
# with awww, and matugen derives a palette from it that kitty, waybar, wofi,
# the window borders and hyprlock pick up without a restart. GTK apps,
# zathura and vimiv get it when they next start.
#
# matugen and not the nix-colors/wpgtk palette this replaces: of the
# methods measured on the six wallpapers in ./wallpapers, it was the only one
# whose terminal colours all stayed readable and whose red and green stayed
# red and green. The six ANSI hues are fixed and only harmonised towards the
# wallpaper (custom_colors with blend). matugen's own base16 output is not
# used for the terminal: only about half its accents were readable.
#
# The scheme types besides tonal-spot that kept the ANSI hues are vibrant
# and rainbow; they are at the end of the picker. fidelity and content turn
# yellow white, expressive and fruit-salad turn red blue.
#
# Generated files live in ~/.local/state/theme, with the scheme type and a
# copy of the chosen wallpaper: logging in and restoring never touch the
# Share, so they work away from home too. Activation regenerates them from the current
# wallpaper, so a fresh home or a changed template is never left without.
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

  templates = {
    kitty = "kitty.conf";
    colors = "colors.css";
    hyprland = "hyprland.lua";
    hyprlock = "hyprlock.conf";
    gtk = "gtk.css";
    zathura = "zathura";
    vimiv = "vimiv";
  };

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
    }) templates;
  };

  pickerStyle = pkgs.writeText "theme-switch.css" ''
    @import url("file://${state}/colors.css");

    window {
      background-color: alpha(@surface, 0.85);
      border: 2px solid @primary;
      border-radius: 16px;
    }
    #input {
      margin: 16px;
      border-radius: 10px;
      border: 1px solid @outline_variant;
      background-color: @surface_container;
      color: @on_surface;
      box-shadow: none;
    }
    #input:focus { border-color: @primary; }
    #outer-box { margin: 0 8px 8px 8px; }
    #entry {
      margin: 6px;
      padding: 8px;
      border-radius: 12px;
      border: 2px solid transparent;
    }
    #entry:selected {
      background-color: alpha(@primary, 0.25);
      border-color: @primary;
    }
    #text {
      color: @on_surface;
      margin-top: 6px;
      font-family: JetBrainsMono Nerd Font;
    }
    #entry:selected #text { color: @primary; }
    #img { border-radius: 8px; }
  '';

  schemes = [ "tonal-spot" "vibrant" "rainbow" ];

  theme-switch = pkgs.writeShellApplication {
    name = "theme-switch";
    runtimeInputs = with pkgs; [
      awww matugen wofi imagemagick procps coreutils findutils gawk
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
      }

      reload() {
        pkill -USR1 kitty || true
        pkill -USR2 waybar || true
        hyprctl eval "dofile(\"$state/hyprland.lua\")" >/dev/null || true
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
          for s in ${lib.escapeShellArgs schemes}; do printf 'text:style: %s\n' "$s"; done
        } | wofi --dmenu --allow-images --insensitive --prompt wallpaper \
              --style ${pickerStyle} --cache-file /dev/null \
              --columns 3 --width 1280 --height 760 \
              -D image_size=240 -D hide_scroll=true ) || exit 0

        case "$sel" in
          "text:style: "*)
            printf '%s\n' "''${sel#text:style: }" > "$state/scheme"
            generate "$(current)"; reload ;;
          *)
            name=''${sel##*:text:}
            f=$(awk -F '\t' -v n="$name" '$1 == n { print $2; exit }' <<< "$list")
            [ -n "$f" ] && apply "$f" ;;
        esac
      }

      case "''${1:-pick}" in
        pick) pick ;;
        apply) apply "$(realpath "$2")" ;;
        # At activation: files for the current wallpaper, nothing reloaded.
        init) generate "$(current)" ;;
        # When awww's daemon starts: the current wallpaper, no transition.
        restore)
          for _ in $(seq 50); do awww query >/dev/null 2>&1 && break; sleep 0.1; done
          awww img "$(current)" --transition-type none ;;
        *) echo "usage: theme-switch [pick | apply <image> | init | restore]" >&2; exit 1 ;;
      esac
    '';
  };

  exec = cmd: "hl.dsp.exec_cmd(${lib.generators.toLua { } cmd})";
in {
  home.packages = [ theme-switch pkgs.awww pkgs.matugen ];

  home.activation.theme = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    run ${theme-switch}/bin/theme-switch init
  '';

  keymap.binds = [
    { mods = [ "mod" "shift" ]; key = "W"; raw.hyprland = exec "theme-switch"; }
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

  # The picker is a layer surface; blur what is behind it like the bar.
  wayland.windowManager.hyprland.settings.layer_rule = [
    { match.namespace = "wofi"; blur = true; }
  ];

  programs.kitty.extraConfig = "include ${state}/kitty.conf";

  wayland.windowManager.hyprland.extraConfig = lib.mkAfter ''
    pcall(dofile, "${state}/hyprland.lua")
  '';

  programs.hyprlock.settings.source = [ "${state}/hyprlock.conf" ];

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
  };
}
