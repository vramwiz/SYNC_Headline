param(
    [string]$PluginPath = 'C:\ProgramData\aviutl2\Plugin\SYNC_Headline\SYNC_Headline.auf2',
    [string]$ImageDirectory
)

# 本番の AUF2 を検査用 EXE で読み込む。
$ErrorActionPreference = 'Stop'
$PluginPath = (Resolve-Path -LiteralPath $PluginPath).Path
if ($ImageDirectory) { $ImageDirectory = [IO.Path]::GetFullPath($ImageDirectory) }
$outputDirectory = Join-Path (Split-Path -Parent $PSScriptRoot) 'Win64\Verification'
$dcuDirectory = Join-Path $outputDirectory 'DCU'
New-Item -ItemType Directory -Path $dcuDirectory -Force | Out-Null
$delphi = 'C:\Program Files (x86)\Embarcadero\Studio\37.0'
$compiler = Join-Path $delphi 'bin\dcc64.exe'
$libraryDirectory = Join-Path $delphi 'lib\Win64\release'
Push-Location $PSScriptRoot
try {
    & $compiler '--no-config' '-B' '-TX.exe' '-$R+' '-$Q+' '-NSSystem;Winapi;Vcl' "-U$libraryDirectory;$libraryDirectory\JA" "-E$outputDirectory" "-NU$dcuDirectory" 'Headline_RenderTests.dpr'
    if ($LASTEXITCODE -ne 0) { throw 'Headline verification build failed.' }
    $testArguments = @($PluginPath)
    if ($ImageDirectory) { $testArguments += $ImageDirectory }
    & (Join-Path $outputDirectory 'Headline_RenderTests.exe') @testArguments
    if ($LASTEXITCODE -ne 0) { throw 'Production AUF2 verification failed.' }
}
finally {
    Pop-Location
}
