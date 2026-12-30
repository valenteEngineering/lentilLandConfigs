#!/usr/bin/env bash
# ===================================================================================
#
#          FILE: setUpOs.sh
#
#         USAGE: ./setUpOs.sh            (from a clone of this repo)
#                bash <(curl -fsSL https://raw.githubusercontent.com/valenteEngineering/lentilLandConfigs/master/setUpOs.sh)
#
#   DESCRIPTION: Turn a fresh Ubuntu 26.04 desktop install into the lentilLand
#                setup: Hyprland (apt) on GDM, Ghostty + zsh, Neovim (LNvim),
#                dev toolchains, and every dotfile in this repo linked in place.
#
#                Safe to re-run: each step checks before it acts, and any
#                existing config it would replace is moved to <name>.bak-<date>.
#
# ===================================================================================

# --- Options (override from the environment: INSTALL_CAD=0 ./setUpOs.sh) ---------
INSTALL_X11="${INSTALL_X11:-1}"               # i3 + polybar fallback session
INSTALL_CAD="${INSTALL_CAD:-1}"               # KiCad
INSTALL_FIREFOX_DEB="${INSTALL_FIREFOX_DEB:-1}" # Firefox from mozillateam PPA instead of the snap
INSTALL_NVIDIA_CT="${INSTALL_NVIDIA_CT:-0}"   # nvidia-container-toolkit (NVIDIA GPU + docker)
REPO_URL="https://github.com/valenteEngineering/lentilLandConfigs.git"
REPO_DIR="${REPO_DIR:-$HOME/lentilLandConfigs}"
NVIM_CONFIG_URL="https://github.com/valenteEngineering/LNvim_Config.git"
NERD_FONT_VERSION="v3.4.0"

# --- Colors / logging ----------------------------------------------------------------
GREEN='\033[0;32m'; RED='\033[0;31m'; YELLOW='\033[1;33m'; NC='\033[0m'
WORK_DIR="$HOME/osSetUp"
LOG_FILE="$WORK_DIR/setup_log.txt"
STAMP="$(date +%Y%m%d-%H%M%S)"
ARCH_DEB="$(dpkg --print-architecture)"

# step "Description" command [args...]   (use a function for anything compound)
step() {
    local msg=$1; shift
    echo -e "${YELLOW}--- ${msg} ---${NC}"
    if "$@"; then
        echo -e "${GREEN}SUCCESS:${NC} ${msg}"; echo "SUCCESS: ${msg}" >> "$LOG_FILE"
    else
        echo -e "${RED}FAILURE:${NC} ${msg}"; echo "FAILURE: ${msg}" >> "$LOG_FILE"
    fi
    echo
}

have() { command -v "$1" >/dev/null 2>&1; }
pkg_list() { grep -vE '^\s*(#|$)' "$1" | awk '{print $1}'; }

# Download the newest GitHub release asset whose name matches a regex.
#   gh_asset <owner/repo> <regex> <outfile>
gh_asset() {
    local url
    url=$(curl -fsSL "https://api.github.com/repos/$1/releases/latest" \
        | jq -r --arg re "$2" '.assets[] | select(.name | test($re)) | .browser_download_url' | head -1)
    [ -n "$url" ] || { echo "no asset matching '$2' in $1" >&2; return 1; }
    curl -fsSL -o "$3" "$url"
}

# Install binary <name> from a GitHub release archive (tar.gz / zip / bare binary).
#   gh_bin <owner/repo> <asset-regex> <binary-name> [dest-dir]
gh_bin() {
    local repo=$1 re=$2 name=$3 dest=${4:-$HOME/.local/bin} tmp
    tmp=$(mktemp -d)
    gh_asset "$repo" "$re" "$tmp/asset" || return 1
    case "$(file -b "$tmp/asset")" in
        gzip*)   tar -xzf "$tmp/asset" -C "$tmp" ;;
        XZ*)     tar -xJf "$tmp/asset" -C "$tmp" ;;
        Zip*)    unzip -q "$tmp/asset" -d "$tmp" ;;
        *)       mv "$tmp/asset" "$tmp/$name" ;;
    esac
    local bin
    bin=$(find "$tmp" -type f -name "$name" | head -1)
    [ -n "$bin" ] || { echo "$name not found in $repo asset" >&2; return 1; }
    mkdir -p "$dest"
    install -m 755 "$bin" "$dest/$name"
    rm -rf "$tmp"
}

