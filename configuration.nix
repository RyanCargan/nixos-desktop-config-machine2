{
  config,
  pkgs,
  inputs,
  lib,
  ...
}:
with pkgs; {
  imports = [
    ./hardware-configuration.nix
    ./cachix.nix
  ];

  services.speechd.enable = false;

  nix = {
    package = pkgs.nixVersions.stable;
    registry.nixpkgs.flake = inputs.nixpkgs;
    extraOptions = ''
      experimental-features = nix-command flakes
      keep-outputs = true
      keep-derivations = true
    '';

    settings = {
      auto-optimise-store = true;
      cores = 3;
      max-jobs = 2;
      substituters = [
        "https://cache.nixos.org"
        "https://nix-community.cachix.org"
      ];
      trusted-public-keys = [
        "nix-community.cachix.org-1:mB9FSh9qf2dCimDSUo8Zy7bkq5CX+/rkCWyvRCYg3Fs="
      ];
      trusted-users = [
        "root"
        "ryan"
      ];
      system-features = ["kvm"];
    };
  };

  nixpkgs = {
    config = {
      # WARNING: global allowBroken can hide broken packages during rebuilds.
      allowBroken = true;
      permittedInsecurePackages = [];

      allowUnfreePredicate = p:
        builtins.all (
          license:
            license.free
            || builtins.elem license.shortName [
              "unfreeRedistributable"
              "unfree"
              "postman"
              "bsl11"
              "bsd3"
              "issl"
              "obsidian"
              "claude"
            ]
        ) (
          if builtins.isList p.meta.license
          then p.meta.license
          else [p.meta.license]
        );

      # Dormant unstable channel: kept available for one-off pkgs
      # (unstable.<pkg>); nothing in this config currently consumes it.
      packageOverrides = pkgs: {
        unstable = import inputs.unstable {
          config = config.nixpkgs.config;
          inherit (pkgs.stdenv.hostPlatform) system;
        };
      };
    };

    overlays = [
      # wine overlay removed: system wine dropped; Steam proton + protontricks
      # (which drive proton's own wine) cover Windows prefixes
      (self: super: {
        dwm = super.dwm.overrideAttrs (_: {
          patches = [
            (super.fetchpatch {
              url = "https://dwm.suckless.org/patches/systray/dwm-systray-6.3.diff";
              sha256 = "1plzfi5l8zwgr8zfjmzilpv43n248n4178j98qdbwpgb4r793mdj";
            })
            (super.fetchpatch {
              url = "https://raw.githubusercontent.com/RyanCargan/dwm/main/patches/dwm-custom-6.3.diff";
              sha256 = "116jf166rv9w1qyg1d52sva8f1hzpg3lij9m16izz5s8y0742hy7";
            })
          ];
        });
        st = super.st.overrideAttrs (_: {
          patches = [];
        });
      })
    ];
  };

  # Compressed RAM-backed swap. memoryPercent is the uncompressed virtual
  # size; at ~3:1 zstd compression, 50% of RAM as disksize consumes ~17%
  # of physical RAM. Existing /swapfile remains as fallback.
  zramSwap = {
    enable = true;
    memoryPercent = 50;
    algorithm = "zstd";
    priority = 5;
  };

  boot = {
    loader.systemd-boot.enable = true;
    loader.efi.canTouchEfiVariables = true;
    supportedFilesystems = ["ntfs"];
    kernelModules = [
      "v4l2loopback"
      "snd-seq"
      "snd-rawmidi"
      "kvm-amd"
    ];
    kernelParams = [
      "mem_sleep_default=deep"
      "usbcore.autosuspend=-1"
      "nvidia-drm.modeset=1"
      "nvidia-drm.fbdev=1"
    ];
    kernel.sysctl = {
      "kernel.perf_event_paranoid" = 1;
      "kernel.kptr_restrict" = 0;
    };
    extraModprobeConfig = ''
      options kvm_amd nested=1
      options nvidia NVreg_TemporaryFilePath=/mnt/ubuntu-storage/tmp
      options nvidia_modeset vblank_sem_control=0
    '';
  };

  users = {
    users.ryan = {
      createHome = true;
      isNormalUser = true;
      group = "users";
      home = "/home/ryan";
      uid = 1000;
      shell = pkgs.zsh;
      extraGroups = [
        "wheel"
        "libvirtd"
        "kvm"
        "qemu-libvirtd"
        "audio"
        "video"
        "networkmanager"
        "vglusers"
        "lxd"
        "jackaudio"
      ];
    };

    users.rishindu = {
      createHome = true;
      isNormalUser = true;
      group = "users";
      home = "/home/rishindu";
      uid = 1001;
      extraGroups = [
        "wheel"
        "libvirtd"
        "qemu-libvirtd"
        "audio"
        "video"
        "networkmanager"
        "vglusers"
        "lxd"
      ];
    };

    groups.libvirtd.members = ["ryan"];
  };

  programs.zsh = {
    enable = true;
    autosuggestions.enable = true;
    syntaxHighlighting.enable = true;
    ohMyZsh = {
      enable = true;
      theme = "robbyrussell";
      plugins = [
        "git"
        "sudo"
        "history"
        "dirhistory"
        "copyfile"
        "copypath"
      ];
    };
    shellAliases = {
      ll = "ls -l";
      la = "ls -la";
      l = "ls -lah";
    };
  };

  time.timeZone = "Asia/Colombo";

  fileSystems = {
    "/mnt/nixos-storage" = {
      device = "/dev/disk/by-uuid/9d21acb3-39de-4ed0-8f4f-0123ad151ef3";
      fsType = "xfs";
      options = [
        "defaults"
        "nofail"
      ];
    };

    "/mnt/ubuntu-storage" = {
      device = "/dev/disk/by-uuid/8cbe52d8-cd1e-4aab-a57f-97966a9fb055";
      fsType = "ext4";
      options = [
        "defaults"
        "nofail"
      ];
    };

    "/mnt/swap-storage" = {
      device = "/dev/disk/by-uuid/d4a5bffe-1f7b-4120-bc7e-dcced60866ce";
      fsType = "ext4";
      options = [
        "defaults"
        "nofail"
      ];
    };

    "/run/media/ryan/nixos" = {
      device = "/mnt/nixos-storage";
      fsType = "none";
      options = [
        "bind"
        "nofail"
      ];
    };

    "/run/media/ryan/ubuntu" = {
      device = "/mnt/ubuntu-storage";
      fsType = "none";
      options = [
        "bind"
        "nofail"
      ];
    };

    "/run/media/ryan/swap" = {
      device = "/mnt/swap-storage";
      fsType = "none";
      options = [
        "bind"
        "nofail"
      ];
    };
  };

  systemd = {
    tmpfiles.rules = ["d /mnt/ubuntu-storage/tmp 1777 root root -"];

    user.services.alsa-restore = {
      description = "Restore ALSA mixer state";
      after = [
        "pipewire.service"
        "wireplumber.service"
      ];
      serviceConfig = {
        Type = "oneshot";
        RemainAfterExit = true;
        ExecStart = "${pkgs.alsa-utils}/bin/alsactl -f /etc/asound.state restore";
      };
      wantedBy = ["default.target"];
    };

    services.nvidia-tdp = {
      description = "Set NVIDIA power limit";
      wantedBy = ["multi-user.target"];
      after = ["nvidia-persistenced.service"];
      requires = ["nvidia-persistenced.service"];
      serviceConfig = {
        Type = "oneshot";
        RemainAfterExit = true;
        ExecStart = "${config.hardware.nvidia.package.bin}/bin/nvidia-smi -i 0 --power-limit=95";
      };
    };
  };

  security.pam = {
    loginLimits = [
      {
        domain = "ryan";
        type = "soft";
        item = "nofile";
        value = "524288";
      }
      {
        domain = "ryan";
        type = "hard";
        item = "nofile";
        value = "524288";
      }
    ];
    services.hyprlock = {};
  };

  networking = {
    useDHCP = false;
    interfaces.enp34s0.useDHCP = true;
    interfaces.wlp3s0f0u8.useDHCP = true;
    networkmanager.enable = true;
    extraHosts = "";
    firewall.allowedTCPPorts = [6443];
  };

  services = {
    fstrim.enable = true;
    flatpak.enable = true;
    # teamviewer dropped (386 MB)
    # opensnitch: daemon-only application firewall (Go, no Qt UI). Connections
    # are logged and matched against the declarative rules below; upstream
    # default action is allow. Rules can also be authored ad hoc with
    # `nix shell nixpkgs#opensnitch-ui` (Qt UI only inside that shell).
    opensnitch = {
      enable = true;
      rules = { };
    };
    logmein-hamachi.enable = true;

    openssh = {
      enable = true;
      settings.X11Forwarding = true;
    };

    clamav = {
      daemon.enable = false;
      updater.enable = false;
    };

    # mullvad-vpn dropped (374 MB)
    xserver = {
      enable = true;
      videoDrivers = ["nvidia"];
      desktopManager.xterm.enable = false;
    };

    displayManager = {
      defaultSession = "hyprland";
      sddm = {
        enable = true;
        wayland.enable = true;
      };
    };

    gvfs = {
      enable = true;
      package = lib.mkForce pkgs.gnome.gvfs;
    };

    pulseaudio.enable = false;
    jack.jackd.enable = false;

    pipewire = {
      enable = true;
      alsa.enable = true;
      pulse.enable = true;
      jack.enable = true;
      wireplumber = {
        enable = true;
        extraConfig = {
          "wireplumber.conf" = {
            properties = {
              "alsa.rules" = [
                {
                  matches = [
                    {
                      "device.name" = "alsa_card.pci-0000_28_00.4";
                    }
                  ];
                  actions = {
                    update-props = {
                      "api.alsa.profile" = "output:analog-stereo+input:analog-stereo";
                    };
                  };
                }
              ];
            };
          };
        };
      };
    };

    blueman.enable = false;
    gnome.gnome-keyring.enable = true;
    avahi.enable = true;

    udev = {
      extraRules = ''
        KERNEL=="video*", SUBSYSTEM=="video4linux", MODE="0660", OWNER="ryan", GROUP="video"

        # Keep internal development partitions hidden from desktop automounters.
        SUBSYSTEM=="block", ENV{ID_FS_UUID}=="9d21acb3-39de-4ed0-8f4f-0123ad151ef3", ENV{UDISKS_IGNORE}="1"
        SUBSYSTEM=="block", ENV{ID_FS_UUID}=="8cbe52d8-cd1e-4aab-a57f-97966a9fb055", ENV{UDISKS_IGNORE}="1"
        SUBSYSTEM=="block", ENV{ID_FS_UUID}=="d4a5bffe-1f7b-4120-bc7e-dcced60866ce", ENV{UDISKS_IGNORE}="1"

        # Force keyboard builtin for mouse so hwdb KEYBOARD_KEY_* mappings apply.
        # Mice are tagged ID_INPUT_MOUSE, not ID_INPUT_KEY, so 60-evdev.rules
        # skips the keyboard builtin. IMPORT builtin runs inline and applies
        # the scancode->keycode mappings from extraHwdb above.
        SUBSYSTEM=="input", KERNEL=="event*", ATTRS{idVendor}=="1c4f", IMPORT{builtin}="hwdb --subsystem=input --lookup-prefix=evdev:", RUN{builtin}+="keyboard"
      '';

      # Disable mouse thumb/side buttons (BTN_SIDE=90004, BTN_EXTRA=90005)
      # at the kernel input layer. Works on X11 and Wayland with no daemon.
      extraHwdb = ''
        evdev:input:b0003v1C4Fp0048e0110*
         KEYBOARD_KEY_90004=reserved
         KEYBOARD_KEY_90005=reserved
      '';
    };
  };

  virtualisation = {
    libvirtd.enable = true;
    spiceUSBRedirection.enable = true;
    # docker dropped: libvirtd/qemu covers VMs; podman via nix shell if ever needed
  };

  programs = {
    virt-manager.enable = true;
    nm-applet.enable = true;
    haguichi.enable = true;

    hyprland = {
      enable = true;
      xwayland.enable = true;
      # Stable 26.11 ships hyprland 0.57.2 — past the 0.56 fix for waybar
      # ext-workspace-v1 activation (waybar #5008/#5198), so no unstable
      # pinning is needed anymore.
      package = pkgs.hyprland;
      portalPackage =
        pkgs.xdg-desktop-portal-hyprland;
    };

    dconf.enable = true;
    droidcam.enable = true;
    gamemode.enable = true;

    nix-ld = {
      enable = true;
      libraries = [openssl];
    };

    direnv = {
      enable = true;
      nix-direnv.enable = true;
    };

    steam = {
      enable = true;
      extraPackages = [
        gamescope
        steamtinkerlaunch
        vkbasalt
      ];
    };
  };

  xdg.portal = {
    enable = true;
    extraPortals = [pkgs.xdg-desktop-portal-gtk];
    config.common.default = "*";
  };

  hardware = {
    bluetooth.enable = false;

    nvidia = {
      open = false;
      package = config.boot.kernelPackages.nvidiaPackages.legacy_580;

      powerManagement.enable = true;
      nvidiaSettings = true;
      nvidiaPersistenced = true;
      modesetting.enable = true;
    };

    graphics = {
      enable = true;
      enable32Bit = true;
      extraPackages = [libGL];
    };

    opentabletdriver = {
      enable = true;
      daemon.enable = true;
    };
  };

  environment.etc."X11/xorg.conf.d/20-nvidia-coolbits.conf".text = ''
    Section "OutputClass"
      Identifier "nvidia"
      MatchDriver "nvidia-drm"
      Driver "nvidia"
      Option "Coolbits" "28"
    EndSection
  '';

  environment.etc."asound.state" = {
    source = ./asound.state;
    mode = "0644";
  };

  fonts = {
    packages = with pkgs; [
      source-code-pro
      liberation_ttf
      dejavu_fonts
      open-sans

      noto-fonts
      noto-fonts-cjk-sans
      noto-fonts-color-emoji

      nerd-fonts.symbols-only
    ];

    fontDir.enable = true;

    fontconfig.defaultFonts = {
      monospace = [
        "Source Code Pro"
        "Symbols Nerd Font"
        "Noto Color Emoji"
      ];
      sansSerif = [
        "Open Sans"
        "Noto Sans"
        "Noto Color Emoji"
      ];
      serif = [
        "Liberation Serif"
        "Noto Serif"
        "Noto Color Emoji"
      ];
      emoji = ["Noto Color Emoji"];
    };
  };

  environment.systemPackages = with pkgs; let
    isLinux = pkgs.stdenv.hostPlatform.isLinux;
    isX86Linux = pkgs.stdenv.hostPlatform.system == "x86_64-linux";

    # --- Python env dropped (5.3 GB closure): uv covers per-project Python
    # --- (`uv run --with pygame ...`); nothing here is needed system-wide.

    # --- Dev tools groups (inline from dev-pkgs.nix) ---
    devTools = rec {
      # Small CLI/dev-shell basics.
      shellCore = with pkgs; [
        git
        jq
        fzf
        ripgrep-all
        lua
        fd
        ripgrep
        tree
        file
        unzip
        zip
        zstd
        ccache
        shellcheck
        shfmt
        ghostty
        wezterm
        tmux
        neovim
        rtk
        go
        soupault
      ];

      # Nix/flake/dev-shell tooling.
      nix = with pkgs; [
        cachix
        nixfmt
        nixpkgs-fmt
        nixos-option
        nix-du
        nix-prefetch-git
        nix-index
        nix-ld
        nil
        nixd
      ];

      # JS/web/project tooling.
      web = with pkgs; [
        nodejs
        pnpm
        sass
        asar
        mkcert
        flyctl
        entr
      ];

      # SQLite and small local DB tooling.
      db = with pkgs; [
        sqlite
        sqlite-utils
        sqlitebrowser
        sqlitecpp
        sqldiff
      ];

      # C/C++/Zig compilers.
      cppCompilers = with pkgs; [
        clang
        # gcc dropped: zig drives C/C++; clang stays for clangd. libstdc++
        # remains via C++ app closures; libgccjit unused (no emacs).
        zig
      ];

      # Build/link tooling.
      cppBuildLink = with pkgs; [
        bintools-unwrapped
        cmake
        gnumake
        mold
        ninja
        pkg-config
      ];

      # Site build extras (hugo pipeline): dart-sass transpiles SCSS via
      # resources | toCSS; hugo's extended libsass is upstream-frozen.
      siteTools = with pkgs; [
        dart-sass
      ];

      # LLVM runtime/toolchain pieces.
      cppLlvmRuntime = with pkgs; [
        clang-tools
        llvmPackages.compiler-rt
        llvmPackages.libcxx
        llvmPackages.lld
        llvmPackages.llvm
        graphviz
      ];

      # Static analysis/indexing/formatting.
      cppStaticAnalysis = with pkgs; [
        ccls
        cppcheck
        # include-what-you-use dropped: unused, and it pinned clang/llvm-22 (1.5 GB)
        universal-ctags
        uncrustify
      ];

      # Native debugging.
      cppDebug = with pkgs;
        [
          gdb
          lldb
          valgrind
        ]
        ++ lib.optionals isX86Linux (
          with pkgs; [
            rr
          ]
        );

      # Parser/codegen tools.
      cppParsingCodegen = with pkgs; [
        bison
        flex
        tree-sitter
      ];

      # Interactive C++.
      cppInteractive = with pkgs; [
      ];

      # WebAssembly / browser-native tooling.
      wasm = with pkgs; [
        binaryen
        # emscripten dropped: freestanding wasm chain is zig cc (cm-c samples);
        # emscripten pins its own llvm/clang (~2.5 GB with libs)
      ];

      # Vulkan runtime/dev tools.
      vulkanRuntimeDev = lib.optionals isLinux (
        with pkgs; [
          vulkan-headers
          vulkan-loader
          vulkan-tools
          vulkan-validation-layers
          vulkan-extension-layer
        ]
      );

      # Shader toolchain.
      shaderToolchain = lib.optionals isLinux (
        with pkgs; [
          shader-slang
          shaderc
          glslang
          spirv-cross
          spirv-headers
          spirv-tools
        ]
      );

      # GPU debugging. RenderDoc is mostly relevant on x86 Linux.
      gpuDebug = lib.optionals isX86Linux (
        with pkgs; [
          renderdoc
        ]
      );

      # CPU profiling.
      profilingCpu = with pkgs; [
        perf
        flamegraph
        hotspot
        gperftools
      ];

      # Memory profiling.
      profilingMemory = with pkgs; [
        heaptrack
        kdePackages.kcachegrind
      ];

      # Kernel/system tracing.
      tracingKernel = with pkgs; [
        # bpftrace dropped (bcc + private llvm-21 lib, ~700 MB):
        # `nix shell nixpkgs#bpftrace` when needed
        kernelshark
        sysprof
        trace-cmd
      ];

      # Instrumentation profiler.
      profilingInstrumentation = with pkgs; [
        tracy
      ];

      # Python project tooling. (poetry dropped: uv covers per-project python)
      python = with pkgs; [
        uv
      ];

      # Mostly headless dev shell.
      headless =
        shellCore
        ++ nix
        ++ web
        ++ db
        ++ cppCompilers
        ++ cppBuildLink
        ++ cppLlvmRuntime
        ++ cppStaticAnalysis
        ++ cppDebug
        ++ cppParsingCodegen
        ++ cppInteractive
        ++ python;

      # Explicit graphics/game/native-app dev layer.
      graphics = vulkanRuntimeDev ++ shaderToolchain ++ gpuDebug;

      # Full local dev inventory.
      full =
        headless
        ++ wasm
        ++ graphics
        ++ profilingCpu
        ++ profilingMemory
        ++ siteTools
        ++ tracingKernel
        ++ profilingInstrumentation;
    };

    # --- Libraries (inline from dev-pkgs.nix) ---
    devLibs = rec {
      # Core build/runtime libraries whose dev outputs/headers/pkg-config metadata
      # are useful inside project shells.
      core = with pkgs; [
        zlib
        openssl
        libffi

        sqlite
        sqlitecpp

        cppzmq
        libgccjit

        llvmPackages.libclang
        llvmPackages.llvm
      ];

      # Graphics/windowing/input/rendering libraries.
      graphics = lib.optionals isLinux (
        with pkgs; [
          SDL2

          libGL
          libxkbcommon

          wayland
          wayland-protocols

          libx11
          libxext
          libxi
          libxxf86vm

          vulkan-headers
          vulkan-loader
          vulkan-validation-layers
          vulkan-extension-layer
        ]
      );

      full = core ++ graphics;
    };

    # OS/rescue/shell basics that are not specifically dev-shell inventory.
    pkgsShellCore = [
      vim
      wget
      ripgrep-all
      silver-searcher-ng
      btop
      gron
      go-org
      groff
      gnupg
      elinks
      fbida
      pinentry-gnome3
      busybox
      starship
      erdtree
    ];

    pkgsFileArchiveDisk = [
      aria2
      bat
      bchunk
      colordiff
      cpulimit
      desktop-file-utils
      dpkg
      evtest
      exfatprogs
      findutils
      gparted
      gptfdisk
      grub2_efi
      httrack
      hwinfo
      ifmetric
      inxi
      qdirstat
      lshw
      lsix
      ncdu
      nethogs
      newt
      p7zip
      parallel
      parted
      pciutils
      smartmontools
      subversion
      trash-cli
      unrar
      xfsprogs
      cdrtools
      syslinux
      xorriso
    ];

    pkgsNetworkRemote = [
      autossh
      awscli2
      cloudflared
      iproute2
      libpcap
      garage_2
      mosh
      ngrok
      nmap
      # opensnitch-ui dropped: hard qtwebengine consumer
      remmina
      samba
      sshfs
      tcpdump
      tigervnc
      tor
      torsocks
      wireshark
    ];

    pkgsCommsPresence = [
      # cheese dropped (107 MB exclusive + gst/gvfs drag): droidcam covers the
      # webcam; ffmpeg/pipewire capture if needed
      # telegram-desktop dropped (324 MB own): web.telegram.org in firefox
      # covers it; qtwebengine/webkit chains it held go with it
    ];

    pkgsWaylandHypr = [
      grim
      hyprlock
      hyprpaper
      rofi
      slurp
      swappy
      waybar
      wl-clipboard
    ];

    pkgsDesktopCommon = [
      autokey
      conky
      dmenu
      dunst
      feh
      flameshot
      glava
      guake
      ksnip
      libnotify
      maim
      polkit_gnome
      # 26.11's system-path no longer aggregates libexec at all (sw/ carries
      # only bin/etc/lib/sbin/share); expose the agent on PATH instead and
      # exec it by name from hyprland.conf
      (pkgs.runCommand "polkit-gnome-agent-symlink" { }
        "mkdir -p $out/bin && ln -s ${pkgs.polkit_gnome}/libexec/polkit-gnome-authentication-agent-1 $out/bin/polkit-gnome-authentication-agent-1")
      st
      tilda
      # tilix dropped: 4th terminal; dragged ldc + llvm-18 (~1.4 GB total)
      # ulauncher dropped: unused; rofi holds all launcher binds
      virtualgl
      volctl
      xclip
      xdotool
      xterm
      yad
      # zenity declaration dropped (246 MB exclusive: flite/freepats speech
      # synth + gst-plugins-bad): the binary stays available via the steam
      # FHS env / winetricks chains that pull it anyway
    ];

    pkgsDesktopKdeQt = [
      kdePackages.ark
      kdePackages.kalarm
    ];

    # X11 inspection/compat utilities.
    pkgsX11Tools = [
      xdpyinfo
      xev
      xhost
      xmessage
      xmodmap
      xprop
      xrandr
      xwininfo
    ];

    pkgsXfceCompat = [
      thunar
      thunar-volman
      tumbler
      xfce4-screenshooter
      xfce4-whiskermenu-plugin
    ];

    pkgsBrowsers = [
      tor-browser
      inputs.firefox.packages.${pkgs.stdenv.hostPlatform.system}.firefox-nightly-bin
    ];

    # Non-core web/network user tools.
    pkgsWebUserTools = [
      filezilla
      speedtest-cli
    ];

    pkgsDocsWriting = [
      abiword
      # calibre (3.1 GB closure) -> foliate (lightweight epub reader)
      foliate
      zathura # keyboard-driven PDF reader (foliate covers epubs)
      # djvu2pdf was removed in 26.11 (unmaintained); djvulibre's ddjvu
      # covers DJVU -> anything via `ddjvu -format=pdf`.
      djvulibre
      exiftool
      ghostscript
      graphviz
      kdePackages.kate
      kdePackages.okular
      ocamlPackages.cpdf
      pandoc
      pdftk
      poppler-utils
      vale
      yacreader
    ];

    pkgsAudioCore = [
      alsa-tools
      alsa-utils
      pavucontrol
      pipewire
      qpwgraph
      wireplumber
    ];

    pkgsAudioProduction = [
      # audacity dropped (58 MB exclusive): reaper covers recording/editing
      csound
      reaper
      sox
      easyeffects # audio DSP; restored 2026-12-12 (HM dotfiles hold per-device EQ)
    ];

    pkgsVideoMedia = [
      ffmpeg-full
      mkvtoolnix
      vlc
      pkgs.wl-screenrec
    ];

    pkgsArtImage3d = [
      blender
      inkscape
      openimageio
    ];

    pkgsEducationMiscGui = [
      # hakuneko removed: nixpkgs marks 6.1.7 insecure (Electron 6, EOL 2020).
      # Restore with + hakuneko and nixpkgs.config.permittedInsecurePackages.
      input-remapper
      # jmtpfs removed in 26.11 (unmaintained); gvfs handles MTP in the
      # desktop session, simple-mtpfs if CLI mounting is ever needed
      lightspark
      pspp
    ];

    pkgsDbServices = [
      isso
    ];

    pkgsSystemHeaders = [
      linuxHeaders
      linuxKernel.packages.linux_6_6.v4l2loopback
    ];

    pkgsAndroid = [
      android-tools
      watchman
      wmname
    ];

    # Minimal CUDA toolkit for Bend `gen-cu` → `.cu` compilation (~160 MB vs 2-3 GB cudatoolkit).
    # Uncomment when you actually compile Bend CUDA output; remove after.
    # Requires: nixpkgs.config.cudaSupport = true; allowUnfree = true.
    # cudaMinimal = with cudaPackages; [
    #   cuda_nvcc         # nvcc compiler driver + compiler headers; invokes host compiler (clang) for host code
    #   cuda_cudart       # libcudart.so + cuda_runtime.h; runtime API (cudaMalloc, cudaLaunchKernel, cudaMemcpy, streams/events)
    #   cuda_cccl         # CCCL headers (block_load.cuh, nv/target); HVM/Bend kernels use for block-level reductions/scans
    #   cuda_nvrtc        # nvrtc.h + libnvrtc.so; runtime compilation (JIT) for SM-specific kernels at startup
    #   # cuda_crt NOT needed: host_config.h moved to cuda_crt in CUDA 13+; we're on Pascal → CUDA 12 max
    # ];

    pkgsGameLaunchCompat = [
      appimage-run
      protontricks
      vkbasalt-cli
      winetricks
    ];

    pkgsGamesNative = [
      darkplaces
      quakespasm
    ];

    pkgsEmulation = [
      # kega-fusion removed in 26.11 (unmaintained, GTK2) -> mednafen per
      # nixpkgs suggestion
      mednafen
      libjpeg8
      mednafen
    ];

    pkgsIdeEditorsAgents = [
      llama-cpp-vulkan
    ];
  in
    lib.unique (
      pkgsShellCore
      ++ pkgsFileArchiveDisk
      ++ pkgsNetworkRemote
      ++ pkgsCommsPresence
      ++ pkgsWaylandHypr
      ++ pkgsDesktopCommon
      ++ pkgsDesktopKdeQt
      ++ pkgsX11Tools
      ++ pkgsXfceCompat
      ++ pkgsBrowsers
      ++ pkgsWebUserTools
      ++ pkgsDocsWriting
      ++ pkgsAudioCore
      ++ pkgsAudioProduction
      ++ pkgsVideoMedia
      ++ pkgsArtImage3d
      ++ pkgsEducationMiscGui
      ++ pkgsDbServices
      ++ pkgsSystemHeaders
      ++ pkgsAndroid
      ++ pkgsGameLaunchCompat
      ++ pkgsGamesNative
      ++ pkgsEmulation
      ++ pkgsIdeEditorsAgents
      # Full dev toolchain + libraries inlined (was devPkgs.systemPackages)
      ++ devTools.full
      ++ devLibs.full
    );

  system.stateVersion = "21.11";
}
