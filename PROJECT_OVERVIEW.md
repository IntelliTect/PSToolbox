# IntelliTect.PSToolbox — Project Overview

> Current state of the repository after the Path B modernization (v2.x).
> Target runtime: **PowerShell 7.2+** on Windows, Linux, and macOS.

---

## 1. Repository layout

| Path | Purpose |
|---|---|
| `Modules/IntelliTect.Common` | Generic utilities (temp paths, dispose helpers, ANSI highlight, path env, wait-for) |
| `Modules/IntelliTect.File` | File-system helpers (encoding, recycle bin, force delete, lock test) |
| `Modules/IntelliTect.Git` | `git` CLI wrappers and helpers |
| `Modules/IntelliTect.CredentialManager` | Thin Windows Credential Manager wrapper (Windows-only) |
| `Modules/IntelliTect.PSToolbox` | Umbrella module — installs the four above |
| `Modules.Tests/` | Pester 5 tests (one file per module) |
| `.github/workflows/PullRequest.yml` | PR CI: Pester (Win + Ubuntu) + PSScriptAnalyzer |
| `.github/workflows/Deploy.yml` | Publishes changed modules to PSGallery via `Publish-PSResource` |
| `Publish.ps1` | Local publisher that uses `Publish-PSResource` and (optionally) caches the API key in the `dotnet user-secrets` file location |
| `PSScriptAnalyzerSettings.psd1` | Active analyzer ruleset (errors/warnings, two project-specific exclusions) |
| `CONTRIBUTING.md`, `README.md`, `LICENSE.txt` | Standard repo docs |
| `Project.code-workspace`, `.vscode/` | VS Code project files |

The 1.x layout (loose `Functions/`, `Archived Modules/`, `submodules/`, `Setup.ps1`, `Main.ps1`, AzureRM/Dropbox/Word/ChatGPT/Google modules) has been removed. The 1.x history is preserved at tag `v1.0-legacy` and branch `legacy/v1`.

---

## 2. Modules

### 2.1 `IntelliTect.Common` 🟢

No external dependencies. Exports (explicit):

| Function | Purpose |
|---|---|
| `Add-PathToEnvironmentVariable` | Append a path to `$env:PATH` (or any env var) with dedup; User/Machine/Process scope |
| `Invoke-ShouldProcess` | Wraps `$PSCmdlet.ShouldProcess` + scriptblock execution |
| `ConvertFrom-Hashtable` | Hashtable → `PSCustomObject` (kept for back-compat; native cast preferred) |
| `Highlight` (alias `HL`) | Print matching substrings via ANSI escapes — cross-platform |
| `Add-DisposeScript` | Bolts `Dispose()` + `IsDisposed` onto an arbitrary object |
| `Register-AutoDispose` (alias `Using`) | `try { … } finally { $obj.Dispose() }` |
| `Get-TempDirectory` | Disposable `[DirectoryInfo]` under `$env:TEMP` |
| `Get-TempFile` | Disposable temp file |
| `Get-FileSystemTempItemPath` | Generates a non-existent path under `$env:TEMP` |
| `Test-Command`, `Test-Property`, `Test-VariableExists` | Predicate helpers |
| `Wait-ForCondition` | Poll a predicate over a pipeline with timeout |

Removed in 2.0.0: `Get-IsWindowsPlatform`, `Set-IsWindowsVariable` (use `$IsWindows`), `Initialize-Array` (use `@(...)`), `ConvertTo-Lines` (use `-split`).

### 2.2 `IntelliTect.File` 🟢

Depends on `IntelliTect.Common`. Exports (explicit):

| Function | Purpose |
|---|---|
| `Edit-File` (alias `Edit`) | Create-if-missing then `Invoke-Item` |
| `Test-FileIsLocked` | Detect open/locked files |
| `Set-FileEncoding` / `Get-FileEncoding` | Encoding helpers (BOM-based detection) |
| `Remove-FileToRecycleBin` | Send to recycle bin (Windows-only; degrades gracefully) |
| `Remove-FileSystemItemForcibly` | Robocopy-based force delete (Windows-only) |

### 2.3 `IntelliTect.Git` 🟢

Depends on `IntelliTect.Common`. Exports (explicit): `Invoke-GitCommand`, `Get-GitRepo`, `Get-GitItemStatus`, `Update-GitAuthor`, `New-GitIgnore`, `Undo-Git`, `Get-GitBranch`, `Remove-GitBranch`, `Find-GitBranch`, `Get-GitItemProperty`, `Push-GitBranch`, `Invoke-GitDiff`.

Notable: `New-GitIgnore` uses `https://www.toptal.com/developers/gitignore/api/` (the current `gitignore.io` URL). `Push-GitBranch` routes through `Invoke-GitCommand` and checks `$LASTEXITCODE`.

### 2.4 `IntelliTect.CredentialManager` 🟡 (deprecated, Windows-only)

**Deprecated as of `IntelliTect.PSToolbox` 2.1.0** and removed from the umbrella's `RequiredModules`. The standalone module remains installable from PSGallery (`Install-Module IntelliTect.CredentialManager`) but will not receive further updates and will eventually be unlisted.

Depends on `IntelliTect.Common`. Wraps `cmdkey.exe` (write) and `ADVAPI32.CredRead` P/Invoke (read). Exports `Set-CredentialManagerCredential`, `Get-CredentialManagerCredential`, `Remove-CredentialManagerCredential`, `Get-CredentialPassword`. Throws on non-Windows. Emits a `Write-Warning` on import.

