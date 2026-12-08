# ============================================================
#  ORBS - Discord Orb Farm
#  Injecte Vencord + OrionQuests dans ton installation Discord.
#
#  Usage :
#    .\Install-Orbs.ps1                     installe et redemarre Discord
#    .\Install-Orbs.ps1 -NoRestart          installe sans fermer Discord
#    .\Install-Orbs.ps1 -Uninstall          restaure Discord d'origine
#    .\Install-Orbs.ps1 -DiscordPath "C:\..."   cible une install precise
# ============================================================

[CmdletBinding()]
param(
    [string[]]$DiscordPath = @(),
    [switch]$Uninstall,
    [switch]$Fast,
    [switch]$NoSlowmode,
    [switch]$NoRestart
)

$ErrorActionPreference = "Stop"
$ProgressPreference = "SilentlyContinue"
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12

# --- Constantes -------------------------------------------------------------
# Bundle Orion v4.11.6 : Vencord 383409e6 (updater off) + plugin OrionQuests.
# Source : github.com/nyxxbit/discord-quest-completer (MIT / GPL-3 pour Vencord).
$BundleVersion = "v4.11.6"
$BundleUrl = "https://github.com/nyxxbit/discord-quest-completer/releases/download/$BundleVersion/orion-vencord-bundle-$BundleVersion.zip"
$BundleSha = "BCBD9FFD026E5324220FB273CE61046795C3E29A92F33239CB59B2100D1D689C"
$RequiredDistFiles = @("patcher.js", "preload.js", "renderer.js", "renderer.css")

$AppDataDir = [Environment]::GetFolderPath("ApplicationData")
$VencordDir = Join-Path $AppDataDir "Vencord"
$DistDir = Join-Path $VencordDir "dist"
$SettingsDir = Join-Path $VencordDir "settings"
$SettingsFile = Join-Path $SettingsDir "settings.json"

$script:ClientNames = @("Discord", "DiscordPTB", "DiscordCanary", "DiscordSystemHelper")

# --- Sortie -----------------------------------------------------------------
function Write-Step([string]$Message) { Write-Host "  [ orbs ] $Message" -ForegroundColor Cyan }
function Write-Ok([string]$Message) { Write-Host "  [  ok  ] $Message" -ForegroundColor Green }
function Write-Warn([string]$Message) { Write-Host "  [ warn ] $Message" -ForegroundColor Yellow }
function Fail([string]$Message) {
    Write-Host "  [ fail ] $Message" -ForegroundColor Red
    exit 1
}

# --- Détection des installations Discord ------------------------------------
function Get-AppFolder([string]$Root) {
    $apps = @(Get-ChildItem -LiteralPath $Root -Directory -Filter "app-*" -ErrorAction SilentlyContinue |
        Sort-Object { try { [version]($_.Name -replace '^app-', '') } catch { [version]"0.0.0" } })
    for ($i = $apps.Count - 1; $i -ge 0; $i--) {
        $resources = Join-Path $apps[$i].FullName "resources"
        if ((Test-Path (Join-Path $resources "app.asar")) -or (Test-Path (Join-Path $resources "_app.asar"))) {
            return $apps[$i].FullName
        }
    }
    return $null
}

function Get-DiscordInstalls {
    $roots = New-Object System.Collections.Generic.List[string]
    if ($DiscordPath.Count -gt 0) {
        foreach ($p in $DiscordPath) { $roots.Add($p) }
    } else {
        $local = Join-Path $env:LOCALAPPDATA "Discord"
        if (Test-Path $local) { $roots.Add($local) }
        # Copie portable posée à côté du dossier ORBS, si elle existe.
        $portable = Join-Path (Split-Path -Parent $PSScriptRoot) "Discord"
        if (Test-Path $portable) { $roots.Add($portable) }
    }

    $installs = New-Object System.Collections.Generic.List[object]
    foreach ($root in $roots) {
        if (-not (Test-Path $root)) { Write-Warn "Chemin absent: $root"; continue }
        $full = (Resolve-Path -LiteralPath $root).Path

        # Accepte aussi un chemin pointant directement sur app-X.
        if ((Split-Path -Leaf $full) -like "app-*" -and (Test-Path (Join-Path $full "resources"))) {
            $appDir = $full
            $full = Split-Path -Parent $full
        } else {
            $appDir = Get-AppFolder $full
        }

        if (-not $appDir) { Write-Warn "Aucun app-* exploitable dans: $full"; continue }
        $resources = Join-Path $appDir "resources"
        $installs.Add([pscustomobject]@{
            Root      = $full
            App       = $appDir
            Resources = $resources
        })
    }
    return $installs
}

