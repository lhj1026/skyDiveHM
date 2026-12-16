# PowerShell 7. Create a separate ARM64 laboratory project without copying credentials.
param([string]$StudioHome='D:\Huawei\DevEcoStudio',[string]$FlutterHome='D:\Huawei\flutter_sky',
  [string]$Artifacts='')
$ErrorActionPreference='Stop'
$root=(Resolve-Path "$PSScriptRoot/../..").Path
$work=Join-Path $root ('build/s-'+[guid]::NewGuid().ToString('N').Substring(0,6))
if ($Artifacts) { $Artifacts=(Resolve-Path $Artifacts).Path }
$out="$work/skyDiveHM"
$npm=(Get-Command npm.cmd).Source
$node=(Get-Command node.exe).Source
$env:DEVECO_SDK_HOME="$StudioHome/sdk"
$env:OHOS_SDK_HOME=$env:DEVECO_SDK_HOME
$env:OHOS_NDK_HOME="$StudioHome/sdk/default/openharmony/native"
$env:DEVECO_STUDIO_HOME=$StudioHome
$env:OHOS_HOME=$StudioHome
$env:FLUTTER_NO_VERSION_CHECK='true'
$env:JAVA_HOME="$StudioHome/jbr"
$env:Path="$FlutterHome/bin;$StudioHome/tools/hvigor/bin;$StudioHome/tools/ohpm/bin;$StudioHome/tools/node;$env:Path"
$env:GIT_CONFIG_COUNT='1'
$env:GIT_CONFIG_KEY_0='core.longpaths'
$env:GIT_CONFIG_VALUE_0='true'
New-Item "$out/entry" -ItemType Directory -Force | Out-Null
Copy-Item "$PSScriptRoot/rn" "$work/rn" -Recurse
foreach ($item in 'AppScope','hvigor','hvigorfile.ts','oh-package.json5','code-linter.json5',
    'oh-package-lock.json5','entry/oh-package-lock.json5','entry/src','entry/build-profile.json5','entry/hvigorfile.ts','entry/oh-package.json5','entry/obfuscation-rules.txt') {
  Copy-Item -LiteralPath "$root/$item" -Destination "$out/$item" -Recurse
}
git -C $root show HEAD:build-profile.json5 | Set-Content "$out/build-profile.json5" -Encoding utf8NoBOM
if ($LASTEXITCODE) {throw 'Cannot read unsigned project profile from Git'}
function Build-Runtimes {
  Set-Location rn
  & "$PSScriptRoot/Bitmaps.ps1" -Destination "$work/rn/bitmaps.js"
  & $npm install --ignore-scripts --legacy-peer-deps --no-audit --no-fund
  if ($LASTEXITCODE) {throw 'npm install failed'}
  & $node bundle.cjs
  if ($LASTEXITCODE) {throw 'Metro failed'}
  Set-Location $work
  flutter.bat create --template module --no-pub sky_card
  if ($LASTEXITCODE) {throw 'Flutter module creation failed'}
  Set-Location sky_card
  Copy-Item "$PSScriptRoot/main.dart" lib/main.dart -Force
  Copy-Item "$PSScriptRoot/pubspec.yaml" pubspec.yaml -Force
  flutter.bat pub get
  if ($LASTEXITCODE) {throw 'pub get failed'}
  flutter.bat build har --release --no-pub
  if ($LASTEXITCODE) {throw 'Flutter HAR failed'}
}
Push-Location $work
try {
  if (!$Artifacts) {
    Build-Runtimes
    $Artifacts=$work
  }
  Set-Location $out
  & "$PSScriptRoot/Wire.ps1" -Project $out -Artifacts $Artifacts
  ohpm.bat install
  if ($LASTEXITCODE) {throw 'ohpm install failed'}
  hvigorw.bat --mode module -p module=entry@default -p product=default -p buildMode=debug assembleHap --no-daemon
  if ($LASTEXITCODE) {throw 'assembleHap failed'}
  Write-Output "DevEco Studio project: $out"
} finally {Pop-Location}
