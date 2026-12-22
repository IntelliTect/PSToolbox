#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.0' }
# Tests for build/Publish-FeedPackage.ps1, which packs modules for the GitHub Packages feed.
BeforeAll {
    $script:Script = (Resolve-Path (Join-Path $PSScriptRoot '../build/Publish-FeedPackage.ps1')).Path
    $script:RepositoryUrl = 'https://github.com/IntelliTect/PSToolbox'

    function New-FakeModule([string] $Name, [string] $Requires = '@()') {
        $folder = (New-Item -ItemType Directory -Force -Path (Join-Path $TestDrive "$([guid]::NewGuid())/1.2.3")).FullName
        Set-Content -LiteralPath (Join-Path $folder "$Name.psd1") -Value @"
@{
    # Kept comment.
    RootModule      = '$Name.psm1'
    ModuleVersion   = '1.2.3'
    GUID            = '$([guid]::NewGuid())'
    Author          = 'Test'
    Description     = 'A test module.'
    RequiredModules = $Requires
}
"@
        Set-Content -LiteralPath (Join-Path $folder "$Name.psm1") -Value "function Get-$Name { '$Name' }"
        $folder
    }

    function Expand-Package([string] $Path) {
        $folder = Join-Path $TestDrive ([guid]::NewGuid())
        [IO.Compression.ZipFile]::ExtractToDirectory($Path, $folder)
        $folder
    }
}

Describe 'Publish-FeedPackage.ps1' {
    BeforeEach { $script:Output = Join-Path $TestDrive ([guid]::NewGuid()) }

    It 'packs the module under its own name and version, with its files' {
        & $script:Script -ModulePath (New-FakeModule 'FakeOne') -OutputPath $script:Output 6>$null

        $package = Expand-Package (Join-Path $script:Output 'FakeOne.1.2.3.nupkg')
        Join-Path $package 'FakeOne.psm1' | Should -Exist
        (Import-PowerShellDataFile (Join-Path $package 'FakeOne.psd1')).ModuleVersion | Should -Be '1.2.3'
    }

    It 'names this repository in the package, so GitHub links the two' {
        & $script:Script -ModulePath (New-FakeModule 'FakeOne') -OutputPath $script:Output 6>$null

        $package = Expand-Package (Join-Path $script:Output 'FakeOne.1.2.3.nupkg')
        $nuspec = [xml](Get-Content -Raw (Join-Path $package 'FakeOne.nuspec'))
        $nuspec.package.metadata.repository.url | Should -Be $script:RepositoryUrl
    }

    It 'takes the build number as the patch, and leaves the source manifest alone' {
        $module = New-FakeModule 'FakeOne'
        & $script:Script -ModulePath $module -OutputPath $script:Output -BuildNumber 42 6>$null

        $package = Expand-Package (Join-Path $script:Output 'FakeOne.1.2.42.nupkg')
        $manifest = Join-Path $package 'FakeOne.psd1'
        (Import-PowerShellDataFile $manifest).ModuleVersion | Should -Be '1.2.42'
        Get-Content -Raw $manifest | Should -Match '# Kept comment\.'
        (Import-PowerShellDataFile (Join-Path $module 'FakeOne.psd1')).ModuleVersion | Should -Be '1.2.3'
    }

    It 'packs a module whose required module is not installed, and keeps the dependency' {
        & $script:Script -ModulePath (New-FakeModule 'FakeTwo' "@('Not.Installed.Here')") -OutputPath $script:Output 6>$null

        $package = Expand-Package (Join-Path $script:Output 'FakeTwo.1.2.3.nupkg')
        $nuspec = [xml](Get-Content -Raw (Join-Path $package 'FakeTwo.nuspec'))
        $nuspec.package.metadata.dependencies.dependency.id | Should -Be 'Not.Installed.Here'
    }

    It 'refuses a folder without a manifest' {
        $empty = (New-Item -ItemType Directory -Path (Join-Path $TestDrive ([guid]::NewGuid()))).FullName
        { & $script:Script -ModulePath $empty -OutputPath $script:Output } | Should -Throw '*0 .psd1 files*'
    }

    It 'is twice-runnable: a second run replaces the package' {
        $module = New-FakeModule 'FakeOne'
        & $script:Script -ModulePath $module -OutputPath $script:Output 6>$null
        { & $script:Script -ModulePath $module -OutputPath $script:Output 6>$null } | Should -Not -Throw
        @(Get-ChildItem -LiteralPath $script:Output).Name | Should -Be 'FakeOne.1.2.3.nupkg'
    }
}
