# This file defines overlays
{inputs, nixpkgs, ...}: let
  addPatches = pkg: patches: pkg.overrideAttrs (oldAttrs: {
    patches = (oldAttrs.patches or [ ]) ++ patches;
  });
in {
  # This one brings our custom packages from the 'pkgs' directory
  additions = final: _prev: import ../pkgs {pkgs = final;};

  # This one contains whatever you want to overlay
  # You can change versions, add patches, set compilation flags, anything really.
  # https://nixos.wiki/wiki/Overlays
  modifications = final: prev: {
    # example = prev.example.overrideAttrs (oldAttrs: rec {
    # ...
    # });
    # pcmanfm = prev.pcmanfm.override { withGtk3 = true; };
    inputs.nix-pkgs-24-05.qemu = addPatches prev.qemu [
      ./qemu-8.2.0.patch # anti-detection qemu
    ];

    # The cat in nixpad's bar (home-manager/nixpad/cat.nix).
    wayland-bongocat = prev.wayland-bongocat.overrideAttrs (_: {
      # TEMP(flake-update): 2.2.0 for the emotes and the idle animations;
      # nixpkgs has 2.1.0. Once it has 2.2.0 or later, keep only the
      # substituteInPlace in postPatch.
      version = "2.2.0";
      src = final.fetchFromGitHub {
        owner = "saatvik333";
        repo = "wayland-bongocat";
        tag = "v2.2.0";
        hash = "sha256-GScV/zP2D4CcCZw6uZWGclaAlZ5S5rPntmKjaYnonmE=";
      };
      makeFlags = [ "release" ];
      installPhase = ''
        runHook preInstall
        install -Dm755 build/release/bongocat $out/bin/bongocat
        install -Dm644 man/bongocat.1 $out/share/man/man1/bongocat.1
        runHook postInstall
      '';
      doInstallCheck = false;
      # The input helper is started as /proc/self/exe, the plain binary in
      # the store, which under a NixOS wrapper has no input group. Through
      # the wrapper it gets it (nixos/nixpad/bongocat.nix). 2.2.0 honours
      # CC, so nixpkgs' Makefile edit is not needed.
      #
      # The paws go by key code, as on QWERTY, and the cat reads kmonad's
      # output (nixos/nixpad/kmonad.kbd), which is Colemak: there E (18) is
      # under the right hand and P (25) under the left, all other letters
      # keep their side. Fn (464, or 143 on some ThinkPads) is bottom left.
      postPatch = ''
        substituteInPlace src/platform/input.c \
          --replace-fail 'posix_spawn(&helper_pid, "/proc/self/exe"' \
                         'posix_spawn(&helper_pid, "/run/wrappers/bin/bongocat"'
        substituteInPlace include/graphics/paw_frame.h \
          --replace-fail '15, 16, 17, 18, 19, 20, 29,  30,' \
                         '15, 16, 17, 25, 19, 20, 29,  30,' \
          --replace-fail '56, 58, 125,' '56, 58, 125, 143, 464,'
      '';
    });
  };

  # When applied, the master (branch) nixpkgs set (declared in the flake inputs) will
  # be accessible through 'pkgs.master'
  master-packages = final: _prev: {
    master = import inputs.nixpkgs-master {
      system = final.stdenv.hostPlatform.system;
      config.allowUnfree = true;
    };
  };
}
