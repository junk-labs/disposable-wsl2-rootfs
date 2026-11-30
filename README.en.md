# Minimal Disposable WSL2 Images

[日本語ドキュメント (Original / Source of Truth)](./README.md)

> **Note on Documentation Source of Truth**:
> This project is developed in Japanese, and **[`README.md`](./README.md) serves as the official source of truth**. This English documentation (`README.en.md`) is provided as an AI-translated reference without warranty; in the event of any discrepancy, the Japanese version takes precedence. Additionally, localization pull requests for other languages are not accepted.

Lightweight, disposable custom Debian images for WSL2, automatically built daily via GitHub Actions.
Spin up a clean development environment in seconds from a local cache and tear it down when you're done—without burning mobile data (such as on an LTE connection) while on the go.
While this guide focuses on disposable usage, you can also install and use these images as standard persistent WSL2 distributions.

## Features

- **Fully Automated Builds & Diff Detection**: Runs scheduled daily builds and updates GitHub Releases only when upstream packages or Dockerfiles have changed.
- **Layered Architecture (`base` -> `docker`)**: Provides a minimal `base` layer and a `docker` variant built on top of it with native Docker Engine, Python 3, and Git pre-installed.
- **No Docker Desktop Required**: Runs native `dockerd` directly inside WSL2 via `systemd` (default user: `dev` with passwordless `sudo`).

---

## Available Images

Each release includes `rootfs-<arch>.tar.xz` and `packages-<arch>.sha256` for differential update checks.

> [!WARNING]
> Please note that the `rootfs-<arch>.tar.xz` files in releases whose titles do not start with `[RELEASE]` are temporarily uploaded for internal testing (such as CI testing or adding packages) and are broken/unusable. Please do not use them, as they will be deleted as soon as testing ends or the changes are merged into `main`.
> Because this project follows a rolling release model, past versions are not retained. For the stable release, please download it via the permalinks in the table below.

| Codename | Variant | Arch | Download URL (Fixed) | Included |
| :--- | :--- | :--- | :--- | :--- |
| **trixie** | `base` | `amd64` | `https://github.com/junk-labs/mini-disposable-wsl2-images/releases/download/main.trixie.base.latest/rootfs-amd64.tar.xz` | Debian 13 slim, `systemd`, `sudo`, `curl`, `ca-certificates` |
| **trixie** | `base` | `arm64` | `https://github.com/junk-labs/mini-disposable-wsl2-images/releases/download/main.trixie.base.latest/rootfs-arm64.tar.xz` | Debian 13 slim, `systemd`, `sudo`, `curl`, `ca-certificates` |
| **trixie** | `docker` | `amd64` | `https://github.com/junk-labs/mini-disposable-wsl2-images/releases/download/main.trixie.docker.latest/rootfs-amd64.tar.xz` | `base` + `docker-ce`, `docker-compose-plugin`, `python3`, `git` |
| **trixie** | `docker` | `arm64` | `https://github.com/junk-labs/mini-disposable-wsl2-images/releases/download/main.trixie.docker.latest/rootfs-arm64.tar.xz` | `base` + `docker-ce`, `docker-compose-plugin`, `python3`, `git` |

---

## Ultra Quick Start (Windows Batch File)

Place a `start.bat` file with the following contents in the same folder as `rootfs-<arch>.tar.xz` and run it to **automatically register and launch the distribution using the parent folder's name** (acting as a launcher on subsequent runs):

```bat
@echo off
set WSL_UTF8=1
chcp 65001 >nul 2>&1

cd /d "%~dp0"
for %%I in (.) do set "DISTRO_NAME=%%~nxI"

wsl -l -q | findstr /x /i /c:"%DISTRO_NAME%" >nul 2>&1
if %errorlevel% neq 0 (
    for %%F in ("%~dp0rootfs-*.tar.xz") do (
        echo Importing and registering [%DISTRO_NAME%] from [%%~nxF]...
        wsl --import %DISTRO_NAME% "%~dp0." "%%F"
        goto :run
    )
)

:run
wsl -d %DISTRO_NAME%
```

* Note: Avoid spaces or non-ASCII characters in the folder name (e.g., `D:\WSL\dev-env01`).
* Note: To remove the environment later, run `wsl --unregister <folder-name>` to delete both the WSL registration and its virtual disk (`ext4.vhdx`).

---

## Quick Start (Windows PowerShell)

### 1. Local Cache Updater & Disposable Launcher Script

Add the following function to your PowerShell profile (`$PROFILE`) to automate the entire lifecycle with a single `wsl-sandbox` command: **compare remote vs. local hash → download only if updated → import instance → log in → auto-destroy upon exit**.

