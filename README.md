# Minimal Disposable WSL2 Images

[English Documentation (AI-translated reference)](./README.en.md)

> **ドキュメントの正本（Source of Truth）について**:
> このプロジェクトは日本語で開発されており、**本ドキュメント（`README.md`）を正とします**。英語版ドキュメント（`README.md`）は AI 翻訳による無保証の参考資料として用意されたものであるため、万が一内容に矛盾がある場合は日本語版が優先されます。また、他言語へのローカライズ（翻訳PR等）にも対応しません。


GitHub Actions で毎日自動ビルドされる、WSL2 向けの軽量・使い捨て用カスタム Debian イメージです。
出先（LTE環境など）でも通信量を消費せず、ローカルキャッシュから数秒でクリーンな開発環境を立ち上げて破棄できます。
ここでは使い捨てする手順を案内していますが普通にインストールしても使えます。

## Features

- **完全自動ビルド & 差分検知**: 毎日定時ビルドを実行し、パッケージ更新や Dockerfile 変更がある場合のみ Release を更新します。
- **階層構造 (`base` -> `docker`)**: 最小構成の `base` の上に、生 Docker Engine / Python3 / Git を載せた `docker` バリアントを提供しています。
- **Docker Desktop 不要**: WSL2 内の `systemd` 経由でネイティブの `dockerd` が直接起動します（デフォルトユーザー: `dev` / パスワードなし `sudo` 可）。

---

## Available Images

各リリースには `rootfs-<arch>.tar.xz` と差分比較用の `packages-<arch>.sha256` が含まれます。

> [!WARNING]
> `[RELEASE]` 以外で始まるタイトルのリリースに置いてある `rootfs-<arch>.tar.xz` はCIのテストやパッケージ追加などの内部テストのため一時的に公開されていますが**壊れており使い物になりません。**
> テストが完了したり　`main`　にマージ完了した時点で削除しますので使用しないでください。
> ローリングリリースのため過去のバージョンは一切公開されません。安定版は下記の表の固定リンクからダウンロードしてください。

| Codename | Variant | Arch | Download URL (Fixed) | Included |
| :--- | :--- | :--- | :--- | :--- |
| **trixie** | `base` | `amd64` | `https://github.com/junk-labs/mini-disposable-wsl2-images/releases/download/main.trixie.base.latest/rootfs-amd64.tar.xz` | Debian 13 slim, `systemd`, `sudo`, `curl`, `ca-certificates` |
| **trixie** | `base` | `arm64` | `https://github.com/junk-labs/mini-disposable-wsl2-images/releases/download/main.trixie.base.latest/rootfs-arm64.tar.xz` | Debian 13 slim, `systemd`, `sudo`, `curl`, `ca-certificates` |
| **trixie** | `docker` | `amd64` | `https://github.com/junk-labs/mini-disposable-wsl2-images/releases/download/main.trixie.docker.latest/rootfs-amd64.tar.xz` | `base` + `docker-ce`, `docker-compose-plugin`, `python3`, `git` |
| **trixie** | `docker` | `arm64` | `https://github.com/junk-labs/mini-disposable-wsl2-images/releases/download/main.trixie.docker.latest/rootfs-arm64.tar.xz` | `base` + `docker-ce`, `docker-compose-plugin`, `python3`, `git` |

---

## Ultra Quick Start (Windows バッチファイル)

`rootfs-<arch>.tar.xz` と同じフォルダに `start.bat` を作成して実行すると、**フォルダ名をディストリビューション名として自動登録＆起動**します（2回目以降は起動ランチャーとして動作）。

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

* ※ フォルダ名には日本語やスペースを含めないでください（例: `D:\WSL\dev-env01`）。
* ※ 環境を削除する場合は `wsl --unregister <フォルダ名>` を実行すると登録と仮想ディスク（`ext4.vhdx`）が削除されます。

---

## Quick Start (Windows PowerShellを使用した使い捨て環境)

### 1. ローカルキャッシュの更新 & 使い捨て環境の起動スクリプト

以下の関数を PowerShell プロファイル（`$PROFILE`）に追加しておくと、`wsl-sandbox` コマンド一つで**「リモートとローカルのハッシュ比較 → 更新時のみダウンロード → インスタンス作成 → ログイン → 終了後に自動破棄」**まで全自動で行えます。

```powershell
function wsl-sandbox {
    param(
        [string]$Repo = "junk-labs/mini-disposable-wsl2-images",
        [string]$Image = "main.trixie.docker.amd64",
        [string]$CacheDir = "$env:LOCALAPPDATA\wsl-images",
        [string]$InstanceName = "sandbox-$(Get-Date -Format 'HHmmss')",
        [switch]$Keep,      # 指定すると終了後もインスタンスを削除しない
        [switch]$Offline    # 指定するとリモート確認をスキップして即起動（LTE節約用）
    )

    $Parts      = $Image -split '\.'
    $Arch       = $Parts[-1]
    $ReleaseTag = ($Parts[0..($Parts.Length - 2)] -join '.') + ".latest"
    $TarName    = "rootfs-$Arch.tar.xz"
    $HashName   = "packages-$Arch.sha256"

    $TargetDir = Join-Path $CacheDir $Image
    $TarPath   = Join-Path $TargetDir $TarName
    $HashPath  = Join-Path $TargetDir $HashName
    $BaseUrl   = "https://github.com/$Repo/releases/download/$Image.latest"

    New-Item -ItemType Directory -Path $TargetDir -Force | Out-Null

    # 1. キャッシュ確認と差分ダウンロード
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

    # 2. 使い捨てインスタンスの作成と起動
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

### 2. 使い方

```powershell
# 自宅Wi-Fi等でキャッシュを最新化しつつ使い捨て起動（シェルを抜けたら自動削除）
wsl-sandbox

# 出先（LTE回線）で通信を一切行わずにローカルキャッシュから即起動
wsl-sandbox -Offline

# 作業が終わった後も環境を残しておきたい場合
wsl-sandbox -Keep

# ARM64版や base イメージを使う場合
wsl-sandbox -Image "main.trixie.docker.arm64"
wsl-sandbox -Image "main.trixie.base.amd64"
```

---

## Architecture & Directory Structure

```text
.
├── .github/workflows/build-wsl.yml       # 動的Matrix検出・差分ビルド・自動リリース
└── dockerfiles/
    ├── Dockerfile.trixie.base    # ベース層 (amd64・arm64共用)
    └── Dockerfile.trixie.docker  # 派生層: Docker/Python/Git (amd64・arm64共用)
```

### Adding New Variants
`dockerfiles/Dockerfile.<codename>.<variant>` の命名規則でファイルを追加して `push` するだけで、ワークフローが自動的に検出して `<branch>.<codename>.<variant>.latest` タグへリリースを生成します。

---

## クレジット（Credits & AI Disclosure）

❤️ **このリポジトリの内容の99%は、Google検索画面に住む Gemini によって作成されました。**（残りの1%は人間の横着さと「Debian11の古いWSLイメージを放置するMicro$oft」への呆れで構成されています。）

---

## ライセンス

MIT License
