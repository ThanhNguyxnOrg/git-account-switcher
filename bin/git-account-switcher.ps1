<#
.SYNOPSIS
    git-account-switcher (gswitch) - Fast Multi-Account GitHub & Git Identity Switcher
.DESCRIPTION
    Switches active GitHub CLI token, Git user.name, and Git user.email in one command.
    Supports global and repository-local switching, first-time setup wizard,
    auto-syncing from GitHub CLI, and dynamic account management.
#>

[CmdletBinding()]
param(
    [Parameter(Position = 0)]
    [string]$Command,

    [Parameter(Position = 1)]
    [string]$Argument,

    [Parameter(Position = 2)]
    [string]$Extra1,

    [Parameter(Position = 3)]
    [string]$Extra2,

    [Parameter(Position = 4)]
    [string]$Extra3,

    [Parameter(Position = 5)]
    [string]$Extra4,

    [Alias("l")]
    [switch]$Local,
    [Alias("g")]
    [switch]$Global,
    [Alias("f")]
    [switch]$Force,
    [Alias("c", "clear-local")]
    [switch]$ClearLocal,
    [Alias("h")]
    [switch]$Help,
    [Alias("v")]
    [switch]$Version
)

[Console]::OutputEncoding = [System.Text.Encoding]::UTF8

$SCRIPT_VERSION = "1.1.1"
$ReleasesRepo = "ThanhNguyxnOrg/git-account-switcher"
$ReleaseWorkflow = "ThanhNguyxnOrg/git-account-switcher/.github/workflows/release.yml"

$HomeDir = if ($env:GIT_ACCOUNT_SWITCHER_HOME) { $env:GIT_ACCOUNT_SWITCHER_HOME } else { $HOME }
$ConfigFile = if ($env:GIT_ACCOUNT_SWITCHER_CONFIG) { $env:GIT_ACCOUNT_SWITCHER_CONFIG } else { "$HomeDir\.config\git-account-switcher\accounts.json" }
$ConfigDir  = if ($ConfigFile) { [System.IO.Path]::GetDirectoryName($ConfigFile) } else { "$HomeDir\.config\git-account-switcher" }
$ProfileFile = if ($env:GIT_ACCOUNT_SWITCHER_PROFILE) { $env:GIT_ACCOUNT_SWITCHER_PROFILE } else { $PROFILE }
$script:Utf8NoBom = New-Object System.Text.UTF8Encoding($false)

