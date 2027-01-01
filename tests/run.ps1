# Test bench. Run with the 32-bit PowerShell:
#   C:\Windows\SysWOW64\WindowsPowerShell\v1.0\powershell.exe -ExecutionPolicy Bypass -File tests\run.ps1
param([string]$Work = "$env:TEMP\igr-tests", [string]$Lang='EN_US', [int]$X=5120, [int]$Y=1440, [int]$CropX=900, [string]$Only='*', [switch]$NoPictures, [ValidateSet('','vp','bare')][string]$Profile='')
# Profiles: vp = only the functions of Vox Populi 5.5.1 (vox_populi_methods.txt, from its source), bare = a game
# where mods have removed or renamed things that are easily taken for granted
$ErrorActionPreference='Stop'
. "$PSScriptRoot\find-game.ps1"
$user=Join-Path ([Environment]::GetFolderPath('MyDocuments')) "My Games\Sid Meier's Civilization 5\cache"
Add-Type -Path "$PSScriptRoot\Host.cs" -ReferencedAssemblies System.Drawing
[LuaHost]::Init($game)
New-Item -ItemType Directory -Force $Work | Out-Null
if(-not (Test-Path "$Work\db.lua")){ [Sql]::Dump("$user\Civ5DebugDatabase.db","$Work\db.lua",'%') }
if(-not (Test-Path "$Work\text-all.lua")){ [Sql]::Dump("$user\Localization-Merged.db","$Work\text-all.lua",'LocalizedText') }
Copy-Item "$Work\text-all.lua" "$Work\text.lua" -Force
$mod=(Get-ChildItem "$PSScriptRoot\..\build" -Directory | Select-Object -First 1).FullName
$map=[ordered]@{}
foreach($d in "$game\Assets\UI","$game\Assets\Gameplay\Lua","$game\Assets\DLC\Expansion\UI","$game\Assets\DLC\Expansion2\UI",$mod){ foreach($f in Get-ChildItem $d -Recurse -Filter *.lua){ $map[$f.Name.ToLower()]=$f.FullName } }
[IO.File]::WriteAllLines("$Work\lua_files.txt", @($map.Keys | % { "$_|$($map[$_])" }))
Get-ChildItem $Work -Filter *.draw | Remove-Item
$e=[LuaHost]::Run("$PSScriptRoot\harness.lua",@('MOD','GAME','WORK','TESTS','LANG','SCREENX','SCREENY','PROFILE'),@($mod,$game,$Work,$PSScriptRoot,$Lang,"$X","$Y",$Profile))
if($e){"HARNESS: $e"}
if(Test-Path "$Work\log.txt"){ Get-Content "$Work\log.txt" -Encoding utf8 }
if(-not $NoPictures){
 # The last one wins, so the newest expansion comes after the base game
 foreach($f in @(Get-ChildItem "$game\Resource\DX9" -Filter *Textures.fpk | % FullName) + @('UITextures','Expansion1UITextures','Expansion2UITextures','Upgrade1Textures' | % { "$game\Resource\DX9\$_.fpk" }) + @(Get-ChildItem "$game\Assets\DLC" -Recurse -Filter *.fpk | % FullName)){ [Art]::AddArchive($f) }
 [Art]::AddFolder("$game\Assets"); [Art]::AddFolder("$mod\Art")
 foreach($d in Get-ChildItem $Work -Filter *.draw | ? { $_.BaseName -like $Only }){ [Art]::Draw($d.FullName,"$Work\$($d.BaseName).png",$CropX,$Y) }
 "missing art: " + ([Art]::Missing -join ', ')
}
