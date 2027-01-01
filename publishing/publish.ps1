# Puts the mod on the Steam Workshop without ModBuddy, through the library that comes with the Civilization V SDK.
# Civilization V uses the Workshop's old kind of item (one .civ5mod file each), which SteamCMD cannot handle.
# Needs Steam running and signed in, the SDK (free, steam://install/16830) and the 32-bit Windows PowerShell:
#   C:\Windows\SysWOW64\WindowsPowerShell\v1.0\powershell.exe -ExecutionPolicy Bypass -File publishing\publish.ps1 -Sdk <folder>
# Without more it only checks. -Publish makes a new item that only its owner can see (with -Public: everybody); -Update <id> -Note <text>
# replaces the file, title, description and picture of an item and leaves its visibility alone.
# -Update <id> -TextOnly replaces only the title and the description, so nobody has to download the mod again.
param([Parameter(Mandatory)][string]$Sdk, [switch]$Publish, [switch]$Public, [uint64]$Update, [string]$Note, [switch]$TextOnly)
$ErrorActionPreference = 'Stop'
if ([IntPtr]::Size -ne 4) { throw 'Run this with the 32-bit Windows PowerShell.' }
if ($Publish -and $Update) { throw 'Choose -Publish or -Update, not both.' }
if ($TextOnly -and -not $Update) { throw '-TextOnly needs -Update.' }
if ($Update -and -not $Note -and -not $TextOnly) { throw 'An update needs a -Note.' }

$title = 'Ingame Editor Redux'
$tags = 'Gameplay', 'GodsAndKings', 'BraveNewWorld', 'Other'		# names that the SDK offers
$root = Split-Path $PSScriptRoot
$packages = @(Get-ChildItem "$root\dist" -Filter "$title (v *).civ5mod")
if ($packages.Count -ne 1) { throw "dist must hold exactly one package, found $($packages.Count)." }
$package = $packages[0]
$picture = Get-Item "$PSScriptRoot\cover-square.jpg"
$text = [IO.File]::ReadAllText("$PSScriptRoot\steam-description.txt").Trim()
if ([Text.Encoding]::UTF8.GetByteCount($text) -ge 8000) { throw 'The description is too long for Steam.' }
if ($picture.Length -ge 1MB) { throw 'The picture must be smaller than 1 MB.' }
"package:     $($package.Name), $($package.Length) bytes"
"picture:     $($picture.Name), $($picture.Length) bytes"
"description: $($text.Length) characters"

$library = Join-Path $Sdk 'ModBuddy\Extensions\Application'
$env:SteamAppId = '16830'		# the SDK signs in as itself and publishes for the game
$env:PATH = "$library;$env:PATH"
[Environment]::CurrentDirectory = $library
[void][Reflection.Assembly]::LoadFrom("$library\SteamworksSharp.dll")
if (-not [Valve.Steamworks]::Initialize()) { throw 'Steam could not be reached. Start it and sign in.' }

function Wait-Steam($answer, [string]$what) {
	$end = (Get-Date).AddMinutes(4)
	while (-not $answer.HasResponded()) {
		if ((Get-Date) -gt $end) { throw "$what`: no answer from Steam. Look at the Workshop page before trying again." }
		[Valve.Steamworks]::RunCallbacks(); Start-Sleep -Milliseconds 100
	}
	"$what`: $($answer.GetResult())"
}

$cloud = New-Object Collections.Generic.List[string]
try {
	$storage = [Valve.Steamworks]::RemoteStorage
	$total = 0; $free = 0
	[void]$storage.GetQuota([ref]$total, [ref]$free)
	"Steam Cloud:  account $($storage.IsCloudEnabledForAccount()), SDK $($storage.IsCloudEnabledForApp()), $free of $total bytes free, $($storage.GetFileCount()) files"
	$mine = $storage.EnumerateUserPublishedFiles(0)
	Wait-Steam $mine 'own items'
	"own items made with the SDK: $($mine.GetTotalResultsCount()) $($mine.GetPublisherFileIds() -join ', ')"
	if (-not ($Publish -or $Update)) { 'Only checked, nothing was uploaded.'; return }

	foreach ($file in $(if (-not $TextOnly) { $package, $picture })) {
		if ($storage.FileExists($file.Name)) { throw "$($file.Name) is already in the SDK's cloud folder. Look at it first." }
		if (-not $storage.FileWrite($file.Name, [IO.File]::ReadAllBytes($file.FullName))) { throw "$($file.Name) could not be written to Steam Cloud." }
		$cloud.Add($file.Name)
		$share = $storage.FileShare($file.Name)
		Wait-Steam $share "sharing $($file.Name)"
		if ("$($share.GetResult())" -ne 'Ok') { throw 'Steam did not accept the file.' }
	}
	if ($Publish) {
		$visibility = if ($Public) { [Valve.RemoteStoragePublishedFileVisibility]::Public } else { [Valve.RemoteStoragePublishedFileVisibility]::Private }
		$answer = $storage.PublishWorkshopFile($package.Name, $picture.Name, [uint32]8930, $title, $text, $visibility, [string[]]$tags, [Valve.WorkshopFileType]::Community)
		Wait-Steam $answer 'publishing'
	} else {
		$request = $storage.CreatePublishedFileUpdateRequest($Update)
		$accepted = $storage.UpdatePublishedFileTitle($request, $title) -and $storage.UpdatePublishedFileDescription($request, $text)
		if (-not $TextOnly) {
			$accepted = $accepted -and $storage.UpdatePublishedFileFile($request, $package.Name) -and
				$storage.UpdatePublishedFilePreviewFile($request, $picture.Name) -and $storage.UpdatePublishedFileSetChangeDescription($request, $Note)
		}
		if (-not $accepted) { throw 'Steam refused to prepare the update.' }
		$answer = $storage.CommitPublishedFileUpdate($request)
		Wait-Steam $answer 'updating'
	}
	if ("$($answer.GetResult())" -ne 'Ok') { throw 'Steam refused. Nothing should be online; check the Workshop page.' }
	$id = $answer.GetPublishedFileId()
	"item: https://steamcommunity.com/sharedfiles/filedetails/?id=$id"

	$details = $storage.GetPublishedFileDetails($id)
	Wait-Steam $details 'reading it back'
	"title '$($details.GetTitle())', game $($details.GetConsumeAppId()), file $($details.GetFilename()) $($details.GetFileSize()) bytes, picture $($details.GetPreviewImageFileSize()) bytes, $($details.GetVisibility())"
} finally {
	# The item keeps its own copies; these would only use up the cloud's space
	foreach ($name in $cloud) { "removing $name from the cloud: $($storage.FileDelete($name))" }
	[Valve.Steamworks]::Shutdown()
}
