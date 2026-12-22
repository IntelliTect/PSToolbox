#Requires -Version 7.4
<#
.SYNOPSIS
    Packs PowerShell modules and, with -ApiKey, publishes them to the IntelliTect GitHub Packages feed.

.DESCRIPTION
    For each module folder:

      1. copies it to a staging folder named after the module, so the source is not changed;
      2. with -BuildNumber, sets the staged manifest's version to <major>.<minor>.<BuildNumber>;
      3. packs it with Compress-PSResource and names this repository in the package's .nuspec, so GitHub
         Packages links the package to it;
      4. with -ApiKey, pushes it with dotnet nuget push --skip-duplicate, so a re-run changes nothing.

    The ScoopBucket PSModules package installs the modules from the feed. It never prompts.

.PARAMETER ModulePath
    The module folders to pack. Each holds one manifest (.psd1), which names the module.

.PARAMETER OutputPath
    Where the packages go. The folder is created when it is missing.

.PARAMETER BuildNumber
    The patch number of the versions to pack: the workflow's run number. Omitted: the manifest's own version.

.PARAMETER ApiKey
    A token that may write packages to the feed. Omitted: pack only.

.EXAMPLE
    ./build/Publish-FeedPackage.ps1 -ModulePath ./Modules/IntelliTect.Common -OutputPath ./out/packages
    Packs without publishing.
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)] [string[]] $ModulePath,
    [Parameter(Mandatory)] [string] $OutputPath,
    [ValidateRange(0, [int]::MaxValue)] [int] $BuildNumber,
    [string] $ApiKey
)
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$source = 'https://nuget.pkg.github.com/IntelliTect/index.json'
$repositoryUrl = 'https://github.com/IntelliTect/PSToolbox'

function Set-NupkgRepository([string] $Path, [string] $Url) {
    $zip = [System.IO.Compression.ZipFile]::Open($Path, [System.IO.Compression.ZipArchiveMode]::Update)
    try {
        $entry = @($zip.Entries | Where-Object { $_.FullName -notmatch '/' -and $_.Name -like '*.nuspec' })
        if ($entry.Count -ne 1) { throw "'$Path' holds $($entry.Count) .nuspec files at its root; a package holds one." }
        $reader = [System.IO.StreamReader]::new($entry[0].Open())
        try { $xml = [xml]$reader.ReadToEnd() } finally { $reader.Dispose() }

        $metadata = $xml.DocumentElement.ChildNodes | Where-Object LocalName -eq 'metadata' | Select-Object -First 1
        foreach ($old in @($metadata.ChildNodes | Where-Object LocalName -eq 'repository')) { [void]$metadata.RemoveChild($old) }
        $repository = $xml.CreateElement('repository', $xml.DocumentElement.NamespaceURI)
        $repository.SetAttribute('type', 'git')
        $repository.SetAttribute('url', $Url)
        [void]$metadata.AppendChild($repository)

        $name = $entry[0].FullName
        $entry[0].Delete()
        $writer = [System.IO.StreamWriter]::new($zip.CreateEntry($name).Open(), [System.Text.UTF8Encoding]::new($false))
        try { $xml.Save($writer) } finally { $writer.Dispose() }
    }
    finally { $zip.Dispose() }
}

$output = (New-Item -ItemType Directory -Path $OutputPath -Force).FullName
$staging = Join-Path ([IO.Path]::GetTempPath()) "feed-$([guid]::NewGuid().ToString('N'))"
try {
    foreach ($path in $ModulePath) {
        $manifests = @(Get-ChildItem -LiteralPath $path -Filter '*.psd1' -File)
        if ($manifests.Count -ne 1) { throw "'$path' holds $($manifests.Count) .psd1 files; a module folder holds one." }
        $name = $manifests[0].BaseName
        $folder = Join-Path $staging $name
        New-Item -ItemType Directory -Path $folder -Force | Out-Null
        Copy-Item -Path (Join-Path $path '*') -Destination $folder -Recurse -Force

        $manifest = Join-Path $folder $manifests[0].Name
        $version = [version](Import-PowerShellDataFile -LiteralPath $manifest).ModuleVersion
        if ($PSBoundParameters.ContainsKey('BuildNumber')) {
            $version = [version]::new($version.Major, $version.Minor, $BuildNumber)
            # Only the ModuleVersion line changes, so the manifest keeps its comments and layout.
            $pattern = [regex]"(?m)^(\s*ModuleVersion\s*=\s*)(['""])[^'""]*\2"
            $text = Get-Content -Raw -LiteralPath $manifest
            $found = $pattern.Matches($text).Count
            if ($found -ne 1) { throw "$($manifests[0].Name) has $found ModuleVersion = '...' lines; it needs exactly one." }
            $text = $pattern.Replace($text, { param($m) "$($m.Groups[1].Value)'$version'" })
            Set-Content -LiteralPath $manifest -Value $text -NoNewline -Encoding utf8
        }

        # Validation would need the module's RequiredModules installed here.
        Compress-PSResource -Path $folder -DestinationPath $output -SkipModuleManifestValidate
        $package = Join-Path $output "$name.$version.nupkg"
        if (-not (Test-Path -LiteralPath $package)) { throw "Compress-PSResource left no $(Split-Path -Leaf $package) in $output." }
        Set-NupkgRepository -Path $package -Url $repositoryUrl
        Write-Information "Packed $(Split-Path -Leaf $package)" -InformationAction Continue

        if ($ApiKey) {
            dotnet nuget push $package --source $source --api-key $ApiKey --skip-duplicate
            if ($LASTEXITCODE -ne 0) { throw "dotnet nuget push failed for $name (exit $LASTEXITCODE)." }
        }
    }
}
finally {
    if (Test-Path -LiteralPath $staging) { Remove-Item -LiteralPath $staging -Recurse -Force }
}
