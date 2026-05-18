
## Contributing to PSToolbox

- First, make sure you have the required tools installed. If you have Windows 10, you already have them. Otherwise, see [here](https://www.powershellgallery.com/GettingStarted?section=Get%20Started) for instructions.
- Next, clone this repository with the `--recursive` flag, or clone normally and then run `git submodule update --init --recursive` to initialize any submodules.

### General development procedures
- To import your module while developing, run `Import-Module .\IntelliTect.MyModule.psd1`
  - **This is essential** before you start running commands from your module. If a previous version of it is already installed from PowerShell Gallery, PowerShell will automatically load that old version of the module when you try to run a command that it provides unless you have explcitly imported your local development copy of the module.
- Make sure that you haven't already imported a previous version of the module that you're working on.
  - Run `Remove-Module IntelliTect.MyModule` to remove any versions of it from your current session.

### Creating a new Module
- Create a new directory in `Modules` with the name of your module. This name must be prefixed with `IntelliTect.`
- Create a PowerShell Module file (`.psm1`) that contains all of your module's functions.
  - This should be named the same as your module's directory, although this is not a requirement.
- Create a manifest file (`.psd1`) in this directory.
  - The manifest **must** have the same name as your module's directory.
  - You can do this easily by running `New-ModuleManifest IntelliTect.MyModule.psd1`
- Update the `CompanyName` and `Copyright` fields in the new manifest to include IntelliTect.
- Update the `Author` field to include yourself and anyone else who contributed.
- Uncomment and update the `Description` field in the manifest. This should include concise information on what your module does and how to use it.
- Uncomment and set the `RootModule` field to point to your primary `.psm1` file. This file should be in the same directory as the manifest.
  - If your module is written in C#, point this at the primary DLL instead. See IntelliTect.PSDropbin for an example.
- Update `FunctionsToExport`, `CmdletsToExport`, and any other relevant export fields to include the commands that your module provides.
- Add a new `.ps1` file to `Modules.Tests` that contains the tests for your module.
  - These tests use [Pester](https://github.com/pester/Pester). Look at the other tests in this directory for examples.
- Add your module to the `RequiredModules` list of the `IntelliTect.PSToolbox` module so that it will be included when someone wants to obtain all of the PSToolbox modules.

### Contributing to an existing module
- Make all your changes to the code as desired. Then,
- Increment the module's version in its manifest file (`.psd1`)
- Ensure that the various `Export` fields in the manifest reflect any new or removed functions in the module.
- If you're able to, push your changes to Github and then follow the deployment instructions below.
  - Otherwise, submit a pull request on Github with your changes. Whoever merges the pull request is responsible for publishing to PowerShell Gallery.


## Deploying to PowerShell Gallery

### Steps to Deploy
- Sign in to powershellgallery.com using the IntelliTect account, and then get the API key from the user profile page.
- Open a PowerShell window.
- Navigate to the root folder of the PowerShellGallery project.
- Run `.\Publish.ps1`
  - Param: `-Filter` - limit the modules that are evaluated for publishing
    - Ex. `.\Publish.ps1 -Filter '*Git*'`
  - Param: `-PowerShellGalleryAPIKey` - pass the API key explicitly.
  - Param: `-SaveAPIKey` - cache the API key after it is entered, so future runs find it automatically.
  - Script will evaluate all sub-folders under `Modules/` that have a name like `IntelliTect.*`.
  - If a module passes all checks then it will be queued for publishing.

### API key resolution order
`Publish.ps1` looks for the PSGallery API key in this order:
1. The `-PowerShellGalleryAPIKey` parameter
2. The `$env:POWERSHELL_GALLERY_API_KEY` environment variable (the CI workflow sets this)
3. The `dotnet user-secrets` file (cached from a prior run with `-SaveAPIKey`)
4. An interactive `Read-Host -AsSecureString` prompt

### Where `-SaveAPIKey` writes the key
The key is stored in a plain JSON file in the standard
[`dotnet user-secrets`](https://learn.microsoft.com/en-us/aspnet/core/security/app-secrets)
location, using a project-specific GUID that lives in `Publish.ps1` as `$script:UserSecretsId`:

- **Windows:** `%APPDATA%\Microsoft\UserSecrets\<id>\secrets.json`
  (`%APPDATA%` lives in the roaming half of the profile, so the cache follows
  AD roaming profiles and OneDrive Known Folder Move setups)
- **macOS / Linux:** `~/.microsoft/usersecrets/<id>/secrets.json`

> **At-rest caveat:** the user-secrets file is **not encrypted on disk**, matching
> Microsoft's documented `dotnet user-secrets` behaviour. The effective threat
> model is the same as the historical `cmdkey`-based storage on Windows — any
> process running as your user account can read either. Use `-PowerShellGalleryAPIKey`
> ad-hoc and skip `-SaveAPIKey` if you need stronger protection. For a general-purpose
> encrypted vault see `Microsoft.PowerShell.SecretManagement` + `SecretStore`.

### Module Requirements
- Must have Description and Author properties in the manifest.
- Must contain exported commands.
- Current version must not exist on powershellgallery.com.