```powershell
function wsl-sandbox {
    param(
        [string]$Repo = "junk-labs/mini-disposable-wsl2-images",
        [string]$Image = "main.trixie.docker.amd64",
        [string]$CacheDir = "$env:LOCALAPPDATA\wsl-images",
        [string]$InstanceName = "sandbox-$(Get-Date -Format 'HHmmss')",
        [switch]$Keep,      # Do not unregister/delete the instance after exiting
        [switch]$Offline    # Skip remote check and launch immediately from cache (saves LTE data)
    )

    $Parts      = $Image -split '\.'
    $Arch       = $Parts[-1]
    $ReleaseTag = ($Parts[0..($Parts.Length - 2)] -join '.') + ".latest"
    $TarName    = "rootfs-$Arch.tar.xz"
    $HashName   = "packages-$Arch.sha256"

    $TargetDir = Join-Path $CacheDir $Image
    $TarPath   = Join-Path $TargetDir $TarName
    $HashPath  = Join-Path $TargetDir $HashName
    $BaseUrl   = "https://github.com"

    New-Item -ItemType Directory -Path $TargetDir -Force | Out-Null

    # 1. Check cache and download if updated
    if (-not $Offline) {
        try {
            $RemoteHash = (Invoke-RestMethod -Uri "$BaseUrl/$HashName" -TimeoutSec 5).Trim()
            $LocalHash  = if (Test-Path $HashPath) { (Get-Content $HashPath -Raw).Trim() } else { "" }

            if ($RemoteHash -ne $LocalHash -or -not (Test-Path $TarPath)) {
                Write-Host "[Update] Downloading latest $Image..." -ForegroundColor Cyan
                Invoke-WebRequest -Uri "$BaseUrl/$TarName" -OutFile $TarPath
                Set-Content -Path $HashPath -Value $RemoteHash -NoNewline
            } else {
                Write-Host "[Cache] $Image is up to date." -ForegroundColor Green
            }
        } catch {
            Write-Host "[Warn] Offline or fetch failed. Using local cache." -ForegroundColor Yellow
        }
    }

    if (-not (Test-Path $TarPath)) {
        Write-Error "Local cache not found at $TarPath. Run online once first."
        return
    }

    # 2. Import and launch disposable instance
    $InstallDir = Join-Path $env:TEMP "wsl-$InstanceName"
    New-Item -ItemType Directory -Path $InstallDir -Force | Out-Null

    try {
        Write-Host "[Start] Creating temporary instance '$InstanceName'..." -ForegroundColor Cyan
        wsl --import $InstanceName $InstallDir $TarPath --version 2
        wsl -d $InstanceName
    } finally {
        if (-not $Keep) {
            Write-Host "[Cleanup] Unregistering '$InstanceName'..." -ForegroundColor DarkGray
            wsl --terminate $InstanceName 2>$null
            wsl --unregister $InstanceName 2>$null
            Remove-Item -Path $InstallDir -Recurse -Force -ErrorAction SilentlyContinue
        } else {
            Write-Host "[Keep] Instance '$InstanceName' preserved." -ForegroundColor Green
        }
    }
}
```

### 2. Usage

```powershell
# Update cache (e.g., on home Wi-Fi) and launch disposable shell (auto-deleted on exit)
wsl-sandbox

# Launch immediately from local cache with zero network requests (for LTE / offline use)
wsl-sandbox -Offline

# Keep the WSL instance after exiting the shell
wsl-sandbox -Keep

# Use ARM64 or base images
wsl-sandbox -Image "main.trixie.docker.arm64"
wsl-sandbox -Image "main.trixie.base.amd64"
```

---

## Architecture & Directory Structure

```text
.
├── .github/workflows/build-wsl.yml       # Dynamic matrix discovery, diff build & auto-release
└── dockerfiles/
    ├── Dockerfile.trixie.base.amd64      # Base layer (amd64　/　amd64)
    └── Dockerfile.trixie.docker.arm64    # Variant layer: Docker/Python/Git (amd64　/　amd64)
```

### Adding New Variants
Simply add a new Dockerfile following the naming convention `dockerfiles/Dockerfile.<codename>.<variant>` and push it. The workflow will automatically detect it and publish releases under the `<codename>.<variant>.latest` tag.

---

## Credits & AI Disclosure

❤️ **99% of this repository was created by Gemini living inside Google Search.** (The remaining 1% consists of human laziness and sheer disbelief at Micro$oft leaving ancient Debian 11 WSL images untouched.)

---

## License

MIT License
