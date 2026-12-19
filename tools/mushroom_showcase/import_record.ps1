$ErrorActionPreference = 'Stop'
# Only install this approved archive, then record the original battle with actual art.
$root = 'C:\Dev\PvZ\PVZ-Adventure'
$desktop = [Environment]::GetFolderPath('Desktop')
$godot = Join-Path $desktop 'Godot_v4.7.2-stable_win64.exe'
$expected = '9b3ac5d0ca58d4133969620c8834dace2c6e7a55f5fcc86211bf4b7265a08e45'
$paths = @((Join-Path $HOME 'Downloads'), $desktop)
$archive = Get-ChildItem $paths -File -Filter 'mushroom_engine_assets_optimized*.zip' -ErrorAction SilentlyContinue |
    Where-Object { (Get-FileHash -Algorithm SHA256 -LiteralPath $_.FullName).Hash.ToLowerInvariant() -eq $expected } |
    Select-Object -First 1
if (-not $archive) { throw 'Download mushroom_engine_assets_optimized.zip to Downloads or Desktop, then run this command again.' }
if (-not (Test-Path $godot)) { throw "Godot not found: $godot" }
if (-not (Test-Path (Join-Path $root 'project.godot'))) { throw 'Project not found.' }
Set-Location $root
Add-Type -AssemblyName System.IO.Compression.FileSystem
$zip = [IO.Compression.ZipFile]::OpenRead($archive.FullName)
try {
    $prefix = 'assets/adventure/zombies/mushroom/'
    foreach ($entry in $zip.Entries) {
        if (-not $entry.FullName.StartsWith($prefix) -or $entry.FullName.Substring($prefix.Length) -notmatch '^[A-Za-z0-9_]+\.(webp|tres|json)$') {
            throw "Unexpected archive member: $($entry.FullName)"
        }
    }
    foreach ($entry in $zip.Entries) {
        $target = Join-Path $root $entry.FullName
        [IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($target)) | Out-Null
        [IO.Compression.ZipFileExtensions]::ExtractToFile($entry, $target, $true)
    }
} finally { $zip.Dispose() }
$env:APPDATA = Join-Path $root '.godot\mushroom-showcase-user'
New-Item -ItemType Directory -Force $env:APPDATA | Out-Null
function Invoke-GodotImport([string]$suffix) {
    $log = Join-Path $root ".godot\mushroom-art-import-$suffix.log"
    $proc = Start-Process -FilePath $godot -ArgumentList @('--headless','--path',$root,'--import','--log-file',$log) -PassThru -Wait
    if ($proc.ExitCode -ne 0) { throw "Import failed: $log" }
}
Invoke-GodotImport 'initial'
$artDir = Join-Path $root 'assets\adventure\zombies\mushroom'
$utf8 = [Text.UTF8Encoding]::new($false)
$changed = $false
foreach ($texture in Get-ChildItem $artDir -Filter '*.webp') {
    $import = $texture.FullName + '.import'
    if (-not (Test-Path $import)) { throw "Missing texture import: $import" }
    $before = [IO.File]::ReadAllText($import)
    $after = $before -replace '(?m)^compress/mode=\d+', 'compress/mode=1'
    $after = $after -replace '(?m)^compress/lossy_quality=[0-9.]+', 'compress/lossy_quality=0.88'
    $after = $after -replace '(?m)^mipmaps/generate=(true|false)', 'mipmaps/generate=false'
    if ($after -ne $before) { [IO.File]::WriteAllText($import,$after,$utf8); $changed = $true }
}
if ($changed) { Invoke-GodotImport 'compressed' }
$sourceBytes = (Get-ChildItem $artDir -Filter '*.webp' | Measure-Object Length -Sum).Sum
$importedBytes = 0
foreach ($sidecar in Get-ChildItem $artDir -Filter '*.webp.import') {
    $m = [regex]::Match([IO.File]::ReadAllText($sidecar.FullName),'(?m)^path="res://([^"]+)"')
    if (-not $m.Success) { throw "No imported texture path: $($sidecar.Name)" }
    $importedBytes += (Get-Item (Join-Path $root $m.Groups[1].Value)).Length
}
$avi = Join-Path $root '.godot\mushroom-formal-showcase.avi'
$log = Join-Path $root '.godot\mushroom-formal-showcase.log'
$targetVideo = Join-Path $desktop 'PVZ_Mushroom_Formal_Review.mp4'
$tempVideo = Join-Path $desktop 'PVZ_Mushroom_Formal_Review.tmp.mp4'
$p = Start-Process -FilePath $godot -ArgumentList @('--path',$root,'--log-file',$log,'--write-movie',$avi,'--fixed-fps','30','--resolution','1066x600','--quit-after','2200','tests/adventure/record_mushroom_fungal_showcase.tscn') -PassThru -Wait
if ($p.ExitCode -ne 0 -or -not (Test-Path $avi) -or -not (Select-String -Path $log -Pattern 'SHOWCASE PASS' -Quiet) -or (Select-String -Path $log -Pattern 'SCRIPT ERROR|Mushroom imported art missing' -Quiet)) {
    throw "Formal recording rejected: $log"
}
& ffmpeg.exe -hide_banner -loglevel error -y -i $avi -c:v libx264 -preset fast -crf 19 -pix_fmt yuv420p -c:a aac -b:a 128k -movflags +faststart $tempVideo
if ($LASTEXITCODE -ne 0) { throw 'MP4 encoding failed.' }
& ffprobe.exe -v error -show_entries format=duration,size -of json $tempVideo
if ($LASTEXITCODE -ne 0) { throw 'MP4 verification failed.' }
Move-Item -LiteralPath $tempVideo -Destination $targetVideo -Force
Remove-Item -LiteralPath $avi -ErrorAction SilentlyContinue
$report = @("Source WebP bytes: $sourceBytes","Imported CTEX bytes: $importedBytes","RGBA8 texture budget: 11858376 bytes (11.31 MiB), not measured GPU residency.","Recording: $targetVideo") -join [Environment]::NewLine
[IO.File]::WriteAllText((Join-Path $desktop 'PVZ_Mushroom_Asset_Budget.txt'),$report,$utf8)
Write-Host $report
