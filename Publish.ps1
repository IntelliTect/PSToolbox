[CmdletBinding(SupportsShouldProcess=$True, ConfirmImpact="High")]
param (
    [string]$Filter = "",
    [bool]$IgnoreNoExportedCommands = $false,
    [string]$PowerShellGalleryAPIKey,
    [switch]$SaveAPIKey
)

# Stable ID for the dotnet user-secrets file location used to cache the PSGallery API key.
# Do NOT regenerate this GUID - changing it orphans every cached key on every developer's
# machine. The same value is documented in CONTRIBUTING.md and PROJECT_OVERVIEW.md.
$script:UserSecretsId = 'ceecaf78-f82b-4d32-a2dd-a3593b46dbf8'
$script:UserSecretsKey = 'PowerShellGalleryAPIKey'

function Get-UserSecretsFilePath {
    if ($IsWindows -or $PSVersionTable.PSEdition -eq 'Desktop') {
        $base = $env:APPDATA
        if (-not $base) { return $null }
        return Join-Path $base "Microsoft\UserSecrets\$script:UserSecretsId\secrets.json"
    }
    else {
        $home = $env:HOME
        if (-not $home) { return $null }
        return Join-Path $home ".microsoft/usersecrets/$script:UserSecretsId/secrets.json"
    }
}

function Get-UserSecret {
    param([Parameter(Mandatory)][string]$Name)
    $path = Get-UserSecretsFilePath
    if (-not $path -or -not (Test-Path -LiteralPath $path)) { return $null }
    try {
        $data = Get-Content -LiteralPath $path -Raw | ConvertFrom-Json -ErrorAction Stop
    }
    catch {
        Write-Verbose "Could not parse user-secrets file at '$path': $($_.Exception.Message)"
        return $null
    }
    if ($null -ne $data -and $data.PSObject.Properties.Name -contains $Name) {
        return [string]$data.$Name
    }
    return $null
}

function Set-UserSecret {
    param(
        [Parameter(Mandatory)][string]$Name,
        [Parameter(Mandatory)][string]$Value
    )
    $path = Get-UserSecretsFilePath
    if (-not $path) {
        throw "Cannot determine user-secrets file path: neither APPDATA (Windows) nor HOME is set."
    }
    $dir = Split-Path -Parent $path
    if (-not (Test-Path -LiteralPath $dir)) {
        New-Item -ItemType Directory -Path $dir -Force | Out-Null
    }
    $data = if (Test-Path -LiteralPath $path) {
        try { Get-Content -LiteralPath $path -Raw | ConvertFrom-Json -ErrorAction Stop }
        catch { [PSCustomObject]@{} }
    }
    else {
        [PSCustomObject]@{}
    }
    if ($data.PSObject.Properties.Name -contains $Name) {
        $data.$Name = $Value
    }
    else {
        $data | Add-Member -NotePropertyName $Name -NotePropertyValue $Value -Force
    }
    $data | ConvertTo-Json -Depth 4 | Set-Content -LiteralPath $path -Encoding utf8
}


$omniModule = "IntelliTect.PSToolbox"
$moduleFolders = Get-ChildItem $PSScriptRoot\Modules\IntelliTect.* -Directory -Filter $filter
$modulesToPublish = @()

Write-Progress -Activity "Publish IntelliTect Module" -Status "Searching for manifests ready to publish"

if(!$moduleFolders) {
    throw "Nothing matches the filter, '$Filter'"
}

foreach ($item in $moduleFolders){
    $moduleName = $item.Name


    $manifestPath = "$($item.FullName)\$moduleName.psd1"

    if (!(Test-Path $manifestPath)) {
            Write-Error "$($moduleName): Manifest was not found."
    }
    else {
        $moduleStatus = ""
        $testModuleFailed = $null
        $manifest = Test-ModuleManifest -Path $manifestPath -ErrorVariable testModuleFailed
        if (!$manifest.Description){
            $moduleStatus += "`n`tMissing required description."
        }
        if (!$manifest.Author){
            $moduleStatus += "`n`tMissing required author(s)."
        }
        if ($manifest.ExportedCommands.Count -eq 0 -and $moduleName -ne $omniModule -and -not $IgnoreNoExportedCommands){
            $moduleStatus += "`n`tNo exported commands."
        }


        # This cmdlet doesn't report errors properly.
        # We can't use -ErrorVariable, and can't use try/catch. So, we use a slient continue and check the result for null instead.
        Write-Progress -Activity "Publish IntelliTect Module" -Status "Checking if module has ever been published."
        $moduleInfo = Find-Module $moduleName -ErrorAction SilentlyContinue

        if ($moduleInfo) {
            if($moduleInfo.Version -eq $manifest.Version) {
            $moduleStatus = "Current version is already published. $($moduleInfo.Version) $($moduleStatus)"
            }
            elseif ($moduleInfo.Version -gt $manifest.Version) {
                $moduleStatus = "Newer version is already published. $($moduleStatus)"
            }
            Write-Progress -Activity "Publish IntelliTect Module" -Status "$($moduleName): Ready to publish. $($moduleInfo.Version) -> $($manifest.Version)"
        }
        else {
            Write-Progress -Activity "Publish IntelliTect Module" -Status "$($moduleName): Ready to publish new module version $($manifest.Version)"
        }

        if($testModuleFailed) {}
        elseif($moduleStatus -ne "") {
            Write-Warning "$($moduleName): $moduleStatus"
        }
        else {
            $modulesToPublish += $item
        } 
    }
}

if ($modulesToPublish.Count -gt 0){

    # API key resolution order:
    #   1. -PowerShellGalleryAPIKey parameter
    #   2. $env:POWERSHELL_GALLERY_API_KEY (CI provides this)
    #   3. dotnet user-secrets JSON file (set by a prior run with -SaveAPIKey)
    #   4. Interactive prompt
    if (!$PowerShellGalleryAPIKey -and $env:POWERSHELL_GALLERY_API_KEY) {
        $PowerShellGalleryAPIKey = $env:POWERSHELL_GALLERY_API_KEY
    }

    if (!$PowerShellGalleryAPIKey) {
        $cached = Get-UserSecret -Name $script:UserSecretsKey
        if ($cached) {
            $PowerShellGalleryAPIKey = $cached
        }
    }

    if(!$PowerShellGalleryAPIKey) {
        $secure = Read-Host "Enter your PS Gallery API Key" -AsSecureString
        $PowerShellGalleryAPIKey = [System.Net.NetworkCredential]::new('', $secure).Password
    }

    if (!$PowerShellGalleryAPIKey) {
        throw "No API key was given. Stopping"
    }

    if ($SaveAPIKey) {
        Set-UserSecret -Name $script:UserSecretsKey -Value $PowerShellGalleryAPIKey
        Write-Verbose "Saved PSGallery API key to user-secrets file: $(Get-UserSecretsFilePath)"
    }

    foreach ($item in $modulesToPublish) {
        Publish-PSResource -Path $item.FullName -ApiKey $PowerShellGalleryAPIKey -Repository PSGallery
    }
    Write-Progress -Activity "Publish IntelliTect Module" -Completed
}

