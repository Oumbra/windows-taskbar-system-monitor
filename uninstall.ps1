# Retire la tâche planifiée et le dossier de TrafficMonitor.
# PawnIO et Visual C++ Runtime restent installés : d'autres logiciels peuvent s'en servir.
param([switch]$SansPause)
$ErrorActionPreference = 'Stop'
$NomTache = 'TrafficMonitor (barre des taches)'

$principal = [Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()
if (-not $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
    $arguments = "-NoProfile -ExecutionPolicy Bypass -File `"$PSCommandPath`""
    if ($SansPause) { $arguments += ' -SansPause' }
    $p = Start-Process powershell -Verb RunAs -ArgumentList $arguments -PassThru -Wait
    exit $p.ExitCode
}

$code = 0
try {
    $tache = Get-ScheduledTask -TaskName $NomTache -ErrorAction SilentlyContinue
    if (-not $tache) { throw "Tâche « $NomTache » introuvable : rien à désinstaller." }
    $exe = $tache.Actions | Where-Object { $_.Execute -like '*\TrafficMonitor.exe' } | Select-Object -First 1 -ExpandProperty Execute
    $dossier = if ($exe) { Split-Path $exe }

    Get-Process TrafficMonitor -ErrorAction SilentlyContinue | Where-Object { $_.Path -eq $exe } | Stop-Process -Force
    Start-Sleep 1
    Unregister-ScheduledTask -TaskName $NomTache -Confirm:$false
    Write-Host 'Tâche planifiée supprimée.'

    # Garde-fou : ne supprimer que le dossier créé par install.ps1
    if ($dossier -and $dossier.Length -gt 3 -and (Test-Path "$dossier\TrafficMonitor.exe") -and (Test-Path "$dossier\plugins\Tuiles.dll")) {
        Remove-Item -LiteralPath $dossier -Recurse -Force
        Write-Host "Dossier supprimé : $dossier"
    }
    Write-Host 'Désinstallation terminée.' -ForegroundColor Green
}
catch { $code = 1; Write-Host "ÉCHEC : $($_.Exception.Message)" -ForegroundColor Red }
if (-not $SansPause) { Read-Host 'Entrée pour fermer' | Out-Null }
exit $code