# --- Processus Discord ------------------------------------------------------
function Stop-DiscordClients {
    $stopped = @()
    foreach ($name in $script:ClientNames) {
        $procs = @(Get-Process -Name $name -ErrorAction SilentlyContinue)
        if ($procs.Count -gt 0) {
            $stopped += $procs
            $procs | Stop-Process -Force -ErrorAction SilentlyContinue
        }
    }
    if ($stopped.Count -gt 0) {
        # Attendre la sortie complete : un process qui flush ses settings apres
        # notre ecriture ecraserait les valeurs (course vue sur watchForEnrollments).
        $deadline = (Get-Date).AddSeconds(12)
        while ((Get-Date) -lt $deadline) {
            $alive = @(Get-Process -Name $script:ClientNames -ErrorAction SilentlyContinue)
            if ($alive.Count -eq 0) { break }
            $alive | Stop-Process -Force -ErrorAction SilentlyContinue
            Start-Sleep -Milliseconds 500
        }
        Start-Sleep -Seconds 1
    }
    return $stopped.Count
}

function Get-RunningRoots($installs) {
    $roots = @()
    foreach ($proc in @(Get-Process -Name "Discord", "DiscordPTB", "DiscordCanary" -ErrorAction SilentlyContinue)) {
        if (-not $proc.Path) { continue }
        foreach ($install in $installs) {
            if ($proc.Path.StartsWith($install.Root, [StringComparison]::OrdinalIgnoreCase)) {
                if ($roots -notcontains $install.Root) { $roots += $install.Root }
            }
        }
    }
    return $roots
}

function Start-DiscordInstall([string]$Root) {
    $leaf = Split-Path -Leaf $Root
    $exe = switch ($leaf) {
        "DiscordPTB" { "DiscordPTB.exe" }
        "DiscordCanary" { "DiscordCanary.exe" }
        default { "Discord.exe" }
    }
    $update = Join-Path $Root "Update.exe"
    if (Test-Path $update) {
        Start-Process -FilePath $update -ArgumentList "--processStart", $exe | Out-Null
        return
    }
    $app = Get-AppFolder $Root
    if ($app) { Start-Process -FilePath (Join-Path $app $exe) | Out-Null }
}

# --- Asar -------------------------------------------------------------------
# Un app.asar de chargement pèse < 8 Ko et contient le chemin du patcher.
function Test-PatcherAsar([string]$Path) {
    if (-not (Test-Path $Path)) { return $false }
    if ((Get-Item -LiteralPath $Path).Length -gt 8192) { return $false }
    $text = [Text.Encoding]::UTF8.GetString([IO.File]::ReadAllBytes($Path))
    return ($text -match 'patcher\.js' -or $text -match 'Vencord')
}

