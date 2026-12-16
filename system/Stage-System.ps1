param(
  [string] $SdkHome = $env:DEVECO_SDK_HOME,
  [string] $StudioHome = 'D:\Huawei\DevEcoStudio',
  [switch] $SourcesOnly
)
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot
if (!$SourcesOnly) {
  if (!$SdkHome) { throw 'Provide -SdkHome with a compatible DevEco SDK root.' }
  $SdkHome = (Resolve-Path -LiteralPath $SdkHome).Path
  $sdk = Join-Path $SdkHome 'default'
  $info = (Get-Content -LiteralPath "$sdk/sdk-pkg.json" -Raw | ConvertFrom-Json).data
  if ($info.platformVersion -ne '26.0.1') { throw 'Expected platform 26.0.1' }
  $ets = "$sdk/openharmony/ets"
  $checks = @{
    'kits/@kit.AccessibilityKit.d.ts' = @('AccessibilityAction','AccessibilityEventInfo')
    'api/application/AccessibilityExtensionContext.d.ts' = @('getRootInActiveWindow(', 'getElements(', 'executeAction(')
    'api/@ohos.application.AccessibilityExtensionAbility.d.ts' = @('onAccessibilityConnect(', 'onAccessibilityEventInfo(')
  }
  foreach ($file in $checks.Keys) {
    $src = Get-Content -LiteralPath "$ets/$file" -Raw
    foreach ($symbol in $checks[$file]) {
      if (!$src.Contains($symbol)) { throw "Missing system API $symbol in $file. Public project unchanged." }
    }
  }
}
# Always work in a new location, without signing material, caches or vendor dependencies.
$out = Join-Path $root ('build/system-' + [guid]::NewGuid().ToString('N').Substring(0,8))
New-Item -Path "$out/entry" -ItemType Directory -Force | Out-Null
foreach ($item in 'AppScope','hvigor','hvigorfile.ts','oh-package.json5','build-profile.json5','code-linter.json5',
    'oh-package-lock.json5','entry/oh-package-lock.json5','entry/src','entry/build-profile.json5','entry/hvigorfile.ts','entry/oh-package.json5','entry/obfuscation-rules.txt') {
  Copy-Item -LiteralPath "$root/$item" -Destination "$out/$item" -Recurse
}
$main = "$out/entry/src/main"
Copy-Item "$PSScriptRoot/*.ets" -Destination "$main/ets/agent" -Force
Copy-Item "$PSScriptRoot/sky_access.json" -Destination "$main/resources/base/profile/"
$module = Get-Content "$main/module.json5" -Raw | ConvertFrom-Json
$module.module.requestPermissions += [pscustomobject]@{name='ohos.permission.ACCESSIBILITY_EXTENSION_ABILITY'}
$module.module.extensionAbilities += [pscustomobject]@{
  name='SkyExtension'; type='accessibility'; srcEntry='./ets/agent/SkyExtension.ets'
  exported=$true; metadata=@(@{name='ohos.accessibleability';resource='$profile:sky_access'})
}
$module | ConvertTo-Json -Depth 32 | Set-Content "$main/module.json5" -Encoding utf8NoBOM
Write-Output $out
if ($SourcesOnly) { return }
$old = $env:DEVECO_SDK_HOME
$oldPath = $env:Path
$oldJava = $env:JAVA_HOME
Push-Location $out
try {
  if (Test-Path -LiteralPath "$StudioHome\tools\hvigor\bin\hvigorw.bat") {
    $env:Path = "$StudioHome\tools\hvigor\bin;$StudioHome\tools\ohpm\bin;$StudioHome\tools\node;$oldPath"
    $env:JAVA_HOME = "$StudioHome\jbr"
  }
  $env:DEVECO_SDK_HOME = $SdkHome
  ohpm.bat install
  if ($LASTEXITCODE) { throw 'ohpm failed' }
  hvigorw.bat --mode module -p module=entry@default -p product=default assembleHap --no-daemon
  if ($LASTEXITCODE) { throw 'System build failed' }
} finally {
  Pop-Location
  $env:DEVECO_SDK_HOME = $old
  $env:JAVA_HOME = $oldJava
  $env:Path = $oldPath
}


