param(
    [ValidateSet('Windows', 'iOS')]
    [string] $OS = 'Windows',

    [ValidateSet('Default', 'Release', 'Smol', 'Production')]
    [string] $Mode = 'Default',

    [switch] $Vet,
    [switch] $Debug,
    [switch] $Clean,
    [switch] $Stage,
    [switch] $Run,
    [switch] $Package,
    [switch] $Help,
    [switch] $CaptureScreenshot
)

$ErrorActionPreference = 'Stop'
$ProjectRoot = $PSScriptRoot

if ($Help -or $PSBoundParameters.Count -eq 0) {
    @'
Usage:
  .\build.ps1 [-OS <Windows|iOS>] [-Mode <Default|Release|Smol|Production>]
              [-Vet] [-Debug] [-Clean] [-Stage] [-Run] [-Package] [-Help]
  .\build.ps1 -CaptureScreenshot

Options:
  -OS              Target platform. Default: Windows.
  -Mode            Odin optimization profile. Default: Default.
  -Vet             Enable Odin vet and strict style checks.
  -Debug           Enable Odin debug information and ODIN_DEBUG.
  -Clean           Remove dist; by itself, exit without building. With build options, clean first.
  -Stage           Stage the application and runtime data after building.
  -Run             Run the staged Windows executable (not supported for iOS). Launches
                   and waits until the app exits on its own.
  -Package         Create a Windows installer or iOS IPA after staging.
  -Help            Show this usage message without configuring or building.
  -CaptureScreenshot Launch the staged Windows app, wait 5 seconds, capture a
                    window screenshot, convert it to WebP, and exit. This flag
                    is exclusive and cannot be combined with any other flag.

Examples:
  .\build.ps1
  .\build.ps1 -Clean
  .\build.ps1 -OS Windows -Mode Production -Vet -Stage
  .\build.ps1 -CaptureScreenshot
'@
    exit 0
}

# -CaptureScreenshot is exclusive: it cannot be combined with any other flag.
if ($CaptureScreenshot -and $PSBoundParameters.Count -gt 1) {
    throw "-CaptureScreenshot cannot be combined with any other build flag."
}

# An iOS app is not directly executable on the Windows build host. Reject this
# before cleaning, configuring CMake, or invoking any compiler.
if ($OS -eq 'iOS' -and $Run) {
    Write-Host 'Error: -Run is not supported with -OS:iOS. Build, stage, or package the .app instead.' -ForegroundColor Red
    exit 2
}

$RawInvocation = $MyInvocation.Line
if ([string]::IsNullOrWhiteSpace($RawInvocation)) {
    $RawInvocation = $MyInvocation.InvocationName
}
Write-Host "Invocation: $RawInvocation"
Write-Host ("Effective parameters: OS={0}; Mode={1}; Vet={2}; Debug={3}; Clean={4}; Stage={5}; Run={6}; Package={7}; CaptureScreenshot={8}" -f `
    $OS, $Mode, [bool]$Vet, [bool]$Debug, [bool]$Clean, [bool]$Stage, [bool]$Run, [bool]$Package, [bool]$CaptureScreenshot)

function Invoke-Native {
    param(
        [Parameter(Mandatory = $true)] [string] $FilePath,
        [Parameter(Mandatory = $true)] [string[]] $Arguments
    )

    & $FilePath @Arguments
    if ($LASTEXITCODE -ne 0) {
        throw "Command failed with exit code $LASTEXITCODE`: $FilePath $($Arguments -join ' ')"
    }
}

function Remove-IfPresent {
    param([Parameter(Mandatory = $true)] [string] $Path)
    if (Test-Path -LiteralPath $Path) {
        Remove-Item -LiteralPath $Path -Recurse -Force
    }
}

function Get-RequiredCommand {
    param([Parameter(Mandatory = $true)] [string[]] $Names)
    foreach ($Name in $Names) {
        $Command = Get-Command $Name -ErrorAction SilentlyContinue
        if ($Command) { return $Command }
    }
    throw "Required command not found: $($Names -join ', ')"
}

$DistRoot = Join-Path $ProjectRoot 'dist'
if ($Clean) {
    Remove-IfPresent $DistRoot
    if ($PSBoundParameters.Keys | Where-Object { $_ -ne 'Clean' }) {
        Write-Host 'Cleaned dist; continuing with the requested build.'
    }
    else {
        Write-Host 'Cleaned dist. No build requested.'
        exit 0
    }
}

$ProjectFile = Join-Path $ProjectRoot 'project.json'
if (-not (Test-Path -LiteralPath $ProjectFile -PathType Leaf)) {
    throw "Project metadata file is missing: $ProjectFile"
}
$Project = Get-Content -LiteralPath $ProjectFile -Raw | ConvertFrom-Json

$CMakeCommand = Get-RequiredCommand @('cmake.exe', 'cmake')
$NinjaCommand = Get-RequiredCommand @('ninja.exe', 'ninja')

