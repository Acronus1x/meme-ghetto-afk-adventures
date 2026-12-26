$ErrorActionPreference='Stop'
Set-Location $PSScriptRoot
$ver=([regex]::Match((Get-Content game/project.godot -Raw),'config/version="(\d+\.\d+\.\d+)"')).Groups[1].Value
if(!$ver){throw 'Version missing'}
$editor=Join-Path $PWD 'build/editor'
New-Item -ItemType Directory -Force $editor | Out-Null
# Keep editor settings, import cache metadata and safe saves local to this build.
foreach($binary in 'Godot_v4.4.1-stable_win64.exe','Godot_v4.4.1-stable_win64_console.exe'){
  $source=Join-Path $PWD "tools/$binary"
  $target=Join-Path $editor $binary
  if(!(Test-Path -LiteralPath $target) -or (Get-FileHash $target).Hash -ne (Get-FileHash $source).Hash){
    Copy-Item -LiteralPath $source -Destination $target
  }
}
New-Item -ItemType File -Force "$editor/_sc_" | Out-Null
$engine=Join-Path $editor 'Godot_v4.4.1-stable_win64_console.exe'
function Invoke-GameBuildStep {
  $log=& $engine --headless --path game @args 2>&1
  $log
  if ($LASTEXITCODE -ne 0 -or $log -match 'ERROR:|Safe save failed') {throw 'Godot build failed'}
}
& ./native/build.cmd
if ($LASTEXITCODE -ne 0) {throw 'Native guard build failed'}
Invoke-GameBuildStep --editor --import --quit
Invoke-GameBuildStep --script res://licenses.gd
Invoke-GameBuildStep --export-release Windows ../build/AFK.exe
& ./scripts/icon.ps1
Copy-Item game/OFL.txt build
(Get-Content README.txt -Raw) -replace 'ADVENTURES   •   \d+\.\d+\.\d+',("ADVENTURES   •   "+$ver) | Set-Content build/README.txt -Encoding utf8
tar.exe -acf Meme_Ghetto_AFK_Adventures_${ver}_Windows_x64.zip -C build AFK.exe AFK.pck mga_guard.dll README.txt Godot.txt OFL.txt
if ($LASTEXITCODE -ne 0) { throw 'ZIP failed' }
