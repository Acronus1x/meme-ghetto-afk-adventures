#requires -Version 7.2
param([Parameter(Mandatory)][string]$Version,[ValidateSet('DryRun','Draft','Publish')][string]$Mode='DryRun',[string]$Previous,[string]$Approve)
$ErrorActionPreference='Stop'
Set-Location "$PSScriptRoot/.."
$repo='Acronus1x/meme-ghetto-afk-adventures'
$tag="v$Version"
$project=Get-Content game/project.godot -Raw
if($Version -cne ([regex]::Match($project,'config/version="(\d+\.\d+\.\d+)"')).Groups[1].Value -or !$Version){throw 'Version must match project.godot'}
$dir="dist/$tag"
$files='AFK-Adventures-win-x64.zip','AFK-Launcher-win-x64.zip','manifest.json','manifest.sig'
function Assert-Result {if($LASTEXITCODE -ne 0){throw "Command failed $LASTEXITCODE"}}
function Get-Checks([string]$At){foreach($n in $files){(Get-FileHash "$At/$n" -Algorithm SHA256).Hash}}
if($Mode -eq 'DryRun'){
 New-Item -ItemType Directory -Force qa|Out-Null
 & ./build.ps1
 Assert-Result
 dotnet publish launcher -c Release -o build/launcher
 Assert-Result
 & ./scripts/package.ps1 -Version $Version
 $engine='./tools/Godot_v4.4.1-stable_win64_console.exe'
 $original=$env:APPDATA
 try{
  $env:APPDATA="$PWD\qa\build-$([guid]::NewGuid().ToString('N'))"
  New-Item -ItemType Directory -Path $env:APPDATA|Out-Null
  foreach($script in 'storage_test','check','test'){
   $report=& $engine --headless --path game --quit-after 10 --script "res://$script.gd" 2>&1
   Assert-Result
   $report
   if($report -match 'ERROR|^miss '){throw "Test failed $script"}
  }
 }finally{$env:APPDATA=$original}
 $set=@($dir)
 if($Previous){$set+=$Previous}
 dotnet run --project tests -- @set
 Assert-Result
 $head=git rev-parse HEAD
 Assert-Result
 $receipt=@{commit=$head;hashes=@(Get-Checks $dir);tag=$tag;notes=(Get-FileHash PATCHNOTES.md).Hash}
 $receipt|ConvertTo-Json|Set-Content "qa/$tag.checked.json"
 Write-Host "Local verification complete. No upload."
 return
}
if($Approve -cne "$Mode-$tag"){throw 'Explicit approval required'}
$ok=Get-Content "qa/$tag.checked.json" -Raw|ConvertFrom-Json
if($ok.tag -cne $tag -or (git rev-parse HEAD) -cne $ok.commit -or (git status --porcelain) -or $ok.notes -ne (Get-FileHash PATCHNOTES.md).Hash){throw 'Unverified source. Commit and repeat DryRun.'}
if((@(Get-Checks $dir) -join ',') -ne ($ok.hashes -join ',')){throw 'Release assets changed'}
$gh=(Get-Command gh -ErrorAction SilentlyContinue).Source
if(!$gh){$gh="$env:ProgramFiles\GitHub CLI\gh.exe"}
if((& $gh api user --jq .login) -cne 'Acronus1x'){throw 'Incorrect account'}
$remote=& $gh repo view $repo --json nameWithOwner,visibility --jq '.nameWithOwner+" "+.visibility'
if($remote -cne "$repo PUBLIC"){throw 'Repository not verified'}
$sha=& $gh api "repos/$repo/commits/main" --jq .sha
if($sha -cne $ok.commit){throw 'Push the reviewed commit to main first'}
if($Mode -eq 'Draft'){
 $tags=& $gh api "repos/$repo/git/matching-refs/tags/$tag" --jq '.[].ref'
 Assert-Result
 if($tags -contains "refs/tags/$tag"){throw 'Tag exists'}
 $drafts=& $gh release list -R $repo --limit 100 --json tagName --jq '.[].tagName'
 Assert-Result
 if($drafts -contains $tag){throw 'Release exists'}
 $latest=& $gh release list -R $repo --limit 1 --exclude-drafts --exclude-pre-releases --json tagName --jq '.[].tagName'
 Assert-Result
 if($latest -and [version]$latest.TrimStart('v') -ge [version]$Version){throw 'Choose a higher version'}
 $assets=$files|ForEach-Object {"$dir/$_"}
 & $gh release create $tag -R $repo --draft --target $ok.commit --title "AFK Adventures $tag" --notes-file PATCHNOTES.md @assets
 Assert-Result
 return
}
$r=& $gh release view $tag -R $repo --json isDraft,assets,targetCommitish,isPrerelease|ConvertFrom-Json
if(!$r.isDraft -or $r.isPrerelease -or $r.targetCommitish -cne $ok.commit -or $r.assets.Count -ne 4){throw 'Unexpected draft'}
$temp="qa/verify-$([guid]::NewGuid().ToString('N'))"
foreach($n in $files){
 & $gh release download $tag -R $repo --dir $temp --pattern $n
 Assert-Result
}
if((@(Get-Checks $temp) -join ',') -ne ($ok.hashes -join ',')){throw 'Remote assets changed'}
$tags=& $gh api "repos/$repo/git/matching-refs/tags/$tag" --jq '.[].ref'
Assert-Result
if($tags -contains "refs/tags/$tag"){throw 'Tag already exists'}
& $gh release edit $tag -R $repo --draft=false --latest
Assert-Result