# Symlink <repo path> to <target>, moving any real file/dir there aside first.
link() {
    local src=$1 dst=$2
    mkdir -p "$(dirname "$dst")"
    if [ -L "$dst" ]; then
        [ "$(readlink -f "$dst")" = "$(readlink -f "$src")" ] && return 0
        rm "$dst"
    elif [ -e "$dst" ]; then
        mv "$dst" "$dst.bak-$STAMP"
        echo "  moved existing $dst -> $dst.bak-$STAMP"
    fi
    ln -s "$src" "$dst"
}

# Write a deb822 .sources file + keyring for a third-party repo.
#   add_repo <name> <key-url> <uri> <suite> <components>
add_repo() {
    local name=$1 key=$2 uri=$3 suite=$4 comps=$5
    local keyring="/etc/apt/keyrings/$name.gpg"
    sudo install -d -m 0755 /etc/apt/keyrings
    curl -fsSL "$key" | sudo gpg --batch --yes --dearmor -o "$keyring" || return 1
    sudo chmod a+r "$keyring"
    sudo tee "/etc/apt/sources.list.d/$name.sources" >/dev/null <<EOF
Types: deb
URIs: $uri
Suites: $suite
Components: $comps
Architectures: $ARCH_DEB
Signed-By: $keyring
EOF
}