$OSKey = $OS.ToLowerInvariant()
$ModeKey = $Mode.ToLowerInvariant()
$Variant = "$OSKey-$ModeKey"
if ($Debug) { $Variant += '-debug' }
if ($Vet)   { $Variant += '-vet' }

$BuildRoot = Join-Path $DistRoot 'build'
$StageRoot = Join-Path $BuildRoot 'stage'
$CMakeRoot = Join-Path $BuildRoot 'cmake'
$BuildDirectory = Join-Path $CMakeRoot $Variant
$PackageCacheRoot = Join-Path $DistRoot 'packages/cache'
$PackageOutputRoot = Join-Path $DistRoot 'packages'

$VetValue = if ($Vet) { 'ON' } else { 'OFF' }
$DebugValue = if ($Debug) { 'ON' } else { 'OFF' }
$CMakeArguments = @(
    '-S', $ProjectRoot,
    '-B', $BuildDirectory,
    '-G', 'Ninja',
    "-DTARGET_OS=$OS",
    "-DBUILD_MODE=$Mode",
    "-DBUILD_VET=$VetValue",
    "-DBUILD_DEBUG=$DebugValue",
    "-DBUILD_VARIANT=$Variant"
)

# -----------------------------------------------------------------------------
# Screenshot capture mode (-CaptureScreenshot)
# Launches the staged app, waits 5 seconds, captures a window screenshot,
# converts it to WebP, and exits. Exclusive: no other flags may be present.
# -----------------------------------------------------------------------------
if ($CaptureScreenshot) {
    if (-not (Test-Path -LiteralPath $StageRoot -PathType Container)) {
        throw "Nothing has been prestaged: $StageRoot does not exist. Run a build with -Stage first."
    }

    $StageExecutable = Join-Path $StageRoot "$($Project.executable).exe"
    if (-not (Test-Path -LiteralPath $StageExecutable -PathType Leaf)) {
        throw "Nothing has been prestaged: staged executable not found at $StageExecutable. Run a build with -Stage first."
    }

    $FfmpegCommand = Get-RequiredCommand @('ffmpeg.exe', 'ffmpeg')

    Add-Type -AssemblyName System.Drawing
    Add-Type -AssemblyName System.Windows.Forms

    Add-Type -TypeDefinition @"
using System;
using System.Runtime.InteropServices;
public static class User32 {
    [StructLayout(LayoutKind.Sequential)]
    public struct RECT { public int Left; public int Top; public int Right; public int Bottom; }
    [DllImport("user32.dll")]
    public static extern bool GetWindowRect(IntPtr hWnd, ref RECT lpRect);
}
"@

    Write-Host "Launching $($Project.name) for screenshot capture..."
    $Process = Start-Process -FilePath $StageExecutable -WorkingDirectory $StageRoot -PassThru

    # Wait for the window to appear (up to 10 seconds)
    $Window = [IntPtr]::Zero
    $Deadline = [DateTime]::Now.AddSeconds(10)
    while ([DateTime]::Now -lt $Deadline) {
        if (-not $Process.HasExited) {
            $Process.Refresh()
            if ($Process.MainWindowHandle -ne [IntPtr]::Zero) {
                $Window = $Process.MainWindowHandle
                break
            }
        }
        Start-Sleep -Milliseconds 200
    }

    if ($Window -eq [IntPtr]::Zero) {
        Write-Host "Warning: could not find a window handle; capturing the full screen instead." -ForegroundColor Yellow
    }
    else {
        # Bring window to foreground
        $Shell = New-Object -ComObject WScript.Shell
        $Shell.AppActivate($Process.Id) | Out-Null
        Start-Sleep -Milliseconds 500
    }

    # Wait 5 seconds for the app to render its first frame
    Write-Host "Waiting 5 seconds before capturing screenshot..."
    Start-Sleep -Seconds 5

    # Determine capture region
    $PngPath = Join-Path $ProjectRoot 'screenshot.png'
    $WebpPath = Join-Path $ProjectRoot 'screenshot.webp'

    if ($Window -ne [IntPtr]::Zero) {
        $Rect = New-Object User32+RECT
        if ([User32]::GetWindowRect($Window, [ref]$Rect)) {
            $CaptureLeft = $Rect.Left
            $CaptureTop = $Rect.Top
            $Width = $Rect.Right - $Rect.Left
            $Height = $Rect.Bottom - $Rect.Top
        }
        else {
            $Screen = [System.Windows.Forms.Screen]::PrimaryScreen.Bounds
            $CaptureLeft = $Screen.Left
            $CaptureTop = $Screen.Top
            $Width = $Screen.Width
            $Height = $Screen.Height
        }
    }
    else {
        $Screen = [System.Windows.Forms.Screen]::PrimaryScreen.Bounds
        $CaptureLeft = $Screen.Left
        $CaptureTop = $Screen.Top
        $Width = $Screen.Width
        $Height = $Screen.Height
    }

    # Capture the window
    $Bmp = New-Object System.Drawing.Bitmap($Width, $Height)
    $Gfx = [System.Drawing.Graphics]::FromImage($Bmp)
    $Gfx.CopyFromScreen($CaptureLeft, $CaptureTop, 0, 0, $Bmp.Size)
    $Gfx.Dispose()
    $Bmp.Save($PngPath, [System.Drawing.Imaging.ImageFormat]::Png)
    $Bmp.Dispose()

    Write-Host "Captured screenshot to $PngPath"

    # Close the app
    if (-not $Process.HasExited) {
        $Process.CloseMainWindow() | Out-Null
        if (-not $Process.WaitForExit(3000)) {
            $Process.Kill()
        }
    }

    # Convert PNG to WebP
    Write-Host "Converting PNG to WebP..."
    Invoke-Native $FfmpegCommand.Source @('-y', '-i', $PngPath, '-q:v', '100', '-lossless', '1', $WebpPath)

    # Remove intermediate PNG
    Remove-Item -LiteralPath $PngPath -Force

    Write-Host "Screenshot saved to $WebpPath"
    exit 0
}

