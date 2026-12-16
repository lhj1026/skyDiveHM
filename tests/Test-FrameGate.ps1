param([string]$SdkHome = $env:DEVECO_SDK_HOME)
$ErrorActionPreference = 'Stop'
$bin = Join-Path $SdkHome 'default/openharmony/native/llvm/bin'
$out = Join-Path (Split-Path $PSScriptRoot) 'build'
New-Item -Path $out -ItemType Directory -Force | Out-Null
& "$bin/clang++.exe" --target=x86_64-pc-windows-msvc -O2 -c "$PSScriptRoot/gate.cpp" -o "$out/gate.obj"
if ($LASTEXITCODE) { throw 'compile failed' }
$dll = Join-Path $out 'gate.dll'
& "$bin/lld-link.exe" /dll /noentry /nodefaultlib "/out:$dll" "$out/gate.obj"
if ($LASTEXITCODE) { throw 'link failed' }
Add-Type -TypeDefinition @"
using System.Runtime.InteropServices;
public class GateTest {
 [DllImport(@"$dll")] public static extern int replay(int scenario,int frames);
}
"@
foreach ($n in 0..5) {
  $count=[GateTest]::replay($n,300)
  if ($count -ne @(1,19,11,1,11,0)[$n]) {throw "unexpected count $count for trace $n"}
  $sw=[Diagnostics.Stopwatch]::StartNew()
  $total=[GateTest]::replay($n,1000000)
  $sw.Stop()
  "$n = $count / 300, $($sw.Elapsed.TotalMilliseconds) ms per million decisions, $total selected"
}
