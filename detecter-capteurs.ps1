# Détecte les capteurs utiles de ce PC et écrit le résultat en JSON.
# Lancé par install.ps1 dans un processus séparé, avec les droits administrateur
# et le pilote PawnIO démarré.
param(
    [Parameter(Mandatory)][string]$AppDir,
    [Parameter(Mandatory)][string]$Sortie
)
$ErrorActionPreference = 'Stop'
Add-Type -Path (Join-Path $AppDir 'LibreHardwareMonitorLib.dll')

$pc = New-Object LibreHardwareMonitor.Hardware.Computer
$pc.IsCpuEnabled = $true
$pc.IsGpuEnabled = $true
$pc.IsMotherboardEnabled = $true
$pc.Open()

$capteurs = New-Object System.Collections.ArrayList
function Add-Capteurs($materiel, [string]$prefixe) {
    # Même format d'identifiant que le plugin HardwareMonitor : chemin du matériel + type + nom
    $chemin = "$prefixe$($materiel.Identifier)/"
    foreach ($c in $materiel.Sensors) {
        [void]$capteurs.Add([pscustomobject]@{
            Materiel = "$($materiel.HardwareType)"
            Type     = "$($c.SensorType)"
            Nom      = $c.Name
            Valeur   = $c.Value
            Id       = "$chemin$($c.SensorType)/$($c.Name)"
        })
    }
    foreach ($sous in $materiel.SubHardware) { Add-Capteurs $sous $chemin }
}
try {
    foreach ($passe in 1..2) {
        foreach ($m in $pc.Hardware) {
            $m.Update()
            foreach ($sous in $m.SubHardware) { $sous.Update() }
        }
        Start-Sleep -Milliseconds 800
    }
    foreach ($m in $pc.Hardware) { Add-Capteurs $m '' }
}
finally { $pc.Close() }

# Température CPU : capteur de référence selon la marque (AMD puis Intel)
$tempCpu = @($capteurs | Where-Object { $_.Materiel -eq 'Cpu' -and $_.Type -eq 'Temperature' })
$choixCpu = $null
foreach ($nom in 'Core (Tctl/Tdie)', 'Core (Tctl)', 'Core (Tdie)', 'CPU Package', 'Core Average', 'Core Max') {
    $choixCpu = $tempCpu | Where-Object { $_.Nom -eq $nom } | Select-Object -First 1
    if ($choixCpu) { break }
}
if (-not $choixCpu) { $choixCpu = $tempCpu | Select-Object -First 1 }

# Ventilateur CPU : nom exact, sinon nom contenant CPU, sinon premier ventilateur qui tourne
$ventilos = @($capteurs | Where-Object { $_.Type -eq 'Fan' -and $_.Materiel -notlike 'Gpu*' })
$certain = $true
$fanCpu = $ventilos | Where-Object { $_.Nom -eq 'CPU Fan' } | Select-Object -First 1
if (-not $fanCpu) { $fanCpu = $ventilos | Where-Object { $_.Nom -match 'CPU' } | Select-Object -First 1 }
if (-not $fanCpu) {
    $fanCpu = $ventilos | Where-Object { $_.Valeur -gt 0 } | Select-Object -First 1
    $certain = $false
}

# Ventilateur GPU : carte dédiée en priorité
$fanGpu = $null
foreach ($type in 'GpuNvidia', 'GpuAmd', 'GpuIntel') {
    $fanGpu = $capteurs | Where-Object { $_.Materiel -eq $type -and $_.Type -eq 'Fan' } | Select-Object -First 1
    if ($fanGpu) { break }
}

[pscustomobject]@{
    CpuTemp       = if ($choixCpu) { $choixCpu.Nom } else { '' }
    CpuTempValeur = if ($choixCpu) { $choixCpu.Valeur } else { $null }
    CpuFan        = if ($fanCpu) { $fanCpu.Id } else { '' }
    CpuFanValeur  = if ($fanCpu) { $fanCpu.Valeur } else { $null }
    CpuFanCertain = $certain
    GpuFan        = if ($fanGpu) { $fanGpu.Id } else { '' }
    GpuFanValeur  = if ($fanGpu) { $fanGpu.Valeur } else { $null }
    Ventilateurs  = @($capteurs | Where-Object { $_.Type -eq 'Fan' } | ForEach-Object { "$($_.Id) = $($_.Valeur)" })
} | ConvertTo-Json | Out-File $Sortie -Encoding utf8
