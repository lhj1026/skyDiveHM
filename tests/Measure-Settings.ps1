param([string]$h='D:\Huawei\DevEcoStudio\sdk\default\openharmony\toolchains\hdc.exe')
$ErrorActionPreference='Stop'
$settingsPid=(& $h shell 'pidof com.huawei.hmos.settings').Trim()
if($settingsPid -notmatch '^\d+$'){throw '请先启动设置'}
function Latest-Times { & $h shell 'hilog -x -T JSAPP | grep SkyPhoneTiming'|Where-Object {$_ -match 'com.example.skydivehm/JSAPP: SkyPhoneTiming'}|Select-Object -Last 3 }
$before=Latest-Times
$begin=& $h shell 'hitrace --trace_begin --trace_clock mono -b 65536 ace graphic'
if(!($begin -match 'OpenRecording done')){throw ($begin -join ' ')}
try {
  $run=& $h shell 'aa test -b com.example.skydivehm -m entry_test -s unittest OpenHarmonyTestRunner -s class PhoneNavigation#openDisplayPage -s timeout 15000'
} finally {
  $filter="hitrace --trace_finish | grep -E 'tracing_mark_write: (B\|$settingsPid\|H:(DispatchTouchEvent|NavDestination Page|FlushLayoutTask|UIVsyncTask|OnVsyncEvent|OnLayoutFinish \[NavDestination|ReceiveVsync)|B\|[0-9]+\|H:(PresentFence_0 |Waiting for PresentFence_0 |.*FenceSignaled))'"
  $trace=& $h shell $filter
}
$run|Select-Object -Last 10
if(!($run -match 'Pass: 1')){throw ($run -match 'stream=Error|stack=')}
$trace|Where-Object {$_ -match 'tracing_mark_write:'}|Set-Content build/settings-frames.log
$logs=Latest-Times
if($logs.Count -ne 3 -or $logs[0] -in $before){throw '缺少新时间记录'}
$rows=foreach($line in $logs){
  $v=($line -split 'SkyPhoneTiming ')[-1].Trim().Split(',') |ForEach-Object {[double]$_}
  [pscustomobject]@{pass=$v[0];queryMs=$v[2]-$v[1];clickMs=$v[3]-$v[2];proofAfterClickMs=$v[4]-$v[2];backAfterClickMs=$v[5]-$v[2];homeAfterBackMs=$v[6]-$v[5];times=$v}
}
ConvertTo-Json -InputObject $rows -Depth 4|Set-Content build/phone-timing.json
$rows|Format-Table pass,queryMs,clickMs,proofAfterClickMs,backAfterClickMs,homeAfterBackMs