# apt install a list file: one batch, then one at a time if the batch fails.
apt_install_list() {
    local list=$1 pkgs failed=()
    mapfile -t pkgs < <(pkg_list "$list")
    sudo DEBIAN_FRONTEND=noninteractive apt-get install -y "${pkgs[@]}" && return 0
    echo "  batch install failed, retrying one at a time"
    for p in "${pkgs[@]}"; do
        sudo DEBIAN_FRONTEND=noninteractive apt-get install -y "$p" >/dev/null 2>&1 || failed+=("$p")
    done
    [ ${#failed[@]} -eq 0 ] || { echo "  could not install: ${failed[*]}"; return 1; }
}

# --- Steps -----------------------------------------------------------------------------

get_repo() {
    local here
    here="$(cd "$(dirname "${BASH_SOURCE[0]}")" 2>/dev/null && pwd)"
    if [ -n "$here" ] && [ -d "$here/config/hypr" ]; then
        REPO_DIR="$here"
    elif [ -d "$REPO_DIR/.git" ]; then
        git -C "$REPO_DIR" pull --ff-only || true
    else
        git clone "$REPO_URL" "$REPO_DIR"
    fi
    PKG_DIR="$REPO_DIR/packages"
}

repo_docker() {
    . /etc/os-release
    add_repo docker https://download.docker.com/linux/ubuntu/gpg \
        https://download.docker.com/linux/ubuntu "$VERSION_CODENAME" stable
}
repo_vscode() {
    # stop the `code` package from writing a second, conflicting vscode repo entry
    echo "code code/add-microsoft-repo boolean false" | sudo debconf-set-selections
    add_repo vscode https://packages.microsoft.com/keys/microsoft.asc \
        https://packages.microsoft.com/repos/code stable main
}
repo_slack() {
    add_repo slack https://packagecloud.io/slacktechnologies/slack/gpgkey \
        https://packagecloud.io/slacktechnologies/slack/debian/ jessie main
}
repo_firefox() {
    sudo add-apt-repository -y -n ppa:mozillateam/ppa || return 1
    sudo tee /etc/apt/preferences.d/mozilla-firefox >/dev/null <<'EOF'
Package: *
Pin: release o=LP-PPA-mozillateam
Pin-Priority: 1001

Package: firefox
Pin: version 1:1snap*
Pin-Priority: -1
EOF
}
repo_nvidia_ct() {
    curl -fsSL https://nvidia.github.io/libnvidia-container/gpgkey \
        | sudo gpg --batch --yes --dearmor -o /usr/share/keyrings/nvidia-container-toolkit-keyring.gpg
    curl -fsSL https://nvidia.github.io/libnvidia-container/stable/deb/nvidia-container-toolkit.list \
        | sed 's#deb https://#deb [signed-by=/usr/share/keyrings/nvidia-container-toolkit-keyring.gpg] https://#' \
        | sudo tee /etc/apt/sources.list.d/nvidia-container-toolkit.list >/dev/null
}

install_chrome() {
    have google-chrome && return 0
    wget -q -O "$WORK_DIR/chrome.deb" https://dl.google.com/linux/direct/google-chrome-stable_current_amd64.deb \
        && sudo apt-get install -y "$WORK_DIR/chrome.deb"
}

install_tailscale() {
    have tailscale && return 0
    curl -fsSL https://tailscale.com/install.sh | sh
}

swap_firefox_snap() {
    snap list firefox >/dev/null 2>&1 && sudo snap remove firefox
    sudo apt-get install -y --allow-downgrades firefox
}

install_flatpaks() {
    flatpak remote-add --user --if-not-exists flathub https://dl.flathub.org/repo/flathub.flatpakrepo || return 1
    pkg_list "$PKG_DIR/flatpak.txt" | xargs -r flatpak install --user -y flathub
}

install_snaps() {
    local p rc=0
    for p in $(pkg_list "$PKG_DIR/snap.txt"); do
        snap list "$p" >/dev/null 2>&1 || sudo snap install "$p" || rc=1
    done
    return $rc
}

install_nerd_font() {
    fc-list | grep -q "JetBrainsMono Nerd Font" && return 0
    mkdir -p ~/.local/share/fonts/JetBrainsMono
    wget -q -O "$WORK_DIR/JetBrainsMono.zip" \
        "https://github.com/ryanoasis/nerd-fonts/releases/download/${NERD_FONT_VERSION}/JetBrainsMono.zip" \
        && unzip -o -q "$WORK_DIR/JetBrainsMono.zip" -d ~/.local/share/fonts/JetBrainsMono \
        && fc-cache -f
}

install_neovim() {
    local tmp; tmp=$(mktemp -d)
    curl -fsSL -o "$tmp/nvim.tar.gz" https://github.com/neovim/neovim/releases/latest/download/nvim-linux-x86_64.tar.gz || return 1
    rm -rf ~/.local/opt/nvim && mkdir -p ~/.local/opt ~/.local/bin
    tar -xzf "$tmp/nvim.tar.gz" -C ~/.local/opt && mv ~/.local/opt/nvim-linux-x86_64 ~/.local/opt/nvim
    ln -sfn ~/.local/opt/nvim/bin/nvim ~/.local/bin/nvim
    rm -rf "$tmp"
}

install_nvim_config() {
    [ -d ~/.config/nvim/.git ] && return 0
    [ -e ~/.config/nvim ] && mv ~/.config/nvim ~/.config/nvim.bak-"$STAMP"
    git clone "$NVIM_CONFIG_URL" ~/.config/nvim
}

install_yazi() {
    local tmp; tmp=$(mktemp -d)
    gh_asset sxyazi/yazi 'yazi-x86_64-unknown-linux-gnu\.zip$' "$tmp/yazi.zip" || return 1
    unzip -q "$tmp/yazi.zip" -d "$tmp"
    install -m 755 "$tmp"/yazi-*/yazi "$tmp"/yazi-*/ya ~/.local/bin/
    rm -rf "$tmp"
}

install_starship() {
    have starship && return 0
    curl -fsSL https://starship.rs/install.sh | sh -s -- -y
}

install_micromamba() {
    [ -x ~/.local/bin/micromamba ] && return 0
    curl -fsSL https://micro.mamba.pm/api/micromamba/linux-64/latest | tar -xj -C ~/.local bin/micromamba
}

install_uv() {
    have uv && return 0
    curl -LsSf https://astral.sh/uv/install.sh | env UV_NO_MODIFY_PATH=1 sh
}

install_rustup() {
    [ -x ~/.cargo/bin/rustup ] && return 0
    curl --proto '=https' --tlsv1.2 -fsSL https://sh.rustup.rs | sh -s -- -y --no-modify-path
}

install_nvm_node() {
    export NVM_DIR="$HOME/.nvm"
    if [ ! -s "$NVM_DIR/nvm.sh" ]; then
        local ver
        ver=$(curl -fsSL https://api.github.com/repos/nvm-sh/nvm/releases/latest | jq -r .tag_name)
        curl -fsSL "https://raw.githubusercontent.com/nvm-sh/nvm/${ver}/install.sh" | PROFILE=/dev/null bash || return 1
    fi
    . "$NVM_DIR/nvm.sh"
    nvm install --lts && nvm alias default 'lts/*'
}

install_npm_globals() {
    export NVM_DIR="$HOME/.nvm"; . "$NVM_DIR/nvm.sh" || return 1
    pkg_list "$PKG_DIR/npm-global.txt" | xargs -r npm install -g
}

install_deno() {
    [ -x ~/.deno/bin/deno ] && return 0
    gh_bin denoland/deno '^deno-x86_64-unknown-linux-gnu\.zip$' deno "$HOME/.deno/bin"
}

install_pixi() {
    [ -x ~/.pixi/bin/pixi ] && return 0
    curl -fsSL https://pixi.sh/install.sh | PIXI_NO_PATH_UPDATE=1 bash
}

install_python_tools() {
    local rc=0
    pipx install grip     || rc=1
    pipx install jiratui  || rc=1
    ~/.local/bin/uv tool install rich-cli || rc=1
    return $rc
}

install_go_tools() {
    GOPATH="$HOME/.go" go install github.com/kopecmaciej/vi-mongo@latest
}

install_lazygit() {
    gh_bin jesseduffield/lazygit 'lazygit_.*_[Ll]inux_x86_64\.tar\.gz$' lazygit
}

install_syncthing_v2() {
    gh_bin syncthing/syncthing 'syncthing-linux-amd64-v.*\.tar\.gz$' syncthing
}

install_gcm() {
    if ! have git-credential-manager; then
        gh_asset git-ecosystem/git-credential-manager 'gcm-linux[-_](x64|amd64)[-.][0-9.]+\.deb$' "$WORK_DIR/gcm.deb" \
            && sudo apt-get install -y "$WORK_DIR/gcm.deb" || return 1
    fi
    git config --global credential.credentialStore secretservice
    git-credential-manager configure
}

link_dotfiles() {
    local d
    for d in hypr waybar ghostty kitty yazi mako lazygit btop; do
        link "$REPO_DIR/config/$d" "$HOME/.config/$d"
    done
    if [ "$INSTALL_X11" = 1 ]; then
        link "$REPO_DIR/config/i3" "$HOME/.config/i3"
        link "$REPO_DIR/config/polybar" "$HOME/.config/polybar"
    fi
    link "$REPO_DIR/config/starship.toml" "$HOME/.config/starship.toml"
    link "$REPO_DIR/config/wireplumber/wireplumber.conf.d/51-bluez-autoswitch.conf" \
         "$HOME/.config/wireplumber/wireplumber.conf.d/51-bluez-autoswitch.conf"
    link "$REPO_DIR/config/systemd/user/syncthing.service.d/v2.conf" \
         "$HOME/.config/systemd/user/syncthing.service.d/v2.conf"
    link "$REPO_DIR/home/zshrc" "$HOME/.zshrc"
    link "$REPO_DIR/home/tmux.conf" "$HOME/.tmux.conf"

    # personal scripts
    for f in "$REPO_DIR"/bin/*; do link "$f" "$HOME/.local/bin/$(basename "$f")"; done

    # .desktop overrides need an absolute $HOME
    mkdir -p ~/.local/share/applications
    for f in "$REPO_DIR"/applications/*.desktop; do
        sed "s|@HOME@|$HOME|g" "$f" > ~/.local/share/applications/"$(basename "$f")"
    done

    # machine-local files Hyprland sources (never committed)
    [ -e "$REPO_DIR/config/hypr/monitors.conf" ] || cp "$REPO_DIR/config/hypr/monitors.conf.example" "$REPO_DIR/config/hypr/monitors.conf"
    [ -e "$REPO_DIR/config/hypr/local.conf" ]    || cp "$REPO_DIR/config/hypr/local.conf.example"    "$REPO_DIR/config/hypr/local.conf"

    # bash: keep Ubuntu's ~/.bashrc, source ours from it
    local hook="[ -f \"$REPO_DIR/home/bashrc.extra\" ] && . \"$REPO_DIR/home/bashrc.extra\""
    grep -qF "home/bashrc.extra" ~/.bashrc 2>/dev/null || printf '\n# lentilLandConfigs\n%s\n' "$hook" >> ~/.bashrc

    git config --global core.editor nvim
}

yazi_plugins() {
    ~/.local/bin/ya pkg install
}

setup_groups() {
    getent group i2c >/dev/null || sudo groupadd --system i2c
    echo i2c-dev | sudo tee /etc/modules-load.d/i2c-dev.conf >/dev/null
    local g
    for g in i2c dialout plugdev docker; do
        getent group "$g" >/dev/null && sudo usermod -aG "$g" "$USER"
    done
    return 0
}

# --- Main ------------------------------------------------------------------------------
main() {
    . /etc/os-release
    if [ "$VERSION_ID" != "26.04" ]; then
        echo -e "${YELLOW}Warning:${NC} written for Ubuntu 26.04, this is $PRETTY_NAME. Continuing in 5s (Ctrl+C to stop)."
        sleep 5
    fi

    mkdir -p "$WORK_DIR" ~/.local/bin
    echo "Setup log started at $(date)" > "$LOG_FILE"
    echo "---------------------------------" >> "$LOG_FILE"
    export PATH="$HOME/.local/bin:$HOME/.cargo/bin:$PATH"

    # Bootstrap: git/curl/jq are needed by everything below
    step "apt update"                         sudo apt-get update
    step "Install bootstrap tools"            sudo apt-get install -y git curl wget jq unzip file gnupg ca-certificates software-properties-common
    step "Get lentilLandConfigs repo"         get_repo
    step "Upgrade installed packages"         sudo apt-get upgrade -y

    # Third-party apt repos
    step "Add Docker repo"                    repo_docker
    step "Add VS Code repo"                   repo_vscode
    step "Add Slack repo"                     repo_slack
    step "Add openrazer PPA"                  sudo add-apt-repository -y -n ppa:openrazer/stable
    [ "$INSTALL_FIREFOX_DEB" = 1 ] && step "Add mozillateam PPA (Firefox deb)" repo_firefox
    [ "$INSTALL_NVIDIA_CT" = 1 ]   && step "Add nvidia-container-toolkit repo" repo_nvidia_ct
    step "apt update (new repos)"             sudo apt-get update

    # apt packages
    step "Install core apt packages"          apt_install_list "$PKG_DIR/apt.txt"
    [ "$INSTALL_X11" = 1 ] && step "Install i3/X11 fallback packages" apt_install_list "$PKG_DIR/apt-x11.txt"
    [ "$INSTALL_CAD" = 1 ] && step "Install CAD packages"            apt_install_list "$PKG_DIR/apt-cad.txt"
    step "Install Docker"                     sudo apt-get install -y docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin
    step "Install VS Code"                    sudo DEBIAN_FRONTEND=noninteractive apt-get install -y code
    step "Install Slack"                      sudo apt-get install -y slack-desktop
    step "Install openrazer"                  sudo apt-get install -y openrazer-meta
    [ "$INSTALL_FIREFOX_DEB" = 1 ] && step "Replace Firefox snap with deb" swap_firefox_snap
    [ "$INSTALL_NVIDIA_CT" = 1 ]   && step "Install nvidia-container-toolkit" sudo apt-get install -y nvidia-container-toolkit
    step "Install Google Chrome"              install_chrome
    step "Install Tailscale"                  install_tailscale
    step "Install flatpaks"                   install_flatpaks
    step "Install snaps"                      install_snaps

    # Binaries from upstream releases
    step "Install JetBrainsMono Nerd Font"    install_nerd_font
    step "Install Neovim"                     install_neovim
    step "Install LNvim config"               install_nvim_config
    step "Install lazygit"                    install_lazygit
    step "Install lazydocker"                 gh_bin jesseduffield/lazydocker 'lazydocker_.*_Linux_x86_64\.tar\.gz$' lazydocker
    step "Install yazi"                       install_yazi
    step "Install starship"                   install_starship
    step "Install glow"                       gh_bin charmbracelet/glow 'glow_.*_Linux_x86_64\.tar\.gz$' glow
    step "Install mdcat"                      gh_bin swsnr/mdcat 'mdcat-.*-x86_64-unknown-linux-(musl|gnu)\.tar\.gz$' mdcat
    step "Install csview"                     gh_bin wfxr/csview 'csview-.*-x86_64-unknown-linux-musl\.tar\.gz$' csview
    step "Install yq"                         gh_bin mikefarah/yq '^yq_linux_amd64$' yq
    step "Install arduino-cli"                gh_bin arduino/arduino-cli 'arduino-cli_.*_Linux_64bit\.tar\.gz$' arduino-cli
    step "Install Syncthing v2"               install_syncthing_v2
    step "Install Git Credential Manager"     install_gcm

    # Language toolchains / package managers
    step "Install uv"                         install_uv
    step "Install micromamba"                 install_micromamba
    step "Install rustup"                     install_rustup
    step "Install nvm + node LTS"             install_nvm_node
    step "Install npm globals"                install_npm_globals
    step "Install deno"                       install_deno
    step "Install pixi"                       install_pixi
    step "Install pipx/uv tools"              install_python_tools
    step "Install go tools"                   install_go_tools

    # Dotfiles + system bits
    step "Link dotfiles"                      link_dotfiles
    step "Install yazi plugins"               yazi_plugins
    step "Add user to i2c/dialout/plugdev/docker" setup_groups

    # --- Summary ---
    echo -e "\n\n${YELLOW}=====================================${NC}"
    echo -e "${YELLOW}           SETUP SUMMARY           ${NC}"
    echo -e "${YELLOW}=====================================${NC}"
    while IFS= read -r line; do
        case "$line" in
            SUCCESS:*) echo -e "${GREEN}${line}${NC}" ;;
            FAILURE:*) echo -e "${RED}${line}${NC}" ;;
            *)         echo "$line" ;;
        esac
    done < "$LOG_FILE"

    cat <<EOF

------------------------------------
Next:
  1. Reboot (groups, i2c-dev, fonts). Pick "Hyprland" on the GDM login screen.
  2. Edit $REPO_DIR/config/hypr/monitors.conf for this machine's screens.
  3. Put machine/work-only bits in:
       $REPO_DIR/config/hypr/local.conf   (Hyprland)
       ~/.zshrc.local  ~/.bashrc.local        (shell aliases, mounts)
  4. sudo tailscale up
EOF
}

main "$@"
