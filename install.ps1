[Console]::OutputEncoding = [System.Text.Encoding]::UTF8
$ErrorActionPreference = "Stop"

$SourceDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$SourceExe = Join-Path $SourceDir "agent_pharmakode.exe"
$InstallDir = "C:\Pharmakode"
$TargetExe = Join-Path $InstallDir "agent_pharmakode.exe"
$ConfigPath = Join-Path $InstallDir "config.ini"

# Paramètres API centraux (pré-remplis)
$LambdaUrl = "https://fzajtajg4baxxmdxumk6xvaxqm0vvvga.lambda-url.eu-north-1.on.aws/"
$ApiSecret = "phk_mvp_2026"

function ConvertTo-LaboSlug($Text) {
    if ([string]::IsNullOrWhiteSpace($Text) -or $Text.Trim().ToUpper() -eq "AUTO") {
        return "labo_" + (Get-Random -Minimum 1000 -Maximum 9999)
    }
    $normalized = $Text.Normalize([Text.NormalizationForm]::FormD)
    $sb = New-Object System.Text.StringBuilder
    foreach ($c in $normalized.ToCharArray()) {
        if ([Globalization.CharUnicodeInfo]::GetUnicodeCategory($c) -ne [Globalization.UnicodeCategory]::NonSpacingMark) {
            [void]$sb.Append($c)
        }
    }
    $slug = $sb.ToString().ToLower() -replace '[^a-z0-9]+', '_'
    $slug = $slug.Trim('_')
    $clean = $slug -replace '^(?:(?:laboratoire|labo|d|de|des|du|analyses|medicales)_)+', ''
    if (-not [string]::IsNullOrWhiteSpace($clean)) {
        $slug = "labo_" + $clean.Trim('_')
    }
    if ($slug.Length -gt 35) { $slug = $slug.Substring(0, 35).Trim('_') }
    return $slug
}

Clear-Host
Write-Host "============================================================" -ForegroundColor Cyan
Write-Host "   INSTALLATION DE L'AGENT PHARMAKODE (POSTE LABORATOIRE)   " -ForegroundColor Cyan
Write-Host "============================================================" -ForegroundColor Cyan
Write-Host ""

if (-not (Test-Path $SourceExe)) {
    Write-Host "[ERREUR] Fichier introuvable : $SourceExe" -ForegroundColor Red
    Write-Host "Placez agent_pharmakode.exe dans le meme dossier que cet installateur." -ForegroundColor Yellow
    exit 1
}

# 1. Saisie du nom du laboratoire
$LaboNom = Read-Host "1. Nom du laboratoire (laisser vide pour AUTO-detection dans le PDF)"
if ([string]::IsNullOrWhiteSpace($LaboNom)) {
    $LaboNom = "AUTO"
} else {
    $LaboNom = $LaboNom.Trim()
}

# 2. Saisie / suggestion automatique du labo_id
$SlugSuggere = ConvertTo-LaboSlug $LaboNom
$LaboIdInput = Read-Host "2. Identifiant technique labo_id [Entree = $SlugSuggere]"
$LaboId = if ([string]::IsNullOrWhiteSpace($LaboIdInput)) { $SlugSuggere } else { $LaboIdInput.Trim() }

# 3. Sélection du dossier d'export PDF du SIL (fenêtre Windows ou saisie manuelle)
Write-Host ""
Write-Host "3. Selection du dossier ou le logiciel du laboratoire (SIL) exporte les PDF..." -ForegroundColor Yellow
Add-Type -AssemblyName System.Windows.Forms
$owner = New-Object System.Windows.Forms.Form -Property @{ TopMost = $true }
$dialog = New-Object System.Windows.Forms.FolderBrowserDialog
$dialog.Description = "Selectionnez le dossier d'export PDF du logiciel du laboratoire"
$dialog.ShowNewFolderButton = $true

$DossierExport = ""
if ($dialog.ShowDialog($owner) -eq [System.Windows.Forms.DialogResult]::OK) {
    $DossierExport = $dialog.SelectedPath
    Write-Host "   Dossier selectionne : $DossierExport" -ForegroundColor Green
} else {
    $DossierExport = Read-Host "   Chemin complet du dossier d'export PDF (ex: C:\SIL\Exports)"
    if ([string]::IsNullOrWhiteSpace($DossierExport)) {
        $DossierExport = Join-Path $InstallDir "Exports_SIL"
    }
}
$owner.Dispose()

# 4. URL portail résultats (optionnelle)
Write-Host ""
$UrlPortail = Read-Host "4. URL du portail resultats web (optionnel, laisser vide si aucun)"
$UrlPortail = $UrlPortail.Trim()

