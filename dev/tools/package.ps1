# Builds dist\CosmiksQL.zip containing only what the game needs (no dev/ folder).
# usage: powershell -File dev\tools\package.ps1
$root = Resolve-Path (Join-Path $PSScriptRoot "..\..")
$dist = Join-Path $root "dist"
$stage = Join-Path $dist "CosmiksQL"
if (Test-Path $stage) { Remove-Item $stage -Recurse -Force }
New-Item -ItemType Directory -Force $stage | Out-Null
foreach ($item in "CosmiksQL.toc", "CosmiksQL_Forever.toc", "CosmiksQL_Vanilla.toc", "Core.lua", "Quests.lua", "Engine.lua", "Travel.lua", "Arrow.lua", "Guide.lua", "Automation.lua", "FastLoot.lua", "UI.lua", "Repair.lua", "Focus.lua", "DamageMeter.lua", "Corpse.lua", "XP.lua", "QuestItem.lua", "Trainer.lua", "Options.lua", "Markers.lua", "Camera.lua", "MapQuests.lua", "MinimapQuests.lua", "Skin.lua", "Cooldowns.lua", "FlightETA.lua", "MapReveal.lua", "Comm.lua", "Friends.lua", "AuctionHouse.lua", "Cleanup.lua", "Bindings.xml", "ProgressLog.lua", "TrackerHighlight.lua", "Search.lua", "QuestMobs.lua", "Media", "Routes", "README.md") {
    Copy-Item (Join-Path $root $item) $stage -Recurse
}
$zip = Join-Path $dist "CosmiksQL.zip"
if (Test-Path $zip) { Remove-Item $zip }
Compress-Archive -Path $stage -DestinationPath $zip
Write-Output "Wrote $zip"