$HelperScript = Join-Path $PSScriptRoot "git-account-switcher"
if (-not (Test-Path $HelperScript)) {
    $helperCmd = Get-Command "git-account-switcher" -ErrorAction SilentlyContinue
    if ($helperCmd) {
        $HelperScript = $helperCmd.Source
    } else {
        $HelperScript = Join-Path $PSScriptRoot "git-account-switcher.ps1"
    }
}
$HelperScript = $HelperScript.Replace('\', '/')

function Write-Utf8NoBomFile([string]$Path, [string]$Text) {
    $parent = Split-Path $Path -Parent
    if ($parent -and -not (Test-Path $parent)) {
        New-Item -ItemType Directory -Path $parent -Force | Out-Null
    }
    [System.IO.File]::WriteAllText($Path, $Text, $script:Utf8NoBom)
}

function Write-Utf8NoBomAtomic([string]$Path, [string]$Text) {
    $tmp = "$Path.tmp.$([System.Guid]::NewGuid().ToString('N'))"
    Write-Utf8NoBomFile $tmp $Text
    Move-Item -LiteralPath $tmp -Destination $Path -Force
}

function Quote-ShSingle([string]$Value) {
    return "'" + $Value.Replace("'", "'\''") + "'"
}

function Get-CredHelperCommand([string]$User) {
    return "!$(Quote-ShSingle $HelperScript) cred $(Quote-ShSingle $User) get github.com"
}

function Add-GitEmptyConfigValue([string[]]$ScopeArgs, [string]$Key) {
    $psi = New-Object System.Diagnostics.ProcessStartInfo
    $psi.FileName = "git"
    $psi.UseShellExecute = $false
    $psi.CreateNoWindow = $true
    if ($psi.PSObject.Properties.Name -contains "ArgumentList") {
        $psi.ArgumentList.Add("config")
        foreach ($arg in $ScopeArgs) { $psi.ArgumentList.Add($arg) }
        $psi.ArgumentList.Add("--add")
        $psi.ArgumentList.Add($Key)
        $psi.ArgumentList.Add("")
    } else {
        $parts = @("config") + $ScopeArgs + @("--add", $Key, '""')
        $quoted = $parts | ForEach-Object { if ($_ -match '[\s]') { '"' + $_ + '"' } else { $_ } }
        $psi.Arguments = ($quoted -join ' ')
    }
    $process = [System.Diagnostics.Process]::Start($psi)
    $process.WaitForExit()
    return $process.ExitCode
}

function Test-SafeKey([string]$Key) {
    return ($Key -match '^[a-z0-9._-]+$')
}

function Test-SafeUser([string]$User) {
    return ($User -match '^[A-Za-z0-9][A-Za-z0-9._-]*$')
}

function Test-SafeField([string]$Value) {
    return ($Value -notmatch '[\r\n]')
}

function Test-IsSshSigningKey([string]$Key) {
    if (-not $Key) { return $false }
    return ($Key -match '^(ssh-|sk-ssh-|ecdsa-sha2-|sk-ecdsa-|key::)' -or $Key.EndsWith('.pub'))
}

function Format-SigningKey([string]$Key) {
    if (-not $Key) { return $null }
    if ($Key -match '^(sk-ssh-|sk-ecdsa-|ecdsa-sha2-)' -and -not $Key.EndsWith('.pub')) {
        return "key::$Key"
    }
    return $Key
}

function Test-SafeSshKeyPath([string]$Path) {
    if (-not $Path) { return $true }
    if ($Path -match '[\r\n]' -or $Path.StartsWith('-')) { return $false }
    if ($Path -match '[;|&$`''"<>(){}]') { return $false }
    return $true
}

function Expand-SshKeyPath([string]$Path) {
    if (-not $Path) { return "" }
    $base = $HomeDir.TrimEnd('/', '\')
    if ($Path.StartsWith('~/') -or $Path.StartsWith('~\')) {
        return "$base/$($Path.Substring(2))"
    }
    if ($Path -eq '~') {
        return $base
    }
    return $Path
}

function Build-SshCommand([string]$RawPath) {
    $expanded = (Expand-SshKeyPath $RawPath).Replace('\', '/')
    return "ssh -i $(Quote-ShSingle $expanded) -o IdentitiesOnly=yes"
}

function Get-SshKeyFromCommand([string]$Cmd) {
    if (-not $Cmd) { return $null }
    if ($Cmd -match "-i\s+'([^']+)'") { return $matches[1] }
    if ($Cmd -match '-i\s+([^\s]+)') { return $matches[1] }
    return $null
}

function Get-Accounts {
    $list = New-Object System.Collections.ArrayList
    if (Test-Path $ConfigFile) {
        try {
            $raw = Get-Content -Path $ConfigFile -Raw -Encoding UTF8
            if ($raw -and $raw.Trim()) {
                $json = $raw | ConvertFrom-Json
                $idx = 1
                foreach ($item in $json) {
                    $sKey = if ($item.signingkey) { ([string]$item.signingkey).Trim() } elseif ($item.signingKey) { ([string]$item.signingKey).Trim() } else { $null }
                    if (-not $sKey) { $sKey = $null }
                    $sshKey = if ($item.ssh_key) { ([string]$item.ssh_key).Trim() } elseif ($item.sshKey) { ([string]$item.sshKey).Trim() } else { $null }
                    if (-not $sshKey) { $sshKey = $null }
                    $null = $list.Add([PSCustomObject]@{
                        Index       = $idx
                        Key         = [string]$item.key
                        AliasList   = [string[]]$item.aliases
                        Label       = [string]$item.label
                        Username    = [string]$item.username
                        Name        = [string]$item.name
                        Email       = [string]$item.email
                        Description = [string]$item.description
                        SigningKey  = $sKey
                        SshKey      = $sshKey
                    })
                    $idx++
                }
            }
        } catch {
            Write-Host "[WARNING] Could not parse $ConfigFile : $_" -ForegroundColor Yellow
        }
    }
    return @($list)
}

function Save-Accounts($accountsList) {
    if (-not (Test-Path $ConfigDir)) {
        New-Item -ItemType Directory -Path $ConfigDir -Force | Out-Null
    }
    $export = @()
    $idx = 1
    foreach ($a in @($accountsList)) {
        $cleanedAliases = New-Object System.Collections.Generic.List[string]
        $null = $cleanedAliases.Add("$idx")
        if ($a.AliasList) {
            foreach ($al in $a.AliasList) {
                $alStr = [string]$al
                if ($alStr -notmatch '^\d+$' -and -not $cleanedAliases.Contains($alStr.ToLower())) {
                    $null = $cleanedAliases.Add($alStr.ToLower())
                }
            }
        }
        if ($a.Key -and -not $cleanedAliases.Contains($a.Key.ToLower())) {
            $null = $cleanedAliases.Add($a.Key.ToLower())
        }
        if ($a.Username -and -not $cleanedAliases.Contains($a.Username.ToLower())) {
            $null = $cleanedAliases.Add($a.Username.ToLower())
        }

        $itemObj = [ordered]@{
            index       = $idx
            key         = [string]$a.Key
            aliases     = @($cleanedAliases)
            label       = [string]$a.Label
            username    = [string]$a.Username
            name        = [string]$a.Name
            email       = [string]$a.Email
            description = [string]$a.Description
        }
        $sKey = if ($a.SigningKey) { $a.SigningKey } elseif ($a.signingkey) { $a.signingkey } else { $null }
        if ($sKey) {
            $itemObj["signingkey"] = [string]$sKey
        }
        $sshKey = if ($a.SshKey) { $a.SshKey } elseif ($a.ssh_key) { $a.ssh_key } elseif ($a.sshKey) { $a.sshKey } else { $null }
        if ($sshKey) {
            $itemObj["ssh_key"] = [string]$sshKey
        }
        $export += [PSCustomObject]$itemObj
        $idx++
    }

    $jsonText = if ($export.Count -eq 0) {
        "[]"
    } elseif ($export.Count -eq 1) {
        $single = $export[0] | ConvertTo-Json -Depth 5
        "[`n$single`n]"
    } else {
        $export | ConvertTo-Json -Depth 5
    }
    Write-Utf8NoBomAtomic $ConfigFile ($jsonText + "`n")
}

function Get-ActiveGhUser {
    try {
        $statusOut = gh auth status --active 2>&1
        foreach ($line in $statusOut) {
            if ($line -match 'Logged in to .* account ([a-zA-Z0-9_-]+)') {
                return $matches[1]
            }
        }
    } catch {}

    try {
        $u = gh api user --jq ".login" 2>$null
        if ($u -and $u.Trim()) { return $u.Trim() }
    } catch {}

    return "(none / not logged in)"
}

function Clear-LocalRepoOverrides([string]$RepoPath) {
    $prefix = if ($RepoPath) { @("-C", $RepoPath) } else { @() }
    $keys = @(
        "user.name",
        "user.email",
        "credential.https://github.com.username",
        "credential.https://github.com.helper",
        "credential.https://gist.github.com.username",
        "credential.https://gist.github.com.helper",
        "user.signingkey",
        "commit.gpgsign",
        "gpg.format",
        "core.sshCommand"
    )
    foreach ($k in $keys) {
        git @prefix config --local --unset-all $k 2>$null
    }
}

function Get-ActiveFolderBinding {
    $currPath = (Get-Location).Path.Replace('\', '/').TrimEnd('/') + '/'
    $bindingLines = git config --global --list --show-origin 2>$null | Where-Object { $_ -match 'includeif\.gitdir' }
    foreach ($bl in $bindingLines) {
        if ($bl -match 'includeif\.gitdir(?:/i)?:(.*)\.path=(.*)') {
            $boundPat = $matches[1]
            $cfgTarget = $matches[2]
            $cleanPat = $boundPat.TrimEnd('/') + '/'
            if ($currPath.ToLower().StartsWith($cleanPat.ToLower())) {
                $boundUser = git config -f $cfgTarget credential.https://github.com.username 2>$null
                return [PSCustomObject]@{
                    Pattern    = $boundPat
                    ConfigFile = $cfgTarget
                    Username   = $boundUser
                }
            }
        }
    }
    return $null
}

function Invoke-Repair {
    $isRepo = (git rev-parse --is-inside-work-tree 2>$null) -eq "true"
    $matchedBinding = Get-ActiveFolderBinding
    $activeGh = Get-ActiveGhUser

    Write-Host ""
    Write-Host ">> Running gswitch repair..." -ForegroundColor Cyan

    if (-not $isRepo) {
        Write-Host "[INFO] Current directory is not a Git repository." -ForegroundColor Gray
        if ($matchedBinding -and $matchedBinding.Username -and $activeGh -ne "(none / not logged in)" -and $activeGh.ToLower() -ne $matchedBinding.Username.ToLower()) {
            $switchOutput = gh auth switch -u $matchedBinding.Username 2>&1
            if ($LASTEXITCODE -eq 0) {
                Write-Host "[OK] Synced GitHub CLI to folder binding account: $($matchedBinding.Username)" -ForegroundColor Green
            } else {
                Write-Host "[ERROR] Failed to switch GitHub CLI to '$($matchedBinding.Username)': $switchOutput" -ForegroundColor Red
                return $false
            }
        } else {
            Write-Host "[INFO] Run 'gswitch repair' inside a repository to clear shadowing local overrides." -ForegroundColor Gray
        }
        Write-Host "[OK] Done. Run 'gswitch status' to verify." -ForegroundColor Green
        Write-Host ""
        return $true
    }

    $locName = git config --local user.name 2>$null
    $locEmail = git config --local user.email 2>$null
    $locCredUser = git config --local credential.https://github.com.username 2>$null
    $locHelper = git config --local credential.https://github.com.helper 2>$null
    $locGistUser = git config --local credential.https://gist.github.com.username 2>$null
    $locGistHelper = git config --local credential.https://gist.github.com.helper 2>$null
    $locSign = git config --local user.signingkey 2>$null
    $locSsh = git config --local core.sshCommand 2>$null
    $hasLocalOverride = [bool]($locName -or $locEmail -or $locCredUser -or $locHelper -or $locGistUser -or $locGistHelper -or $locSign -or $locSsh)

    if ($matchedBinding) {
        if ($hasLocalOverride) {
            Clear-LocalRepoOverrides
            Write-Host "[OK] Cleared repository-local overrides so this repo inherits folder binding '$($matchedBinding.Pattern)'." -ForegroundColor Green
        } else {
            Write-Host "[OK] No repository-local overrides are shadowing folder binding '$($matchedBinding.Pattern)'." -ForegroundColor Green
        }
        if ($matchedBinding.Username -and $activeGh.ToLower() -ne $matchedBinding.Username.ToLower()) {
            $switchOutput = gh auth switch -u $matchedBinding.Username 2>&1
            if ($LASTEXITCODE -eq 0) {
                Write-Host "[OK] Synced GitHub CLI to folder binding account: $($matchedBinding.Username)" -ForegroundColor Green
            } else {
                Write-Host "[ERROR] Failed to switch GitHub CLI to '$($matchedBinding.Username)': $switchOutput" -ForegroundColor Red
                return $false
            }
        }
    } elseif ($hasLocalOverride) {
        Write-Host "[INFO] Local overrides detected, and no folder includeIf binding matches this directory." -ForegroundColor Yellow
        Write-Host "       To switch globally and clear all local overrides, run: gswitch --clear-local <account>" -ForegroundColor DarkYellow
        Write-Host "       (On Windows PowerShell, '-ClearLocal' or '-c' also works.)" -ForegroundColor DarkGray
    } else {
        Write-Host "[OK] No shadowing local overrides or folder binding mismatches detected." -ForegroundColor Green
    }

    Write-Host ""
    return $true
}

function Show-Status {
    $activeGh = Get-ActiveGhUser
    $globalName  = git config --global user.name 2>$null
    $globalEmail = git config --global user.email 2>$null
    
    $isRepo = (git rev-parse --is-inside-work-tree 2>$null) -eq "true"
    $localName = $null
    $localEmail = $null
    $localCredUser = $null
    $localHelper = $null
    $localSign = $null
    if ($isRepo) {
        $localName     = git config --local user.name 2>$null
        $localEmail    = git config --local user.email 2>$null
        $localCredUser = git config --local credential.https://github.com.username 2>$null
        $localHelper   = git config --local credential.https://github.com.helper 2>$null
        $localSign     = git config --local user.signingkey 2>$null
    }

    Write-Host ""
    Write-Host "============================================================" -ForegroundColor Cyan
    Write-Host " CURRENT GITHUB & GIT IDENTITY" -ForegroundColor Cyan
    Write-Host "============================================================" -ForegroundColor Cyan
    Write-Host " GitHub CLI Active : " -NoNewline; Write-Host "$activeGh" -ForegroundColor Green
    Write-Host " Git Global Name   : " -NoNewline; Write-Host "$globalName" -ForegroundColor Green
    Write-Host " Git Global Email  : " -NoNewline; Write-Host "$globalEmail" -ForegroundColor Green
    
    $effectiveName  = git config user.name 2>$null
    $effectiveEmail = git config user.email 2>$null
    $effectiveSign  = git config user.signingkey 2>$null
    $effectiveSshCmd = git config core.sshCommand 2>$null

    if ($effectiveSign) {
        Write-Host " Git Signing Key   : " -NoNewline; Write-Host "$effectiveSign" -ForegroundColor Green
    }
    if ($effectiveSshCmd) {
        Write-Host " Git SSH Command   : " -NoNewline; Write-Host "$effectiveSshCmd" -ForegroundColor Green
    }

    # Check if current directory matches any configured folder binding
    $matchedBinding = Get-ActiveFolderBinding
    $hasLocalOverride = $isRepo -and ($localName -or $localEmail -or $localCredUser -or $localHelper -or $localSign)

    if ($hasLocalOverride) {
        Write-Host " ------------------------------------------------------------" -ForegroundColor DarkGray
        Write-Host " [Repo Local Override detected in current directory]" -ForegroundColor Yellow
        if ($localName) { Write-Host " Git Local Name    : " -NoNewline; Write-Host "$localName" -ForegroundColor Yellow }
        if ($localEmail) { Write-Host " Git Local Email   : " -NoNewline; Write-Host "$localEmail" -ForegroundColor Yellow }
        if ($localCredUser) { Write-Host " Git Local Cred    : " -NoNewline; Write-Host "$localCredUser" -ForegroundColor Yellow }
        if (-not $localCredUser -and $localHelper) { Write-Host " Git Local Helper  : " -NoNewline; Write-Host "$localHelper" -ForegroundColor Yellow }
        if ($localSign) { Write-Host " Git Local SignKey : " -NoNewline; Write-Host "$localSign" -ForegroundColor Yellow }
        if ($matchedBinding) {
            Write-Host " [WARNING] Folder Binding active ($($matchedBinding.Pattern)) is currently SHADOWED by this local override!" -ForegroundColor Red
            Write-Host "           To restore the folder binding (author, credentials, gh), run: gswitch repair" -ForegroundColor DarkYellow
        }
    } elseif ($matchedBinding) {
        Write-Host " ------------------------------------------------------------" -ForegroundColor DarkGray
        Write-Host " [Folder includeIf Binding Active in this directory]" -ForegroundColor Yellow
        Write-Host " Bound Folder      : " -NoNewline; Write-Host "$($matchedBinding.Pattern)" -ForegroundColor DarkCyan
        Write-Host " Effective Name    : " -NoNewline; Write-Host "$effectiveName" -ForegroundColor Green
        Write-Host " Effective Email   : " -NoNewline; Write-Host "$effectiveEmail" -ForegroundColor Green
        $boundUser = $matchedBinding.Username
        if ($boundUser -and $activeGh -ne "(none / not logged in)" -and $activeGh.ToLower() -ne $boundUser.ToLower()) {
            Write-Host " [INFO] GitHub CLI is active as '$activeGh', while this folder commits/pushes as '$boundUser'." -ForegroundColor DarkYellow
            Write-Host "        To re-sync GitHub CLI to '$boundUser', run: gswitch repair" -ForegroundColor DarkGray
        }
    } elseif ($effectiveEmail -and ($effectiveEmail -ne $globalEmail -or $effectiveName -ne $globalName)) {
        Write-Host " ------------------------------------------------------------" -ForegroundColor DarkGray
        Write-Host " [Effective identity differs from global settings]" -ForegroundColor Yellow
        Write-Host " Effective Name    : " -NoNewline; Write-Host "$effectiveName" -ForegroundColor Yellow
        Write-Host " Effective Email   : " -NoNewline; Write-Host "$effectiveEmail" -ForegroundColor Yellow
    }

    if ($isRepo) {
        $remoteUrl = git config --get remote.origin.url 2>$null
        if ($remoteUrl) {
            Write-Host " ------------------------------------------------------------" -ForegroundColor DarkGray
            Write-Host " Remote Origin     : " -NoNewline; Write-Host "$remoteUrl" -ForegroundColor Gray
            if ($remoteUrl -match '^git@github\.com:' -or $remoteUrl -match '^ssh://') {
                if ($effectiveSshCmd) {
                    Write-Host " [OK] Remote uses SSH with configured core.sshCommand." -ForegroundColor Green
                } else {
                    Write-Host " [WARNING] Remote uses SSH ($remoteUrl)." -ForegroundColor Yellow
                    Write-Host "           Git credential helper applies to HTTPS URLs." -ForegroundColor DarkYellow
                    Write-Host "           Switch remote to HTTPS, or set ""ssh_key"" for this profile in accounts.json:" -ForegroundColor DarkYellow
                    Write-Host "           git remote set-url origin https://github.com/<org>/<repo>.git" -ForegroundColor DarkYellow
                }
            }
        }
    }
    Write-Host "============================================================" -ForegroundColor Cyan
    Write-Host ""
}

function Show-List {
    $accounts = @(Get-Accounts)
    $activeGh = Get-ActiveGhUser
    
    if ($accounts.Count -eq 0) {
        Write-Host ""
        Write-Host "[INFO] No account profiles configured yet." -ForegroundColor Yellow
        Write-Host "       Run 'gswitch setup', 'gswitch add', or 'gswitch sync' to add accounts." -ForegroundColor Gray
        Write-Host ""
        return
    }

    Write-Host ""
    Write-Host "Configured Account Profiles ($($accounts.Count)):" -ForegroundColor Yellow
    Write-Host "================================================================================" -ForegroundColor DarkGray
    foreach ($a in $accounts) {
        $isActive = ($a.Username.ToLower() -eq $activeGh.ToLower())
        $aliasStr = if ($a.AliasList) { ($a.AliasList -join ', ') } else { "$($a.Index), $($a.Key)" }
        if ($isActive) {
            Write-Host " > [$($a.Index)] " -NoNewline -ForegroundColor Green
            Write-Host "$($a.Label.PadRight(16)) " -NoNewline -ForegroundColor Green
            Write-Host "$($a.Username.PadRight(16)) " -NoNewline -ForegroundColor Green
            Write-Host "$($a.Email.PadRight(40)) " -NoNewline -ForegroundColor Green
            Write-Host "* ACTIVE" -ForegroundColor Green
            Write-Host "       Aliases: $aliasStr" -ForegroundColor DarkGreen
        } else {
            Write-Host "   [$($a.Index)] " -NoNewline -ForegroundColor White
            Write-Host "$($a.Label.PadRight(16)) " -NoNewline -ForegroundColor White
            Write-Host "$($a.Username.PadRight(16)) " -NoNewline -ForegroundColor Gray
            Write-Host "$($a.Email.PadRight(40)) " -NoNewline -ForegroundColor DarkGray
            Write-Host ""
            Write-Host "       Aliases: $aliasStr" -ForegroundColor DarkCyan
        }
    }
    Write-Host "================================================================================" -ForegroundColor DarkGray
    Write-Host ""
}

function Switch-Account($acc, [bool]$isLocalSwitch, [bool]$clearLocalSwitch) {
    if (-not (Test-SafeUser $acc.Username)) {
        Write-Host "[ERROR] Account username contains unsafe characters; refusing to switch." -ForegroundColor Red
        return $false
    }
    if (-not (Test-SafeField $acc.Name) -or -not (Test-SafeField $acc.Email) -or ($acc.SigningKey -and -not (Test-SafeField $acc.SigningKey))) {
        Write-Host "[ERROR] Account profile fields cannot contain newlines." -ForegroundColor Red
        return $false
    }
    if ($acc.SshKey -and -not (Test-SafeSshKeyPath $acc.SshKey)) {
        Write-Host "[ERROR] Account ssh_key contains unsafe characters; refusing to configure core.sshCommand." -ForegroundColor Red
        return $false
    }

    $isRepo = (git rev-parse --is-inside-work-tree 2>$null) -eq "true"
    if ($isLocalSwitch -and -not $isRepo) {
        Write-Host "[ERROR] Cannot apply --local: current directory is not a Git repository." -ForegroundColor Red
        return $false
    }

    $matchedBinding = Get-ActiveFolderBinding

    Write-Host ""
    Write-Host ">> Switching to account: [$($acc.Label)] ($($acc.Username))..." -ForegroundColor Yellow

    # 1. Switch GitHub CLI
    $switchOutput = gh auth switch -u $acc.Username 2>&1
    if ($LASTEXITCODE -ne 0) {
        Write-Host "[ERROR] Failed to switch GitHub CLI: $switchOutput" -ForegroundColor Red
        return $false
    }

    $helperCommand = Get-CredHelperCommand $acc.Username
    $sshCmd = if ($acc.SshKey) { Build-SshCommand $acc.SshKey } else { $null }
    $resolvedSignKey = Format-SigningKey $acc.SigningKey

    # 2. Switch Git Identity & Credential Helper
    if ($isLocalSwitch) {
        git config --local user.name "$($acc.Name)"
        git config --local user.email "$($acc.Email)"
        git config --local credential.https://github.com.username "$($acc.Username)"
        git config --local --unset-all credential.https://github.com.helper 2>$null
        Add-GitEmptyConfigValue @("--local") "credential.https://github.com.helper" | Out-Null
        git config --local --add credential.https://github.com.helper $helperCommand
        git config --local credential.https://gist.github.com.username "$($acc.Username)"
        git config --local --unset-all credential.https://gist.github.com.helper 2>$null
        Add-GitEmptyConfigValue @("--local") "credential.https://gist.github.com.helper" | Out-Null
        git config --local --add credential.https://gist.github.com.helper $helperCommand

        if ($resolvedSignKey) {
            git config --local user.signingkey "$resolvedSignKey"
            git config --local commit.gpgsign true
            if (Test-IsSshSigningKey $resolvedSignKey) {
                git config --local gpg.format ssh
            } else {
                git config --local gpg.format openpgp
            }
            Write-Host "[OK] Git signingkey (LOCAL) : $resolvedSignKey" -ForegroundColor Green
        } else {
            git config --local --unset-all user.signingkey 2>$null
            git config --local --unset-all commit.gpgsign 2>$null
            git config --local --unset-all gpg.format 2>$null
        }

        if ($sshCmd) {
            git config --local core.sshCommand $sshCmd
            Write-Host "[OK] Git SSH key (LOCAL)    : $($acc.SshKey)" -ForegroundColor Green
        } else {
            git config --local --unset-all core.sshCommand 2>$null
        }

        Write-Host "[OK] GitHub CLI switched to : $($acc.Username)" -ForegroundColor Green
        Write-Host "[OK] Git user.name (LOCAL)  : $($acc.Name)" -ForegroundColor Green
        Write-Host "[OK] Git user.email (LOCAL) : $($acc.Email)" -ForegroundColor Green
        Write-Host "[OK] Git cred helper (LOCAL): $helperCommand" -ForegroundColor Green
        Write-Host ""
        if ($matchedBinding) {
            Write-Host "[WARNING] This local override now SHADOWS active folder binding '$($matchedBinding.Pattern)'." -ForegroundColor Yellow
            Write-Host "          Note: GitHub CLI ('gh') was still switched globally to '$($acc.Username)'." -ForegroundColor DarkYellow
            Write-Host "          To restore the folder binding later, run: gswitch repair" -ForegroundColor DarkYellow
        }
        Write-Host "=> Applied locally with isolated push permissions for this repository only!" -ForegroundColor Cyan
    } else {
        if ($isRepo) {
            $hasLocalName = git config --local user.name 2>$null
            $hasLocalEmail = git config --local user.email 2>$null
            $hasLocalCred = git config --local credential.https://github.com.username 2>$null
            $hasLocalHelper = git config --local credential.https://github.com.helper 2>$null
            $hasLocalSign = git config --local user.signingkey 2>$null
            $hasLocalSsh = git config --local core.sshCommand 2>$null
            if ($hasLocalName -or $hasLocalEmail -or $hasLocalCred -or $hasLocalHelper -or $hasLocalSign -or $hasLocalSsh) {
                if ($clearLocalSwitch) {
                    Clear-LocalRepoOverrides
                    Write-Host "[INFO] Cleared repository-local overrides in current repository." -ForegroundColor Yellow
                } else {
                    Write-Host "[INFO] Repository-local overrides are active and were left untouched." -ForegroundColor Yellow
                    Write-Host "       They continue to shadow global settings in this repository." -ForegroundColor DarkYellow
                    Write-Host "       Use 'gswitch -l <account>' to update them, or 'gswitch --clear-local <account>' to remove them." -ForegroundColor DarkYellow
                }
            }
        }

        git config --global user.name "$($acc.Name)"
        git config --global user.email "$($acc.Email)"
        if ($resolvedSignKey) {
            git config --global user.signingkey "$resolvedSignKey"
            git config --global commit.gpgsign true
            if (Test-IsSshSigningKey $resolvedSignKey) {
                git config --global gpg.format ssh
            } else {
                git config --global --unset-all gpg.format 2>$null
            }
            Write-Host "[OK] Git signingkey (GLOBAL): $resolvedSignKey" -ForegroundColor Green
        } else {
            git config --global --unset-all user.signingkey 2>$null
            git config --global --unset-all commit.gpgsign 2>$null
            git config --global --unset-all gpg.format 2>$null
        }

        if ($sshCmd) {
            git config --global core.sshCommand $sshCmd
            Write-Host "[OK] Git SSH key (GLOBAL)   : $($acc.SshKey)" -ForegroundColor Green
        } else {
            git config --global --unset-all core.sshCommand 2>$null
        }

        Write-Host "[OK] GitHub CLI switched to : $($acc.Username)" -ForegroundColor Green
        Write-Host "[OK] Git user.name (GLOBAL) : $($acc.Name)" -ForegroundColor Green
        Write-Host "[OK] Git user.email (GLOBAL): $($acc.Email)" -ForegroundColor Green
        Write-Host ""
        if ($matchedBinding -and $matchedBinding.Username -and $matchedBinding.Username.ToLower() -ne $acc.Username.ToLower()) {
            Write-Host "[WARNING] Folder binding '$($matchedBinding.Pattern)' is active for '$($matchedBinding.Username)'." -ForegroundColor Yellow
            Write-Host "          Git commits and HTTPS pushes in this folder will still use '$($matchedBinding.Username)', while 'gh' uses '$($acc.Username)'." -ForegroundColor DarkYellow
            Write-Host "          To re-sync 'gh' with this folder's binding, run: gswitch repair" -ForegroundColor DarkYellow
        } else {
            Write-Host "=> Ready to commit & push as $($acc.Label)!" -ForegroundColor Cyan
        }
    }
    Write-Host ""
    return $true
}

function Add-AccountInteractive([string]$passedUser, [string]$passedKey, [string]$passedName, [string]$passedEmail, [string]$passedLabel, [string]$passedAliases) {
    Write-Host ""
    Write-Host "=== Add New GitHub Account Profile ===" -ForegroundColor Cyan
    
    $user = $passedUser
    if (-not $user) {
        $user = Read-Host "Enter GitHub Username (e.g. octocat)"
    }
    if (-not $user) {
        Write-Host "Cancelled: username cannot be empty." -ForegroundColor Gray
        return
    }
    if (-not (Test-SafeUser $user)) {
        Write-Host "[ERROR] Invalid GitHub username: use letters, digits, dot, underscore, or hyphen." -ForegroundColor Red
        return
    }

    Write-Host "Querying GitHub user details for '$user'..." -ForegroundColor DarkGray
    $userId = "0"
    $defaultName = $user
    try {
        $info = gh api "users/$user" --jq "{id: .id, login: .login, name: .name}" 2>$null | ConvertFrom-Json
        if ($info.id) { $userId = $info.id }
        if ($info.name) { $defaultName = $info.name }
    } catch {}

    $key = $passedKey
    if (-not $key) {
        $key = Read-Host "Enter role/key for quick switching (e.g. work, personal, school) [default: $($user.ToLower())]"
    }
    if (-not $key) { $key = $user.ToLower() }
    $key = $key.ToLower()
    if (-not (Test-SafeKey $key)) {
        Write-Host "[ERROR] Invalid key '$key'. Use lowercase letters, digits, dot, underscore, or hyphen." -ForegroundColor Red
        return
    }

    $label = $passedLabel
    if (-not $label) {
        if ($passedUser -and $passedKey) {
            $label = (Get-Culture).TextInfo.ToTitleCase($key)
        } else {
            $label = Read-Host "Enter display label [default: $user]"
        }
    }
    if (-not $label) { $label = $user }

    $commitName = $passedName
    if (-not $commitName) {
        if ($passedUser -and $passedKey) {
            $commitName = $defaultName
        } else {
            $commitName = Read-Host "Enter Git commit author name [default: $defaultName]"
        }
    }
    if (-not $commitName) { $commitName = $defaultName }
    if (-not (Test-SafeField $commitName)) {
        Write-Host "[ERROR] Commit author name cannot contain newlines." -ForegroundColor Red
        return
    }

    $defaultEmail = if ($userId -ne "0") { "$userId+$user@users.noreply.github.com" } else { "$user@users.noreply.github.com" }
    $commitEmail = $passedEmail
    if (-not $commitEmail) {
        if ($passedUser -and $passedKey) {
            $commitEmail = $defaultEmail
        } else {
            $commitEmail = Read-Host "Enter Git commit email [default: $defaultEmail]"
        }
    }
    if (-not $commitEmail) { $commitEmail = $defaultEmail }
    if (-not (Test-SafeField $commitEmail)) {
        Write-Host "[ERROR] Commit email cannot contain newlines." -ForegroundColor Red
        return
    }

    $customAliases = $passedAliases
    if (-not $customAliases -and -not ($passedUser -and $passedKey)) {
        $customAliases = Read-Host "Enter additional shortcut aliases (comma-separated, e.g. 'work, w, corp') [optional]"
    }

    $existingAcc = $null
    $accounts = New-Object System.Collections.ArrayList
    foreach ($item in @(Get-Accounts)) {
        if ($item.Key.ToLower() -ne $key.ToLower() -and $item.Username.ToLower() -ne $user.ToLower()) {
            $null = $accounts.Add($item)
        } else {
            $existingAcc = $item
            Write-Host "[INFO] Updating existing profile for '$($item.Label)' ($($item.Username))..." -ForegroundColor Yellow
        }
    }

    $newIdx = $accounts.Count + 1
    $aliasSet = New-Object System.Collections.Generic.List[string]
    $null = $aliasSet.Add("$newIdx")
    if ($aliasSet -notcontains $key.ToLower()) { $null = $aliasSet.Add($key.ToLower()) }
    if ($aliasSet -notcontains $user.ToLower()) { $null = $aliasSet.Add($user.ToLower()) }
    # Preserve existing custom text aliases if updating
    if ($existingAcc -and $existingAcc.AliasList) {
        foreach ($al in $existingAcc.AliasList) {
            $alStr = [string]$al
            if ($alStr -notmatch '^\d+$' -and -not $aliasSet.Contains($alStr.ToLower())) {
                $null = $aliasSet.Add($alStr.ToLower())
            }
        }
    }
    if ($customAliases) {
        $parts = $customAliases -split '[,; ]+'
        foreach ($p in $parts) {
            $cleaned = $p.Trim().ToLower()
            if ($cleaned -and $cleaned -match '^[a-z0-9._-]+$' -and $cleaned -notmatch '^\d+$' -and ($aliasSet -notcontains $cleaned)) {
                $null = $aliasSet.Add($cleaned)
            }
        }
    }

    $preservedSigningKey = if ($existingAcc) { $existingAcc.SigningKey } else { $null }
    $preservedDescription = if ($existingAcc -and $existingAcc.Description) { $existingAcc.Description } else { "$label account ($user)" }
    $null = $accounts.Add([PSCustomObject]@{
        Index       = $newIdx
        Key         = $key
        AliasList   = @($aliasSet)
        Label       = $label
        Username    = $user
        Name        = $commitName
        Email       = $commitEmail
        Description = $preservedDescription
        SigningKey  = $preservedSigningKey
    })

    Save-Accounts $accounts
    Write-Host ""
    Write-Host "[OK] Account '$label' ($user) successfully configured!" -ForegroundColor Green
    Show-List
}

function Remove-BindingsForAccount([string]$Key) {
    if (-not (Test-SafeKey $Key.ToLower())) {
        Write-Host "[WARNING] Account key contains unsafe characters; skipping profile-file cleanup." -ForegroundColor Yellow
        return
    }
    $removed = 0
    $files = @()
    $bindingKeys = git config --global --name-only --get-regexp '^includeif\.gitdir' 2>$null
    foreach ($bindingKey in @($bindingKeys)) {
        if (-not $bindingKey) { continue }
        $bindingFile = git config --global --get $bindingKey 2>$null
        if ($bindingFile -and $bindingFile.Replace('\', '/').ToLower().EndsWith("/.gitconfig-$($Key.ToLower())")) {
            git config --global --unset-all $bindingKey 2>$null
            $removed++
            $files += $bindingFile
        }
    }
    $profileFile = Join-Path $HomeDir ".gitconfig-$Key"
    if (Test-Path $profileFile) { $files += $profileFile }
    $remaining = (git config --global --get-regexp '^includeif\.gitdir' 2>$null | Out-String)
    foreach ($file in @($files | Select-Object -Unique)) {
        if ($file -and $remaining -notlike "*$file*" -and (Test-Path $file)) {
            if (Select-String -Path $file -Pattern 'git-account-switcher.*cred' -Quiet) {
                Remove-Item -LiteralPath $file -Force
                Write-Host "[OK] Removed generated profile config: $file" -ForegroundColor Green
            }
        }
    }
    if ($removed -gt 0) {
        Write-Host "[INFO] Removed $removed folder binding(s) for '$Key'." -ForegroundColor Yellow
    }
}

function Remove-Account([string]$target, [bool]$forceDelete) {
    if (-not $target) {
        Show-List
        $target = Read-Host "Enter account number, key, username, or alias to remove (or Enter to cancel)"
    }
    if (-not $target) {
        Write-Host "Cancelled." -ForegroundColor Gray
        return
    }

    $accounts = @(Get-Accounts)
    $clean = $target.Trim().ToLower()
    $match = $null

    foreach ($a in $accounts) {
        $aliasesLower = @($a.AliasList | ForEach-Object { $_.ToString().ToLower() })
        if ($a.Index.ToString() -eq $clean -or $a.Key.ToLower() -eq $clean -or $a.Username.ToLower() -eq $clean -or ($aliasesLower -contains $clean)) {
            $match = $a
            break
        }
    }

    if (-not $match) {
        Write-Host "[ERROR] Account '$target' not found. Run 'gswitch list' to view available accounts." -ForegroundColor Red
        return
    }

    $proceed = $forceDelete
    if (-not $proceed) {
        $confirm = Read-Host "Are you sure you want to remove '$($match.Label)' ($($match.Username))? [y/N]"
        $proceed = ($confirm -match '^[yY]$')
    }

    if ($proceed) {
        Remove-BindingsForAccount $match.Key
        $remaining = New-Object System.Collections.ArrayList
        foreach ($a in $accounts) {
            if ($a.Username.ToLower() -ne $match.Username.ToLower() -and $a.Key.ToLower() -ne $match.Key.ToLower()) {
                $null = $remaining.Add($a)
            }
        }
        Save-Accounts $remaining
        Write-Host ""
        Write-Host "[OK] Account '$($match.Label)' ($($match.Username)) removed successfully." -ForegroundColor Green
        Show-List
    } else {
        Write-Host "Cancelled." -ForegroundColor Gray
    }
}

function Add-Alias-To-Account([string]$target, [string]$newAlias) {
    $accounts = @(Get-Accounts)
    if ($accounts.Count -eq 0) {
        Write-Host "[ERROR] No accounts configured yet. Run 'gswitch add' or 'gswitch setup'." -ForegroundColor Red
        return
    }

    if (-not $target) {
        Show-List
        $target = Read-Host "Enter account number, key, or username to add alias to"
    }
    if (-not $target) {
        Write-Host "Cancelled." -ForegroundColor Gray
        return
    }

    $cleanTarget = $target.Trim().ToLower()
    $match = $null
    foreach ($a in $accounts) {
        $aliasesLower = @($a.AliasList | ForEach-Object { $_.ToString().ToLower() })
        if ($a.Index.ToString() -eq $cleanTarget -or $a.Key.ToLower() -eq $cleanTarget -or $a.Username.ToLower() -eq $cleanTarget -or ($aliasesLower -contains $cleanTarget)) {
            $match = $a
            break
        }
    }

    if (-not $match) {
        Write-Host "[ERROR] Account '$target' not found. Run 'gswitch list' to view accounts." -ForegroundColor Red
        return
    }

    if (-not $newAlias) {
        Write-Host "Account selected: $($match.Label) ($($match.Username))" -ForegroundColor Cyan
        Write-Host "Current aliases : $($match.AliasList -join ', ')" -ForegroundColor Gray
        $newAlias = Read-Host "Enter new shortcut alias (e.g. 'w', 'corp', 'main')"
    }
    if (-not $newAlias) {
        Write-Host "Cancelled: alias cannot be empty." -ForegroundColor Gray
        return
    }

    $cleanAlias = $newAlias.Trim().ToLower()
    if ($cleanAlias -notmatch '^[a-z0-9._-]+$' -or $cleanAlias -match '^\d+$') {
        Write-Host "[ERROR] Invalid alias. Use letters, digits, dot, underscore, or hyphen; numeric aliases are reserved for indexes." -ForegroundColor Red
        return
    }

    # Check if this alias is already claimed by another account
    foreach ($a in $accounts) {
        if ($a.Username.ToLower() -ne $match.Username.ToLower()) {
            $otherAliases = @($a.AliasList | ForEach-Object { $_.ToString().ToLower() })
            if ($a.Key.ToLower() -eq $cleanAlias -or $a.Username.ToLower() -eq $cleanAlias -or ($otherAliases -contains $cleanAlias)) {
                Write-Host "[WARNING] Alias '$cleanAlias' is already used by '$($a.Label)' ($($a.Username))." -ForegroundColor Yellow
                $confirm = Read-Host "Do you want to reassign this alias to '$($match.Label)'? [y/N]"
                if ($confirm -notmatch '^[yY]$') {
                    Write-Host "Cancelled." -ForegroundColor Gray
                    return
                }
                # Remove from other account
                $newOther = @($a.AliasList | Where-Object { $_.ToString().ToLower() -ne $cleanAlias })
                $a.AliasList = $newOther
            }
        }
    }

    $curAliases = @($match.AliasList | ForEach-Object { $_.ToString().ToLower() })
    if ($curAliases -contains $cleanAlias) {
        Write-Host "[INFO] Account '$($match.Label)' already has alias '$cleanAlias'." -ForegroundColor Yellow
        return
    }

    $match.AliasList = @($match.AliasList) + $cleanAlias
    Save-Accounts $accounts
    Write-Host ""
    Write-Host "[OK] Added alias '$cleanAlias' to account '$($match.Label)' ($($match.Username))!" -ForegroundColor Green
    Write-Host "     All aliases: $($match.AliasList -join ', ')" -ForegroundColor DarkCyan
    Write-Host ""
}

function Remove-Alias-From-Account([string]$target, [string]$aliasToRemove) {
    $accounts = @(Get-Accounts)
    if ($accounts.Count -eq 0) {
        Write-Host "[ERROR] No accounts configured yet." -ForegroundColor Red
        return
    }

    if (-not $target) {
        Show-List
        $target = Read-Host "Enter account number, key, or username to remove alias from"
    }
    if (-not $target) {
        Write-Host "Cancelled." -ForegroundColor Gray
        return
    }

    $cleanTarget = $target.Trim().ToLower()
    $match = $null
    foreach ($a in $accounts) {
        $aliasesLower = @($a.AliasList | ForEach-Object { $_.ToString().ToLower() })
        if ($a.Index.ToString() -eq $cleanTarget -or $a.Key.ToLower() -eq $cleanTarget -or $a.Username.ToLower() -eq $cleanTarget -or ($aliasesLower -contains $cleanTarget)) {
            $match = $a
            break
        }
    }

    if (-not $match) {
        Write-Host "[ERROR] Account '$target' not found." -ForegroundColor Red
        return
    }

    if (-not $aliasToRemove) {
        Write-Host "Current aliases for '$($match.Label)': $($match.AliasList -join ', ')" -ForegroundColor Cyan
        $aliasToRemove = Read-Host "Enter alias to remove"
    }
    if (-not $aliasToRemove) {
        Write-Host "Cancelled." -ForegroundColor Gray
        return
    }

    $cleanAlias = $aliasToRemove.Trim().ToLower()
    $remainingAliases = @($match.AliasList | Where-Object { $_.ToString().ToLower() -ne $cleanAlias })

    if ($remainingAliases.Count -eq $match.AliasList.Count) {
        Write-Host "[WARNING] Alias '$cleanAlias' was not found on '$($match.Label)'." -ForegroundColor Yellow
        return
    }

    $match.AliasList = $remainingAliases
    Save-Accounts $accounts
    Write-Host ""
    Write-Host "[OK] Removed alias '$cleanAlias' from account '$($match.Label)'." -ForegroundColor Green
    Write-Host "     Remaining aliases: $($match.AliasList -join ', ')" -ForegroundColor DarkCyan
    Write-Host ""
}

function Open-ConfigEditor {
    if (-not (Test-Path $ConfigDir)) {
        New-Item -ItemType Directory -Path $ConfigDir -Force | Out-Null
    }
    if (-not (Test-Path $ConfigFile)) {
        Write-Utf8NoBomFile $ConfigFile "[]"
    }

    Write-Host ""
    Write-Host "Configuration file location:" -ForegroundColor Cyan
    Write-Host "  $ConfigFile" -ForegroundColor Green
    Write-Host ""

    $codeCmd = Get-Command "code" -ErrorAction SilentlyContinue
    if ($codeCmd) {
        Write-Host "Opening in VS Code..." -ForegroundColor DarkGray
        Start-Process "code" -ArgumentList "`"$ConfigFile`""
        return
    }

    if ($IsWindows -or $env:OS -match "Windows") {
        Write-Host "Opening in Notepad..." -ForegroundColor DarkGray
        Start-Process "notepad.exe" -ArgumentList "`"$ConfigFile`""
        return
    }

    if ($env:EDITOR) {
        & $env:EDITOR $ConfigFile
        return
    }

    Write-Host "You can edit this file directly in your favorite text editor." -ForegroundColor Gray
}

function Bind-FolderToAccount([string]$folderPath, [string]$targetAccount) {
    if (-not $folderPath) {
        $folderPath = Read-Host "Enter folder path to bind (e.g. C:\Projects\Work or ~/projects/work)"
    }
    if (-not $folderPath) {
        Write-Host "Cancelled: folder path cannot be empty." -ForegroundColor Gray
        return
    }

    $resolvedFolder = $folderPath
    try {
        if (Test-Path $folderPath) {
            $resolvedFolder = (Resolve-Path $folderPath).Path
        }
    } catch {}

    $accounts = @(Get-Accounts)
    if ($accounts.Count -eq 0) {
        Write-Host "[ERROR] No accounts configured yet." -ForegroundColor Red
        return
    }

    if (-not $targetAccount) {
        Show-List
        $targetAccount = Read-Host "Enter account number, key, username, or alias to bind to this folder"
    }
    if (-not $targetAccount) {
        Write-Host "Cancelled." -ForegroundColor Gray
        return
    }

    $cleanTarget = $targetAccount.Trim().ToLower()
    $match = $null
    foreach ($a in $accounts) {
        $aliasesLower = @($a.AliasList | ForEach-Object { $_.ToString().ToLower() })
        if ($a.Index.ToString() -eq $cleanTarget -or $a.Key.ToLower() -eq $cleanTarget -or $a.Username.ToLower() -eq $cleanTarget -or ($aliasesLower -contains $cleanTarget)) {
            $match = $a
            break
        }
    }

    if (-not $match) {
        Write-Host "[ERROR] Account '$targetAccount' not found." -ForegroundColor Red
        return
    }

    if (-not (Test-SafeKey $match.Key.ToLower())) {
        Write-Host "[ERROR] Account key contains unsafe characters; refusing to create a profile file." -ForegroundColor Red
        return
    }
    if (-not (Test-SafeUser $match.Username)) {
        Write-Host "[ERROR] Account username contains unsafe characters; refusing to generate a credential helper." -ForegroundColor Red
        return
    }
    if ($match.SigningKey -and -not (Test-SafeField $match.SigningKey)) {
        Write-Host "[ERROR] Account signingkey contains invalid newline characters." -ForegroundColor Red
        return
    }
    if ($match.SshKey -and -not (Test-SafeSshKeyPath $match.SshKey)) {
        Write-Host "[ERROR] Account ssh_key contains unsafe characters; refusing to configure core.sshCommand." -ForegroundColor Red
        return
    }

    # Normalize folder path for gitdir (must use forward slashes / and end with /)
    $gitdirPattern = $resolvedFolder.Replace('\', '/').TrimEnd('/') + '/'

    # 1. Create included gitconfig file (authorship + isolated credential helper)
    $profileConfigFile = Join-Path $HomeDir ".gitconfig-$($match.Key)"
    if (Test-Path $profileConfigFile) {
        $oldContent = Get-Content -Path $profileConfigFile -Raw -ErrorAction SilentlyContinue
        if ($oldContent -notmatch 'git-account-switcher.*cred') {
            Move-Item -LiteralPath $profileConfigFile -Destination "$profileConfigFile.bak" -Force
        } else {
            Remove-Item -LiteralPath $profileConfigFile -Force
        }
    }
    $helperCommand = Get-CredHelperCommand $match.Username
    git config -f $profileConfigFile user.name $match.Name
    git config -f $profileConfigFile user.email $match.Email
    if ($match.SigningKey) {
        $resolvedSignKey = Format-SigningKey $match.SigningKey
        git config -f $profileConfigFile user.signingkey $resolvedSignKey
        git config -f $profileConfigFile commit.gpgsign true
        if (Test-IsSshSigningKey $resolvedSignKey) {
            git config -f $profileConfigFile gpg.format ssh
        } else {
            git config -f $profileConfigFile gpg.format openpgp
        }
    }
    if ($match.SshKey) {
        git config -f $profileConfigFile core.sshCommand (Build-SshCommand $match.SshKey)
    }
    foreach ($hostName in @("https://github.com", "https://gist.github.com")) {
        git config -f $profileConfigFile --add "credential.$hostName.username" $match.Username
        Add-GitEmptyConfigValue @("-f", $profileConfigFile) "credential.$hostName.helper" | Out-Null
        git config -f $profileConfigFile --add "credential.$hostName.helper" $helperCommand
    }

    # 2. Add to global ~/.gitconfig, replacing any binding for the same folder.
    $bindingKeys = git config --global --name-only --get-regexp '^includeif\.gitdir' 2>$null
    $removedBindingFiles = @()
    foreach ($bindingKey in @($bindingKeys)) {
        if (-not $bindingKey) { continue }
        $boundPattern = $bindingKey -replace '^includeif\.gitdir(?:/i)?:', '' -replace '\.path$', ''
        if ($boundPattern.TrimEnd('/').ToLower() -eq $gitdirPattern.TrimEnd('/').ToLower()) {
            $oldBindingFile = git config --global --get $bindingKey 2>$null
            if ($oldBindingFile) { $removedBindingFiles += $oldBindingFile }
            git config --global --unset-all $bindingKey 2>$null
        }
    }
    $includeKey = if ($IsWindows -or $env:OS -match "Windows") { "includeIf.gitdir/i:$gitdirPattern.path" } else { "includeIf.gitdir:$gitdirPattern.path" }
    $normalizedProfileConfig = $profileConfigFile.Replace('\', '/')
    git config --global $includeKey $normalizedProfileConfig
    $remainingBindings = (git config --global --get-regexp '^includeif\.gitdir' 2>$null | Out-String)
    foreach ($oldFile in @($removedBindingFiles | Select-Object -Unique)) {
        if ($oldFile -and $remainingBindings -notlike "*$oldFile*" -and (Test-Path $oldFile)) {
            if (Select-String -Path $oldFile -Pattern 'git-account-switcher.*cred' -Quiet) {
                Remove-Item -LiteralPath $oldFile -Force
                Write-Host "[OK] Removed old generated profile config: $oldFile" -ForegroundColor Green
            }
        }
    }

    Write-Host ""
    Write-Host "[OK] Folder '$resolvedFolder' successfully bound to account '$($match.Label)'!" -ForegroundColor Green
    Write-Host "     All Git repositories inside '$resolvedFolder' will automatically commit & push as:" -ForegroundColor Cyan
    Write-Host "     Name    : $($match.Name)" -ForegroundColor Green
    Write-Host "     Email   : $($match.Email)" -ForegroundColor Green
    Write-Host "     Username: $($match.Username) (auto-authenticated via gh token)" -ForegroundColor Green
    Write-Host ""

    # 3. Check for existing repositories with local overrides inside $resolvedFolder
    if (Test-Path $resolvedFolder) {
        $reposWithLocalOverride = @()
        $checkFolders = @()
        if (Test-Path (Join-Path $resolvedFolder ".git")) {
            $checkFolders += $resolvedFolder
        } else {
            try {
                $subDirs = Get-ChildItem -Path $resolvedFolder -Directory -ErrorAction SilentlyContinue
                foreach ($sd in $subDirs) {
                    if (Test-Path (Join-Path $sd.FullName ".git")) {
                        $checkFolders += $sd.FullName
                    }
                }
            } catch {}
        }
        foreach ($r in $checkFolders) {
            $locName = git -C $r config --local user.name 2>$null
            $locEmail = git -C $r config --local user.email 2>$null
            $locCred = git -C $r config --local credential.https://github.com.username 2>$null
            $locHelper = git -C $r config --local credential.https://github.com.helper 2>$null
            $locSign = git -C $r config --local user.signingkey 2>$null
            if ($locName -or $locEmail -or $locCred -or $locHelper -or $locSign) {
                $reposWithLocalOverride += [PSCustomObject]@{
                    Path  = $r
                    Name  = $locName
                    Email = $locEmail
                }
            }
        }
        if ($reposWithLocalOverride.Count -gt 0) {
            Write-Host "[NOTICE] Found $($reposWithLocalOverride.Count) repository(ies) with local (.git/config) overrides:" -ForegroundColor Yellow
            foreach ($ro in $reposWithLocalOverride) {
                Write-Host "  - $([System.IO.Path]::GetFileName($ro.Path)): user.name='$($ro.Name)', user.email='$($ro.Email)'" -ForegroundColor DarkYellow
            }
            Write-Host "  Local overrides take precedence over folder bindings in Git." -ForegroundColor DarkYellow
            $cleanOverride = Read-Host "Would you like to clear local overrides in these repositories so they inherit '$($match.Label)'? [Y/n]"
            if (-not $cleanOverride -or $cleanOverride -match '^[yY]$') {
                foreach ($ro in $reposWithLocalOverride) {
                    Clear-LocalRepoOverrides $ro.Path
                    Write-Host "  [CLEARED] Cleared local override for $([System.IO.Path]::GetFileName($ro.Path))" -ForegroundColor Green
                }
                Write-Host ""
            } else {
                Write-Host "  [SKIPPED] Local overrides preserved. Note: these repos will not use the folder binding until local configs are cleared." -ForegroundColor Gray
                Write-Host ""
            }
        }
    }
}

function Unbind-Folder([string]$folderPath) {
    if (-not $folderPath) {
        Show-FolderBindings
        $folderPath = Read-Host "Enter folder path to unbind (or Enter to cancel)"
    }
    if (-not $folderPath) {
        Write-Host "Cancelled." -ForegroundColor Gray
        return
    }

    $resolvedFolder = $folderPath
    try {
        if (Test-Path $folderPath) {
            $resolvedFolder = (Resolve-Path $folderPath).Path
        }
    } catch {}
    $gitdirPattern = $resolvedFolder.Replace('\', '/').TrimEnd('/') + '/'

    $keys = git config --global --name-only --get-regexp '^includeif\.gitdir' 2>$null
    $found = $false
    $removedFiles = @()
    foreach ($k in @($keys)) {
        if (-not $k) { continue }
        $kClean = $k -replace '^includeif\.gitdir(?:/i)?:', '' -replace '\.path$', ''
        $kNorm = $kClean.TrimEnd('/') + '/'
        if ($kNorm.ToLower() -eq $gitdirPattern.ToLower()) {
            $bindingFile = git config --global --get $k 2>$null
            if ($bindingFile) { $removedFiles += $bindingFile }
            git config --global --unset-all $k 2>$null
            $found = $true
        }
    }

    $remaining = (git config --global --get-regexp '^includeif\.gitdir' 2>$null | Out-String)
    foreach ($file in @($removedFiles | Select-Object -Unique)) {
        if ($file -and $remaining -notlike "*$file*" -and (Test-Path $file)) {
            if (Select-String -Path $file -Pattern 'git-account-switcher.*cred' -Quiet) {
                Remove-Item -LiteralPath $file -Force
                Write-Host "[OK] Removed generated profile config: $file" -ForegroundColor Green
            }
        }
    }

    if ($found) {
        Write-Host ""
        Write-Host "[OK] Unbound folder '$resolvedFolder'." -ForegroundColor Green
        Write-Host ""
    } else {
        Write-Host ""
        Write-Host "[WARNING] No binding found matching '$resolvedFolder'." -ForegroundColor Yellow
        Write-Host ""
    }
}

function Show-FolderBindings {
    Write-Host ""
    Write-Host "Configured Folder Bindings (includeIf):" -ForegroundColor Yellow
    Write-Host "================================================================================" -ForegroundColor DarkGray
    $lines = git config --global --list --show-origin 2>$null | Where-Object { $_ -match 'includeif\.gitdir' }
    if (-not $lines) {
        Write-Host "  No folder bindings configured." -ForegroundColor Gray
        Write-Host "  Use 'gswitch bind <folder> <account>' to bind a folder to an account." -ForegroundColor DarkCyan
    } else {
        $accounts = @(Get-Accounts)
        foreach ($l in $lines) {
            if ($l -match 'includeif\.gitdir(?:/i)?:(.*)\.path=(.*)') {
                $dir = $matches[1]
                $cfg = $matches[2]
                $accLabel = ""
                if ($cfg -match '\.gitconfig-(.+)$') {
                    $accKey = $matches[1]
                    $matchedAcc = $accounts | Where-Object { $_.Key.ToLower() -eq $accKey.ToLower() }
                    if ($matchedAcc) {
                        $accLabel = "$($matchedAcc.Label) ($($matchedAcc.Username))"
                    } else {
                        $accLabel = $accKey
                    }
                }
                Write-Host "  Folder  : " -NoNewline; Write-Host "$dir" -ForegroundColor Green
                if ($accLabel) {
                    Write-Host "  Account : " -NoNewline; Write-Host "$accLabel" -ForegroundColor Yellow
                }
                Write-Host "  Config  : " -NoNewline; Write-Host "$cfg" -ForegroundColor DarkCyan
                Write-Host ""
            }
        }
    }
    Write-Host "================================================================================" -ForegroundColor DarkGray
    Write-Host ""
}

function Update-Gswitch {
    Write-Host ""
    Write-Host "============================================================" -ForegroundColor Cyan
    Write-Host " Updating git-account-switcher (gswitch)" -ForegroundColor Cyan
    Write-Host " Current Version: v$SCRIPT_VERSION" -ForegroundColor DarkCyan
    Write-Host "============================================================" -ForegroundColor Cyan
    Write-Host ""

    $binDir = "$HomeDir\.local\bin"
    if (-not (Test-Path $binDir)) {
        New-Item -ItemType Directory -Path $binDir -Force | Out-Null
    }

    # Detect if running from local git repo or installed script
    $isLocalRepo = $false
    $repoRoot = $null
    if ($PSScriptRoot) {
        $parentDir = Split-Path $PSScriptRoot -Parent
        if ((Test-Path (Join-Path $PSScriptRoot "..\bin")) -and (Test-Path (Join-Path $parentDir ".git"))) {
            $isLocalRepo = $true
            $repoRoot = $parentDir
        } elseif ((Test-Path (Join-Path $PSScriptRoot "git-account-switcher.ps1")) -and (Test-Path (Join-Path $PSScriptRoot "..\.git"))) {
            $isLocalRepo = $true
            $repoRoot = Split-Path $PSScriptRoot -Parent
        }
    }

    $filesToUpdate = @(
        "git-account-switcher.ps1", "git-account-switcher.cmd", "git-account-switcher",
        "gswitch.cmd", "gswitch",
        "switch-git.ps1", "switch-git.cmd", "switch-git"
    )

    if ($isLocalRepo -and $repoRoot) {
        Write-Host "Detected local development repository at: $repoRoot" -ForegroundColor Yellow
        Write-Host "Updating binaries in $binDir from local bin/..." -ForegroundColor Cyan
        $localBin = Join-Path $repoRoot "bin"
        foreach ($file in $filesToUpdate) {
            $src = Join-Path $localBin $file
            if (Test-Path $src) {
                Copy-Item -Path $src -Destination $binDir -Force
                Write-Host "  [OK] Updated $file" -ForegroundColor Green
            }
        }
    } else {
        if (-not (Get-Command gh -ErrorAction SilentlyContinue)) {
            Write-Host "[ERROR] GitHub CLI (gh) is required to verify releases." -ForegroundColor Red
            return $false
        }
        $tag = if ($env:GSWITCH_UPDATE_TAG) {
            $env:GSWITCH_UPDATE_TAG
        } else {
            (gh release view --repo $ReleasesRepo --json tagName --jq ".tagName" 2>$null | Select-Object -First 1)
        }
        if (-not $tag) {
            Write-Host "[ERROR] No GitHub release found for $ReleasesRepo." -ForegroundColor Red
            Write-Host "        Create a v* release with attested assets, or set GSWITCH_UPDATE_TAG." -ForegroundColor Gray
            return $false
        }

        $tmp = Join-Path ([System.IO.Path]::GetTempPath()) ("gswitch-release-" + [System.Guid]::NewGuid().ToString("N"))
        New-Item -ItemType Directory -Path $tmp -Force | Out-Null
        try {
            Write-Host "Downloading verified release $tag..." -ForegroundColor Cyan
            gh release download $tag --repo $ReleasesRepo --dir $tmp --clobber 2>&1 | Out-Null
            if ($LASTEXITCODE -ne 0) { throw "release download failed" }

            $manifest = Join-Path $tmp "SHA256SUMS"
            if (-not (Test-Path $manifest)) { throw "release is missing SHA256SUMS" }
            gh attestation verify $manifest --repo $ReleasesRepo --signer-workflow $ReleaseWorkflow --deny-self-hosted-runners 2>&1 | Out-Null
            if ($LASTEXITCODE -ne 0) { throw "attestation verification failed" }

            $version = $tag -replace '^v', ''
            $stage = "gswitch-v$version"
            $archive = Join-Path $tmp "$stage.zip"
            if (-not (Test-Path $archive)) { throw "release is missing $stage.zip" }
            $manifestLines = Get-Content -Path $manifest
            $expectedLine = $manifestLines | Where-Object { $_ -match ("^[0-9a-fA-F]{64}\s+\*?" + [regex]::Escape("$stage.zip") + "$") } | Select-Object -First 1
            if (-not $expectedLine) { throw "SHA256SUMS has no entry for $stage.zip" }
            $expected = ($expectedLine -split '\s+')[0].ToLower()
            $actual = (Get-FileHash -Path $archive -Algorithm SHA256).Hash.ToLower()
            if ($actual -ne $expected) { throw "checksum mismatch for $stage.zip" }
            Expand-Archive -Path $archive -DestinationPath $tmp -Force

            $backups = @{}
            foreach ($file in $filesToUpdate) {
                $dest = Join-Path $binDir $file
                if (Test-Path $dest) {
                    $backup = Join-Path $tmp "backup-$file"
                    Copy-Item -Path $dest -Destination $backup -Force
                    $backups[$file] = $backup
                }
                $source = Join-Path (Join-Path $tmp $stage) "bin\$file"
                if (-not (Test-Path $source)) { throw "archive is missing bin\$file" }
                Copy-Item -Path $source -Destination "$dest.new" -Force
                Move-Item -Path "$dest.new" -Destination $dest -Force
                Write-Host "  [OK] Verified & updated $file" -ForegroundColor Green
            }
            Write-Host "  [OK] Attestation, archive checksum, and replacement verified for $tag" -ForegroundColor Green
        } catch {
            Write-Host "[ERROR] Verified update failed: $_" -ForegroundColor Red
            foreach ($file in $filesToUpdate) {
                if ($backups -and $backups.ContainsKey($file) -and (Test-Path $backups[$file])) {
                    Copy-Item -Path $backups[$file] -Destination (Join-Path $binDir $file) -Force
                }
            }
            return $false
        } finally {
            Remove-Item -Path $tmp -Recurse -Force -ErrorAction SilentlyContinue
        }
    }

    Write-Host ""
    Write-Host "[OK] git-account-switcher updated successfully! (v$SCRIPT_VERSION)" -ForegroundColor Green
    Write-Host "     All profiles and folder bindings preserved." -ForegroundColor DarkCyan
    Write-Host ""
    return $true
}

function Get-PowerShellCompletionScript {
    return @'
Register-ArgumentCompleter -Native -CommandName @('gswitch', 'git-account-switcher', 'switch-git') -ScriptBlock {
    param($wordToComplete, $commandAst, $cursorPosition)

    $subcommands = @(
        'status', 'who', 'list', 'ls', 'doctor', 'check',
        'bind', 'unbind', 'bindings', 'repair', 'fix', 'sync', 'setup',
        'add', 'remove', 'rm', 'alias', 'unalias',
        'edit', 'config', 'update', 'upgrade', 'version',
        'completion', 'help', '-l', '--local', '-g', '--global', '-f', '--force', '-v', '-h'
    )

    $elements = $commandAst.Elements
    $count = $elements.Count

    $accKeys = @()
    $cfg = if ($env:GIT_ACCOUNT_SWITCHER_CONFIG) { $env:GIT_ACCOUNT_SWITCHER_CONFIG } elseif ($env:GIT_ACCOUNT_SWITCHER_HOME) { "$env:GIT_ACCOUNT_SWITCHER_HOME\.config\git-account-switcher\accounts.json" } else { "$HOME\.config\git-account-switcher\accounts.json" }
    if (Test-Path $cfg) {
        try {
            $raw = Get-Content -Path $cfg -Raw -Encoding UTF8
            $json = $raw | ConvertFrom-Json
            foreach ($item in $json) {
                if ($item.key) { $accKeys += [string]$item.key }
                if ($item.username -and $item.username -ne $item.key) { $accKeys += [string]$item.username }
                if ($item.aliases) {
                    foreach ($al in $item.aliases) {
                        $alStr = [string]$al
                        if ($alStr -notmatch '^\d+$' -and $accKeys -notcontains $alStr) { $accKeys += $alStr }
                    }
                }
            }
        } catch {}
    }

    if ($count -le 2) {
        $candidates = $subcommands + $accKeys
        $candidates | Where-Object { $_ -like "$wordToComplete*" } | ForEach-Object {
            [System.Management.Automation.CompletionResult]::new($_, $_, 'ParameterValue', $_)
        }
        return
    }

    $firstArg = $elements[1].Value.ToLower()

    if ($firstArg -in @('-l', '--local', 'remove', 'rm', 'delete', 'alias', 'unalias')) {
        $accKeys | Where-Object { $_ -like "$wordToComplete*" } | ForEach-Object {
            [System.Management.Automation.CompletionResult]::new($_, $_, 'ParameterValue', $_)
        }
        return
    }

    if ($firstArg -in @('bind')) {
        if ($count -ge 4) {
            $accKeys | Where-Object { $_ -like "$wordToComplete*" } | ForEach-Object {
                [System.Management.Automation.CompletionResult]::new($_, $_, 'ParameterValue', $_)
            }
        }
        return
    }

    if ($firstArg -eq 'completion') {
        @('powershell', 'bash', 'zsh', 'install') | Where-Object { $_ -like "$wordToComplete*" } | ForEach-Object {
            [System.Management.Automation.CompletionResult]::new($_, $_, 'ParameterValue', $_)
        }
        return
    }
}
'@
}

function Get-BashCompletionScript {
    return @'
_gswitch_completions() {
    local cur prev words cword
    if declare -F _init_completion >/dev/null 2>&1; then
        _init_completion || return
    else
        cur="${COMP_WORDS[COMP_CWORD]}"
        prev="${COMP_WORDS[COMP_CWORD-1]}"
    fi

    local subcommands="status who list ls doctor check repair fix bind unbind bindings sync setup add remove rm alias unalias edit config update upgrade version completion help -l --local -g --global -c --clear-local -f --force -v -h"
    local cfg="${GIT_ACCOUNT_SWITCHER_CONFIG:-${GIT_ACCOUNT_SWITCHER_HOME:-$HOME}/.config/git-account-switcher/accounts.json}"
    local acc_keys=""

    if [[ -f "$cfg" ]] && command -v python3 >/dev/null 2>&1; then
        acc_keys=$(GSWITCH_COMPLETION_CFG="$cfg" python3 -c "
import json, os
try:
    with open(os.environ['GSWITCH_COMPLETION_CFG'], encoding='utf-8-sig') as f:
        data = json.load(f)
    keys = []
    for a in data:
        if a.get('key'): keys.append(a['key'])
        if a.get('username') and a['username'] not in keys: keys.append(a['username'])
        for al in a.get('aliases', []):
            if not str(al).isdigit() and al not in keys: keys.append(str(al))
    print(' '.join(keys))
except:
    pass
" 2>/dev/null || true)
    fi

    if [[ "$COMP_CWORD" -eq 1 ]]; then
        COMPREPLY=( $(compgen -W "$subcommands $acc_keys" -- "$cur") )
        return 0
    fi

    case "$prev" in
        -l|--local|remove|rm|delete|alias|unalias)
            COMPREPLY=( $(compgen -W "$acc_keys" -- "$cur") )
            return 0
            ;;
        completion)
            COMPREPLY=( $(compgen -W "bash zsh powershell install" -- "$cur") )
            return 0
            ;;
        bind)
            compopt -o filenames 2>/dev/null || true
            COMPREPLY=( $(compgen -d -- "$cur") )
            return 0
            ;;
        *)
            if [[ "${COMP_WORDS[1]}" == "bind" && "$COMP_CWORD" -eq 3 ]]; then
                COMPREPLY=( $(compgen -W "$acc_keys" -- "$cur") )
                return 0
            fi
            ;;
    esac
}
complete -F _gswitch_completions gswitch git-account-switcher switch-git
'@
}

function Get-ZshCompletionScript {
    return @'
#compdef gswitch git-account-switcher switch-git
autoload -U +X bashcompinit && bashcompinit
_gswitch_completions() {
    local cur prev words cword
    cur="${COMP_WORDS[COMP_CWORD]}"
    prev="${COMP_WORDS[COMP_CWORD-1]}"

    local subcommands="status who list ls doctor check repair fix bind unbind bindings sync setup add remove rm alias unalias edit config update upgrade version completion help -l --local -g --global -c --clear-local -f --force -v -h"
    local cfg="${GIT_ACCOUNT_SWITCHER_CONFIG:-${GIT_ACCOUNT_SWITCHER_HOME:-$HOME}/.config/git-account-switcher/accounts.json}"
    local acc_keys=""

    if [[ -f "$cfg" ]] && command -v python3 >/dev/null 2>&1; then
        acc_keys=$(GSWITCH_COMPLETION_CFG="$cfg" python3 -c "
import json, os
try:
    with open(os.environ['GSWITCH_COMPLETION_CFG'], encoding='utf-8-sig') as f:
        data = json.load(f)
    keys = []
    for a in data:
        if a.get('key'): keys.append(a['key'])
        if a.get('username') and a['username'] not in keys: keys.append(a['username'])
        for al in a.get('aliases', []):
            if not str(al).isdigit() and al not in keys: keys.append(str(al))
    print(' '.join(keys))
except:
    pass
" 2>/dev/null || true)
    fi

    if [[ "$COMP_CWORD" -eq 1 ]]; then
        COMPREPLY=( $(compgen -W "$subcommands $acc_keys" -- "$cur") )
        return 0
    fi

    case "$prev" in
        -l|--local|remove|rm|delete|alias|unalias)
            COMPREPLY=( $(compgen -W "$acc_keys" -- "$cur") )
            return 0
            ;;
        completion)
            COMPREPLY=( $(compgen -W "bash zsh powershell install" -- "$cur") )
            return 0
            ;;
        bind)
            COMPREPLY=( $(compgen -d -- "$cur") )
            return 0
            ;;
        *)
            if [[ "${COMP_WORDS[1]}" == "bind" && "$COMP_CWORD" -eq 3 ]]; then
                COMPREPLY=( $(compgen -W "$acc_keys" -- "$cur") )
                return 0
            fi
            ;;
    esac
}
complete -F _gswitch_completions gswitch git-account-switcher switch-git
'@
}

function Handle-Completion($subArg) {
    if ($subArg -eq "bash") {
        Write-Output (Get-BashCompletionScript)
        return
    }
    if ($subArg -eq "zsh") {
        Write-Output (Get-ZshCompletionScript)
        return
    }
    if ($subArg -eq "powershell" -or -not $subArg) {
        Write-Output (Get-PowerShellCompletionScript)
        return
    }
    if ($subArg -eq "install") {
        Write-Host ""
        Write-Host "Installing shell auto-completion for git-account-switcher..." -ForegroundColor Cyan

        if (-not (Test-Path $ConfigDir)) {
            New-Item -ItemType Directory -Path $ConfigDir -Force | Out-Null
        }

        # 1. PowerShell Profile
        $psCompFile = Join-Path $ConfigDir "completion.ps1"
        Write-Utf8NoBomFile $psCompFile (Get-PowerShellCompletionScript)
        Write-Host "  [OK] Generated PowerShell completion script -> $psCompFile" -ForegroundColor Green

        $profPath = $ProfileFile
        $profDir = Split-Path $profPath -Parent
        if (-not (Test-Path $profDir)) {
            New-Item -ItemType Directory -Path $profDir -Force | Out-Null
        }
        if (-not (Test-Path $profPath)) {
            New-Item -ItemType File -Path $profPath -Force | Out-Null
        }

        $includeLine = "if (Test-Path `"$psCompFile`") { . `"$psCompFile`" }"
        if (-not (Select-String -Path $profPath -Pattern $psCompFile -SimpleMatch -Quiet)) {
            $profContent = Get-Content -Path $profPath -Raw -ErrorAction SilentlyContinue
            $newContent = if ($profContent) { $profContent.TrimEnd("`r", "`n") + "`n" } else { "" }
            Write-Utf8NoBomFile $profPath ($newContent + $includeLine + "`n")
            Write-Host "  [OK] Added completion loader to PowerShell profile ($profPath)" -ForegroundColor Green
        } else {
            Write-Host "  [OK] PowerShell profile already configured." -ForegroundColor Green
        }

        # 2. Bash / Git Bash Profile
        $bashCompFile = Join-Path $ConfigDir "completion.bash"
        Write-Utf8NoBomFile $bashCompFile (Get-BashCompletionScript)
        Write-Host "  [OK] Generated Bash completion script -> $bashCompFile" -ForegroundColor Green

        $bashRc = Join-Path $HomeDir ".bashrc"
        $bashUnixPath = $bashCompFile.Replace('\', '/')
        $bashInclude = "[[ -f `"$bashUnixPath`" ]] && source `"$bashUnixPath`""
        if (Test-Path $bashRc) {
            if (-not (Select-String -Path $bashRc -Pattern $bashUnixPath -SimpleMatch -Quiet)) {
                $bashContent = Get-Content -Path $bashRc -Raw -ErrorAction SilentlyContinue
                $newBashContent = if ($bashContent) { $bashContent.TrimEnd("`r", "`n") + "`n" } else { "" }
                Write-Utf8NoBomFile $bashRc ($newBashContent + $bashInclude + "`n")
                Write-Host "  [OK] Added completion loader to $bashRc" -ForegroundColor Green
            }
        }

        Write-Host ""
        Write-Host "[OK] Shell auto-completion successfully installed!" -ForegroundColor Green
        Write-Host "     Type 'gswitch <Tab>' in a new terminal session to auto-complete accounts and commands." -ForegroundColor Cyan
        Write-Host ""
        return
    }

    Write-Host "[ERROR] Unknown completion target: '$subArg'. Supported: powershell, bash, zsh, install" -ForegroundColor Red
}

function Setup-Wizard {
    Write-Host ""
    Write-Host "============================================================" -ForegroundColor Cyan
    Write-Host " git-account-switcher First-Time Setup Wizard" -ForegroundColor Cyan
    Write-Host "============================================================" -ForegroundColor Cyan
    Write-Host ""
    Write-Host "This wizard will help you configure your GitHub accounts." -ForegroundColor White
    Write-Host ""

    # Check if gh CLI has accounts
    $statusLines = gh auth status 2>&1
    $detected = @()
    foreach ($line in $statusLines) {
        if ($line -match 'Logged in to .* account ([a-zA-Z0-9_-]+)') {
            $detected += $matches[1]
        }
    }

    if ($detected.Count -gt 0) {
        Write-Host "Found $($detected.Count) account(s) in GitHub CLI: $($detected -join ', ')" -ForegroundColor Green
        $auto = Read-Host "Would you like to auto-import them now? [Y/n]"
        if (-not $auto -or $auto -match '^[yY]$') {
            Sync-FromGitHubCli
            return
        }
    }

    Write-Host "Let's add your accounts one by one." -ForegroundColor Yellow
    $adding = $true
    while ($adding) {
        Add-AccountInteractive
        $more = Read-Host "Do you want to add another account? [y/N]"
        if ($more -notmatch '^[yY]$') {
            $adding = $false
        }
    }
}

function Sync-FromGitHubCli {
    Write-Host ""
    Write-Host "Scanning GitHub CLI for authenticated accounts..." -ForegroundColor Cyan
    
    $statusLines = gh auth status 2>&1
    $detectedUsernames = @()
    foreach ($line in $statusLines) {
        if ($line -match 'Logged in to .* account ([a-zA-Z0-9_-]+)') {
            if ($detectedUsernames -notcontains $matches[1]) {
                $detectedUsernames += $matches[1]
            }
        }
    }
    
    if ($detectedUsernames.Count -eq 0) {
        Write-Host "[WARNING] No authenticated GitHub CLI accounts found." -ForegroundColor Yellow
        Write-Host "          Run 'gh auth login' first to sign in to your accounts." -ForegroundColor Gray
        return
    }
    
    Write-Host "Found $($detectedUsernames.Count) account(s): $($detectedUsernames -join ', ')" -ForegroundColor Green
    
    $existing = @(Get-Accounts)
    $newList = New-Object System.Collections.ArrayList
    
    # 1. Preserve existing accounts that are authenticated, or keep existing ones
    foreach ($u in $detectedUsernames) {
        $match = $existing | Where-Object { $_.Username.ToLower() -eq $u.ToLower() }
        if ($match) {
            Write-Host "  [KEEP] Preserved profile for '$($match.Label)' ($u)" -ForegroundColor Green
            $null = $newList.Add($match)
        } else {
            Write-Host "  [NEW] Fetching account details for '$u'..." -ForegroundColor DarkCyan
            $userInfo = $null
            try {
                $userInfo = gh api "users/$u" --jq "{id: .id, login: .login, name: .name}" 2>$null | ConvertFrom-Json
            } catch {}
            
            $userId   = if ($userInfo -and $userInfo.id) { $userInfo.id } else { "0" }
            $userName = if ($userInfo -and $userInfo.name) { $userInfo.name } else { $u }
            $userEmail = if ($userId -ne "0") { "$userId+$u@users.noreply.github.com" } else { "$u@users.noreply.github.com" }
            
            $null = $newList.Add([PSCustomObject]@{
                Key         = $u.ToLower()
                AliasList   = @($u.ToLower())
                Label       = $u
                Username    = $u
                Name        = $userName
                Email       = $userEmail
                Description = "GitHub account $u"
            })
        }
    }

    # Also keep any accounts that might be configured but not currently in gh auth status
    foreach ($old in $existing) {
        $inDetected = $detectedUsernames | Where-Object { $_.ToLower() -eq $old.Username.ToLower() }
        if (-not $inDetected) {
            $null = $newList.Add($old)
        }
    }

    Save-Accounts $newList
    Write-Host ""
    Write-Host "[OK] Successfully synced $($newList.Count) account(s) to $ConfigFile!" -ForegroundColor Green
    Show-List
}

function Invoke-Doctor {
    Write-Host ""
    Write-Host "============================================================" -ForegroundColor Cyan
    Write-Host "  GIT ACCOUNT SWITCHER - SYSTEM & REPO DIAGNOSTICS (DOCTOR)  " -ForegroundColor Cyan
    Write-Host "============================================================" -ForegroundColor Cyan
    
    $issueCount = 0
    $warnCount = 0

    # 1. Check Git
    Write-Host "`n[1/5] Checking Git toolchain..." -ForegroundColor Yellow
    $gitCmd = Get-Command git -ErrorAction SilentlyContinue
    if ($gitCmd) {
        $gitVer = (git --version 2>$null) -replace 'git version ', ''
        Write-Host "  [PASS] Git executable found : $($gitCmd.Source)" -ForegroundColor Green
        Write-Host "         Version              : $gitVer" -ForegroundColor Gray
        $gitParts = ($gitVer -split '\.')
        $gitMajor = 0; $gitMinor = 0
        [void][int]::TryParse($gitParts[0], [ref]$gitMajor)
        if ($gitParts.Count -gt 1) { [void][int]::TryParse($gitParts[1], [ref]$gitMinor) }
        if ($gitMajor -lt 2 -or ($gitMajor -eq 2 -and $gitMinor -lt 13)) {
            Write-Host "  [WARN] Git >= 2.13 is recommended; found $gitVer." -ForegroundColor Yellow
            $warnCount++
        }
    } else {
        Write-Host "  [FAIL] Git executable not found in PATH." -ForegroundColor Red
        $issueCount++
    }

    # 2. Check GitHub CLI (gh)
    Write-Host "`n[2/5] Checking GitHub CLI (gh)..." -ForegroundColor Yellow
    $ghCmd = Get-Command gh -ErrorAction SilentlyContinue
    if ($ghCmd) {
        $ghVer = (gh --version 2>$null | Select-Object -First 1) -replace 'gh version ', ''
        Write-Host "  [PASS] GitHub CLI found     : $($ghCmd.Source)" -ForegroundColor Green
        Write-Host "         Version              : $ghVer" -ForegroundColor Gray
    } else {
        Write-Host "  [FAIL] GitHub CLI (gh) not found in PATH." -ForegroundColor Red
        Write-Host "         Please install from https://cli.github.com" -ForegroundColor DarkGray
        $issueCount++
    }

    # 3. Check Account Profiles & Tokens
    Write-Host "`n[3/5] Checking account profiles & authentication tokens..." -ForegroundColor Yellow
    $accounts = @(Get-Accounts)
    if ($accounts.Count -eq 0) {
        Write-Host "  [WARN] No account profiles configured in $ConfigFile." -ForegroundColor Yellow
        Write-Host "         Run 'gswitch sync' to auto-detect accounts from GitHub CLI." -ForegroundColor DarkGray
        $warnCount++
    } else {
        Write-Host "  Found $($accounts.Count) account profile(s) in $($ConfigFile):" -ForegroundColor Gray
        foreach ($a in $accounts) {
            $tokenOk = $false
            if ($ghCmd) {
                try {
                    $tokenOut = gh auth token -u $a.Username 2>$null
                    if ($LASTEXITCODE -eq 0 -and $tokenOut -and $tokenOut.Trim().Length -gt 0) {
                        $tokenOk = $true
                    }
                } catch {}
            }
            if ($tokenOk) {
                Write-Host "  [PASS] Profile '$($a.Label)' ($($a.Username)): Valid OAuth token" -ForegroundColor Green
            } else {
                Write-Host "  [WARN] Profile '$($a.Label)' ($($a.Username)): Token missing or expired" -ForegroundColor Yellow
                Write-Host "         Run 'gh auth login -h github.com' to authenticate this user." -ForegroundColor DarkYellow
                $warnCount++
            }
            if ($a.SshKey) {
                if (-not (Test-SafeSshKeyPath $a.SshKey)) {
                    Write-Host "  [WARN] Profile '$($a.Label)' ($($a.Username)): ssh_key contains unsafe characters" -ForegroundColor Yellow
                    $warnCount++
                } elseif (-not (Test-Path -LiteralPath (Expand-SshKeyPath $a.SshKey) -PathType Leaf)) {
                    Write-Host "  [WARN] Profile '$($a.Label)' ($($a.Username)): ssh_key file not found: $($a.SshKey)" -ForegroundColor Yellow
                    $warnCount++
                }
            }
            if ($a.SigningKey -and $a.SigningKey.EndsWith('.pub') -and -not (Test-Path -LiteralPath (Expand-SshKeyPath $a.SigningKey) -PathType Leaf)) {
                Write-Host "  [WARN] Profile '$($a.Label)' ($($a.Username)): signingkey file not found: $($a.SigningKey)" -ForegroundColor Yellow
                $warnCount++
            }
        }
    }

    # 4. Check Folder Bindings (includeIf)
    Write-Host "`n[4/5] Checking folder bindings (includeIf)..." -ForegroundColor Yellow
    $bindingLines = git config --global --list --show-origin 2>$null | Where-Object { $_ -match 'includeif\.gitdir' }
    if (-not $bindingLines) {
        Write-Host "  [INFO] No folder bindings configured in ~/.gitconfig." -ForegroundColor Gray
        Write-Host "         To bind a folder: gswitch bind <folder> <account>" -ForegroundColor DarkGray
    } else {
        foreach ($line in $bindingLines) {
            if ($line -match 'includeif\.gitdir(?:/i)?:(.*)\.path=(.*)') {
                $boundPattern = $matches[1]
                $includedFile = $matches[2]
                
                $cleanFolder = $boundPattern.TrimEnd('/')
                $folderExists = Test-Path $cleanFolder
                
                $fileClean = $includedFile.Replace('/', [System.IO.Path]::DirectorySeparatorChar)
                $fileExists = Test-Path $fileClean
                
                if ($folderExists -and $fileExists) {
                    Write-Host "  [PASS] Binding: $boundPattern -> $includedFile" -ForegroundColor Green
                    $helperConfig = git config -f $fileClean --get credential.https://github.com.helper 2>$null
                    if ($helperConfig -match "git-account-switcher.*cred") {
                        Write-Host "         Credential Helper: Configured ($helperConfig)" -ForegroundColor DarkGreen
                    } else {
                        Write-Host "  [WARN] Credential helper missing or non-standard in $fileClean" -ForegroundColor Yellow
                        Write-Host "         Re-run 'gswitch bind $cleanFolder <account>' to repair." -ForegroundColor DarkYellow
                        $warnCount++
                    }
                } else {
                    if (-not $folderExists) {
                        Write-Host "  [WARN] Bound folder does not exist: $boundPattern" -ForegroundColor Yellow
                        $warnCount++
                    }
                    if (-not $fileExists) {
                        Write-Host "  [FAIL] Target config file missing: $includedFile" -ForegroundColor Red
                        $issueCount++
                    }
                }
            }
        }
    }

    # 5. Check Current Working Directory / Repository
    Write-Host "`n[5/5] Checking current repository state..." -ForegroundColor Yellow
    $isRepo = (git rev-parse --is-inside-work-tree 2>$null) -eq "true"
    if ($isRepo) {
        $effName = git config user.name 2>$null
        $effEmail = git config user.email 2>$null
        $effSign = git config user.signingkey 2>$null
        $effSshCmd = git config core.sshCommand 2>$null
        $remoteUrl = git config --get remote.origin.url 2>$null

        Write-Host "  [PASS] Inside Git repository: $((Get-Location).Path)" -ForegroundColor Green
        Write-Host "         Active User Name  : $effName" -ForegroundColor Gray
        Write-Host "         Active User Email : $effEmail" -ForegroundColor Gray
        if ($effSign) {
            Write-Host "         Active Signing Key: $effSign" -ForegroundColor Gray
        }
        if ($effSshCmd) {
            Write-Host "         Active SSH Command: $effSshCmd" -ForegroundColor Gray
        }
        
        if ($remoteUrl) {
            Write-Host "         Remote Origin URL : $remoteUrl" -ForegroundColor Gray
            if ($remoteUrl -match '^git@github\.com:' -or $remoteUrl -match '^ssh://') {
                if ($effSshCmd) {
                    $extractedKey = Get-SshKeyFromCommand $effSshCmd
                    if ($extractedKey -and -not (Test-Path -LiteralPath $extractedKey -PathType Leaf)) {
                        Write-Host "  [WARN] Repository uses SSH remote, but configured SSH key file not found: $extractedKey" -ForegroundColor Yellow
                        $warnCount++
                    } else {
                        Write-Host "  [PASS] Remote uses SSH transport with per-account core.sshCommand" -ForegroundColor Green
                    }
                } else {
                    Write-Host "  [WARN] Repository uses SSH remote ($remoteUrl)." -ForegroundColor Yellow
                    Write-Host "         Git credential helper is bypassed for SSH transport." -ForegroundColor DarkYellow
                    Write-Host "         Switch remote to HTTPS, or set ""ssh_key"" for this profile in accounts.json:" -ForegroundColor DarkYellow
                    Write-Host "         git remote set-url origin https://github.com/<org>/<repo>.git" -ForegroundColor DarkYellow
                    $warnCount++
                }
            } else {
                Write-Host "  [PASS] Remote uses HTTPS transport (credential helper active)" -ForegroundColor Green
            }
        } else {
            Write-Host "  [INFO] No remote.origin.url configured in this repo." -ForegroundColor Gray
        }

        $locName = git config --local user.name 2>$null
        $locEmail = git config --local user.email 2>$null
        if ($locName -or $locEmail) {
            $currP = ((Get-Location).Path.Replace('\', '/').TrimEnd('/') + '/').ToLower()
            $shadowed = $false
            foreach ($bl in $bindingLines) {
                if ($bl -match 'includeif\.gitdir(?:/i)?:(.*)\.path=(.*)') {
                    $bClean = ($matches[1].TrimEnd('/') + '/').ToLower()
                    if ($currP.StartsWith($bClean)) {
                        $shadowed = $true
                        Write-Host "  [WARN] Local repository override active ($locName <$locEmail>) in a bound directory!" -ForegroundColor Yellow
                        Write-Host "         This repo will NOT inherit folder binding '$($matches[1])' until cleared." -ForegroundColor DarkYellow
                        Write-Host "         To restore folder binding (author, credentials, gh): gswitch repair" -ForegroundColor DarkYellow
                        $warnCount++
                        break
                    }
                }
            }
            if (-not $shadowed) {
                Write-Host "  [INFO] Local repository override active ($locName <$locEmail>)" -ForegroundColor Cyan
            }
        }

        $localHelpers = @(git config --local --get-all credential.https://github.com.helper 2>$null)
        if ($localHelpers.Count -gt 0) {
            $hasReset = $false
            $gitDir = git rev-parse --git-dir 2>$null
            if ($gitDir) {
                $localConfigFile = Join-Path (Resolve-Path $gitDir).Path "config"
                if (Test-Path $localConfigFile) {
                    $hasReset = [bool](Select-String -Path $localConfigFile -Pattern '^\s*helper\s*=\s*$' -Quiet)
                }
            }
            if (-not $hasReset -and (git config --global --get-all credential.https://github.com.helper 2>$null)) {
                Write-Host "  [WARN] Local credential helper has no empty reset; a global Git helper may win." -ForegroundColor Yellow
                Write-Host "         Re-run 'gswitch -l <account>' to repair credential isolation." -ForegroundColor DarkYellow
                $warnCount++
            }
            $lastHelper = $localHelpers[-1]
            if ($lastHelper -match 'git-account-switcher.*cred') {
                if ($lastHelper -match "^!'([^']+)' cred ") {
                    $helperScript = $matches[1]
                    if (-not (Test-Path $helperScript)) {
                        Write-Host "  [WARN] Local credential helper script not found: $helperScript" -ForegroundColor Yellow
                        $warnCount++
                    }
                } else {
                    Write-Host "  [WARN] Local credential helper uses a bare command: $lastHelper" -ForegroundColor Yellow
                    $warnCount++
                }
            }
        }
    } else {
        Write-Host "  [INFO] Current directory is not a Git repository." -ForegroundColor Gray
    }

    Write-Host ""
    Write-Host "============================================================" -ForegroundColor Cyan
    if ($issueCount -eq 0 -and $warnCount -eq 0) {
        Write-Host "  DOCTOR RESULT: ALL CHECKS PASSED [OK]" -ForegroundColor Green
    } elseif ($issueCount -eq 0) {
        Write-Host "  DOCTOR RESULT: $warnCount WARNING(S) FOUND (SYSTEM OPERATIONAL)" -ForegroundColor Yellow
    } else {
        Write-Host "  DOCTOR RESULT: $issueCount ISSUE(S), $warnCount WARNING(S) FOUND" -ForegroundColor Red
    }
    Write-Host "============================================================" -ForegroundColor Cyan
    Write-Host ""
    return ($issueCount -eq 0)
}

function Show-HelpMessage {
    Write-Host ""
    Write-Host "============================================================" -ForegroundColor Cyan
    Write-Host " git-account-switcher (gswitch) ⚡" -ForegroundColor Cyan
    Write-Host " Fast Multi-Account GitHub & Git Identity Switcher" -ForegroundColor DarkCyan
    Write-Host "============================================================" -ForegroundColor Cyan
    Write-Host ""
    Write-Host "USAGE:" -ForegroundColor Yellow
    Write-Host "  gswitch [account]                   Switch account globally (by key, username, alias, or index)" -ForegroundColor White
    Write-Host "  gswitch -l [account]                Switch account locally (current repository only)" -ForegroundColor White
    Write-Host "  gswitch -ClearLocal [account]       Switch globally and clear shadowing repo-local overrides" -ForegroundColor White
    Write-Host "  gswitch                             Open interactive account selection menu" -ForegroundColor White
    Write-Host "  gswitch status | who                View active GitHub token & Git identities" -ForegroundColor White
    Write-Host "  gswitch list | ls                   List all configured account profiles with aliases" -ForegroundColor White
    Write-Host "  gswitch doctor | check              Run system & repository diagnostic health checks" -ForegroundColor White
    Write-Host "  gswitch update | upgrade            Update git-account-switcher to latest version" -ForegroundColor White
    Write-Host "  gswitch version | -v                Display installed version" -ForegroundColor White
    Write-Host "  gswitch alias [acc] [shortcut]      Add or view shortcut aliases for quick switching" -ForegroundColor White
    Write-Host "  gswitch unalias [acc] [alias]       Remove a shortcut alias from an account profile" -ForegroundColor White
    Write-Host "  gswitch bind [dir] [account]        Permanently bind an entire folder to an account" -ForegroundColor White
    Write-Host "  gswitch unbind [dir]                Remove a folder binding" -ForegroundColor White
    Write-Host "  gswitch repair                      Clear shadowing local overrides and re-sync gh to folder binding" -ForegroundColor White
    Write-Host "  gswitch bindings                    List all active folder bindings (includeIf)" -ForegroundColor White
    Write-Host "  gswitch edit | config               Open accounts.json in VS Code / Notepad" -ForegroundColor White
    Write-Host "  gswitch sync                        Auto-discover & sync accounts from GitHub CLI" -ForegroundColor White
    Write-Host "  gswitch setup                       Launch interactive first-time setup wizard" -ForegroundColor White
    Write-Host "  gswitch add [user] [key] [name] [email]  Add or update an account profile" -ForegroundColor White
    Write-Host "  gswitch remove [key] [-f]           Remove an account profile and re-index list" -ForegroundColor White
    Write-Host "  gswitch help                        Display this help message" -ForegroundColor White
    Write-Host ""
    Write-Host "COMMANDS:" -ForegroundColor Yellow
    Write-Host "  add      Add a new profile interactively or via args: gswitch add <user> <key> [name] [email]" -ForegroundColor White
    Write-Host "  alias    Add shortcut alias: gswitch alias <acc> <shortcut> (or list all if no args)" -ForegroundColor White
    Write-Host "  unalias  Remove shortcut alias: gswitch unalias <acc> <shortcut>" -ForegroundColor White
    Write-Host "  bind     Bind a directory to an account (includeIf): gswitch bind <dir> <account>" -ForegroundColor White
    Write-Host "  unbind   Remove a folder binding: gswitch unbind <dir>" -ForegroundColor White
    Write-Host "  bindings List all active directory bindings configured on system" -ForegroundColor White
    Write-Host "  doctor   Run complete self-diagnostics on Git, GitHub CLI, tokens, bindings, and remotes" -ForegroundColor White
    Write-Host "  edit     Open accounts.json directly in VS Code / Notepad / default editor" -ForegroundColor White
    Write-Host "  remove   Remove a profile by key, user, alias, or index: gswitch remove <key> [-f]" -ForegroundColor White
    Write-Host "  sync     Scan 'gh auth status', fetch IDs, and configure private noreply emails" -ForegroundColor White
    Write-Host "  setup    Launch the first-time guided setup wizard" -ForegroundColor White
    Write-Host "  status   Display active GitHub CLI user and global/local Git user.name & email" -ForegroundColor White
    Write-Host "  list     Display formatted table of all configured profiles with * ACTIVE badge" -ForegroundColor White
    Write-Host "  update   Download and install latest release of git-account-switcher" -ForegroundColor White
    Write-Host "  version  Display installed version: gswitch version / gswitch -v" -ForegroundColor White
    Write-Host "  completion Install or output tab auto-completion: gswitch completion [install|powershell|bash|zsh]" -ForegroundColor White
    Write-Host ""
    Write-Host "FLAGS:" -ForegroundColor Yellow
    Write-Host "  -l, --local                         Scope changes to current repository only (.git/config)" -ForegroundColor White
    Write-Host "  -g, --global                        Scope changes system-wide (default)" -ForegroundColor White
    Write-Host "  -c, -ClearLocal                     When switching globally, remove shadowing repo-local overrides" -ForegroundColor White
    Write-Host "  -f, --force                         Force action without interactive confirmation" -ForegroundColor White
    Write-Host "  -h, --help                          Show detailed help information" -ForegroundColor White
    Write-Host ""
    Write-Host "EXAMPLES:" -ForegroundColor Yellow
    Write-Host "  gswitch personal                    # Switch to 'personal' profile globally" -ForegroundColor Gray
    Write-Host "  gswitch work                        # Switch to 'work' profile globally" -ForegroundColor Gray
    Write-Host "  gswitch 1                           # Switch to profile #1" -ForegroundColor Gray
    Write-Host "  gswitch -l work                     # Apply 'work' author & push token to THIS repository only" -ForegroundColor Gray
    Write-Host "  gswitch -ClearLocal personal        # Switch globally and remove stale repo-local overrides" -ForegroundColor Gray
    Write-Host "  gswitch alias work w                # Add shortcut alias 'w' to work account" -ForegroundColor Gray
    Write-Host "  gswitch unalias work w              # Remove shortcut alias 'w' from work" -ForegroundColor Gray
    Write-Host "  gswitch bind C:\Projects\Work work  # All repos in C:\Projects\Work commit as work" -ForegroundColor Gray
    Write-Host "  gswitch unbind C:\Projects\Work     # Remove folder binding" -ForegroundColor Gray
    Write-Host "  gswitch bindings                    # View all active folder bindings" -ForegroundColor Gray
    Write-Host "  gswitch edit                        # Open accounts.json in editor" -ForegroundColor Gray
    Write-Host "  gswitch sync                        # Auto-import all accounts from 'gh auth status'" -ForegroundColor Gray
    Write-Host "  gswitch add                         # Add a new account interactively" -ForegroundColor Gray
    Write-Host "  gswitch add octocat work            # Add 'octocat' with key 'work' non-interactively" -ForegroundColor Gray
    Write-Host "  gswitch remove work                 # Remove the 'work' account profile" -ForegroundColor Gray
    Write-Host "  gswitch remove 2 -f                 # Force remove account #2 without confirmation" -ForegroundColor Gray
    Write-Host "  gswitch update                      # Update gswitch to latest version" -ForegroundColor Gray
    Write-Host "  gswitch version                     # Show installed version (e.g. v$SCRIPT_VERSION)" -ForegroundColor Gray
    Write-Host "  gswitch completion install          # Install shell tab auto-completion to profile" -ForegroundColor Gray
    Write-Host "  git who                             # Fast alias to inspect current identity" -ForegroundColor Gray
    Write-Host ""
    Write-Host "CONFIG PATH:" -ForegroundColor Yellow
    Write-Host "  $ConfigFile" -ForegroundColor DarkCyan
    Write-Host ""
}

# -------------------------------------------------------------
# Dispatcher
# -------------------------------------------------------------
if ($Command -eq "cred") {
    $targetUser = $Argument
    $action = $Extra1
    $credHost = $Extra2
    if ($credHost -and $credHost.ToLower() -notin @("github.com", "gist.github.com")) {
        exit 0
    }
    if (-not $credHost -and -not $targetUser -and [Console]::IsInputRedirected) {
        while ($null -ne ($stdinLine = [Console]::In.ReadLine())) {
            if ($stdinLine -match '^host=(.+)$') { $credHost = $matches[1].Trim() }
            if (-not $targetUser -and $stdinLine -match '^username=(.+)$') { $targetUser = $matches[1].Trim() }
        }
    }
    if ($credHost -and $credHost.ToLower() -notin @("github.com", "gist.github.com")) {
        exit 0
    }
    if ($targetUser -and -not (Test-SafeUser $targetUser)) {
        exit 0
    }
    if ($action -eq "get" -or -not $action) {
        if ($targetUser) {
            $token = ""
            try {
                $token = (gh auth token -u $targetUser 2>$null)
                if ($token) { $token = $token.Trim() }
            } catch {}
            if ($token) {
                Write-Output "username=$targetUser"
                Write-Output "password=$token"
            }
        }
    }
    exit 0
}

if ($Help -or $Command -in @("help", "-h", "--help", "-?", "/?")) {
    Show-HelpMessage
    exit 0
}

if ($Version -or $Command -in @("version", "-v", "--version", "-V")) {
    Write-Host "git-account-switcher (gswitch) v$SCRIPT_VERSION" -ForegroundColor Cyan
    exit 0
}

if ($Command -in @("update", "upgrade")) {
    $updateOk = Update-Gswitch
    if (-not $updateOk) { exit 1 }
    exit 0
}

if ($Command -in @("completion", "completions", "autocomplete")) {
    Handle-Completion $Argument
    exit 0
}

if ($Command -in @("status", "who", "current", "-s")) {
    Show-Status
    exit 0
}

if ($Command -in @("doctor", "check", "diag", "diagnose")) {
    $doctorOk = Invoke-Doctor
    if (-not $doctorOk) { exit 1 }
    exit 0
}

if ($Command -in @("list", "ls")) {
    Show-List
    exit 0
}

if ($Command -in @("sync", "import")) {
    Sync-FromGitHubCli
    exit 0
}

if ($Command -in @("setup", "init")) {
    Setup-Wizard
    exit 0
}

if ($Command -eq "add") {
    Add-AccountInteractive $Argument $Extra1 $Extra2 $Extra3 $Extra4
    exit 0
}

if ($Command -in @("alias", "aliases", "shortcut")) {
    if (-not $Argument) {
        Show-List
        exit 0
    }
    Add-Alias-To-Account $Argument $Extra1
    exit 0
}

if ($Command -in @("unalias", "rmalias")) {
    Remove-Alias-From-Account $Argument $Extra1
    exit 0
}

if ($Command -in @("bind", "folder", "link")) {
    Bind-FolderToAccount $Argument $Extra1
    exit 0
}

if ($Command -in @("unbind", "unlink")) {
    Unbind-Folder $Argument
    exit 0
}

if ($Command -in @("repair", "fix")) {
    $repairOk = Invoke-Repair
    if (-not $repairOk) { exit 1 }
    exit 0
}

if ($Command -in @("bindings", "folders", "dirs")) {
    Show-FolderBindings
    exit 0
}

if ($Command -in @("edit", "config")) {
    Open-ConfigEditor
    exit 0
}

if ($Command -in @("remove", "rm", "delete")) {
    $isForce = $Force.IsPresent -or ($Extra1 -in @("-f", "--force", "-y", "--yes")) -or ($Argument -in @("-f", "--force"))
    $target = if ($Argument -in @("-f", "--force")) { $Extra1 } else { $Argument }
    Remove-Account $target $isForce
    exit 0
}

# Handle flags passed before command: gswitch -l <target> or gswitch --clear-local <target>
$targetArg = $Command
$applyLocal = $Local.IsPresent
$clearLocal = $ClearLocal.IsPresent

if ($Command -in @("-l", "--local")) {
    $applyLocal = $true
    $targetArg = $Argument
} elseif ($Command -in @("-g", "--global")) {
    $applyLocal = $false
    $targetArg = $Argument
} elseif ($Command -in @("-c", "-clear-local", "--clear-local")) {
    $clearLocal = $true
    $targetArg = $Argument
}

$accounts = @(Get-Accounts)

# If no accounts exist at all, offer setup wizard
if ($accounts.Count -eq 0) {
    Write-Host "[INFO] No account profiles found." -ForegroundColor Yellow
    $runWizard = Read-Host "Would you like to run the first-time setup wizard now? [Y/n]"
    if (-not $runWizard -or $runWizard -match '^[yY]$') {
        Setup-Wizard
        exit 0
    } else {
        exit 0
    }
}

# If no target argument provided, display interactive selector
if (-not $targetArg) {
    Show-Status
    Write-Host "Available accounts:" -ForegroundColor Yellow
    foreach ($a in $accounts) {
        $aliasStr = if ($a.AliasList) { ($a.AliasList -join ', ') } else { "$($a.Index), $($a.Key)" }
        Write-Host " [$($a.Index)] " -NoNewline -ForegroundColor White
        Write-Host "$($a.Label.PadRight(16)) " -NoNewline -ForegroundColor Green
        Write-Host "$($a.Email.PadRight(40)) " -NoNewline -ForegroundColor Gray
        Write-Host "(aliases: $aliasStr)" -ForegroundColor DarkCyan
    }
    Write-Host ""
    $choice = Read-Host "Select account [1-$($accounts.Count)], 's' to sync, 'a' to add, 'e' to edit, or Enter to cancel"
    if ($choice -match '^[sS]$') {
        Sync-FromGitHubCli
        exit 0
    }
    if ($choice -match '^[aA]$') {
        Add-AccountInteractive
        exit 0
    }
    if ($choice -match '^[eE]$') {
        Open-ConfigEditor
        exit 0
    }
    if ($choice) {
        $targetArg = $choice
    } else {
        Write-Host "Cancelled." -ForegroundColor Gray
        exit 0
    }
}

# Resolve target account
$selected = $null
$cleanTarget = $targetArg.Trim().ToLower()

# 1. Exact match
foreach ($a in $accounts) {
    $aliasesLower = @($a.AliasList | ForEach-Object { $_.ToString().ToLower() })
    if ($a.Index.ToString() -eq $cleanTarget -or `
        $a.Key.ToLower() -eq $cleanTarget -or `
        $a.Username.ToLower() -eq $cleanTarget -or `
        ($aliasesLower -contains $cleanTarget)) {
        $selected = $a
        break
    }
}

# 2. Substring match fallback (minimum 3 chars, query must be part of username or key)
if (-not $selected -and $cleanTarget.Length -ge 3) {
    foreach ($a in $accounts) {
        if ($a.Username.ToLower().Contains($cleanTarget) -or `
            $a.Key.ToLower().Contains($cleanTarget)) {
            $selected = $a
            break
        }
    }
}

if ($selected) {
    if (-not (Switch-Account $selected $applyLocal $clearLocal)) {
        exit 1
    }
} else {
    Write-Host "[ERROR] Account '$targetArg' not found. Run 'gswitch list' to view available accounts or 'gswitch sync' to auto-detect." -ForegroundColor Red
    exit 1
}