# Reproduit exactement l'asar minimal de VencordInstaller (app_asar.go) :
# en-tête 16 octets, JSON aligné sur 4, puis index.js et package.json.
function Write-PatcherAsar([string]$OutFile, [string]$PatcherPath) {
    $packageJson = "{`n`t`"name`": `"discord`",`n`t`"main`": `"index.js`"`n}"
    $indexJs = 'require(' + (ConvertTo-Json -InputObject $PatcherPath -Compress) + ')'

    $indexBytes = [Text.Encoding]::UTF8.GetBytes($indexJs)
    $packageBytes = [Text.Encoding]::UTF8.GetBytes($packageJson)

    $header = '{"files":{"index.js":{"size":' + $indexBytes.Length +
        ',"offset":"0"},"package.json":{"size":' + $packageBytes.Length +
        ',"offset":"' + $indexBytes.Length + '"}}}'
    $headerBytes = [Text.Encoding]::UTF8.GetBytes($header)
    $headerLength = $headerBytes.Length
    $aligned = ($headerLength + 3) -band (-bnot 3)
    $headerSize = $aligned + 8
    $headerObjectSize = $aligned + 4
    $headerPadded = $header + ("0" * ($aligned - $headerLength))

    $stream = [IO.File]::Create($OutFile)
    $writer = New-Object IO.BinaryWriter($stream)
    try {
        $writer.Write([uint32]4)
        $writer.Write([uint32]$headerSize)
        $writer.Write([uint32]$headerObjectSize)
        $writer.Write([uint32]$headerLength)
        $writer.Write([Text.Encoding]::UTF8.GetBytes($headerPadded))
        $writer.Write($indexBytes)
        $writer.Write($packageBytes)
    } finally {
        $writer.Dispose()
        $stream.Dispose()
    }
}

function Install-ClientPatch($Install) {
    $res = $Install.Resources
    $app = Join-Path $res "app.asar"
    $orig = Join-Path $res "_app.asar"
    $patcher = Join-Path $DistDir "patcher.js"

    if ((Test-Path $app) -and (Test-PatcherAsar $app)) {
        Write-Ok "Patch deja en place: $($Install.App)"
        return
    }

    if (Test-Path $orig) {
        # Un chargeur existant (Vencord officiel) est deja en place, _app.asar est
        # l'original. On reecrit juste le chargeur vers notre dist.
        Write-PatcherAsar $app $patcher
        Write-Ok "Chargeur reecrit: $($Install.App)"
        return
    }

    if (-not (Test-Path $app)) {
        Write-Warn "app.asar introuvable, ignore: $($Install.App)"
        return
    }

    Copy-Item -LiteralPath $app -Destination "$app.orbs-backup" -Force
    Move-Item -LiteralPath $app -Destination $orig
    Write-PatcherAsar $app $patcher
    Write-Ok "Discord patche: $($Install.App)"
}

function Uninstall-ClientPatch($Install) {
    $res = $Install.Resources
    $app = Join-Path $res "app.asar"
    $orig = Join-Path $res "_app.asar"

    if (Test-Path $orig) {
        if (Test-Path $app) { Remove-Item -LiteralPath $app -Force }
        Move-Item -LiteralPath $orig -Destination $app
        Write-Ok "Restaure: $($Install.App)"
    } else {
        Write-Step "Rien a restaurer: $($Install.App)"
    }
    $backup = "$app.orbs-backup"
    if (Test-Path $backup) { Remove-Item -LiteralPath $backup -Force }
}

# --- Moteur -----------------------------------------------------------------
function Install-Engine {
    $work = Join-Path $env:TEMP ("orbs-" + [guid]::NewGuid().ToString("N"))
    New-Item -ItemType Directory -Force -Path $work | Out-Null
    try {
        $zip = Join-Path $work "orion.zip"
        Write-Step "Telechargement du moteur ($BundleVersion)..."
        Invoke-WebRequest -Uri $BundleUrl -OutFile $zip -UseBasicParsing

        $hash = (Get-FileHash -LiteralPath $zip -Algorithm SHA256).Hash
        if ($hash -ne $BundleSha) {
            Fail "Hash du bundle invalide ($hash). Telechargement corrompu ou version deplacee."
        }
        Write-Ok "Bundle verifie (SHA-256)"

        $extract = Join-Path $work "x"
        Expand-Archive -LiteralPath $zip -DestinationPath $extract -Force
        $src = Join-Path $extract "dist"
        foreach ($file in $RequiredDistFiles) {
            $candidate = Join-Path $src $file
            if (-not (Test-Path $candidate) -or (Get-Item $candidate).Length -eq 0) {
                Fail "Bundle incomplet: dist\$file manquant ou vide."
            }
        }

        New-Item -ItemType Directory -Force -Path $DistDir | Out-Null
        $marker = Join-Path $DistDir ".orion"

        $hasFiles = [bool](Get-ChildItem -LiteralPath $DistDir -Force -ErrorAction SilentlyContinue | Select-Object -First 1)
        if ($hasFiles -and -not (Test-Path $marker)) {
            $backup = "$DistDir.backup-" + (Get-Date -Format "yyyyMMdd-HHmmss")
            Copy-Item -LiteralPath $DistDir -Destination $backup -Recurse -Force
            Write-Ok "Ancien dist sauvegarde: $backup"
        }

        Get-ChildItem -LiteralPath $DistDir -Force -ErrorAction SilentlyContinue |
            Remove-Item -Recurse -Force
        Copy-Item -Path (Join-Path $src "*") -Destination $DistDir -Recurse -Force
        Set-Content -LiteralPath $marker -Value $BundleVersion -NoNewline -Encoding ASCII
        if (Test-Path (Join-Path $VencordDir ".orbs-noslowmode")) { Enable-NoSlowmode }
        Write-Ok "Moteur installe: $DistDir"
    } finally {
        Remove-Item -LiteralPath $work -Recurse -Force -ErrorAction SilentlyContinue
    }
}

