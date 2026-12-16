param([switch]$Live,[switch]$Mic,[switch]$OnDemand,[ValidateRange(3,30)][int]$Seconds=10)
$ErrorActionPreference="Stop"
Set-Location $PSScriptRoot
if($Live -and !$env:OPENAI_API_KEY){
    $env:OPENAI_API_KEY=[Environment]::GetEnvironmentVariable("OPENAI_API_KEY","User")
    if(!$env:OPENAI_API_KEY){$env:OPENAI_API_KEY=[Environment]::GetEnvironmentVariable("OPENAI_API_KEY","Machine")}
}
$speech=(Get-ChildItem "$env:windir\Microsoft.NET\assembly\GAC_MSIL\System.Speech" -Recurse -Filter System.Speech.dll | Select-Object -First 1).FullName
& "$env:windir\Microsoft.NET\Framework64\v4.0.30319\csc.exe" /nologo /platform:x64 "/reference:$speech" Source.cs
if($LASTEXITCODE){exit $LASTEXITCODE}
node bench.mjs $(if($Live){"live"}else{"local"}) $(if($Mic){"mic"}else{"speech"}) $Seconds $(if($OnDemand){"demand"}else{"all"})
exit $LASTEXITCODE
