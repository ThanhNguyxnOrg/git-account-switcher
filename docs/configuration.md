# Configuration File Guide (`accounts.json`) 📋

`git-account-switcher` stores your account profiles in a lightweight, transparent JSON file.

---

## 📍 File Locations

The configuration file is stored in standard user configuration directories:

| Operating System | Default Path |
| :--- | :--- |
| **Windows** | `C:\Users\<Username>\.config\git-account-switcher\accounts.json` |
| **macOS** | `/Users/<username>/.config/git-account-switcher/accounts.json` |
| **Linux** | `~/.config/git-account-switcher/accounts.json` |

> [!TIP]
> You can override this location anytime by setting the `GIT_ACCOUNT_SWITCHER_CONFIG` environment variable. `GIT_ACCOUNT_SWITCHER_HOME` overrides the home directory used for generated profile files, binaries, and completion scripts (useful for testing or isolated installs).

To open and edit your configuration in your default editor:
```bash
gswitch edit
```

---

## 📄 JSON Schema Specification

```json
[
  {
    "index": 1,
    "key": "personal",
    "aliases": ["1", "personal", "octocat", "p", "main"],
    "label": "Personal",
    "username": "octocat",
    "name": "Mona Lisa",
    "email": "583231+octocat@users.noreply.github.com",
    "signingkey": "~/.ssh/id_ed25519_personal.pub",
    "ssh_key": "~/.ssh/id_ed25519_personal",
    "description": "Personal open source & side projects"
  }
]
```

### Field Reference

| Field | Type | Description |
| :--- | :--- | :--- |
| `index` | Integer | Auto-assigned display sequence (1, 2, 3...). Used for quick numeric switching (`gswitch 1`). |
| `key` | String | Unique slug identifier (e.g. `work`, `personal`, `school`). |
| `aliases` | Array[String] | Array of shortcuts, abbreviations, and nicknames that trigger switching to this profile. |
| `label` | String | Human-readable title displayed in the interactive selection menu. |
| `username` | String | Exact GitHub handle used for authentication (`gh auth switch -u <username>`). |
| `name` | String | Git author name stamped on commits (`git config user.name "<name>"`). |
| `email` | String | Git author email stamped on commits (`git config user.email "<email>"`). |
| `signingkey` | String | *(Optional)* GPG Key ID or SSH Public Key (`ssh-*`, `sk-ssh-*`, `ecdsa-sha2-*`, `sk-ecdsa-*`, `key::*`, or `*.pub` path) used to sign commits (`commit.gpgsign = true`; sets `gpg.format = ssh` for SSH keys and unsets it for GPG keys). |
| `ssh_key` | String | *(Optional)* Path to an SSH private key file (e.g. `~/.ssh/id_ed25519_work`). When set, `gswitch` configures `core.sshCommand = "ssh -i '<path>' -o IdentitiesOnly=yes"` for SSH remotes (`git@github.com:...`) without touching `~/.ssh/config`. Omit for the default zero-SSH HTTPS workflow. |
| `description` | String | Optional note explaining the role of this account profile. |

---

## 🔒 Privacy-Protected Noreply Emails

GitHub allows you to keep your personal email private by using a special `noreply` address. Commits using this email will still be associated with your profile and earn contribution green squares, but your real email won't be exposed in public Git commit logs.

### Format
```
<USER_ID>+<USERNAME>@users.noreply.github.com
```

### How to Find Your Numerical GitHub User ID

**Option 1: Using GitHub CLI (Instant)**
```bash
gh api user --jq '.id'
```

**Option 2: Using GitHub Public API in Browser**
Open `https://api.github.com/users/<your-username>` and look for the `"id"` field.

> [!TIP]
> Running `gswitch sync` automatically resolves your User ID and constructs this noreply email for every account without any manual lookup!

---

## 💡 Real-World Configuration Examples

### Example 1: Freelancer / Independent Contractor
*Managing personal projects alongside multiple distinct client repositories.*

```json
[
  {
    "index": 1,
    "key": "personal",
    "aliases": ["1", "personal", "p", "main"],
    "label": "Personal",
    "username": "dev-freelancer",
    "name": "Alex Dev",
    "email": "12345678+dev-freelancer@users.noreply.github.com",
    "description": "Alex's personal open-source projects"
  },
  {
    "index": 2,
    "key": "fintech",
    "aliases": ["2", "fintech", "client-a", "bank"],
    "label": "FinTech Corp",
    "username": "alex-fintech",
    "name": "Alex Dev (Consultant)",
    "email": "alex.consultant@fintechcorp.example.com",
    "description": "Client A: Financial banking portal"
  },
  {
    "index": 3,
    "key": "health",
    "aliases": ["3", "health", "client-b"],
    "label": "HealthTech",
    "username": "alex-health",
    "name": "Alex Dev",
    "email": "alex@healthtech.example.org",
    "description": "Client B: Telemedicine mobile backend"
  }
]
```