# 5. Numéro(s) mobile du labo à ignorer
$TelsLabo = Read-Host "5. Mobile(s) du laboratoire a ignorer dans l'en-tete (ex: 0550123456, optionnel)"
$TelsLabo = $TelsLabo.Trim()

# 6. Fenêtre anti-doublon
$AntiDoublonInput = Read-Host "6. Blocage doublons en heures [Entree = 24]"
$AntiDoublon = if ([string]::IsNullOrWhiteSpace($AntiDoublonInput)) { "24" } else { $AntiDoublonInput.Trim() }

Write-Host ""
Write-Host "------------------------------------------------------------" -ForegroundColor DarkGray
Write-Host "Installation en cours dans $InstallDir ..." -ForegroundColor Cyan

# Arrêt d'une éventuelle ancienne instance
Get-Process -Name "agent_pharmakode" -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue
Start-Sleep -Milliseconds 500

# Création des dossiers
New-Item -ItemType Directory -Force -Path $InstallDir | Out-Null
New-Item -ItemType Directory -Force -Path $DossierExport | Out-Null

# Copie de l'exécutable
Copy-Item -Path $SourceExe -Destination $TargetExe -Force

# Ajout exclusion Windows Defender
try {
    Add-MpPreference -ExclusionPath $InstallDir -ErrorAction Stop
    Write-Host "[OK] Exclusion Windows Defender ajoutee pour $InstallDir" -ForegroundColor Green
} catch {
    Write-Host "[INFO] Exclusion Windows Defender ignoree (antivirus tiers ou deja configure)." -ForegroundColor Yellow
}

# Écriture du fichier config.ini (UTF-8 sans BOM)
$IniContent = @"
[API]
lambda_url = $LambdaUrl
api_secret = $ApiSecret

[LABORATOIRE]
labo_id = $LaboId
labo_nom = $LaboNom
dossier_export = $DossierExport
url_portail_defaut = $UrlPortail
tels_labo_ignorer = $TelsLabo
anti_doublon_heures = $AntiDoublon

[EXTRACTION_SIL]
regex_dossier = (?:N[\xB0o]?\s*)?(?:Dossier|Demande|R[\xE9e]f|Ref|Bilan|Code|ID)\s*[:#\xB0-]?\s*([A-Z0-9/_-]{3,})
regex_patient = (?:Patient|Nom\s*(?:&|et)?\s*Pr[\xE9e]nom|Nom|B[\xE9e]n[\xE9e]ficiaire)\s*[:#-]?\s*([A-Za-z\xC0-\xFF.'-]+(?:[^\S\r\n]+[A-Za-z\xC0-\xFF.'-]+)*)
"@

$Utf8NoBom = New-Object System.Text.UTF8Encoding($false)
[System.IO.File]::WriteAllText($ConfigPath, $IniContent, $Utf8NoBom)
Write-Host "[OK] Fichier config.ini genere." -ForegroundColor Green

# Création du raccourci de démarrage automatique Windows
$StartupDir = [Environment]::GetFolderPath("Startup")
$ShortcutPath = Join-Path $StartupDir "Pharmakode Agent.lnk"
$WshShell = New-Object -ComObject WScript.Shell
$Shortcut = $WshShell.CreateShortcut($ShortcutPath)
$Shortcut.TargetPath = $TargetExe
$Shortcut.WorkingDirectory = $InstallDir
$Shortcut.Description = "Agent de notification WhatsApp Pharmakode"
$Shortcut.Save()
Write-Host "[OK] Demarrage automatique Windows configure." -ForegroundColor Green

# Lancement immédiat de l'agent en arrière-plan
Start-Process -FilePath $TargetExe -WorkingDirectory $InstallDir
Start-Sleep -Seconds 2

$ProcessusActif = Get-Process -Name "agent_pharmakode" -ErrorAction SilentlyContinue
Write-Host ""
if ($ProcessusActif) {
    Write-Host "============================================================" -ForegroundColor Green
    Write-Host "   INSTALLATION REUSSIE ! L'AGENT EST ACTIF EN ARRIERE-PLAN " -ForegroundColor Green
    Write-Host "============================================================" -ForegroundColor Green
    Write-Host "Labo ID   : $LaboId"
    Write-Host "Labo Nom  : $LaboNom"
    Write-Host "Surveille : $DossierExport"
    Write-Host "Journal   : $InstallDir\pharmakode.log"
} else {
    Write-Host "[ATTENTION] L'agent ne semble pas actif. Verifiez $InstallDir\pharmakode.log" -ForegroundColor Red
}