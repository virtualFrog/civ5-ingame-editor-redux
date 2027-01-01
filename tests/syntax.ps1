# Compiles every Lua file with the game's Lua library. Run with the 32-bit PowerShell.
$ErrorActionPreference='Stop'
. "$PSScriptRoot\find-game.ps1"
Add-Type -Path "$PSScriptRoot\Host.cs" -ReferencedAssemblies System.Drawing
[LuaHost]::Init($game)
$n=0;$bad=0
foreach($f in Get-ChildItem "$PSScriptRoot\..\mod" -Recurse -Filter *.lua){ $n++; $m=[LuaHost]::Check($f.FullName); if($m){$bad++; $m} }
"$n files, $bad with syntax errors"
