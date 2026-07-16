# Сборка плагина и прогон тестов без IDE.
#
#   .\build.ps1            собрать DLL
#   .\build.ps1 -Tests     собрать DLL и прогнать все тесты
#
# Требуется RAD Studio (10.3 Rio и новее) и TMS Component Pack.
param(
    [switch]$Tests,
    [string]$Studio = 'C:\Program Files (x86)\Embarcadero\Studio\22.0',
    [string]$Tms = 'C:\Git\Components\TMS Component Pack',
    [string]$OutDir = "$PSScriptRoot\out"
)

$ErrorActionPreference = 'Stop'

$dcc = Join-Path $Studio 'bin\dcc32.exe'
if (-not (Test-Path $dcc)) { throw "Не найден компилятор: $dcc" }
if (-not (Test-Path $Tms)) { throw "Не найден TMS Component Pack: $Tms" }

$ns = 'System;Winapi;Vcl;Vcl.Imaging;Vcl.Touch;Vcl.Samples;Vcl.Shell;System.Win;Data;Datasnap;Web;Soap;Xml;Bde'
$dcu = Join-Path $OutDir 'dcu'
New-Item -ItemType Directory -Force -Path $OutDir, $dcu | Out-Null

function Invoke-Dcc {
    param([string]$Project, [string]$WorkDir, [string[]]$UnitPaths)
    $u = ($UnitPaths -join ';')
    Push-Location $WorkDir
    try {
        $output = & $dcc -B "-NS$ns" "-U$u" "-R$u" "-I$Tms" "-N$dcu" "-E$OutDir" $Project 2>&1
        $bad = $output | Select-String -Pattern 'Error|Fatal|Warning'
        if ($bad) {
            $output | Write-Host
            throw "Сборка $Project не прошла"
        }
        Write-Host ("  ok  {0}" -f (Split-Path $Project -Leaf))
    }
    finally { Pop-Location }
}

Write-Host 'Сборка плагина:'
Invoke-Dcc -Project 'UDS_Game.dpr' -WorkDir $PSScriptRoot -UnitPaths @($Tms)
Write-Host ("  -> {0}\UDS_Game.dll" -f $OutDir)

if (-not $Tests) { return }

Write-Host ''
Write-Host 'Сборка тестов:'
$testsDir = Join-Path $PSScriptRoot 'tests'
Invoke-Dcc -Project 'api_check.dpr' -WorkDir $testsDir -UnitPaths @($PSScriptRoot)
Invoke-Dcc -Project 'settings_check.dpr' -WorkDir $testsDir -UnitPaths @($PSScriptRoot)
Invoke-Dcc -Project 'dfm_check.dpr' -WorkDir $testsDir -UnitPaths @($Tms, $PSScriptRoot)

Write-Host ''
Write-Host 'Прогон тестов:'
$failed = $false
foreach ($exe in 'api_check', 'settings_check', 'dfm_check') {
    Write-Host ''
    Write-Host "--- $exe ---"
    & (Join-Path $OutDir "$exe.exe")
    if ($LASTEXITCODE -ne 0) { $failed = $true }
}

Write-Host ''
if ($failed) { throw 'Есть провалившиеся проверки' }
Write-Host 'Все проверки пройдены.'
