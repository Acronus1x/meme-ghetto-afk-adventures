param([string]$Release="qa/lock/release")
$ErrorActionPreference="Stop"
$admin=([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
if($admin){throw "Non-elevated token required"}
$exe=(Resolve-Path "$Release/AFK.exe").Path
$base=Join-Path $PWD ("qa\lock\Проверка "+[guid]::NewGuid().ToString("N"))
$env:USERPROFILE=$base
$env:APPDATA="$base\AppData\Roaming"
$env:LOCALAPPDATA="$base\AppData\Local"
New-Item -ItemType Directory -Path $env:APPDATA,$env:LOCALAPPDATA|Out-Null
$dir="$env:APPDATA\MemeGhettoAFKAdventures"
"Elevated=$admin. Before start exists=$(Test-Path $dir) $dir"
function Start-GuardTest([string]$name,[string]$opt){
 $p=Start-Process -FilePath $exe -WorkingDirectory (Split-Path $exe) -WindowStyle Hidden -ArgumentList ($opt+' --log-file "'+$base+'\'+$name+'.log"') -PassThru
 return $p
}
function Test-GuardExit($p,[string]$name,[int]$code){
 if(!$p.WaitForExit(14000)){ $p.Kill(); throw "Timeout $name" }
 $log=Get-Content "$base\$name.log" -Raw
 "$name exit=$($p.ExitCode) $log"
 if($p.ExitCode -ne $code -or ($code -eq 0 -and $log -notmatch 'AFK_READY') -or ($code -ne 0 -and $log -match 'AFK_READY')){throw "Failed $name"}
}
$p=Start-GuardTest first '--quit-after 900'
try {
 for($i=0;$i -lt 100;$i++){
  if($p.HasExited){break}
  if((Test-Path "$base\first.log") -and (Select-String 'AFK_READY' "$base\first.log" -Quiet)){break}
  Start-Sleep -Milliseconds 100
 }
 Get-Content "$base\first.log"
 if(!(Test-Path "$dir\profiles") -or $p.HasExited){throw "No first launch"}
 if((Get-ChildItem "$dir\profiles" -Force).Count){throw "Unexpected saves"}
 Test-GuardExit (Start-GuardTest second '--headless --quit-after 30') second 2
 if($p.HasExited){throw "First unexpectedly closed"}
 $p.Kill()
 $p.WaitForExit()
 "Forced termination of first PID $($p.Id)"
}finally{if(!$p.HasExited){$p.Kill();$p.WaitForExit()}}
Set-Content "$dir\instance.lock" "stale PID 12345"
Test-GuardExit (Start-GuardTest recovered '--quit-after 90') recovered 0
Test-GuardExit (Start-GuardTest cleanExit '--quit-after 90') cleanExit 0
if((Get-Content "$dir\instance.lock") -ne "stale PID 12345"){throw "stale lock modified"}
$lock=Get-Item "$dir\instance.lock"
$lock.IsReadOnly=$true
try{Test-GuardExit (Start-GuardTest denied '--headless --quit-after 20') denied 3}finally{$lock.IsReadOnly=$false}
"PASS"
