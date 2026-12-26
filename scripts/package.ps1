param([Parameter(Mandatory)][string]$Version,[string]$OutDir="dist/v$Version",[string]$Files="build",[string]$Notes="PATCHNOTES.md")
$ErrorActionPreference='Stop'
if($Version -notmatch '^\d+\.\d+\.\d+$'){throw 'Invalid version'}
New-Item -ItemType Directory -Force $OutDir|Out-Null
$out=(Resolve-Path $OutDir).Path
$zip='AFK-Adventures-win-x64.zip'
$launcher='AFK-Launcher-win-x64.zip'
Copy-Item "Meme_Ghetto_AFK_Adventures_$($Version)_Windows_x64.zip" "$out/$zip"
$nuget=if($env:NUGET_PACKAGES){$env:NUGET_PACKAGES}else{Join-Path $HOME '.nuget/packages'}
$pkgs=(Get-Content launcher/obj/project.assets.json -Raw|ConvertFrom-Json -AsHashtable).project.frameworks.Values.downloadDependencies
foreach($id in 'Microsoft.NETCore.App.Runtime.win-x64','Microsoft.WindowsDesktop.App.Runtime.win-x64'){
 $dep=$pkgs|Where-Object {$_.name -eq $id}|Select-Object -First 1
 $pkg=if($dep){"$id/"+$dep.version.Split(',')[0].TrimStart('[')}
 if(!$pkg){throw "Missing $id"}
 $src=Join-Path $nuget $pkg
 Copy-Item (Get-ChildItem "$src/LICENSE*" -File|Select-Object -First 1).FullName "build/launcher/$id.txt"
 if($id -like '*NETCore*'){Copy-Item "$src/THIRD-PARTY-NOTICES.TXT" build/launcher}
}
tar.exe -acf "$out/$launcher" -C build/launcher AFK-Launcher.exe Microsoft.NETCore.App.Runtime.win-x64.txt Microsoft.WindowsDesktop.App.Runtime.win-x64.txt THIRD-PARTY-NOTICES.TXT
if($LASTEXITCODE){throw 'ZIP failed'}
function Get-Asset([string]$Path) {
 $f=Get-Item -LiteralPath $Path
 @{name=$f.Name;size=$f.Length;sha256=(Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash}
}
$entries=foreach($name in 'AFK.exe','AFK.pck','mga_guard.dll','README.txt','Godot.txt','OFL.txt'){Get-Asset "$Files/$name"}
$lv=([xml](Get-Content launcher/Launcher.csproj -Raw)).Project.PropertyGroup.Version
$m=[ordered]@{
 schema_version=1; game_version=$Version; launcher_version=$lv; min_launcher_version='1.0.0';release_tag="v$Version";platform='win-x64';entrypoint='AFK.exe';save_schema=1;profile_format=2
 notes=(Get-Content $Notes -Raw).Trim();game=(Get-Asset "$out/$zip");launcher=(Get-Asset "$out/$launcher"); files=$entries
}
$bytes=[Text.Encoding]::UTF8.GetBytes(($m|ConvertTo-Json -Depth 6))
$s=& "$PSScriptRoot/key.ps1"
try {
 $sig=$s.SignData($bytes,[Security.Cryptography.HashAlgorithmName]::SHA256,[Security.Cryptography.DSASignatureFormat]::IeeeP1363FixedFieldConcatenation)
 if(!$s.VerifyData($bytes,$sig,[Security.Cryptography.HashAlgorithmName]::SHA256)){throw 'Invalid signature'}
 [IO.File]::WriteAllBytes("$out/manifest.json",$bytes)
 [IO.File]::WriteAllBytes("$out/manifest.sig",$sig)
}finally{$s.Dispose()}
Get-ChildItem $out -File|Get-FileHash|Select-Object Hash,@{n='Asset';e={Split-Path $_.Path -Leaf}}

