param(
    [Parameter(Mandatory = $true)]
    [ValidateNotNullOrEmpty()]
    [string] $PackageId,

    [Parameter(Mandatory = $true)]
    [ValidateNotNullOrEmpty()]
    [string] $RouteId,

    [Parameter(Mandatory = $true)]
    [ValidateNotNullOrEmpty()]
    [string] $AreaName,

    [Parameter(Mandatory = $true)]
    [ValidateRange(1, [int]::MaxValue)]
    [int] $Version,

    [Parameter(Mandatory = $true)]
    [ValidateNotNullOrEmpty()]
    [string] $Bounds,

    [Parameter(Mandatory = $true)]
    [ValidatePattern('^[A-Za-z0-9._-]+$')]
    [string] $ReleaseTag,

    [Parameter(Mandatory = $true)]
    [ValidateScript({ Test-Path -LiteralPath $_ -PathType Container })]
    [string] $AssetsDirectory,

    [Parameter(Mandatory = $true)]
    [string] $OutputPath
)

$ErrorActionPreference = 'Stop'

$parsedBounds = @()
foreach ($part in $Bounds.Split(',')) {
    $value = 0.0
    $parsed = [double]::TryParse(
        $part.Trim(),
        [System.Globalization.NumberStyles]::Float,
        [System.Globalization.CultureInfo]::InvariantCulture,
        [ref] $value
    )
    if (-not $parsed) {
        throw "Invalid bounds value '$part'; use comma-separated decimal degrees."
    }
    $parsedBounds += $value
}
if ($parsedBounds.Count -ne 4) {
    throw 'Bounds must contain four numbers: west,south,east,north.'
}

$west = $parsedBounds[0]
$south = $parsedBounds[1]
$east = $parsedBounds[2]
$north = $parsedBounds[3]
if ($west -lt -180 -or $east -gt 180 -or $west -ge $east) {
    throw 'Bounds longitude must satisfy -180 <= west < east <= 180.'
}
if ($south -lt -90 -or $north -gt 90 -or $south -ge $north) {
    throw 'Bounds latitude must satisfy -90 <= south < north <= 90.'
}

$assetsRoot = (Resolve-Path -LiteralPath $AssetsDirectory).Path
$mapPath = Join-Path $assetsRoot 'map.mbtiles'
if (-not (Test-Path -LiteralPath $mapPath -PathType Leaf)) {
    throw "Required map asset is missing: $mapPath"
}

$elevationFiles = @(
    Get-ChildItem -LiteralPath $assetsRoot -File |
        Where-Object { $_.Extension -ieq '.hgt' } |
        Sort-Object Name
)
if ($elevationFiles.Count -eq 0) {
    throw "At least one SRTM .hgt asset is required in $assetsRoot"
}
foreach ($file in $elevationFiles) {
    if ($file.Name -notmatch '^[NS]\d{2}[EW]\d{3}\.hgt$') {
        throw "Unexpected HGT tile name '$($file.Name)'; use e.g. S08E110.hgt."
    }
}

$releaseRoot = "https://github.com/devabrahmasta/Naik-/releases/download/$ReleaseTag"
$files = @()
$estimatedBytes = [long] 0
$assetPaths = @($mapPath) + @($elevationFiles | ForEach-Object { $_.FullName })
foreach ($path in $assetPaths) {
    $item = Get-Item -LiteralPath $path
    if ($item.Length -le 0) {
        throw "Asset is empty: $($item.FullName)"
    }
    $hash = (Get-FileHash -LiteralPath $item.FullName -Algorithm SHA256).Hash.ToLowerInvariant()
    $type = if ($item.Name -ieq 'map.mbtiles') { 'mbtiles' } else { 'srtm' }
    $encodedName = [Uri]::EscapeDataString($item.Name)
    $estimatedBytes += [long] $item.Length
    $files += [ordered]@{
        name      = $item.Name
        type      = $type
        sizeBytes = [long] $item.Length
        sha256    = $hash
        url       = "$releaseRoot/$encodedName"
    }
}

$manifest = [ordered]@{
    packageId      = $PackageId
    routeId        = $RouteId
    areaName       = $AreaName
    version        = $Version
    estimatedBytes = $estimatedBytes
    bounds         = @($west, $south, $east, $north)
    files          = $files
}
$catalog = [ordered]@{ packages = @($manifest) }
$json = ConvertTo-Json -InputObject $catalog -Depth 8
$outputDirectory = Split-Path -Parent $OutputPath
if ($outputDirectory -and -not (Test-Path -LiteralPath $outputDirectory)) {
    New-Item -ItemType Directory -Path $outputDirectory -Force | Out-Null
}
$utf8NoBom = New-Object System.Text.UTF8Encoding($false)
[System.IO.File]::WriteAllText($OutputPath, "$json`n", $utf8NoBom)
Write-Output "Wrote catalog for package '$PackageId' to $OutputPath"
