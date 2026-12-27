{
  inputs,
  outputs,
  lib,
  config,
  pkgs,
  ...
}: {
  imports = [
    ../common/configuration.nix
    ../common/lan-hosts.nix
    ../common/overlay.nix

    inputs.nixos-hardware.nixosModules.lenovo-thinkpad-z

    ./hardware-configuration.nix

    ./kmonad.nix
    ./bongocat.nix

    ./userconfig.nix

    ./secfix-agent.nix
    ./clamav.nix
  ];

  programs.ssh.startAgent = true;

  hardware.keyboard.qmk.enable = true;

  services.flatpak.enable = true;
  xdg.portal = {
      enable = true;
      extraPortals = [
	pkgs.xdg-desktop-portal-gtk
      ];
    config.common.default = "*";
  };

  fileSystems."/mnt/rimonssd" = {
    device = "/dev/disk/by-uuid/CA47-0649";
    fsType = "exfat";
    options = [
      "noauto"
      "x-systemd.automount"
      "x-systemd.mount-timeout=3s"   # bounds the mount command itself
      "x-systemd.device-timeout=1s"  # bounds waiting for the device to appear (default 90s)
      "noatime"
      "uid=1000"
      "gid=100"
    ];
  };

  # Accessing the path repeatedly while the SSD is out would otherwise trip
  # systemd's start rate limit (5 in 10s) and block mounting once it's back.
  systemd.units."mnt-rimonssd.mount" = {
    overrideStrategy = "asDropin";
    text = ''
      [Unit]
      StartLimitIntervalSec=0
    '';
  };

  # The Share on cranium, mounted when opened and unmounted after a minute
  # unused. Away from home without the VPN, opening it fails after 5 s
  # instead of hanging. Options as in ../packardserver/media-stack.nix.
  fileSystems."/mnt/neocortexshare" = {
    device = "//cranium.internal.qwt.ch/Share";
    fsType = "cifs";
    options = [
      "noauto"
      "x-systemd.automount"
      "x-systemd.idle-timeout=60"
      "x-systemd.device-timeout=5s"
      "x-systemd.mount-timeout=5s"
      "credentials=${config.sops.templates."neocortexshare-credentials".path}"
      "uid=${config.userConfig.username}"
      "gid=users"
      "vers=3.0"
      "soft"
    ];
  };

  # Root-only. Evelyn's Samba password, the same secret cranium sets it from
  # (../cranium/samba.nix).
  sops.secrets."samba/evelyn_password" = { };
  sops.templates."neocortexshare-credentials".content = ''
    username=${config.userConfig.username}
    password=${config.sops.placeholder."samba/evelyn_password"}
  '';

  # As for rimonssd: opening the folder repeatedly while away would trip
  # the start rate limit and block mounting once back.
  systemd.units."mnt-neocortexshare.mount" = {
    overrideStrategy = "asDropin";
    text = ''
      [Unit]
      StartLimitIntervalSec=0
    '';
  };

  virtualisation = {
    libvirtd = {
      enable = true;
      qemu = {
	package = pkgs.qemu;
        runAsRoot = true;
        swtpm.enable = true;
	 # ovmf = {
  #         enable = true;
  #       };
      };
    };
    docker.enable = true;
    docker.storageDriver = "btrfs";
  };

  # needed for hyprlock
  security.pam.services.hyprlock = { };

  security.pam.yubico = {
    enable = true;
    mode = "challenge-response";
    id = "26701425";
  };

  # for osx-kvm
  boot.extraModprobeConfig = ''
    options kvm_intel nested=1
    options kvm_intel emulate_invalid_guest_state=0
    options kvm ignore_msrs=1
  '';

  environment.persistence."/persist".directories = [
    "/var/lib/libvirt"
  ];

  # low latency windows 10 vm display
  environment.systemPackages = with pkgs; [
    looking-glass-client
  ];
  systemd.tmpfiles.rules = [
    "f /dev/shm/looking-glass 0660 ${config.userConfig.username} qemu-libvirtd -"
  ];

  # backup can be triggered with sudo systemctl start restic-backups-pcloud.service
  services.restic.backups.pcloud = {
    repository = "rclone:pcloud:/nixpad-backups";
    initialize = true;
    rcloneConfigFile = "${config.sops.templates."rclone.conf".path}";
    passwordFile = "${config.sops.secrets."pcloud/password".path}";
    paths = [ "/home/${config.userConfig.username}/nixpad_backup" ];
  };

  home-manager = {
    extraSpecialArgs = { inherit inputs outputs; };
    users = {
      # Import your home-manager configuration
      ${config.userConfig.username} = import ../../home-manager/nixpad/home.nix;
    };
  };

  # The laptop is off at night, and a switch under a running session is
  # asking for trouble: build at noon, activate on the next boot.
  system.autoUpgrade = {
    dates = "12:30";
    operation = "boot";
  };

  # Bootloader.
  boot.loader = {
    grub = {
      enable = true;
      device = "nodev";
      efiSupport = true;
      useOSProber = true;
    };
    efi.canTouchEfiVariables = true;
  };

  # Grub theme
  boot.loader.grub.theme = pkgs.stdenv.mkDerivation {
    pname = "distro-grub-themes";
    version = "3.1";
    src = pkgs.fetchFromGitHub {
      owner = "AdisonCavani";
      repo = "distro-grub-themes";
      rev = "v3.1";
      hash = "sha256-ZcoGbbOMDDwjLhsvs77C7G7vINQnprdfI37a9ccrmPs=";
    };
    installPhase = "cp -r customize/nixos $out";
  };

  networking.hostName = "nixpad"; # Define your hostname.
  # Enable networking
  networking.networkmanager.enable = true;

  # Configure keymap in X11
  services.xserver.xkb = {
    layout = "us";
    variant = "";
  };

  services.pulseaudio.enable = false;
  security.rtkit.enable = true;
  services.pipewire = {
    enable = true;
    alsa.enable = true;
    alsa.support32Bit = true;
    pulse.enable = true;
  };

  programs.dconf.enable = true; # required for gtk

  users.users.${config.userConfig.username}.extraGroups = [ "networkmanager" "video" "network" "rfkill" "power" "lp" "wheel" "libvirtd" "docker" "dialout" ];

  hardware.graphics = {
    enable = true;
    enable32Bit = true;
  };

  hardware.amdgpu.opencl.enable = true;

  hardware.bluetooth.enable = true; # enables support for Bluetooth
  hardware.bluetooth.powerOnBoot = true; # powers up the default Bluetooth controller on boot
  # for udiskie (home-manager/nixpad/devices.nix)
  services.udisks2.enable = true;

  # Some programs need SUID wrappers, can be configured further or are
  # started in user sessions.
  # programs.mtr.enable = true;
  # programs.gnupg.agent = {
  #   enable = true;
  #   enableSSHSupport = true;
  # };

  # List services that you want to enable:

  services.udev.packages = [
    pkgs.openocd
    # TEMP(flake-update): platformio-core pins marshmallow 3, which does
    # not build with flit-core 4 in nixos-unstable; master dropped the pin.
    # Put back `pkgs.platformio-core.udev` once that builds.
    pkgs.master.platformio-core.udev
    pkgs.yubikey-personalization
  ];

  services.pcscd.enable = true; # support YubiKey smart card mode

  services.greetd = {
    enable = true;
    settings = {
      default_session = {
        command = "${pkgs.tuigreet}/bin/tuigreet --user-menu --user-menu-min-uid 1000 --user-menu-max-uid 29999 -c Hyprland --time --issue --asterisks";
        user = "greeter";
      };
    };
  };

  # T3's desktop app (home-manager/nixpad/t3.nix) keeps its pairing with
  # dellserver only in a keyring and refuses to pair without one. A login
  # with the password unlocks it; without one it asks when first used.
  services.gnome.gnome-keyring.enable = true;
  security.pam.services.greetd.enableGnomeKeyring = true;
  # It would bring an ssh agent of its own, next to programs.ssh.startAgent.
  services.gnome.gcr-ssh-agent.enable = false;

  # Disable due to EC locking issues
  services.tlp.enable = false;
  services.thinkfan.enable = false;

  # Fix
  services.power-profiles-daemon.enable = true;
  boot.kernelParams = [ "amd_pstate=active" ];

  # The iGPU shares one power budget with the CPU. Under a CPU-heavy task the SMU
  # clocks it down to ~900MHz of 2200 even while it sits ~80% busy, which is enough
  # to make Hyprland miss frames at 3840x2400 and show up as stutter. Pinning the top
  # DPM state fixes it, but it keeps the GPU clocked up while idle too, so only do it
  # on AC. Matched on boot_vga rather than a card number, which is not stable.
  systemd.services.amdgpu-dpm-level = {
    description = "Pin the integrated GPU's DPM level while on AC";
    wantedBy = [ "multi-user.target" ];
    serviceConfig = {
      Type = "oneshot";
      ExecStart = pkgs.writeShellScript "amdgpu-dpm-level" ''
        if [ "$(cat /sys/class/power_supply/AC/online 2>/dev/null)" = 1 ]; then
          level=high
        else
          level=auto
        fi
        for dev in /sys/class/drm/card*/device; do
          [ "$(cat "$dev/boot_vga" 2>/dev/null)" = 1 ] || continue
          knob="$dev/power_dpm_force_performance_level"
          [ -w "$knob" ] || continue
          echo "$level" > "$knob" && echo "set $knob to $level"
        done
      '';
    };
  };

  services.udev.extraRules = ''
    SUBSYSTEM=="power_supply", KERNEL=="AC", RUN+="${pkgs.systemd}/bin/systemctl start --no-block amdgpu-dpm-level.service"
  '';

  # 15G of RAM with a browser open leaves the kernel reclaiming almost constantly.
  # Reclaiming to the btrfs swapfile blocks on IO and stalls whatever is running,
  # including the compositor. zram keeps reclaim in RAM and leaves the swapfile as
  # overflow only (it stays at a lower priority, so zram is always preferred).
  zramSwap = {
    enable = true;
    algorithm = "zstd";
    memoryPercent = 50;
  };

  boot.kernel.sysctl = {
    # Swapping to zram is cheap, so prefer it over dropping page cache.
    "vm.swappiness" = 180;
    # Readahead is pointless for RAM-backed swap.
    "vm.page-cluster" = 0;
    # Start reclaiming earlier and more gradually. The default (10) lets the machine
    # run into direct reclaim, which is what blocks processes for tens of ms at a time.
    "vm.watermark_scale_factor" = 125;
  };
  systemd.services.battery-thresholds = {
    description = "Set ThinkPad Battery Charge Thresholds";
    wantedBy = [ "multi-user.target" ];
    after = [ "multi-user.target" ];
    startLimitBurst = 0; # Retry indefinitely if needed
    serviceConfig = {
      Type = "oneshot";
      Restart = "on-failure";
      # Modern ThinkPads (Z16 Gen 2) use the standard sysfs interface
      ExecStart = pkgs.writeShellScript "set-battery-thresholds" ''
        # Check if BAT0 exists
        if [ -d /sys/class/power_supply/BAT0 ]; then
          echo 70 > /sys/class/power_supply/BAT0/charge_control_start_threshold
          echo 80 > /sys/class/power_supply/BAT0/charge_control_end_threshold
          echo "Battery thresholds set: 70-80%"
        else
          echo "BAT0 not found, skipping thresholds."
        fi
      '';
    };
  };

 #  services.tlp = {
 #    enable = true;
 #    settings = {
 #      CPU_SCALING_GOVERNOR_ON_AC = "performance";
 #      # CPU_SCALING_GOVERNOR_ON_BAT = "powersave";
 #      CPU_SCALING_GOVERNOR_ON_BAT = "performance";
	#
 #      # CPU_ENERGY_PERF_POLICY_ON_BAT = "power";
 #      CPU_ENERGY_PERF_POLICY_ON_BAT = "performance";
 #      CPU_ENERGY_PERF_POLICY_ON_AC = "performance";
	#
 #      #Optional helps save long term battery health
 #      START_CHARGE_THRESH_BAT0 = 70; # 70 and bellow it starts to charge
 #      STOP_CHARGE_THRESH_BAT0 = 80; # 80 and above it stops charging
 #    };
 #  };
	#
 #  services.thinkfan = {
 #    enable = true;
 #    sensors = [
 #      {
	# type = "hwmon";
	# query = "/sys/class/hwmon";
	# name = "thinkpad";
	# indices = [ 1 2 ];
	# correction = [ 0 5 ];
 #      }
 #    ];
 #    fans = [
 #      {
	# type = "tpacpi";
	# query = "/proc/acpi/ibm/fan";
 #      }
 #    ];
 #    levels = [
 #      [ 0 0 50 ]
 #      [ "level auto" 45 75 ]
 #      [ 200 70 85 ]
 #      [ "level disengaged" 80 255 ]
 #    ];
 #  };

  # macOS advertises itself over Bonjour, but nixpad had no mDNS resolver, so
  # `nixbook.local` would not resolve. nssmdns4 is what puts it in nsswitch.
  services.avahi = {
    enable = true;
    nssmdns4 = true;
    openFirewall = true;
  };

  networking.firewall = {
    allowedTCPPorts = [
      22 # ssh
    ];
    # wireguard trips rpfilter up
    checkReversePath = false;
   #  # if packets are still dropped, they will show up in dmesg
   #  logReversePathDrops = true;
   #  # wireguard trips rpfilter up
   #  extraCommands = ''
   #   ip46tables -t mangle -I nixos-fw-rpfilter -p udp -m udp --sport 51820 -j RETURN
   #   ip46tables -t mangle -I nixos-fw-rpfilter -p udp -m udp --dport 51820 -j RETURN
   # '';
   #  extraStopCommands = ''
   #   ip46tables -t mangle -D nixos-fw-rpfilter -p udp -m udp --sport 51820 -j RETURN || true
   #   ip46tables -t mangle -D nixos-fw-rpfilter -p udp -m udp --dport 51820 -j RETURN || true
   # '';
  };
  # networking.firewall.allowedUDPPorts = [ ... ];
  # Or disable the firewall altogether.
  # networking.firewall.enable = false;
}