For new code, see [`Modules/IntelliTect.CredentialManager/DEPRECATED.md`](Modules/IntelliTect.CredentialManager/DEPRECATED.md): use the `dotnet user-secrets` file location for simple per-project secret caching, or [`Microsoft.PowerShell.SecretManagement`](https://www.powershellgallery.com/packages/Microsoft.PowerShell.SecretManagement) + [`SecretStore`](https://www.powershellgallery.com/packages/Microsoft.PowerShell.SecretStore) for a general-purpose encrypted vault.

### 2.5 `IntelliTect.PSToolbox` (umbrella) 🟢

No `RootModule`; `RequiredModules` pulls in `IntelliTect.Common`, `IntelliTect.File`, and `IntelliTect.Git`. `Functions/Cmdlets/Variables/Aliases ToExport = @()` for fast auto-discovery. Version `2.1.0` (`IntelliTect.CredentialManager` was removed from `RequiredModules` in this release).

---

## 3. Continuous integration

`.github/workflows/PullRequest.yml`:
- `actions/checkout@v4`
- Matrix on `windows-latest` + `ubuntu-latest`
- Installs Pester ≥ 5.5, runs `Modules.Tests` via a `PesterConfiguration` object
- Uploads `Test-Pester.xml` (NUnit-XML) per OS
- Separate `ScriptAnalyzer` job runs `Invoke-ScriptAnalyzer` with `PSScriptAnalyzerSettings.psd1` and fails on errors

`.github/workflows/Deploy.yml`:
- On push to `main` (or manual dispatch)
- Discovers which `Modules/<name>` folders changed since `HEAD~`
- Installs `Microsoft.PowerShell.PSResourceGet`
- Publishes changed modules in dependency order (`Common`, `File`, `Git`, `PSToolbox`) via `Publish-PSResource`
- Reads the API key from the `POWERSHELL_GALLERY_API_KEY` repository secret
- Skips any version already on PSGallery

---

## 4. Local publishing (`Publish.ps1`)

```powershell
# Publish all modules, prompting for the key
.\Publish.ps1

# Publish a single module
.\Publish.ps1 -Filter IntelliTect.Git

# Pass the key explicitly
.\Publish.ps1 -PowerShellGalleryAPIKey '<key>'

# Cache the key in the dotnet user-secrets file for next time
.\Publish.ps1 -PowerShellGalleryAPIKey '<key>' -SaveAPIKey
```

Resolution order for the API key:
1. `-PowerShellGalleryAPIKey` parameter
2. `$env:POWERSHELL_GALLERY_API_KEY` (the CI workflow sets this)
3. Saved entry under `PowerShellGalleryAPIKey` in the `dotnet user-secrets` file
4. Interactive `Read-Host -AsSecureString` prompt

`-SaveAPIKey` writes (or overwrites) the entry in the user-secrets file at:

- **Windows:** `%APPDATA%\Microsoft\UserSecrets\ceecaf78-f82b-4d32-a2dd-a3593b46dbf8\secrets.json`
- **macOS / Linux:** `~/.microsoft/usersecrets/ceecaf78-f82b-4d32-a2dd-a3593b46dbf8/secrets.json`

The GUID is a stable per-project identifier; **do not regenerate it** (it would orphan everyone's cached keys). It is defined as `$script:UserSecretsId` near the top of `Publish.ps1`.

> **Cross-platform note:** With the 2.1.0 switch from Windows Credential Manager to the user-secrets file location, `-SaveAPIKey` now works on Windows, macOS, and Linux. The file is plain JSON and is **not encrypted at rest** (this matches Microsoft's documented `dotnet user-secrets` behaviour); the effective threat model is the same as the prior `cmdkey`-based storage — any process running as the user account can read either.

---

## 5. Known issues / future work

| Area | Note |
|---|---|
| `Get-GitRepo` test on systems with `safe.bareRepository = explicit` | The `IsBare` parse fails because git refuses the bare-repo call in a sandbox-style config. Low priority; affects one test. |
| `IntelliTect.CredentialManager` | Deprecated in umbrella 2.1.0 and removed from `RequiredModules`. The existing 1.1.1.1 PSGallery package remains installable standalone but is unmaintained. Migrate to the `dotnet user-secrets` file location (simple per-project cache) or `Microsoft.PowerShell.SecretManagement` + `SecretStore` (encrypted vault). |
| `Set-FileEncoding` | `ValidateSet` matches the PS 7 `Set-Content -Encoding` accepted values; legacy `Byte`/`String`/`Unknown` were removed. |
| Cross-platform recycle bin | `Remove-FileToRecycleBin` is Windows-only; consider [`Recycle`](https://www.powershellgallery.com/packages/Recycle) for richer behaviour. |

---

## 6. Versioning & release notes

`IntelliTect.PSToolbox` 2.1.0 removed `IntelliTect.CredentialManager` from the umbrella's `RequiredModules`. The module is deprecated; install it standalone if still needed. `Publish.ps1` now caches its API key in the `dotnet user-secrets` file location (`%APPDATA%\Microsoft\UserSecrets\<id>\secrets.json` on Windows; `~/.microsoft/usersecrets/<id>/secrets.json` on macOS/Linux) instead of Windows Credential Manager, which makes `-SaveAPIKey` work cross-platform.

`IntelliTect.PSToolbox` 2.0.0 was a breaking-change release that removed all retired modules (AzureManagement, PSDbxCli, PSDropbin, PSRestore, ResharperNugetSearch, MicrosoftWord, Google, ChatGpt, DotNetCore). The 1.x line is preserved at tag `v1.0-legacy` and branch `legacy/v1` for anyone still on those modules.

Bump the patch component of the affected module's `ModuleVersion` in its `.psd1`; CI will publish on merge to `main`.
