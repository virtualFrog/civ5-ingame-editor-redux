# Sets $game to the folder of Civilization V: the variable CIV5_PATH if it is set, else where Steam installed it
$game = $env:CIV5_PATH
if (-not $game) {
	$game = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\Steam App 8930', 'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\Steam App 8930' |
		ForEach-Object { (Get-ItemProperty $_ -ErrorAction SilentlyContinue).InstallLocation } | Where-Object { $_ } | Select-Object -First 1
}
if (-not $game -or -not (Test-Path -LiteralPath $game)) { throw 'Civilization V was not found. Set the environment variable CIV5_PATH to its folder.' }
