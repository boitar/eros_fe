param(
  [Parameter(Mandatory = $true)][string]$PackageDirectory,
  [Parameter(Mandatory = $true)][string]$OutputDirectory,
  [Parameter(Mandatory = $true)][string]$DisplayVersion,
  [Parameter(Mandatory = $true)][int]$BuildNumber,
  [Parameter(Mandatory = $true)][string]$PortableZipName,
  [string]$VpkPath
)

$ErrorActionPreference = 'Stop'
$version = "$DisplayVersion-build.$BuildNumber"
$resolvedVpk = if ($VpkPath) { $VpkPath } else { (Get-Command vpk -ErrorAction SilentlyContinue).Source }
if (-not $resolvedVpk) {
  $resolvedVpk = Join-Path $env:LOCALAPPDATA '.dotnet\tools\vpk.exe'
}
if (-not (Test-Path $resolvedVpk)) {
  throw 'Velopack CLI 1.2.161 is required. Install it with dotnet tool install vpk --version 1.2.161.'
}
New-Item -ItemType Directory -Path $OutputDirectory -Force | Out-Null
& $resolvedVpk pack --packId com.honjow.erosfe --packVersion $version `
  --packDir $PackageDirectory --outputDir $OutputDirectory --runtime win-x64 `
  --channel win-x64 --packAuthors 'Eros-FE' --packTitle 'Eros-FE' `
  --mainExe fehviewer.exe --delta None
if ($LASTEXITCODE -ne 0) { throw "vpk pack failed with exit code $LASTEXITCODE" }

$feed = Join-Path $OutputDirectory 'releases.win-x64.json'
$fullPackage = Get-ChildItem -Path $OutputDirectory -Filter '*-full.nupkg' | Select-Object -First 1
$portable = Get-ChildItem -Path $OutputDirectory -Filter '*-portable*.zip' | Select-Object -First 1
if (-not (Test-Path $feed) -or -not $fullPackage -or -not $portable) {
  throw 'Velopack did not produce the channel feed, full package, and portable ZIP'
}
Move-Item -LiteralPath $portable.FullName `
  -Destination (Join-Path $OutputDirectory $PortableZipName) -Force
