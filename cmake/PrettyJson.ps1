param(
    [Parameter(Mandatory = $true)]
    [string] $Path
)

$ErrorActionPreference = 'Stop'
$FullPath = [System.IO.Path]::GetFullPath($Path)
$JsonText = [System.IO.File]::ReadAllText($FullPath)
$Value = ConvertFrom-Json -InputObject $JsonText
$Formatted = ConvertTo-Json -InputObject $Value -Depth 100
$Utf8WithoutBom = New-Object System.Text.UTF8Encoding($false)
[System.IO.File]::WriteAllText($FullPath, $Formatted + [Environment]::NewLine, $Utf8WithoutBom)
