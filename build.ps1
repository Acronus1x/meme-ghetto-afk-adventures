$ErrorActionPreference='Stop'
Set-Location $PSScriptRoot
$ver=([regex]::Match((Get-Content game/project.godot -Raw),'config/version="(\d+\.\d+\.\d+)"')).Groups[1].Value
if(!$ver){throw 'Version missing'}
$engine='./tools/Godot_v4.4.1-stable_win64_console.exe'
New-Item -ItemType Directory -Force build | Out-Null
function Invoke-GameBuildStep {
  & $engine --headless --path game @args
  if ($LASTEXITCODE -ne 0) {throw 'Godot build failed'}
}
& ./native/build.cmd
if ($LASTEXITCODE -ne 0) {throw 'Native guard build failed'}
Invoke-GameBuildStep --editor --import --quit
Invoke-GameBuildStep --script res://licenses.gd
Invoke-GameBuildStep --export-release Windows ../build/AFK.exe
Copy-Item game/OFL.txt build
(Get-Content README.txt -Raw) -replace 'ADVENTURES   •   \d+\.\d+\.\d+',("ADVENTURES   •   "+$ver) | Set-Content build/README.txt -Encoding utf8
tar.exe -acf Meme_Ghetto_AFK_Adventures_${ver}_Windows_x64.zip -C build AFK.exe AFK.pck mga_guard.dll README.txt Godot.txt OFL.txt
if ($LASTEXITCODE -ne 0) { throw 'ZIP failed' }
