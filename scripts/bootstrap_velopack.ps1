$ErrorActionPreference = 'Stop'
$version = '1.2.161'
$archiveHash = '31de8f2cf05a47bd5328a9f98b0c41aec1582156f6075f1058b26941f7f17c20'
$destination = Join-Path $PSScriptRoot '..\windows\third_party\velopack'
$archive = Join-Path $env:TEMP "velopack_libc_$version.zip"
$url = "https://github.com/velopack/velopack/releases/download/$version/velopack_libc_$version.zip"

Invoke-WebRequest -Uri $url -OutFile $archive
$actualHash = (Get-FileHash -LiteralPath $archive -Algorithm SHA256).Hash.ToLowerInvariant()
if ($actualHash -ne $archiveHash) {
  throw "Velopack SDK checksum mismatch for $version"
}
New-Item -ItemType Directory -Path $destination -Force | Out-Null
Expand-Archive -LiteralPath $archive -DestinationPath $destination -Force
if (-not (Test-Path (Join-Path $destination 'include\Velopack.hpp')) -or
    -not (Test-Path (Join-Path $destination 'lib\velopack_libc_win_x64_msvc.dll.lib'))) {
  throw 'The Velopack x64 SDK files are missing after extraction'
}
