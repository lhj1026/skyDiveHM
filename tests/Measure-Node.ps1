param([int]$rounds=5,[string]$out='build/node-device.json',[string]$h='D:\Huawei\DevEcoStudio\sdk\default\openharmony\toolchains\hdc.exe')
$ErrorActionPreference='Stop'
$app='com.example.skydivehm';function Get-NodeList { $info=& $h shell "uitest dumpLayout -b $app -p /data/local/tmp/sky-probe-26.json"; if(!($info -match 'saved to:')){throw $info}; $t=(& $h shell 'cat /data/local/tmp/sky-probe-26.json') -join ''; $j=$t|ConvertFrom-Json -AsHashtable;function Read-Node($n){$n.attributes;foreach($child in $n.children){Read-Node $child}};Read-Node $j }
function Invoke-AppNode($ns,$id){$matchesFound=@($ns|Where-Object {($_.id -eq $id -or $_.text -eq $id) -and $_.enabled -eq 'true' -and $_.clickable -eq 'true'});if($matchesFound.Count -ne 1){throw 'ambiguous or unavailable'};$xy=[regex]::Matches($matchesFound[0].bounds,'\d+');$x=[int](([int]$xy[0].Value+[int]$xy[2].Value)/2);$y=[int](([int]$xy[1].Value+[int]$xy[3].Value)/2); $wm=(& $h shell 'hidumper -s WindowManagerService -a -a') -join "`n";$proc=(& $h shell "pidof $app").Trim();$win=[regex]::Match($wm,"(?m)^\S+\s+0\s+$proc\s+(\d+)\s").Groups[1].Value; if(!$win -or $wm -notmatch "Focus window: $win\b"){throw 'focus changed'}; & $h shell "uitest uiInput click $x $y"}

$processId=(& $h shell "pidof $app").Trim()
if($processId -notmatch '^\d+$'){throw 'app not active'}
$rows=@()
for($k=0;$k -lt $rounds;$k++){
  $ns=Get-NodeList
  if($ns.id -notcontains 'quick-run' -or $ns.text -notcontains '雪山环线'){throw '请切换到应用内演示并选择雪山环线'}
  Invoke-AppNode $ns '重置列表'
  $ns=Get-NodeList
  if($ns.text -notcontains '从列表中找到路线并收藏'){throw '重置失败'}
  Invoke-AppNode $ns 'quick-run'
  $ns=Get-NodeList
  if($ns.text -notcontains '已验证 · 雪山环线'){throw '未验证'}
  $line=(& $h shell "hilog -x -P $processId | grep SkyNodeTrace"|Select-Object -Last 1)
  if($line -notmatch 'SkyNodeTrace (quick-\d+-11-) start=([\d.]+) (\[.*\])'){throw 'trace unavailable'}
  $name=$Matches[1];$start=[double]$Matches[2];$samples=$Matches[3]|ConvertFrom-Json
  if($rows.id -contains $name){throw 'stale trace'}
  $save=$samples[1]
  $row=[pscustomobject]@{id=$name;readyToEffectMs=[math]::Round(($save.effect-$save.ready),4);leadToWillDrawMs=if($save.draw -ge 0){[math]::Round(($save.draw-$save.effect),4)}else{$null};totalToProofMs=[math]::Round(($save.proof-$start),4);start=$start;samples=$samples}
  $rows+=$row
  $row |Select-Object id,readyToEffectMs,leadToWillDrawMs,totalToProofMs
  ConvertTo-Json -InputObject $rows -Depth 5|Set-Content $out -Encoding utf8NoBOM
}
