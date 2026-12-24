# Claude Desktop for NixOS

> [!NOTE]
> This is a vibe-coded project: it was written mostly by an AI assistant (Claude) and only lightly reviewed.
> Read the code before you trust it, and use it at your own risk.

A Nix flake that repackages the official [Claude Desktop for Linux](https://code.claude.com/docs/en/desktop-linux)
(beta) `.deb` from Anthropic's apt repository for NixOS, on `x86_64-linux` and `aarch64-linux`.

A daily GitHub Action checks for new releases, builds them on both architectures and opens a pull request.
If anything fails, it opens a GitHub issue (or comments on the open one) labelled `update-failure`.

> Claude Desktop is proprietary software (`license = unfree`). This flake only downloads and repackages
> Anthropic's binaries; it is not affiliated with Anthropic.

## Usage

### Try it

```sh
nix run github:therealironduck/nix-flake-claude-desktop
```

### NixOS module (recommended)

```nix
{
  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
    claude-desktop = {
      url = "github:therealironduck/nix-flake-claude-desktop";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs = { nixpkgs, claude-desktop, ... }: {
    nixosConfigurations.myhost = nixpkgs.lib.nixosSystem {
      modules = [
        claude-desktop.nixosModules.default
        {
          nixpkgs.config.allowUnfreePredicate = pkg: nixpkgs.lib.getName pkg == "claude-desktop";

          programs.claude-desktop.enable = true;

          # Optional: Cowork (Claude's VM-based workspace)
          programs.claude-desktop.cowork = {
            enable = true;
            users = [ "alice" ]; # added to the kvm group
          };
        }
      ];
    };
  };
}
```

| Option | Default | Description |
| --- | --- | --- |
| `programs.claude-desktop.enable` | `false` | Install Claude Desktop |
| `programs.claude-desktop.package` | `pkgs.claude-desktop` | Package to install |
| `programs.claude-desktop.cowork.enable` | `false` | Load `vhost_vsock` and link QEMU, UEFI firmware and virtiofsd to the `/usr/...` paths the app expects |
| `programs.claude-desktop.cowork.users` | `[ ]` | Users added to the `kvm` group |
| `programs.claude-desktop.cowork.qemuPackage` | `qemu_kvm` (x86_64) / `qemu` (aarch64) | QEMU used by Cowork |

### Overlay / package only

```nix
nixpkgs.overlays = [ claude-desktop.overlays.default ];
environment.systemPackages = [ pkgs.claude-desktop ];
# or directly: claude-desktop.packages.${system}.default
```

## Runtime notes

- **Keyring:** sign-in is stored via the Secret Service API. GNOME users have `gnome-keyring` already; KDE users
  have KWallet. On a bare window manager, enable e.g. `services.gnome.gnome-keyring.enable = true;`.
- **Portals:** file pickers and screen sharing use `xdg-desktop-portal`. Desktop environments enable it; on a bare
  window manager set `xdg.portal.enable = true;` plus a backend in `xdg.portal.extraPortals`.
- **Wayland:** with `NIXOS_OZONE_WL=1` set (e.g. `environment.sessionVariables.NIXOS_OZONE_WL = "1";`) the app runs
  natively on Wayland; otherwise it uses XWayland.
- **Sandbox:** the Chromium SUID sandbox helper can't be setuid in the Nix store; the app uses the user-namespace
  sandbox instead, which works on NixOS by default. If it fails to start, try `claude-desktop --no-sandbox`.
- **Not available upstream on Linux yet:** Computer Use; the Quick Entry hotkey on Wayland needs the GlobalShortcuts portal.

## Updating

`sources.json` holds the version, URLs and hashes, and it's the only file the updater changes.

```sh
./scripts/update.sh   # needs nix; fetches the apt index and rewrites sources.json if there's a new version
nix flake check -L   # builds the package and checks its shared libraries
```

### Automation

- `.github/workflows/update.yml` runs daily at 04:17 UTC (and on demand): update check, then build and library check on
  `ubuntu-latest` and `ubuntu-24.04-arm`, then a PR on branch `update/claude-desktop`.
  - On failure it opens or comments on an issue labelled `update-failure` and assigns whoever triggered the run
    (for the daily run: whoever last edited the schedule), so GitHub emails them. The next successful run closes it.
  - Repo setting needed: *Settings, then Actions, then General, then Workflow permissions*: enable **"Allow GitHub
    Actions to create and approve pull requests"**.
  - PRs opened with the default `GITHUB_TOKEN` don't trigger `ci.yml` on their own, so the update workflow starts
    CI on the PR branch itself. Its checks are required before merging (see below).
- `.github/workflows/ci.yml` runs `nix flake check` and the build on pushes and PRs.

### Branch protection

A ruleset on `main` requires a pull request and both CI checks (`build (ubuntu-latest)` and
`build (ubuntu-24.04-arm)`) to pass before merging. Direct pushes to `main` are blocked.
