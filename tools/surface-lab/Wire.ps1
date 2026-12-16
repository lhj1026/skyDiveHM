# Internal step for the disposable project created by Stage.ps1.
param([Parameter(Mandatory)][string]$Project,[Parameter(Mandatory)][string]$Artifacts)
$ErrorActionPreference='Stop'
$entry=Join-Path $Project entry
$main=Join-Path $entry 'src/main'
$lab=Join-Path $main 'ets/lab'
$libs=Join-Path $entry 'libs'
New-Item -ItemType Directory -Path $lab,$libs -Force | Out-Null
Copy-Item "$PSScriptRoot/*.ets" $lab -Force
Copy-Item "$PSScriptRoot/lab.cmake","$PSScriptRoot/Provider.cpp" "$main/cpp" -Force
Copy-Item "$Artifacts/rn/bundle.harmony.js" "$main/resources/rawfile/" -Force
Copy-Item "$Artifacts/rn/node_modules/@react-native-oh/react-native-harmony/react_native_openharmony_release.har" "$libs/rnoh.har" -Force
$flutter="$Artifacts/sky_card/build/ohos/har/release"
$deps=@{
  '@ohos/flutter_ohos'='flutter_embedding_release.har'
  'flutter_native_arm64_v8a'='arm64_v8a_release.har'
  '@ohos/flutter_module'='flutter_module.har'
}
$package=Get-Content "$entry/oh-package.json5" -Raw | ConvertFrom-Json -AsHashtable
$root=Get-Content "$Project/oh-package.json5" -Raw | ConvertFrom-Json -AsHashtable
$root.overrides=@{}
foreach($key in $deps.Keys) {
  $file=$deps[$key]
  Copy-Item "$flutter/$file" $libs -Force
  $root.overrides[$key]="file:./entry/libs/$file"
  $package.dependencies[$key]="file:./libs/$file"
}
$package.dependencies['@rnoh/react-native-openharmony']='file:./libs/rnoh.har'
$root | ConvertTo-Json -Depth 20 | Set-Content "$Project/oh-package.json5" -Encoding utf8NoBOM
$package | ConvertTo-Json -Depth 20 | Set-Content "$entry/oh-package.json5" -Encoding utf8NoBOM
$profile=Get-Content "$entry/build-profile.json5" -Raw | ConvertFrom-Json -AsHashtable
$profile.buildOption.externalNativeOptions.abiFilters=@('arm64-v8a')
$profile | ConvertTo-Json -Depth 20 | Set-Content "$entry/build-profile.json5" -Encoding utf8NoBOM
$m=Get-Content "$main/module.json5" -Raw | ConvertFrom-Json -AsHashtable
$p=Get-Content "$main/resources/base/profile/main_pages.json" -Raw | ConvertFrom-Json -AsHashtable
foreach ($kind in 'Rn','Flutter') {
  $name=$kind+'LabAbility'
  if ($name -notin $m.module.abilities.name) {
    $m.module.abilities+=@{name=$name;srcEntry="./ets/lab/$name.ets";exported=$false;startWindowIcon='$media:startIcon';startWindowBackground='$color:start_window_background'}
    $p.src+='lab/'+$kind+'Card'
  }
}
$m|ConvertTo-Json -Depth 20|Set-Content "$main/module.json5" -Encoding utf8NoBOM
$p|ConvertTo-Json -Depth 20|Set-Content "$main/resources/base/profile/main_pages.json" -Encoding utf8NoBOM
if (!(Select-String -Path "$main/cpp/CMakeLists.txt" -SimpleMatch 'include(lab.cmake)')) {
  Add-Content "$main/cpp/CMakeLists.txt" "`ninclude(lab.cmake)"
}
