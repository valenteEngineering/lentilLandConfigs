# lentilLandConfigs

Fresh Ubuntu 26.04 desktop to the lentilLand setup: Hyprland (from apt) on GDM,
Ghostty + zsh + starship, Neovim with [LNvim_Config](https://github.com/valenteEngineering/LNvim_Config),
dev toolchains, and every dotfile here linked into place.

```bash
bash <(curl -fsSL https://raw.githubusercontent.com/valenteEngineering/lentilLandConfigs/master/setUpOs.sh)
# or from a clone:
git clone https://github.com/valenteEngineering/lentilLandConfigs.git ~/lentilLandConfigs && ~/lentilLandConfigs/setUpOs.sh
```

Options (environment variables, default in brackets): `INSTALL_X11` [1] i3/polybar fallback session,
`INSTALL_CAD` [1] KiCad, `INSTALL_FIREFOX_DEB` [1] Firefox deb instead of snap,
`INSTALL_NVIDIA_CT` [0] nvidia-container-toolkit, `REPO_DIR` [`~/lentilLandConfigs`].

The script can be re-run. Each config it would replace is moved to `<name>.bak-<date>` first.
Results are logged to `~/osSetUp/setup_log.txt`.

## Layout

| Path | Linked to |
|---|---|
| `config/<app>/` | `~/.config/<app>` (hypr, waybar, ghostty, kitty, yazi, mako, lazygit, btop, i3, polybar) |
| `config/starship.toml` | `~/.config/starship.toml` |
| `config/wireplumber/…`, `config/systemd/user/…` | same path under `~/.config` |
| `home/zshrc`, `home/tmux.conf` | `~/.zshrc`, `~/.tmux.conf` |
| `home/bashrc.extra` | sourced from Ubuntu's stock `~/.bashrc` |
| `bin/*` | `~/.local/bin/*` |
| `applications/*.desktop` | copied to `~/.local/share/applications` with `@HOME@` filled in |
| `packages/*.txt` | apt / flatpak / snap / npm package lists |

## Machine-local files (never committed)

- `config/hypr/monitors.conf`: monitor layout, created from `monitors.conf.example`
- `config/hypr/local.conf`: work apps, VPN tray agents, private paths, created from `local.conf.example`
- `~/.zshrc.local`, `~/.bashrc.local`: work aliases, mounts, IPs

This repo is public, so keep employer-specific things in those files.