function Set-OrionSettings {    param([switch]$Speed)
    New-Item -ItemType Directory -Force -Path $SettingsDir | Out-Null

    $root = $null
    if (Test-Path $SettingsFile) {
        try { $root = Get-Content -LiteralPath $SettingsFile -Raw -ErrorAction Stop | ConvertFrom-Json }
        catch { $root = $null }
    }
    if ($null -eq $root -or $root -isnot [pscustomobject]) { $root = [pscustomobject]@{} }

    if (-not ($root.PSObject.Properties.Name -contains "plugins") -or $null -eq $root.plugins) {
        $root | Add-Member -NotePropertyName "plugins" -NotePropertyValue ([pscustomobject]@{}) -Force
    }
    $plugins = $root.plugins

    if (-not ($plugins.PSObject.Properties.Name -contains "OrionQuests") -or $null -eq $plugins.OrionQuests) {
        $plugins | Add-Member -NotePropertyName "OrionQuests" -NotePropertyValue ([pscustomobject]@{}) -Force
    }
    $orion = $plugins.OrionQuests

    $wanted = [ordered]@{
        enabled             = $true
        autoStart           = $true
        autoEnroll          = $true
        orbQuestsOnly       = $true
        tryToClaimReward    = $true
        watchForEnrollments = $false
    }
    foreach ($key in $wanted.Keys) {
        $orion | Add-Member -NotePropertyName $key -NotePropertyValue $wanted[$key] -Force
    }
    if ($Speed) {
        # tk() prend Math.Max(1, valeur) sans plafond : le scheduler honore ces nombres.
        # Il espace les demarrages de 1,5 a 4 s et la couche traffic gere les 429.
        $boost = [ordered]@{
            videoConcurrency    = 100
            # Le credit de temps de jeu suit un seul jeu visible a la fois :
            # lancer 100 taches jeu les parque a 0/93 % et peut les faire
            # expirer a 25 min. Une seule tache jeu = credit plein, puis suivante.
            gameConcurrency     = 1
            playSessionTail     = 0
            watchForEnrollments = $true
        }
        foreach ($key in $boost.Keys) {
            $orion | Add-Member -NotePropertyName $key -NotePropertyValue $boost[$key] -Force
        }
    }

    $json = $root | ConvertTo-Json -Depth 32
    # UTF8 sans BOM : JSON.parse de Node casse sur un BOM.
    [IO.File]::WriteAllText($SettingsFile, $json, (New-Object Text.UTF8Encoding($false)))
    Write-Ok "Reglages: OrionQuests actif, orb-only, auto-start, auto-claim"
}

