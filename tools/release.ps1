#requires -Version 5.1
<#
  本地备用发版：构建 release APK，并上传到 GitHub Release。
  CI 正常时用 GitHub Actions 即可，这个脚本用于离线/手动场景。
  - 令牌优先取环境变量 GITHUB_TOKEN；未设置时安全输入，不写磁盘。
  - 仓库地址从 git remote 自动识别，也可用 -Repo owner/name 指定。
  - 用法：powershell -ExecutionPolicy Bypass -File tools\release.ps1
  - 只构建不上传：-NoUpload；跳过构建只上传：-SkipBuild。
#>
[CmdletBinding()]
param(
    [string]$Token = $env:GITHUB_TOKEN,
    [string]$Repo,
    [switch]$SkipBuild,
    [switch]$NoUpload
)

$ErrorActionPreference = 'Stop'
Set-Location (Join-Path $PSScriptRoot '..')

function Fail($message) {
    Write-Host "错误：$message" -ForegroundColor Red
    exit 1
}

$env:PUB_HOSTED_URL = 'https://pub.flutter-io.cn'
$env:FLUTTER_STORAGE_BASE_URL = 'https://storage.flutter-io.cn'
$env:PUB_CACHE = 'D:\dev\pub-cache'
if (-not $env:JAVA_HOME) { $env:JAVA_HOME = 'D:\dev\android-sdk\jbr' }

if (-not $Repo) {
    $url = git remote get-url github 2>$null
    if (-not $url) { $url = git remote get-url origin 2>$null }
    if ($url -match 'github\.com[:/]([^/]+)/([^/]+?)(\.git)?$') {
        $Repo = "$($Matches[1])/$($Matches[2])"
    }
}
if (-not $Repo) { Fail '无法从 git remote 识别 GitHub 仓库，请用 -Repo owner/name 指定' }
Write-Host "仓库：$Repo"

$pubspec = Get-Content pubspec.yaml -Raw
if ($pubspec -notmatch '(?m)^version:\s*([0-9]+\.[0-9]+\.[0-9]+)\+([0-9]+)\s*$') {
    Fail 'pubspec.yaml 里没有 version: x.y.z+n'
}
$version = $Matches[1]
$buildNumber = $Matches[2]
$tag = "v$version"
Write-Host "版本 $version+$buildNumber → 发行版 $tag"

if (-not $Token) {
    $secure = Read-Host '输入 GitHub 令牌（需 repo 权限，输入不回显）' -AsSecureString
    $Token = [System.Net.NetworkCredential]::new('', $secure).Password
}
if (-not $Token) { Fail '未提供 GitHub 令牌' }

$apk = 'build\app\outputs\flutter-apk\app-release.apk'

if (-not $SkipBuild) {
    Write-Host '=== flutter pub get ==='
    flutter pub get
    if ($LASTEXITCODE -ne 0) { Fail 'flutter pub get 失败' }

    Write-Host '=== flutter build apk --release ==='
    flutter build apk --release
    if ($LASTEXITCODE -ne 0) { Fail 'flutter build apk 失败' }
}
if (-not (Test-Path $apk)) { Fail "找不到 $apk" }

$sizeMb = [math]::Round((Get-Item $apk).Length / 1MB, 1)
Write-Host "APK: $apk ($sizeMb MB)"

if ($NoUpload) {
    Write-Host '已指定 -NoUpload，跳过上传'
    exit 0
}

$headers = @{
    Authorization          = "Bearer $Token"
    Accept                 = 'application/vnd.github+json'
    'X-GitHub-Api-Version' = '2022-11-28'
}
$api = "https://api.github.com/repos/$Repo"

$release = $null
try {
    $release = Invoke-RestMethod "$api/releases/tags/$tag" -Headers $headers -TimeoutSec 30
} catch {
    $code = $_.Exception.Response.StatusCode.value__
    if ($code -ne 404) { Fail "查询发行版失败（HTTP $code）" }
}

if ($release) {
    Write-Host "发行版 $tag 已存在（id=$($release.id)）"
} else {
    $commitMessage = git log -1 --pretty=%B
    $bodyText = (@($commitMessage) | Select-Object -Skip 1) -join "`n"
    if (-not $bodyText.Trim()) { $bodyText = "发布 $tag" }

    $payload = @{
        tag_name         = $tag
        target_commitish = 'master'
        name             = $tag
        body             = $bodyText
        draft            = $false
        prerelease       = $false
    } | ConvertTo-Json

    $release = Invoke-RestMethod "$api/releases" -Method Post -Headers $headers `
        -ContentType 'application/json; charset=utf-8' `
        -Body ([System.Text.Encoding]::UTF8.GetBytes($payload)) -TimeoutSec 60
    if (-not $release.id) { Fail '创建发行版失败，未返回 id' }
    Write-Host "已创建发行版 $tag（id=$($release.id)）"
}

$assetName = "shootlog-$version.apk"
$oldAsset = @($release.assets) | Where-Object { $_.name -eq $assetName }
if ($oldAsset) {
    Invoke-RestMethod "$api/releases/assets/$($oldAsset.id)" -Method Delete -Headers $headers | Out-Null
    Write-Host "已删除旧附件 $assetName"
}

$curl = Join-Path $env:SystemRoot 'System32\curl.exe'
if (-not (Test-Path $curl)) { Fail '找不到 curl.exe（需要 Windows 10 1803 及以上）' }

$uploadPath = Join-Path $env:TEMP $assetName
Copy-Item $apk $uploadPath -Force

& $curl -sS -f -X POST `
    -H "Authorization: Bearer $Token" `
    -H 'Accept: application/vnd.github+json' `
    -H 'X-GitHub-Api-Version: 2022-11-28' `
    -H 'Content-Type: application/vnd.android.package-archive' `
    --data-binary "@$uploadPath" `
    "https://uploads.github.com/repos/$Repo/releases/$($release.id)/assets?name=$assetName"
if ($LASTEXITCODE -ne 0) { Fail '上传 APK 失败' }

Remove-Item $uploadPath -Force -ErrorAction SilentlyContinue
Write-Host "完成：https://github.com/$Repo/releases/tag/$tag"
