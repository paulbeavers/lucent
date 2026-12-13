# shellcheck shell=bash disable=SC2034
# What install.sh installs on Ubuntu, group for group as packages-arch.sh does.

PKGS_BASE=(
    build-essential git curl wget man-db manpages
    xdg-user-dirs xdg-utils
    unzip zip 7zip
    # add-apt-repository, and checking Mozilla's repository key.
    software-properties-common ca-certificates gnupg
    nano
)

# mesa-vulkan-drivers carries every Mesa Vulkan driver, and va-driver-all every
# VA-API one, so the card adds little.
PKGS_GPU=(
    mesa-vulkan-drivers vulkan-tools libvulkan1
    libva2 vainfo va-driver-all mesa-utils
    xwayland
)
PKGS_GPU_AMD=()
PKGS_GPU_INTEL=( intel-media-va-driver )
PKGS_GPU_INTEL_OLD=( i965-va-driver )
# Which branch of NVIDIA's driver a card wants is for ubuntu-drivers to say.
PKGS_GPU_NVIDIA=()
PKGS_GPU_VIRTUAL=()
PKGS_GPU_UNKNOWN=()
# 32-bit is a foreign architecture here, and steam:i386 pulls its own stack.
PKGS_GPU32=()
PKGS_GPU32_AMD=()
PKGS_GPU32_INTEL=()
PKGS_GPU32_NVIDIA=()

PKGS_BROADCOM=( broadcom-sta-dkms dkms linux-headers-generic )

PKGS_AUDIO=(
    pipewire pipewire-audio pipewire-alsa pipewire-pulse pipewire-jack
    wireplumber pavucontrol playerctl
    alsa-utils alsa-ucm-conf
)
# PC sound firmware: an arm64 machine has its own stack.
if [[ $ARCH == x86_64 ]]; then PKGS_AUDIO+=( firmware-sof-signed ); fi

# hyprland and the hypr* tools come from a PPA: see system-ubuntu.sh.
PKGS_HYPRLAND=(
    hyprland uwsm
    swaybg hyprlock hypridle hyprpicker hyprsunset
    hyprpolkitagent hyprland-guiutils
    xdg-desktop-portal-hyprland xdg-desktop-portal-gtk
    qtwayland5 qt6-wayland
)
PKGS_DESKTOP=(
    wofi mako-notifier libnotify-bin
    foot
    thunar thunar-volman thunar-archive-plugin tumbler file-roller
    gvfs gvfs-backends gvfs-fuse udiskie
    network-manager-gnome
    gnome-keyring
    # lucent-config needs it. Arch and Fedora ship it inside polkit.
    pkexec
    swayosd brightnessctl
    grim slurp swappy wl-clipboard cliphist
    nwg-look nwg-displays
    imv mpv
    imagemagick jq
    # PyGObject, its cairo integration and GTK 4's typelib, for lucent-config.
    python3-gi python3-gi-cairo gir1.2-gtk-4.0
    # Not in 26.04, where system-ubuntu.sh builds it.
    quickshell
    dconf-cli
)
# The Nerd Fonts are not packaged: see install_nerd_fonts.
PKGS_FONTS=(
    fonts-jetbrains-mono
    fonts-font-awesome
    fonts-noto-core fonts-noto-mono
    fonts-noto-color-emoji fonts-noto-cjk
)
# libgtk-*-bin and not the libraries, whose names change with the ABI.
PKGS_THEME=(
    papirus-icon-theme adwaita-icon-theme gnome-themes-extra
    libgtk-3-bin libgtk-4-bin
)
PKGS_APPS=( firefox neovim vim )
PKGS_SHELL=( fastfetch btop ripgrep fd-find bat eza fzf zoxide starship bash-completion lazygit )
PKGS_LOGIN=( greetd tuigreet )
# PipeWire sees no Bluetooth audio device without libspa-0.2-bluetooth.
PKGS_BLUETOOTH=( bluez blueman libspa-0.2-bluetooth )
PKGS_GAMING=( steam gamemode mangohud )
