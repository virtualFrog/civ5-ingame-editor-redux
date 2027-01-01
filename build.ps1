# Builds the mod from mod\ and installs it next to the other mods.
#   .\build.ps1            build into build\ only
#   .\build.ps1 -Install   build and copy to the game's MODS folder
#   .\build.ps1 -Package   build and zip it in dist\ for a release
param([switch]$Install, [switch]$Package)
$ErrorActionPreference = 'Stop'

$name    = 'Ingame Editor Redux'
$version = 3		# raise it with every release: the game shows it in the mods menu
$id      = 'b7d0c3a4-6e52-4f0b-9c1e-2f8a51d7e364'

$source = Join-Path $PSScriptRoot 'mod'
$folder = "$name (v $version)"
$target = Join-Path $PSScriptRoot "build\$folder"
Get-ChildItem (Join-Path $PSScriptRoot "build") -Directory -Filter "$name (v *)" -ErrorAction SilentlyContinue | Remove-Item -Recurse -Force
New-Item -ItemType Directory -Force $target | Out-Null
$utf8 = [Text.UTF8Encoding]::new($false)

# New texts, one line each: key | English | German
$strings = foreach ($line in [IO.File]::ReadAllLines("$source\Localization\strings.txt")) {
	$line = $line.Replace('{VERSION}', "$version")
	if ($line -and -not $line.StartsWith('#')) {
		$parts = $line.Split('|')
		if ($parts.Count -ne 3) { throw "strings.txt needs three parts: $line" }
		[pscustomobject]@{ Key = "TXT_KEY_IGR_$($parts[0])"; English = $parts[1]; German = $parts[2] }
	}
}

$englishRows = [regex]::Matches([IO.File]::ReadAllText("$source\Localization\IGR_EN_US.xml"), '(?s)<Row Tag="([^"]+)">.*?</Row>')
$instances = [IO.File]::ReadAllText("$source\UI\_instances.inc.xml")
$scroll    = [IO.File]::ReadAllText("$source\UI\_scroll.inc.xml")
$scrollEnd = [IO.File]::ReadAllText("$source\UI\_scrollend.inc.xml")

foreach ($file in Get-ChildItem $source -Recurse -File) {
	$relative = $file.FullName.Substring($source.Length + 1)
	if ($file.Name -like '_*' -or $file.Name -eq 'strings.txt') { continue }
	$output = Join-Path $target $relative
	New-Item -ItemType Directory -Force (Split-Path $output) | Out-Null

	if ($file.Extension -notin '.xml', '.lua') { Copy-Item -LiteralPath $file.FullName $output; continue }
	$text = [IO.File]::ReadAllText($file.FullName)
	if ($file.Extension -eq '.xml') {
		$text = $text.Replace('<!--@INSTANCES-->', $instances).Replace('<!--@SCROLL-->', $scroll).Replace('<!--@SCROLLEND-->', $scrollEnd)
		if ($relative -like 'Localization\*') {
			# Texts that a translation lacks are taken from English
			$has = [Collections.Generic.HashSet[string]]::new([string[]]([regex]::Matches($text, '<Row Tag="([^"]+)"') | ForEach-Object { $_.Groups[1].Value }))
			$fill = $englishRows | Where-Object { -not $has.Contains($_.Groups[1].Value) } | ForEach-Object { "`t`t" + $_.Value }
			$rows = foreach ($s in $strings) {
				$value = if ($file.Name -eq 'IGR_DE_DE.xml') { $s.German } else { $s.English }
				"`t`t<Row Tag=`"$($s.Key)`">`n`t`t`t<Text>$([Security.SecurityElement]::Escape($value))</Text>`n`t`t</Row>"
			}
			$end = $text.IndexOf('</Language_')
			if ($end -lt 0) { throw "No language table in $relative" }
			$text = $text.Substring(0, $end) + "`n" + ((@($rows) + @($fill)) -join "`n") + "`n`t" + $text.Substring($end)
		}
		[void][xml]$text		# stops the build on malformed XML
	}
	[IO.File]::WriteAllText($output, $text, $utf8)
}