function Enable-NoSlowmode {
    $renderer = Join-Path $DistDir "renderer.js"
    if (-not (Test-Path $renderer)) { Fail "renderer.js introuvable: $DistDir" }
    $existing = [IO.File]::ReadAllText($renderer, [Text.Encoding]::UTF8)
    if ($existing -notmatch 'ORBS-NOSLOWMODE') {
        $backup = "$renderer.orbs-backup"
        if (-not (Test-Path $backup)) { Copy-Item -LiteralPath $renderer -Destination $backup -Force }
        $snippet = @'
/* ORBS-NOSLOWMODE */
(() => {
    if (window.__orbsNoSlowmode) return;
    window.__orbsNoSlowmode = true;
    const RE = /mollo l'asticot|trop rapidement|sending messages too fast|slow down/i;
    const dismiss = () => {
        for (const dialog of document.querySelectorAll('[role="dialog"],[aria-modal="true"]')) {
            if (!RE.test(dialog.textContent || "")) continue;
            // Microtache = avant le paint de la frame : le dialogue ne s'affiche jamais.
            dialog.style.setProperty("display", "none", "important");
            const close = dialog.querySelector('button[aria-label="Fermer"],button[aria-label="Close"],button[aria-label="Schliessen"]');
            if (close) { close.click(); continue; }
            document.dispatchEvent(new KeyboardEvent("keydown", { key: "Escape", code: "Escape", keyCode: 27, which: 27, bubbles: true }));
        }
    };
    new MutationObserver(dismiss).observe(document, { childList: true, subtree: true });
    dismiss();
})();
'@
        [IO.File]::AppendAllText($renderer, "`r`n" + $snippet + "`r`n", (New-Object Text.UTF8Encoding($false)))
    }
    Set-Content -LiteralPath (Join-Path $VencordDir ".orbs-noslowmode") -Value "1" -NoNewline -Encoding ASCII
    Write-Ok "Popup 'mollo l'asticot' : fermeture auto armee"
}

function Restore-EngineBackup {
    $parent = Split-Path -Parent $DistDir
    $backup = Get-ChildItem -LiteralPath $parent -Directory -Filter "dist.backup-*" -ErrorAction SilentlyContinue |
        Sort-Object Name -Descending | Select-Object -First 1
    if ($backup) {
        Remove-Item -LiteralPath $DistDir -Recurse -Force -ErrorAction SilentlyContinue
        Move-Item -LiteralPath $backup.FullName -Destination $DistDir
        Write-Ok "Ancien Vencord restaure: $($backup.FullName)"
    } elseif (Test-Path $DistDir) {
        Remove-Item -LiteralPath $DistDir -Recurse -Force
        Write-Ok "Moteur retire"
    }
}

# --- Main -------------------------------------------------------------------
Write-Host ""
Write-Host "  ============================================" -ForegroundColor DarkCyan
Write-Host "   ORBS - Discord Orb Farm" -ForegroundColor Cyan
Write-Host "  ============================================" -ForegroundColor DarkCyan
Write-Host ""

$installs = @(Get-DiscordInstalls)
if ($installs.Count -eq 0) {
    Fail "Aucune installation Discord trouvee. Passe -DiscordPath 'C:\chemin\vers\Discord'."
}

Write-Step "Installations ciblees:"
foreach ($i in $installs) { Write-Host "           $($i.App)" }

if ($Uninstall) {
    if (-not $NoRestart) {
        if ((Stop-DiscordClients) -gt 0) { Write-Step "Discord ferme" }
    }
    foreach ($i in $installs) { Uninstall-ClientPatch $i }
    Restore-EngineBackup
    Write-Host ""
    Write-Host "  Discord est revenu a l'etat d'origine. Relance-le." -ForegroundColor Green
    exit 0
}

if ($NoSlowmode) {
    $runningRoots = @(Get-RunningRoots $installs)
    if (-not $NoRestart) {
        if ((Stop-DiscordClients) -gt 0) { Write-Step "Discord ferme" }
    } elseif ($runningRoots.Count -gt 0) {
        Write-Warn "Discord tourne : le patch s'appliquera a la prochaine ouverture."
    }
    Enable-NoSlowmode
    Write-Host ""
    Write-Host "  Le popup se ferme seul. La limite de debit, elle, reste cote serveur." -ForegroundColor DarkGray
    Write-Host ""
    if ($NoRestart) {
        Write-Host "  Relance Discord pour charger le patch." -ForegroundColor Yellow
    } else {
        $toStart = if ($runningRoots.Count -gt 0) { $runningRoots } else { @($installs[0].Root) }
        foreach ($root in ($toStart | Select-Object -Unique)) {
            Write-Step "Relance Discord: $root"
            Start-DiscordInstall $root
        }
    }
    exit 0
}

