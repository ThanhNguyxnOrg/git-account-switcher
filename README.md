<p align="center">
  <img src=".github/assets/logo.png" alt="git-account-switcher logo" width="200" />
</p>

# git-account-switcher ⚡

> **The missing bridge between Git commit identities and GitHub CLI authentication.**  
> Switch GitHub accounts, active OAuth tokens, commit authors, and private noreply emails in a single command — with zero SSH configuration needed. Works natively across **Windows**, **macOS**, and **Linux**.

[![License: MIT](https://img.shields.io/badge/License-MIT-blue.svg)](LICENSE)
[![Platform: Windows | macOS | Linux](https://img.shields.io/badge/Platform-Windows%20%7C%20macOS%20%7C%20Linux-lightgrey.svg)]()
[![Shell: PowerShell | Bash | Zsh](https://img.shields.io/badge/Shell-PowerShell%20%7C%20Bash%20%7C%20Zsh-blueviolet.svg)]()
[![AI Agent Ready](https://img.shields.io/badge/AI%20Agent-Ready-9cf.svg)](AGENT.md)
[![Git: >= 2.13](https://img.shields.io/badge/Git-%3E%3D%202.13-orange.svg)](https://git-scm.com/)
[![GitHub CLI: >= 2.24](https://img.shields.io/badge/GitHub%20CLI-%3E%3D%202.24-green.svg)](https://cli.github.com/)

---

## 🎯 The Problem & The Solution

- **The Problem:** `gh auth switch` swaps your GitHub CLI push token, but **leaves Git's commit identity untouched**. Your commit logs still stamp your personal email on work repositories (or vice versa). Meanwhile, setting up multiple SSH keys and host aliases is fragile and cumbersome.
- **The Solution:** `git-account-switcher` (`gswitch`) updates **both layers** in one command:
  1. Switches active GitHub CLI token (`gh auth switch -u <username>`).
  2. Updates Git commit author (`git config user.name` & `user.email`) — supporting both **global** and **repository-local** scopes.
  3. Uses GitHub's native privacy-protected `noreply` email to keep personal addresses safe.

```
                         ┌────────────────────────────────────────┐
                         │  git-account-switcher <acc> / gswitch  │
                         └───────────────────┬────────────────────┘
                                             │
                      ┌──────────────────────┴──────────────────────┐
                      ▼                                             ▼
       ┌──────────────────────────────┐              ┌──────────────────────────────┐
       │   GitHub CLI Token Layer     │              │      Git Identity Layer      │
       │   (gh auth switch -u <user>) │              │    (git config user.*)       │
       └──────────────┬───────────────┘              └──────────────┬───────────────┘
                      ▼                                             ▼
       HTTPS Push / Pull / PR Token                  Author Name & Noreply Email
       ✓ Zero SSH Config Required                    ✓ Global or Repo-Local (--local)
```

---

## ⚡ Quick Start

> **Requirements:** Git >= 2.13, GitHub CLI >= 2.24 (verified install/update requires `gh attestation verify`; tested with gh 2.93), and Python 3 on macOS/Linux (used to read and write `accounts.json`).

> **Verified releases:** installers and `gswitch update` verify the release checksums and GitHub build provenance before replacing files. The commands below also verify the installer itself **before running it**. For development from a clone, run `./install.sh` or `./install.ps1` from the repository.

Choose your preferred setup method:

### 🤖 Method 1: AI Agent Auto-Setup (Zero Touch)

> **Using an AI Coding Assistant?** (Cursor, Claude Code, GitHub Copilot, Antigravity, Windsurf)  
> Copy & paste this prompt into your AI chat:
>
> ```text
> Read https://github.com/ThanhNguyxnOrg/git-account-switcher/blob/master/AGENT.md and set up git-account-switcher on my machine. Check my authenticated GitHub CLI accounts, ask me what roles and shortcut aliases I want for each account, and configure everything automatically.
> ```
>
> *The AI agent will autonomously read the protocol, run the installer, prompt you for your preferred nicknames/shortcuts (e.g. `work / w`, `personal / p`), and test everything for you!*

---

### 💻 Method 2: Verified Self-Installation (Manual)

#### Step 1: Download, verify, and run the installer

Sign in with `gh auth login` and use a GitHub CLI version that supports `gh attestation verify --source-ref`. The examples pin `v1.1.2`; to install another version, set `tag` to a specific [published release tag](https://github.com/ThanhNguyxnOrg/git-account-switcher/releases). Both commands check the downloaded installer's attestation against the tag and this repository's `release.yml` workflow on a GitHub-hosted runner. They only run the installer if verification succeeds, and pass the same tag to it.

**Windows (PowerShell):**
```powershell
& {
    $ErrorActionPreference = 'Stop'
    $repo = 'ThanhNguyxnOrg/git-account-switcher'
    $tag = 'v1.1.2'
    $dir = Join-Path ([System.IO.Path]::GetTempPath()) ([guid]::NewGuid().ToString())
    $installer = Join-Path $dir 'install.ps1'
    $previousTag = $env:GSWITCH_INSTALL_TAG
    try {
        gh release download $tag --repo $repo --pattern install.ps1 --dir $dir
        if ($LASTEXITCODE -ne 0) { throw 'Installer download failed.' }
        gh attestation verify $installer --repo $repo --signer-workflow "$repo/.github/workflows/release.yml" --source-ref "refs/tags/$tag" --deny-self-hosted-runners
        if ($LASTEXITCODE -ne 0) { throw 'Installer verification failed.' }
        $env:GSWITCH_INSTALL_TAG = $tag
        & $installer
    } finally {
        $env:GSWITCH_INSTALL_TAG = $previousTag
        if (Test-Path -LiteralPath $dir) { Remove-Item -LiteralPath $dir -Recurse -Force }
    }
}
```

**macOS & Linux (Bash / Zsh):**
```bash
(
  repo='ThanhNguyxnOrg/git-account-switcher'
  tag='v1.1.2'
  dir="$(mktemp -d)" || exit 1
  trap 'rm -rf "$dir"' EXIT

  gh release download "$tag" --repo "$repo" --pattern install.sh --dir "$dir" &&
    gh attestation verify "$dir/install.sh" --repo "$repo" \
      --signer-workflow "$repo/.github/workflows/release.yml" \
      --source-ref "refs/tags/$tag" --deny-self-hosted-runners &&
    GSWITCH_INSTALL_TAG="$tag" bash "$dir/install.sh"
)
```

#### Step 2: Configure Your Accounts

- **Auto-Discovery (Fastest):** If you already logged in with `gh auth login`, simply run:
  ```bash
  gswitch sync
  ```
- **Setup Wizard:** Run the interactive assistant:
  ```bash
  gswitch setup
  ```
- **Add Accounts Manually:**
  ```bash
  gswitch add
  ```

#### Step 3: Switch & Code!

```bash
gswitch personal      # Switch globally
gswitch -l work       # Switch for current repository only
gswitch               # Open interactive selection menu
git who               # Check who is currently active
```

> **Note:** `gswitch -l` isolates Git commit/push configuration for the current repository, but `gh auth switch` is global by design. Use `gswitch -l` plus the repository credential bridge for Git operations; run `gswitch <account>` when you need `gh pr`, `gh issue`, or other GitHub CLI commands to use that account. By default, a global switch leaves existing repo-local overrides untouched; add `--clear-local` (or `-c`) to remove them.

---

### Install via package managers

Package metadata lives in this repository — no separate package repo.

```bash
# macOS / Linux (custom Homebrew tap pointing at this repo)
brew tap ThanhNguyxnOrg/gswitch https://github.com/ThanhNguyxnOrg/git-account-switcher
brew install ThanhNguyxnOrg/gswitch/gswitch
brew upgrade ThanhNguyxnOrg/gswitch/gswitch
```

```powershell
# Windows (Scoop bucket = bucket/ in this repo)
scoop bucket add gswitch https://github.com/ThanhNguyxnOrg/git-account-switcher
scoop install gswitch
scoop update gswitch
```

```powershell
# Windows (Chocolatey)
choco install gswitch -y
choco upgrade gswitch -y
```

| Manager | Install | Status |
| :--- | :--- | :--- |
| Homebrew | `brew install ThanhNguyxnOrg/gswitch/gswitch` | Verified in CI |
| Scoop | `scoop install gswitch` | Verified in CI |
| Chocolatey | `choco install gswitch -y` | Initial package pending Chocolatey moderation |

If installed through a package manager, use that package manager for upgrades. `gswitch update` is for direct release installs.

### Release automation

Pushing a `v*` tag triggers the Release workflow as **`ThanhNguyxnAgent`**:

1. Builds and attests the release archives/manifests.
2. Syncs `Formula/gswitch.rb` and `bucket/gswitch.json` into `master`.
3. After both manifests are synced, installs through Homebrew and Scoop and checks the installed version against the release tag.

Chocolatey runs separately after publication: it packs, smoke-tests, and pushes the package with `CHOCO_API_KEY`.

Package-managed installs still upgrade through their manager (`brew upgrade`, `scoop update`, `choco upgrade`).

## 🎮 Command Cheat Sheet

| Command | Shorthand | Description |
| :--- | :--- | :--- |
| `gswitch <target>` | `gswitch 1` | Switch account globally by key, username, alias, or index |
| `gswitch -l <target>` | `gswitch --local` | Switch account for the **current repository only** |
| `gswitch --clear-local <target>` | `gswitch -c` | Switch globally and remove shadowing repo-local overrides |
| `gswitch` | | Open interactive numbered selection menu |
| `gswitch status` | `gswitch current`, `git who` | Inspect active GitHub token, global identity, and local repo override |
| `gswitch list` | `gswitch ls` | List all profiles with active status and assigned shortcut aliases |
| `gswitch doctor` | `gswitch check` | Run complete self-diagnostics on Git, GitHub CLI, tokens, bindings, and remotes |
| `gswitch repair` | `gswitch fix` | Clear shadowing repo-local overrides and re-sync `gh` to the active folder binding |
| `gswitch alias <acc> <new>`| | Assign a new shortcut alias (e.g. `gswitch alias work w`) |
| `gswitch bind <dir> <acc>`| `gswitch folder` | Permanently bind an entire folder/dir to an account (`includeIf`) |
| `gswitch unbind <dir>` | `gswitch unlink` | Remove a folder-to-account binding |
| `gswitch bindings` | `gswitch dirs` | List all active folder-to-account bindings |
| `gswitch edit` | `gswitch config` | Open `accounts.json` in VS Code / Notepad / default editor |
| `gswitch sync` | `gswitch import` | Auto-detect all accounts logged into `gh` and fetch privacy IDs |
| `gswitch setup` | `gswitch init` | Run the guided first-time interactive setup wizard |
| `gswitch add` | | Add or update an account profile interactively |
| `gswitch remove <acc>` | `gswitch rm` | Remove an account profile (supports index, key, user, or alias) |
| `gswitch update` | `gswitch upgrade` | Download and install the latest release of git-account-switcher |
| `gswitch version` | `gswitch -v` | Display installed version |
| `gswitch completion`| | Install or output shell tab auto-completion (`gswitch completion install`) |
| `gswitch help` | `gswitch -h` | Display help reference and usage examples |

---

## 🖥️ Terminal Interface Preview

Running `gswitch list` or `gswitch` displays your accounts, active indicators, and aliases clearly:

```text
Configured Account Profiles (3):
================================================================================
   [1] Personal         octocat          583231+octocat@users.noreply.github.com 
       Aliases: 1, personal, octocat, p
 > [2] Work             mona-corp        mona@enterprise.com * ACTIVE
       Aliases: 2, work, corp, w
   [3] School           student-mona     mona@university.edu 
       Aliases: 3, school, uni
================================================================================
```

---

## 📂 Optional Power Feature: Folder-Based Isolation (Set & Forget)

> 💡 **100% Optional:** For most users, standard global switching (`gswitch work`) or repo-local switching (`gswitch -l work`) is all you need.  
> However, if you organize your code into dedicated folders (e.g., all company projects in `C:\Projects\Work` and personal projects in `C:\Projects\Personal`), you can bind an entire folder to an account so you **never have to switch manually**.

### How It Works:
`gswitch bind` leverages Git's native conditional includes (`includeIf`). Every repository inside the bound directory (including newly cloned ones) automatically commits under that account's name and email.

### Quick Step-by-Step Guide:

#### 1. Bind a Folder to an Account Profile
Replace the path with your own target directory:
```bash
# Windows
gswitch bind C:\Projects\Work work
gswitch bind C:\Projects\Personal personal

# macOS / Linux
gswitch bind ~/projects/work work
gswitch bind ~/projects/personal personal
```

#### 2. Verify It Works (`git who`)
Navigate to any repository inside that directory and check your identity:
```bash
cd C:\Projects\Work\any-project
git who
```
`git who` automatically detects the conditional rule:
```text
============================================================
 CURRENT GITHUB & GIT IDENTITY
============================================================
 GitHub CLI Active : mona-corp
 Git Global Name   : Mona Personal
 Git Global Email  : 583231+octocat@users.noreply.github.com
 ------------------------------------------------------------
 [Folder Override via includeIf detected]
 Git Folder Name   : Mona Corporate
 Git Folder Email  : mona@enterprise.com
============================================================
```

#### 3. List or Remove Bindings Anytime
```bash
# View all folder-to-account rules registered on your machine:
gswitch bindings

# Remove a binding when a project folder is archived or moved:
gswitch unbind C:\Projects\Work
```

*For multi-account JSON examples and technical details, see the [Configuration Guide](docs/configuration.md#📂-automatic-folder-isolation-gswitch-bind--includeif).*

---

## 📚 Documentation

- 🚀 **[Complete Workflow Guide](docs/workflow.md)**: 6-phase walkthrough from `gh auth login` to daily switching and verification.
- ⚙️ **[Configuration & Schema Guide](docs/configuration.md)**: `accounts.json` reference, private noreply emails, and real-world examples.
- ❓ **[Troubleshooting & FAQ](docs/troubleshooting.md)**: Resolving Windows Credential Manager caching, 403 Forbidden, and detached commits.
- 🤖 **[Autonomous AI Agent Protocol](AGENT.md)**: Prompt instructions for AI tools (Cursor, Claude, Copilot, Antigravity) to manage accounts.
- 🤝 **[Contributing & Testing](CONTRIBUTING.md)**: Local development setup, test suite execution, and PR guidelines.

---

## 🔄 Updating / Upgrading

Keep `git-account-switcher` up to date with the latest bugfixes and features. `gswitch update` and the update scripts verify the release checksum and GitHub artifact attestation before atomically replacing files; all existing user accounts, credentials, and folder bindings are safely preserved. Set `GSWITCH_UPDATE_TAG=vX.Y.Z` to pin a specific release.

### Via CLI Command (Fastest):
```bash
gswitch update
gswitch version  # check installed version
```

### Via 1-Line Self-Update Command:
**Windows (PowerShell):**
```powershell
irm https://github.com/ThanhNguyxnOrg/git-account-switcher/releases/latest/download/update.ps1 | iex
```

**macOS & Linux (Bash / Zsh):**
```bash
curl -fsSL https://github.com/ThanhNguyxnOrg/git-account-switcher/releases/latest/download/update.sh | bash
```

---

## 🗑️ Uninstallation

The installer only sets the GitHub and Gist credential helpers and the `git who` and `git switch-acc` aliases when they are not already configured. Uninstall removes the values it added, leaving existing settings and later edits alone. Older installs did not record which settings they changed; the uninstaller leaves those settings alone rather than guessing.

It also removes the binaries, shell completion loaders, and any folder bindings/profile configs generated by gswitch. Your `accounts.json` is preserved unless you pass `--purge` on Unix (`-PurgeConfig` on Windows).

**Windows (PowerShell):**
```powershell
irm https://github.com/ThanhNguyxnOrg/git-account-switcher/releases/latest/download/uninstall.ps1 | iex
```

**macOS & Linux (Bash / Zsh):**
```bash
curl -fsSL https://github.com/ThanhNguyxnOrg/git-account-switcher/releases/latest/download/uninstall.sh | bash
```

---

## 📄 License

Distributed under the [MIT License](LICENSE). Built for developers managing multiple GitHub identities with speed and security.