# Manifest
$files = foreach ($file in Get-ChildItem $target -Recurse -File | Sort-Object FullName) {
	$relative = $file.FullName.Substring($target.Length + 1).Replace('\', '/')
	$md5 = (Get-FileHash -LiteralPath $file.FullName -Algorithm MD5).Hash
	$import = if ($relative -like 'Localization/*' -or $relative -like '*.md') { 0 } else { 1 }
	"    <File md5=`"$md5`" import=`"$import`">$relative</File>"
}
$updates = foreach ($file in Get-ChildItem "$target\Localization" -Filter *.xml) {
	"      <UpdateDatabase>Localization/$($file.Name)</UpdateDatabase>"
}
$manifest = @"
<?xml version="1.0" encoding="utf-8"?>
<Mod id="$id" version="$version">
  <Properties>
    <Name>$name</Name>
    <Teaser>Change terrain, units, cities and more while you play, from a docked sidebar.</Teaser>
    <Description>A new interface for the Ingame Editor by DonQuiche, based on InGame Editor+ (v47) by N.Core and axatin.[NEWLINE][NEWLINE]Open it in the game with Ctrl + I or with the IGE button in the top bar.[NEWLINE][NEWLINE]Do not enable it together with Ingame Editor or InGame Editor+.</Description>
    <Authors>DonQuiche, N.Core, axatin (editor); new interface: Ingame Editor Redux</Authors>
    <SpecialThanks>CivFanatics and the translators Ne Ko Chan, Yche2990, al Qamar, Emerald Viper, Error404, Zodiak69 and CJ_GOROH</SpecialThanks>
    <HideSetupGame>0</HideSetupGame>
    <AffectsSavedGames>0</AffectsSavedGames>
    <SupportsSinglePlayer>1</SupportsSinglePlayer>
    <SupportsMultiplayer>0</SupportsMultiplayer>
    <SupportsHotSeat>1</SupportsHotSeat>
    <SupportsMac>1</SupportsMac>
    <ReloadLandmarkSystem>0</ReloadLandmarkSystem>
    <ReloadStrategicViewSystem>0</ReloadStrategicViewSystem>
    <ReloadUnitSystem>0</ReloadUnitSystem>
  </Properties>
  <Dependencies />
  <References>
    <Mod id="d1b6328c-ff44-4b0d-aad7-c657f83610cd" minversion="0" maxversion="999" title="Community Patch" />
    <Mod id="8411a7a8-dad3-4622-a18e-fcc18324c799" minversion="0" maxversion="999" title="Vox Populi" />
  </References>
  <Blocks />
  <Files>
$($files -join "`n")
  </Files>
  <Actions>
    <OnModActivated>
$($updates -join "`n")
    </OnModActivated>
  </Actions>
  <EntryPoints>
    <EntryPoint type="InGameUIAddin" file="Core/IGR_Loader.lua">
      <Name>$name</Name>
      <Description>Editor that can be opened during a game</Description>
    </EntryPoint>
  </EntryPoints>
</Mod>
"@
[void][xml]$manifest
[IO.File]::WriteAllText("$target\$folder.modinfo", $manifest, $utf8)
"Built $target ($($files.Count) files)"

if ($Package) {
	Add-Type -AssemblyName System.IO.Compression, System.IO.Compression.FileSystem
	$dist = Join-Path $PSScriptRoot 'dist'
	$zip = Join-Path $dist "ingame-editor-redux-$version.zip"
	New-Item -ItemType Directory -Force $dist | Out-Null
	if (Test-Path -LiteralPath $zip) { Remove-Item -LiteralPath $zip }
	# Entries are added by hand, because Windows PowerShell would write "\" separators
	$archive = [IO.Compression.ZipFile]::Open($zip, 'Create')
	try {
		foreach ($file in Get-ChildItem -LiteralPath $target -Recurse -File) {
			$relative = $file.FullName.Substring($target.Length + 1).Replace('\', '/')
			[void][IO.Compression.ZipFileExtensions]::CreateEntryFromFile($archive, $file.FullName, "$folder/$relative")
		}
	} finally { $archive.Dispose() }
	"Created $zip"
}

if ($Install) {
	$mods = Join-Path ([Environment]::GetFolderPath('MyDocuments')) "My Games\Sid Meier's Civilization 5\MODS"
	if (-not (Test-Path -LiteralPath $mods)) { throw "Not found: $mods" }
	$installed = Join-Path $mods $folder
	# Older versions of this mod too, so that the mods menu lists it once
	Get-ChildItem -LiteralPath $mods -Directory | Where-Object { $_.Name -match "^$([regex]::Escape($name)) \(v \d+\)$" } | Remove-Item -Recurse -Force
	Copy-Item -LiteralPath $target $mods -Recurse
	"Installed to $installed"
}