---

### Example 2: Corporate Developer & Open Source Maintainer
*Separating internal enterprise code from public open-source contributions.*

```json
[
  {
    "index": 1,
    "key": "work",
    "aliases": ["1", "work", "corp", "w", "job"],
    "label": "Enterprise Work",
    "username": "octocat-enterprise",
    "name": "Mona Lisa",
    "email": "mona.lisa@enterprise-cloud.com",
    "description": "Official company repos & internal tooling"
  },
  {
    "index": 2,
    "key": "oss",
    "aliases": ["2", "oss", "personal", "open"],
    "label": "Open Source",
    "username": "octocat",
    "name": "Mona Lisa Octocat",
    "email": "583231+octocat@users.noreply.github.com",
    "description": "Public packages, crates, and libraries"
  }
]
```

---

### Example 3: Student & Research Lab
*Separating university coursework, research papers, and hobby projects.*

```json
[
  {
    "index": 1,
    "key": "personal",
    "aliases": ["1", "personal", "me"],
    "label": "Personal",
    "username": "student-dev",
    "name": "Jordan Lee",
    "email": "98765432+student-dev@users.noreply.github.com",
    "description": "Personal side projects & portfolio"
  },
  {
    "index": 2,
    "key": "school",
    "aliases": ["2", "school", "cs", "uni"],
    "label": "University",
    "username": "jlee-university",
    "name": "Jordan Lee",
    "email": "jordan.lee@cs.university.edu",
    "description": "CS homework assignments & team labs"
  },
  {
    "index": 3,
    "key": "lab",
    "aliases": ["3", "lab", "research", "ai"],
    "label": "Robotics Lab",
    "username": "jlee-robotics",
    "name": "Jordan Lee (Researcher)",
    "email": "jlee@robotics-institute.org",
    "description": "Autonomous vehicle research codebase"
  }
]
```

---

## 📂 Automatic Folder Isolation (`gswitch bind` / `includeIf`)

If you want all Git repositories inside a specific folder (e.g. `C:\Projects\Work` or `~/projects/work`) to **permanently and automatically commit as a specific account**, `gswitch` provides built-in automated folder binding using Git's native `includeIf` mechanism:

### 1. Bind a Folder to an Account
```bash
# Windows (replace with your target folder path)
gswitch bind C:\Projects\Work work

# macOS / Linux
gswitch bind ~/projects/work work
```

*What happens under the hood:*  
`gswitch` creates `~/.gitconfig-<key>` with the account's name, email, optional signing key, and a dynamic credential helper. The helper uses the absolute path to the installed `git-account-switcher` executable and includes an empty `helper =` reset before the bridge so it reliably wins over any global helper (including GCM). On Windows the include rule is `[includeIf "gitdir/i:<folder>/"]`; on macOS/Linux it is `[includeIf "gitdir:<folder>/"]`. A trailing slash makes Git match every repository under that folder.

> 💡 **Checking Identity Inside a Bound Folder:**  
> Run `git who` (or `gswitch status`) inside any repository within the bound directory to verify. `gswitch` will detect the `includeIf` rule and report:
> ```text
> [Folder Override via includeIf detected]
> Git Folder Name   : Mona Corporate
> Git Folder Email  : mona@enterprise.com
> Push Credential   : mona-corp (dynamic credential bridge)
> ```

### 2. Inspect All Active Folder Bindings
```bash
gswitch bindings
```

### 3. Remove a Folder Binding
```bash
gswitch unbind C:\Projects\Work
```

> [!NOTE]
> **Push Token Isolation:** Thanks to the built-in credential bridge, `git push` inside bound folders automatically uses the correct GitHub token without manual switching. Global switching (`gswitch <key>`) is only needed when using standalone GitHub CLI commands (`gh pr create`, `gh issue`, etc.).

---

## Related Documentation

- 🚀 [Complete Workflow Guide](workflow.md)
- ❓ [Troubleshooting & FAQ](troubleshooting.md)
- 🤖 [Autonomous AI Agent Guide](../AGENT.md)
