# Booting under Secure Boot without the firmware password.
#
# The Dell has a BIOS admin password nobody knows, and Secure Boot is on, so
# neither can be turned off and no key can be added to the firmware. What
# the firmware does trust is Microsoft's third-party CA, which signs shim.
# Shim in turn trusts a key of our own (the MOK), enrolled once at the
# laptop through its MokManager screen, which needs no firmware password:
#
#   firmware -> shim (Debian's, signed by Microsoft)
#            -> systemd-boot (signed with the MOK, as grubx64.efi next to shim)
#            -> kernel (signed with the MOK, checked by shim on systemd-boot's behalf)
#
# Not lanzaboote: its stub lacks the SBAT section shim requires. The kernels
# need none (shim only requires it of what it starts itself); a NixOS
# kernel without one boots on this laptop.
# Initrd and kernel command line are not checked, so this keeps out foreign
# bootloaders, not someone at the keyboard.
#
# The private key is /persist/secureboot/MOK.key (root, 0400), on the laptop
# because every new kernel, including the nightly upgrades, has to be signed
# here. The repo is public, so it only holds the certificate
# (keys/secureboot-mok.crt). A copy of the key is on dellserver, outside the
# repo. If the key is missing, the bootloader install fails and with it the
# switch, and the upgrade's failure notification arrives; the entry that was
# booted last still works.
#
# The firmware entry "NixOS" points at \EFI\shim\shimx64.efi. NixOS doesn't
# manage it (canTouchEfiVariables would add an entry for the unsigned
# systemd-boot, first in the boot order); it was made once at the install:
#   efibootmgr -c -d /dev/<disk> -p 1 -L NixOS -l '\EFI\shim\shimx64.efi'
# Shim is also at the fallback path \EFI\BOOT\BOOTX64.EFI, which the
# firmware's per-disk entries ("UEFI <disk name>") start, password-free.
#
# The firmware's boot menu (F12) asks for the password. To boot a USB
# stick, pick it from the running system for the next boot only:
#   sudo efibootmgr                      # the stick's entry, e.g. Boot0006
#   sudo efibootmgr --bootnext 0006 && sudo reboot
# The stick has to boot through shim itself (signed with the MOK).
{ config, lib, pkgs, ... }:
let
  esp = config.boot.loader.efi.efiSysMountPoint;
  key = "/persist/secureboot/MOK.key";
  cert = ../../keys/secureboot-mok.crt;
  systemdBoot = "${config.systemd.package}/lib/systemd/boot/efi/systemd-bootx64.efi";

  # Debian's shim 16.1, signed by both Microsoft UEFI CAs (2011 and 2023),
  # and MokManager, signed by Debian, whose key shim has built in.
  # snapshot.debian.org keeps every file Debian ever published, by its sha1.
  deb = { name, sha1, hash }: pkgs.fetchurl {
    urls = [
      "https://deb.debian.org/debian/pool/main/s/${name}"
      "https://snapshot.debian.org/file/${sha1}"
    ];
    inherit hash;
  };
  shim = pkgs.runCommand "shim-debian-16.1" {
    nativeBuildInputs = [ pkgs.dpkg ];
    shimDeb = deb {
      name = "shim-signed/shim-signed_1.51+16.1-2_amd64.deb";
      sha1 = "41c37e9daf9c9166ad3c98db4943f35b16e7ef77";
      hash = "sha256-mThowxzKPqsFSgxRwSSkqLOQT0n7AC/rSwnLlBUgDnQ=";
    };
    helpersDeb = deb {
      name = "shim-helpers-amd64-signed/shim-helpers-amd64-signed_1+16.1+2_amd64.deb";
      sha1 = "114c51efcf48c1134c8401e880725b6d362fe801";
      hash = "sha256-am00BxD/wGcZivM3hdHgSDayzA0lnsSwgKBmBNMzqMs=";
    };
  } ''
    dpkg-deb -x $shimDeb x
    dpkg-deb -x $helpersDeb x
    install -Dm444 x/usr/lib/shim/shimx64.efi.signed $out/shimx64.efi
    install -Dm444 x/usr/lib/shim/mmx64.efi.signed $out/mmx64.efi
  '';

  sbsign = "${pkgs.sbsigntool}/bin/sbsign";
  sbverify = "${pkgs.sbsigntool}/bin/sbverify";
in {
  boot.loader.systemd-boot = {
    enable = true;
    # someone at the keyboard could otherwise boot with init=/bin/sh
    editor = false;

    # Runs after every bootloader install (switch, boot, nixos-install).
    # systemd-boot copies a kernel to EFI/nixos only if it isn't there yet,
    # so a kernel signed in place stays signed. Not EFI/nixos for shim: the
    # installer deletes everything there that isn't a kernel or initrd.
    extraInstallCommands = ''
      # The upgrade service runs this with a PATH that has no coreutils.
      export PATH=${pkgs.coreutils}/bin:$PATH

      sign() {
        ${sbsign} --key ${key} --cert ${cert} --output "$2.tmp" "$1"
        mv "$2.tmp" "$2"
      }

      for dir in ${esp}/EFI/shim ${esp}/EFI/BOOT; do
        mkdir -p "$dir"
        install -m644 ${shim}/mmx64.efi "$dir/mmx64.efi"
        sign ${systemdBoot} "$dir/grubx64.efi"
      done
      install -m644 ${shim}/shimx64.efi ${esp}/EFI/shim/shimx64.efi
      # bootctl puts an unsigned systemd-boot here
      install -m644 ${shim}/shimx64.efi ${esp}/EFI/BOOT/BOOTX64.EFI

      for kernel in ${esp}/EFI/nixos/*-bzImage.efi; do
        if ! ${sbverify} --cert ${cert} "$kernel" >/dev/null 2>&1; then
          sign "$kernel" "$kernel"
          echo "signed $(basename "$kernel")"
        fi
      done
    '';
  };
  boot.loader.efi.canTouchEfiVariables = false;

  environment.systemPackages = [ pkgs.efibootmgr ];
}