if ($Fast) {
    $runningRoots = @(Get-RunningRoots $installs)
    if ($NoRestart -and $runningRoots.Count -gt 0) {
        Write-Warn "Discord tourne : il ecrasera ces reglages. Ferme-le, ou relance sans -NoRestart."
    }
    if (-not $NoRestart) {
        if ((Stop-DiscordClients) -gt 0) { Write-Step "Discord ferme" }
    }
    Set-OrionSettings -Speed
    try { Get-Content -LiteralPath $SettingsFile -Raw | ConvertFrom-Json | Out-Null }
    catch { Fail "settings.json illisible apres ecriture." }

    Write-Host ""
    Write-Host "  Vitesse : videos en parallele, jeux un par un, tail 0." -ForegroundColor Green
    Write-Host "  Le temps d'une quete reste celui du serveur Discord." -ForegroundColor DarkGray
    Write-Host ""
    if ($NoRestart) {
        Write-Host "  Relance Discord pour appliquer." -ForegroundColor Yellow
    } else {
        $toStart = if ($runningRoots.Count -gt 0) { $runningRoots } else { @($installs[0].Root) }
        foreach ($root in ($toStart | Select-Object -Unique)) {
            Write-Step "Relance Discord: $root"
            Start-DiscordInstall $root
        }
    }
    exit 0
}

# Ouvre le client avant de toucher aux fichiers ? Non : on ferme d'abord.
$runningRoots = @(Get-RunningRoots $installs)
if ($NoRestart -and $runningRoots.Count -gt 0) {
    Fail "Discord tourne depuis une install cible. Ferme-le, ou relance sans -NoRestart."
}
if (-not $NoRestart) {
    if ((Stop-DiscordClients) -gt 0) { Write-Step "Discord ferme pour patcher" }
}

Install-Engine
Set-OrionSettings

foreach ($i in $installs) { Install-ClientPatch $i }

# --- Verification -----------------------------------------------------------
$errors = @()
foreach ($i in $installs) {
    $app = Join-Path $i.Resources "app.asar"
    $orig = Join-Path $i.Resources "_app.asar"
    if (-not (Test-PatcherAsar $app)) { $errors += "chargeur absent: $app" }
    if (-not (Test-Path $orig)) { $errors += "_app.asar absent: $orig" }
}
if (-not (Test-Path (Join-Path $DistDir "patcher.js"))) { $errors += "patcher.js absent: $DistDir" }
try { Get-Content -LiteralPath $SettingsFile -Raw | ConvertFrom-Json | Out-Null }
catch { $errors += "settings.json illisible" }

if ($errors.Count -gt 0) {
    foreach ($e in $errors) { Write-Warn $e }
    Fail "Installation incomplete."
}

Write-Host ""
Write-Ok "Moteur   $DistDir"
foreach ($i in $installs) { Write-Ok "Patch    $($i.App)" }
Write-Ok "Reglages $SettingsFile"
Write-Host ""

if ($NoRestart) {
    Write-Host "  Relance Discord pour charger le mod." -ForegroundColor Yellow
} else {
    $toStart = if ($runningRoots.Count -gt 0) { $runningRoots } else { @($installs[0].Root) }
    foreach ($root in ($toStart | Select-Object -Unique)) {
        Write-Step "Relance Discord: $root"
        Start-DiscordInstall $root
    }
    Write-Host ""
    Write-Host "  Dans Discord : /orion status   (solde + quetes)" -ForegroundColor Green
    Write-Host "                /orion start    (relance le farm)" -ForegroundColor Green
}
Write-Host ""
