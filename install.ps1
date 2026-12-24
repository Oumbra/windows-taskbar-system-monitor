# Installe le moniteur système de la barre des tâches (TrafficMonitor + tuiles).
# Usage : double-clic sur install.cmd, ou
#   powershell -ExecutionPolicy Bypass -File install.ps1 [-InstallDir "D:\Apps\TrafficMonitor"]
# Relancer le script met à jour une installation existante (l'ancienne config est sauvegardée).
param(
    [string]$InstallDir,
    [string]$Utilisateur = [Security.Principal.WindowsIdentity]::GetCurrent().Name,
    [switch]$SansPause
)
$ErrorActionPreference = 'Stop'
$NomTache = 'TrafficMonitor (barre des taches)'
$Journal = Join-Path $env:TEMP 'windows-taskbar-system-monitor.log'

# --- Droits administrateur -------------------------------------------------
$principal = [Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()
if (-not $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
    $arguments = "-NoProfile -ExecutionPolicy Bypass -File `"$PSCommandPath`" -Utilisateur `"$Utilisateur`""
    if ($InstallDir) { $arguments += " -InstallDir `"$($InstallDir.TrimEnd('\'))`"" }
    if ($SansPause) { $arguments += ' -SansPause' }
    $p = Start-Process powershell -Verb RunAs -ArgumentList $arguments -PassThru -Wait
    exit $p.ExitCode
}

function Write-Etape($texte) { Write-Host "`n== $texte" -ForegroundColor Cyan }
function Write-Fichier($chemin, $texte, $encodage) { [IO.File]::WriteAllText($chemin, $texte, $encodage) }
$utf8 = New-Object Text.UTF8Encoding $true
$code = 0
$aRelancer = $false

Start-Transcript -Path $Journal -Force | Out-Null
try {
    # --- Vérifications -----------------------------------------------------
    Write-Etape 'Vérification du PC et du paquet'
    if ($env:PROCESSOR_ARCHITECTURE -ne 'AMD64') { throw "Ce paquet est prévu pour Windows x64 (détecté : $env:PROCESSOR_ARCHITECTURE)." }
    $build = [Environment]::OSVersion.Version.Build
    if ($build -lt 22000) { Write-Warning "Paquet mis au point sous Windows 11. Sur cette version (build $build), l'affichage peut différer." }
    $net = (Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\NET Framework Setup\NDP\v4\Full' -ErrorAction SilentlyContinue).Release
    if (-not $net -or $net -lt 461808) { throw '.NET Framework 4.7.2 ou plus récent est requis.' }

    foreach ($ligne in Get-Content (Join-Path $PSScriptRoot 'SHA256SUMS.txt')) {
        $somme, $relatif = $ligne -split '  ', 2
        $fichier = Join-Path $PSScriptRoot $relatif
        if (-not (Test-Path -LiteralPath $fichier)) { throw "Fichier manquant (antivirus ou copie incomplète ?) : $relatif" }
        if ((Get-FileHash -LiteralPath $fichier -Algorithm SHA256).Hash -ne $somme) { throw "Fichier modifié ou corrompu : $relatif" }
    }
    Get-ChildItem $PSScriptRoot -Recurse -File | Unblock-File
    Write-Host 'Fichiers du paquet intacts.'

    # --- Dossier cible : installation existante, sinon Program Files -------
    $tache = Get-ScheduledTask -TaskName $NomTache -ErrorAction SilentlyContinue
    if (-not $InstallDir) {
        $exe = if ($tache) { $tache.Actions | Where-Object { $_.Execute -like '*\TrafficMonitor.exe' } | Select-Object -First 1 -ExpandProperty Execute }
        $InstallDir = if ($exe) { Split-Path $exe } else { Join-Path $env:ProgramFiles 'TrafficMonitor' }
    }
    $InstallDir = [IO.Path]::GetFullPath($InstallDir).TrimEnd('\')
    if ($InstallDir.Length -le 3) { throw "Dossier d'installation invalide : $InstallDir" }
    $exeCible = Join-Path $InstallDir 'TrafficMonitor.exe'
    if ((Test-Path $InstallDir) -and (Get-ChildItem $InstallDir -Force | Select-Object -First 1) -and -not (Test-Path $exeCible)) {
        throw "$InstallDir contient déjà autre chose que TrafficMonitor. Choisis un autre dossier avec -InstallDir."
    }
    Write-Host "Dossier d'installation : $InstallDir"

    # --- Prérequis ---------------------------------------------------------
    Write-Etape 'Prérequis : Visual C++ Runtime'
    $dlls = 'mfc140u.dll', 'msvcp140.dll', 'vcruntime140.dll', 'vcruntime140_1.dll'
    if ($dlls | Where-Object { -not (Test-Path "$env:WINDIR\System32\$_") }) {
        $vc = Join-Path $env:TEMP 'vc_redist.x64.exe'
        [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
        Write-Host 'Téléchargement depuis Microsoft...'
        Invoke-WebRequest 'https://aka.ms/vs/17/release/vc_redist.x64.exe' -OutFile $vc -UseBasicParsing
        $sig = Get-AuthenticodeSignature $vc
        if ($sig.Status -ne 'Valid' -or $sig.SignerCertificate.Subject -notmatch 'O=Microsoft Corporation') { throw 'Signature de vc_redist.x64.exe invalide.' }
        $p = Start-Process $vc -ArgumentList '/install /quiet /norestart' -Wait -PassThru
        if ($p.ExitCode -notin 0, 1638, 3010) { throw "Échec de l'installation de Visual C++ Runtime (code $($p.ExitCode))." }
        Remove-Item $vc -ErrorAction SilentlyContinue
        Write-Host 'Installé.'
    }
    else { Write-Host 'Déjà présent.' }

    Write-Etape 'Prérequis : pilote de capteurs PawnIO'
    $redemarrer = $false
    if (-not (Get-Service PawnIO -ErrorAction SilentlyContinue)) {
        $setup = Join-Path $PSScriptRoot 'prerequis\PawnIO_setup.exe'
        if ((Get-AuthenticodeSignature $setup).Status -ne 'Valid') { throw 'Signature de PawnIO_setup.exe invalide.' }
        $p = Start-Process $setup -ArgumentList '-install -silent' -Wait -PassThru
        if ($p.ExitCode -eq 3010) { $redemarrer = $true }
        elseif ($p.ExitCode -ne 0) { throw "Échec de l'installation de PawnIO (code $($p.ExitCode))." }
        Write-Host 'Installé.'
    }
    else { Write-Host 'Déjà présent.' }
    if (Get-Service PawnIO -ErrorAction SilentlyContinue) {
        sc.exe start PawnIO | Out-Null
        Start-Sleep 1
        if ((Get-Service PawnIO).Status -ne 'Running') { Write-Warning 'PawnIO ne démarre pas : température et ventilateur CPU seront indisponibles.' }
    }

    # --- Détection des capteurs --------------------------------------------
    Write-Etape 'Détection des capteurs de ce PC'
    $json = Join-Path $env:TEMP 'capteurs-tuiles.json'
    Remove-Item $json -ErrorAction SilentlyContinue
    powershell.exe -NoProfile -ExecutionPolicy Bypass -File (Join-Path $PSScriptRoot 'detecter-capteurs.ps1') -AppDir (Join-Path $PSScriptRoot 'app') -Sortie $json | Out-Host
    if (-not (Test-Path $json)) { throw 'La détection des capteurs a échoué.' }
    $capteurs = Get-Content $json -Raw -Encoding UTF8 | ConvertFrom-Json
    Remove-Item $json
    Write-Host "Température CPU : $($capteurs.CpuTemp) = $($capteurs.CpuTempValeur)"
    Write-Host "Ventilateur CPU : $($capteurs.CpuFan) = $($capteurs.CpuFanValeur)"
    Write-Host "Ventilateur GPU : $($capteurs.GpuFan) = $($capteurs.GpuFanValeur)"
    if (-not $capteurs.CpuTemp) { Write-Warning 'Aucune température CPU trouvée : la tuile affichera un tiret.' }
    if (-not $capteurs.GpuFan) { Write-Warning 'Aucun ventilateur GPU trouvé : la tuile affichera un tiret.' }
    if (-not $capteurs.CpuFan) { Write-Warning 'Aucun ventilateur CPU trouvé : la tuile affichera un tiret.' }
    elseif (-not $capteurs.CpuFanCertain) {
        Write-Warning 'Aucun ventilateur ne porte le nom CPU. Le premier qui tourne a été choisi, à vérifier parmi :'
        $capteurs.Ventilateurs | ForEach-Object { Write-Host "  $_" }
    }

    # --- Copie des fichiers ------------------------------------------------
    Write-Etape 'Installation des fichiers'
    $enCours = Get-Process TrafficMonitor -ErrorAction SilentlyContinue | Where-Object { $_.Path -eq $exeCible }
    if ($enCours) { $aRelancer = $true; $enCours | Stop-Process -Force }
    # Un processus arrêté reste visible un court instant
    foreach ($i in 1..20) {
        $autre = @(Get-Process TrafficMonitor -ErrorAction SilentlyContinue)
        if (-not $enCours -or -not $autre) { break }
        Start-Sleep -Milliseconds 500
    }
    if ($autre) { throw "Un autre TrafficMonitor tourne déjà ($($autre[0].Path)). Ferme-le puis relance l'installation." }
    New-Item -ItemType Directory -Force $InstallDir | Out-Null
    foreach ($nom in 'config.ini', 'plugins\HardwareMonitor.ini', 'plugins\Tuiles.ini') {
        $f = Join-Path $InstallDir $nom
        if (Test-Path $f) { Copy-Item $f "$f.bak" -Force }
    }
    Copy-Item (Join-Path $PSScriptRoot 'app\*') $InstallDir -Recurse -Force

    # --- Configuration -----------------------------------------------------
    $config = [IO.File]::ReadAllText((Join-Path $PSScriptRoot 'config\config.ini')).Replace('{{CPU_SENSOR}}', $capteurs.CpuTemp)
    Write-Fichier (Join-Path $InstallDir 'config.ini') $config $utf8
    Write-Fichier (Join-Path $InstallDir 'global_cfg.ini') "[config]`r`nportable_mode = true`r`n" $utf8

    $ids = @($capteurs.CpuFan, $capteurs.GpuFan | Where-Object { $_ })
    $hm = "[hardware]`r`nIsCpuEnabled = false`r`nIsGpuEnabled = true`r`nIsMotherboardEnabled = true`r`nIsStorageEnabled = false`r`n[config]`r`nitem_count = $($ids.Count)`r`n"
    for ($i = 0; $i -lt $ids.Count; $i++) {
        $hm += "[item$i]`r`nidentifier = `"$($ids[$i])`"`r`ndecimal_places = 0`r`nspecify_value_width = true`r`nvalue_width = 4`r`nunit = `"RPM`"`r`nshow_unit = true`r`n"
    }
    Write-Fichier (Join-Path $InstallDir 'plugins\HardwareMonitor.ini') $hm $utf8
    # UTF-16 : format lu par GetPrivateProfileString
    Write-Fichier (Join-Path $InstallDir 'plugins\Tuiles.ini') "[capteurs]`r`ncpu_fan=$($capteurs.CpuFan)`r`ngpu_fan=$($capteurs.GpuFan)`r`n" ([Text.Encoding]::Unicode)

    # TrafficMonitor démarre en administrateur sans UAC : seuls les administrateurs
    # doivent pouvoir modifier son dossier.
    icacls $InstallDir /inheritance:r /grant '*S-1-5-32-544:(OI)(CI)F' '*S-1-5-18:(OI)(CI)F' '*S-1-5-32-545:(OI)(CI)RX' | Out-Null
    if ($LASTEXITCODE) { throw "Impossible de protéger $InstallDir (code $LASTEXITCODE)." }
    icacls "$InstallDir\*" /reset /T /C /Q | Out-Null
    icacls $InstallDir /setowner '*S-1-5-32-544' /T /C /Q | Out-Null

    # --- Démarrage automatique ---------------------------------------------
    Write-Etape 'Démarrage automatique'
    $actions = @(
        (New-ScheduledTaskAction -Execute "$env:WINDIR\System32\conhost.exe" -Argument '--headless sc.exe start PawnIO'),
        (New-ScheduledTaskAction -Execute $exeCible -WorkingDirectory $InstallDir)
    )
    $declencheur = New-ScheduledTaskTrigger -AtLogOn -User $Utilisateur
    $declencheur.Delay = 'PT5S'
    $compte = New-ScheduledTaskPrincipal -UserId $Utilisateur -LogonType Interactive -RunLevel Highest
    $options = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -ExecutionTimeLimit ([TimeSpan]::Zero) -Priority 5
    Register-ScheduledTask -TaskName $NomTache -Action $actions -Trigger $declencheur -Principal $compte -Settings $options -Force | Out-Null
    Write-Host "Tâche planifiée créée pour $Utilisateur."

    Start-ScheduledTask -TaskName $NomTache
    $aRelancer = $false
    $lance = $null
    foreach ($i in 1..20) {
        Start-Sleep 1
        $lance = Get-Process TrafficMonitor -ErrorAction SilentlyContinue | Where-Object { $_.Path -eq $exeCible }
        if ($lance) { break }
    }
    if (-not $lance) { throw 'TrafficMonitor ne démarre pas.' }
    Write-Host "`nInstallation terminée : les tuiles apparaissent à droite de la barre des tâches." -ForegroundColor Green
    if ($redemarrer) { Write-Warning 'Redémarre Windows pour finir l''installation de PawnIO.' }
}
catch {
    $code = 1
    Write-Host "`nÉCHEC : $($_.Exception.Message)" -ForegroundColor Red
    Write-Host "Journal : $Journal"
    if ($aRelancer) { Start-ScheduledTask -TaskName $NomTache -ErrorAction SilentlyContinue }
}
finally { Stop-Transcript | Out-Null }
if (-not $SansPause) { Read-Host 'Entrée pour fermer' | Out-Null }
exit $code
