param(
    [Parameter(Mandatory = $true)][string] $PngPath,
    [Parameter(Mandatory = $true)][string] $IcoPath
)
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Drawing
$source = [System.Drawing.Bitmap]::new((Resolve-Path -LiteralPath $PngPath).Path)
$directory = [System.IO.Path]::GetDirectoryName([System.IO.Path]::GetFullPath($IcoPath))
[System.IO.Directory]::CreateDirectory($directory) | Out-Null
$entries = [System.Collections.Generic.List[byte[]]]::new()
try {
    foreach ($size in @(16, 24, 32, 48, 64, 128, 256)) {
        $bitmap = [System.Drawing.Bitmap]::new($size, $size, [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
        try {
            $graphics = [System.Drawing.Graphics]::FromImage($bitmap)
            try {
                $graphics.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
                $graphics.PixelOffsetMode = [System.Drawing.Drawing2D.PixelOffsetMode]::HighQuality
                $graphics.DrawImage($source, 0, 0, $size, $size)
            } finally { $graphics.Dispose() }

            $pixels = [System.IO.MemoryStream]::new()
            $writer = [System.IO.BinaryWriter]::new($pixels)
            try {
                $writer.Write([UInt32]40)
                $writer.Write([Int32]$size)
                $writer.Write([Int32]($size * 2))
                $writer.Write([UInt16]1)
                $writer.Write([UInt16]32)
                $writer.Write([UInt32]0)
                $writer.Write([UInt32]($size * $size * 4))
                $writer.Write([Int32]0); $writer.Write([Int32]0)
                $writer.Write([UInt32]0); $writer.Write([UInt32]0)
                for ($y = $size - 1; $y -ge 0; $y--) {
                    for ($x = 0; $x -lt $size; $x++) {
                        $pixel = $bitmap.GetPixel($x, $y)
                        $writer.Write($pixel.B); $writer.Write($pixel.G)
                        $writer.Write($pixel.R); $writer.Write($pixel.A)
                    }
                }
                $writer.Write([byte[]]::new((([int][Math]::Ceiling($size / 32.0) * 4) * $size)))
                $entries.Add($pixels.ToArray())
            } finally { $writer.Dispose(); $pixels.Dispose() }
        } finally { $bitmap.Dispose() }
    }

    $stream = [System.IO.File]::Open($IcoPath, [System.IO.FileMode]::Create, [System.IO.FileAccess]::Write)
    try {
        $writer = [System.IO.BinaryWriter]::new($stream)
        $writer.Write([UInt16]0); $writer.Write([UInt16]1); $writer.Write([UInt16]$entries.Count)
        $offset = 6 + 16 * $entries.Count
        for ($i = 0; $i -lt $entries.Count; $i++) {
            $size = @(16, 24, 32, 48, 64, 128, 256)[$i]
            $dimension = if ($size -eq 256) { [byte]0 } else { [byte]$size }
            $writer.Write($dimension); $writer.Write($dimension)
            $writer.Write([byte]0); $writer.Write([byte]0)
            $writer.Write([UInt16]1); $writer.Write([UInt16]32)
            $writer.Write([UInt32]$entries[$i].Length); $writer.Write([UInt32]$offset)
            $offset += $entries[$i].Length
        }
        foreach ($entry in $entries) { $writer.Write($entry) }
        $writer.Flush()
    } finally { $stream.Dispose() }
} finally { $source.Dispose() }