# Allow the SDK path to be supplied as an environment variable without
# introducing a platform-specific compiler/build script.
if ($OS -eq 'iOS' -and -not [string]::IsNullOrWhiteSpace($env:IOS_SDK_ROOT)) {
    $CMakeArguments += "-DIOS_SDK_ROOT=$env:IOS_SDK_ROOT"
}

Write-Host "Configuring $($Project.name) for $OS ($Variant)..."
Invoke-Native $CMakeCommand.Source $CMakeArguments

Write-Host "Building $($Project.name) for $OS (including enabled generated assets)..."
Invoke-Native $CMakeCommand.Source @('--build', $BuildDirectory, '--parallel')

$NeedStage = $Stage -or $Run -or $Package
if ($NeedStage) {
    Write-Host "Staging $OS application..."
    Invoke-Native $CMakeCommand.Source @('--build', $BuildDirectory, '--target', 'stage', '--parallel')
}

if ($Run) {
    $StageExecutable = Join-Path $StageRoot "$($Project.executable).exe"
    if (-not (Test-Path -LiteralPath $StageExecutable -PathType Leaf)) {
        throw "Staged executable was not produced: $StageExecutable"
    }

    Write-Host "Launching $($Project.name) (press Ctrl+C or close the window to stop)..."
    $RunProcess = Start-Process -FilePath $StageExecutable -WorkingDirectory $StageRoot `
        -PassThru -NoNewWindow -Wait
    $RunExitCode = $RunProcess.ExitCode

    if ($RunExitCode -ne 0) {
        throw "$($Project.name) exited with code $RunExitCode."
    }
    Write-Host "$($Project.name) exited normally with code $RunExitCode."
}

if ($Package) {
    New-Item -ItemType Directory -Path $PackageOutputRoot -Force | Out-Null

    if ($OS -eq 'Windows') {
        $ISCC = Get-Command 'ISCC.exe' -ErrorAction SilentlyContinue
        if (-not $ISCC) {
            $InnoCandidates = @(
                (Join-Path ${env:ProgramFiles(x86)} 'Inno Setup 6/ISCC.exe'),
                (Join-Path $env:ProgramFiles 'Inno Setup 6/ISCC.exe')
            ) | Where-Object { $_ -and (Test-Path -LiteralPath $_ -PathType Leaf) }
            if ($InnoCandidates.Count -gt 0) {
                $ISCCPath = $InnoCandidates[0]
            }
            else {
                throw 'Inno Setup compiler (ISCC.exe) was not found on PATH or in the standard installation directories.'
            }
        }
        else {
            $ISCCPath = $ISCC.Source
        }

        Write-Host "Creating $($Project.name) Windows installer with Inno Setup..."
        Invoke-Native $ISCCPath @((Join-Path $ProjectRoot 'installer/setup.iss'))
    }
    elseif ($OS -eq 'iOS') {
        $AppBundle = Join-Path $StageRoot "iOS/$($Project.executable).app"
        if (-not (Test-Path -LiteralPath $AppBundle -PathType Container)) {
            throw "Staged iOS application bundle was not produced: $AppBundle"
        }

        $IOSPackageCache = Join-Path $PackageCacheRoot 'iOS'
        $PayloadRoot = Join-Path $IOSPackageCache 'Payload'
        Remove-IfPresent $IOSPackageCache
        New-Item -ItemType Directory -Path $PayloadRoot -Force | Out-Null
        Copy-Item -LiteralPath $AppBundle -Destination $PayloadRoot -Recurse -Force

        $IPAPath = Join-Path $PackageOutputRoot "$($Project.slug)-$($Project.version).ipa"
        Remove-IfPresent $IPAPath
        Add-Type -AssemblyName System.IO.Compression.FileSystem
        [System.IO.Compression.ZipFile]::CreateFromDirectory(
            $IOSPackageCache,
            $IPAPath,
            [System.IO.Compression.CompressionLevel]::Optimal,
            $false
        )
        Write-Host "Created iOS IPA: $IPAPath"
    }
}

Write-Host "$($Project.name) build completed successfully."
