# IntelliTect.CredentialManager is deprecated

**Deprecated as of:** `IntelliTect.PSToolbox` 2.1.0.

This module is a thin Windows-only wrapper over `cmdkey.exe` and the Win32
`CredReadW` API. It exists in this repository for historical reasons and is
no longer included in the `IntelliTect.PSToolbox` umbrella's `RequiredModules`.

The existing `IntelliTect.CredentialManager` 1.1.1.1 release on the
PowerShell Gallery remains functional on Windows but will eventually be
unlisted. No further versions will be published.

## Why

- The module is Windows-only and has zero active Pester tests.
- The PowerShell ecosystem now has two well-supported alternatives that
  cover the same use cases without the maintenance overhead of an in-house
  P/Invoke wrapper.
- The `Publish.ps1` script (the only first-party consumer in this repo) has
  been migrated to the `dotnet user-secrets` file location, which works on
  Windows, macOS, and Linux.

## Recommended replacements

### Option 1 — `dotnet user-secrets` file location (lightweight)

For caching a single secret per project (e.g. a service API key on a
developer's machine), write a plain JSON file at the
[`dotnet user-secrets`](https://learn.microsoft.com/en-us/aspnet/core/security/app-secrets)
location. PowerShell can read and write this file directly; the `dotnet`
CLI is **not** required.

```
Windows:        %APPDATA%\Microsoft\UserSecrets\<id>\secrets.json
macOS / Linux:  ~/.microsoft/usersecrets/<id>/secrets.json
```

`<id>` is any stable GUID you pick once per project. On Windows, `%APPDATA%`
lives in the roaming half of the user profile, so the file follows users
who have AD roaming profiles or sync `%APPDATA%` via OneDrive Known Folder
Move.

> **Caveat:** the user-secrets file is **not encrypted at rest**. This
> matches Microsoft's documented behaviour: *"User secrets aren't encrypted
> at rest. Don't use user secrets for production secrets."* The effective
> threat model is the same as the prior `cmdkey` storage — any process
> running as that user account can read either.

Minimal PowerShell helpers (also used by this repo's `Publish.ps1`):

```powershell
$UserSecretsId  = 'ceecaf78-f82b-4d32-a2dd-a3593b46dbf8'  # pick once per project
$UserSecretsKey = 'PowerShellGalleryAPIKey'

function Get-UserSecretsFilePath {
    if ($IsWindows -or $PSVersionTable.PSEdition -eq 'Desktop') {
        Join-Path $env:APPDATA "Microsoft\UserSecrets\$UserSecretsId\secrets.json"
    } else {
        Join-Path $env:HOME ".microsoft/usersecrets/$UserSecretsId/secrets.json"
    }
}

# Read
$path = Get-UserSecretsFilePath
$value = if (Test-Path -LiteralPath $path) {
    (Get-Content -LiteralPath $path -Raw | ConvertFrom-Json).$UserSecretsKey
}

# Write
$dir = Split-Path -Parent $path
if (-not (Test-Path -LiteralPath $dir)) {
    New-Item -ItemType Directory -Path $dir -Force | Out-Null
}
@{ $UserSecretsKey = 'my-api-key' } | ConvertTo-Json | Set-Content -LiteralPath $path -Encoding utf8
```

### Option 2 — `Microsoft.PowerShell.SecretManagement` + `SecretStore` (encrypted vault)

For a general-purpose encrypted credential store:

```powershell
Install-Module Microsoft.PowerShell.SecretManagement -Scope CurrentUser
Install-Module Microsoft.PowerShell.SecretStore -Scope CurrentUser

Register-SecretVault -Name PSToolbox `
    -ModuleName Microsoft.PowerShell.SecretStore -DefaultVault

# Suppress the interactive password prompt; still AES-encrypted at rest.
Set-SecretStoreConfiguration -Authentication None -Interaction None -Confirm:$false

Set-Secret -Name 'PowerShellGalleryAPIKey' -Secret 'my-api-key' -Vault PSToolbox
$key = Get-Secret -Name 'PowerShellGalleryAPIKey' -Vault PSToolbox -AsPlainText
```

`SecretStore` is Microsoft-maintained, cross-platform, MIT-licensed, and
the canonical answer in the modern PowerShell ecosystem. See the
[official documentation](https://learn.microsoft.com/en-us/powershell/utility-modules/secretmanagement/overview).

## Mapping from legacy `IntelliTect.CredentialManager` cmdlets

| Legacy cmdlet                                | dotnet user-secrets equivalent          | SecretManagement equivalent              |
|---                                           |---                                      |---                                       |
| `Get-CredentialManagerCredential -TargetName`| Read JSON, get property                 | `Get-Secret -Name -AsPlainText`          |
| `Set-CredentialManagerCredential -TargetName`| Write JSON                              | `Set-Secret -Name -Secret`               |
| `Remove-CredentialManagerCredential`         | Remove property from JSON               | `Remove-Secret -Name`                    |
| `Get-CredentialPassword`                     | n/a (string already in hand)            | `Get-Secret -AsPlainText`                |

## Background reading

The full decision rationale, including a survey of every plausible
alternative and citations, lives in this repository at
[`research/is-there-another-prefeable-credential-maanger-ps-m.md`](../../research/is-there-another-prefeable-credential-maanger-ps-m.md)
(local session research artifact, not part of the published module).
