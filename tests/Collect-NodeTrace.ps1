param([string]$h='D:\Huawei\DevEcoStudio\sdk\default\openharmony\toolchains\hdc.exe')
$ErrorActionPreference='Stop'
$last=(& $h shell 'hilog -x -T JSAPP | grep SkyNodeTiming'|Where-Object {$_ -match 'com.example.skydivehm/JSAPP: SkyNodeTiming 4 '}|Select-Object -Last 1)
if($last -notmatch '^\S+\s+\S+\s+(\d+)\s+'){throw 'Missing completed five-round NodeTiming log'}
$testPid=$Matches[1]
$rows=@(& $h shell "hilog -x -P $testPid | grep SkyNodeTrace" |ForEach-Object {
  if($_ -match 'SkyNodeTrace (quick-\d+-11-) start=([\d.]+) (\[.*\])'){
    [pscustomobject]@{id=$Matches[1];start=[double]$Matches[2];samples=($Matches[3]|ConvertFrom-Json)}
  }
}|Select-Object -Last 5)
if($rows.Count -ne 5){throw 'Missing SkyNodeTrace samples'}
ConvertTo-Json -InputObject $rows -Depth 5|Set-Content build/phone-node-uitest.json -Encoding utf8NoBOM
