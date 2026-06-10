<#
AfrikaSSTool
Minecraft mod scanner for suspicious hacked-client indicators.

Notes:
- This tool never deletes or changes mods.
- It uses heuristic checks, so it can flag suspicious indicators but cannot prove every mod is safe.
- High Risk is reserved for strong signs such as known client names, cheat feature names, or suspicious mod metadata.
#>

$ErrorActionPreference = "SilentlyContinue"
Add-Type -AssemblyName System.IO.Compression.FileSystem | Out-Null

$Line = "======================================================================================"

function Write-GradientText {
    param([Parameter(Mandatory = $true)][string]$Text)

    $start = @{ R = 255; G = 35; B = 75 }
    $end = @{ R = 255; G = 95; B = 220 }
    $chars = $Text.ToCharArray()
    $steps = [Math]::Max($chars.Length - 1, 1)
    $esc = [char]27

    for ($i = 0; $i -lt $chars.Length; $i++) {
        $t = $i / $steps
        $r = [int]($start.R + (($end.R - $start.R) * $t))
        $g = [int]($start.G + (($end.G - $start.G) * $t))
        $b = [int]($start.B + (($end.B - $start.B) * $t))
        Write-Host "$esc[38;2;$r;$g;$b`m$($chars[$i])$esc[0m" -NoNewline
    }
    Write-Host ""
}

function Write-GradientBlock {
    param([Parameter(Mandatory = $true)][string]$Text)

    $Text -split "`r?`n" | ForEach-Object {
        if ([string]::IsNullOrWhiteSpace($_)) {
            Write-Host ""
        }
        else {
            Write-GradientText $_
        }
    }
}

function Show-Intro {
    Clear-Host
    Write-Host ""
    Write-Host $Line -ForegroundColor DarkGray

    $title = @'
      AAAAA   FFFFFF  RRRRR    III  K   K   AAAAA    SSSSS   SSSSS
     A     A  F       R    R    I   K  K   A     A  S       S
     AAAAAAA  FFFFF   RRRRR     I   KKK    AAAAAAA   SSSS    SSSS
     A     A  F       R   R     I   K  K   A     A       S       S
     A     A  F       R    R   III  K   K  A     A  SSSSS   SSSSS

                       T O O L   //   M O D   S C A N N E R
'@
    Write-Host $title -ForegroundColor Magenta
    Write-GradientText "                         A F R I K A S S T O O L"
    Write-Host $Line -ForegroundColor DarkGray

    $cat = @'

                         /\_/\
                    ____/ o o \____
                  /      = ^ =      \
                 /   MINECRAFT MOD   \
                /      SCAN CAT       \
                \_____________________/
                   /  /         \  \
                  /__/           \__\

'@
    Write-Host $cat -ForegroundColor Magenta
    Write-Host "  Official creator: BestOfAfrika" -ForegroundColor Cyan
    Write-Host "  Modrinth: https://modrinth.com/BestOfAfrika" -ForegroundColor DarkCyan

    Write-Host $Line -ForegroundColor DarkGray
    Write-Host "  WHAT THIS TOOL DOES" -ForegroundColor Cyan
    Write-Host $Line -ForegroundColor DarkGray
    Write-Host "  - Scans Minecraft .jar mod files inside your mods folder." -ForegroundColor Gray
    Write-Host "  - Checks mod file names, jar contents, mod metadata, mixin files, and client class paths." -ForegroundColor Gray
    Write-Host "  - Sorts results into High Risk, Suspicious, Low Signal, and Clean-Looking." -ForegroundColor Gray
    Write-Host "  - Groups evidence into categories like Combat, Movement / Render, Utility, Known Client," -ForegroundColor Gray
    Write-Host "    Client Menu, Client Structure, Obfuscation, and Archive Issue." -ForegroundColor Gray
    Write-Host "  - Shows likely client modules when a mod contains a client/module folder structure." -ForegroundColor Gray
    Write-Host "  - Keeps the scan output short, then shows clean details only for flagged mods." -ForegroundColor Gray
    Write-Host ""
    Write-Host "  IMPORTANT" -ForegroundColor Yellow
    Write-Host "  - This does not delete, edit, upload, or move any files." -ForegroundColor Gray
    Write-Host "  - This is not a full antivirus. It finds common hacked-client indicators." -ForegroundColor Gray
    Write-Host "  - A clean result lowers suspicion, but it cannot prove a mod is 100% safe." -ForegroundColor Gray
    Write-Host $Line -ForegroundColor DarkGray
}

function Write-Section {
    param(
        [string]$Title,
        [ConsoleColor]$Color = "Magenta"
    )

    Write-Host ""
    Write-Host $Line -ForegroundColor DarkGray
    Write-Host ("  {0}" -f $Title) -ForegroundColor $Color
    Write-Host $Line -ForegroundColor DarkGray
}

function Write-Status {
    param([string]$Text)
    Write-Host ("  > {0}" -f $Text) -ForegroundColor Cyan
}

function Format-DisplayPath {
    param([string]$Path)

    if ([string]::IsNullOrWhiteSpace($Path)) {
        return ""
    }

    $display = $Path
    if ($env:APPDATA) {
        $display = $display.Replace($env:APPDATA, "%APPDATA%")
    }
    if ($env:LOCALAPPDATA) {
        $display = $display.Replace($env:LOCALAPPDATA, "%LOCALAPPDATA%")
    }
    if ($env:USERPROFILE) {
        $display = $display.Replace($env:USERPROFILE, "%USERPROFILE%")
    }

    return $display
}

function Get-DefaultMinecraftPath {
    $possiblePaths = @(
        (Join-Path $env:APPDATA ".minecraft"),
        (Join-Path $env:USERPROFILE "AppData\Roaming\.minecraft")
    )

    foreach ($path in $possiblePaths) {
        if ($path -and (Test-Path -LiteralPath $path)) {
            return $path
        }
    }

    return $null
}

function Resolve-ModFolder {
    param([string]$InputPath)

    if ([string]::IsNullOrWhiteSpace($InputPath)) {
        $InputPath = Get-DefaultMinecraftPath
    }

    if ([string]::IsNullOrWhiteSpace($InputPath)) {
        return $null
    }

    $InputPath = $InputPath.Trim().Trim('"')
    if (-not (Test-Path -LiteralPath $InputPath)) {
        return $null
    }

    $item = Get-Item -LiteralPath $InputPath
    if (-not $item.PSIsContainer) {
        return $null
    }

    if ((Split-Path -Leaf $item.FullName) -ieq "mods") {
        return $item.FullName
    }

    $modsPath = Join-Path $item.FullName "mods"
    if (Test-Path -LiteralPath $modsPath) {
        return (Get-Item -LiteralPath $modsPath).FullName
    }

    return $item.FullName
}

function Get-EntryText {
    param(
        [System.IO.Compression.ZipArchiveEntry]$Entry,
        [int]$MaxBytes = 768000
    )

    try {
        if ($Entry.Length -gt $MaxBytes) {
            return ""
        }

        $stream = $Entry.Open()
        try {
            $reader = New-Object System.IO.StreamReader($stream, [System.Text.Encoding]::UTF8, $true)
            return $reader.ReadToEnd()
        }
        finally {
            if ($reader) { $reader.Dispose() }
            if ($stream) { $stream.Dispose() }
        }
    }
    catch {
        return ""
    }
}

function Add-Finding {
    param(
        [System.Collections.Generic.List[object]]$Findings,
        [string]$Severity,
        [string]$Category,
        [string]$Evidence,
        [string]$Location
    )

    $key = "$Severity|$Category|$Evidence|$Location"
    foreach ($finding in $Findings) {
        if ($finding.Key -eq $key) {
            return
        }
    }

    $Findings.Add([pscustomobject]@{
        Key = $key
        Severity = $Severity
        Category = $Category
        Evidence = $Evidence
        Location = $Location
    })
}

function Test-Patterns {
    param(
        [string]$Text,
        [object[]]$Patterns
    )

    foreach ($pattern in $Patterns) {
        if ($Text -match $pattern.Pattern) {
            return $pattern
        }
    }

    return $null
}

function Get-ModuleSignatures {
    return @(
        [pscustomobject]@{ Category = "Combat"; ModuleName = "AutoCrystal"; Pattern = "(?i)(auto[\s._-]*crystal|crystal[\s._-]*aura|placeInterval|breakInterval)" },
        [pscustomobject]@{ Category = "Combat"; ModuleName = "HitCrystal"; Pattern = "(?i)(hit[\s._-]*crystal|auto[\s._-]*hit[\s._-]*crystal)" },
        [pscustomobject]@{ Category = "Combat"; ModuleName = "TriggerBot"; Pattern = "(?i)(trigger[\s._-]*bot|triggerbot)" },
        [pscustomobject]@{ Category = "Combat"; ModuleName = "AimAssist"; Pattern = "(?i)(aim[\s._-]*assist|silent[\s._-]*aim|aim[\s._-]*bot|aimbot)" },
        [pscustomobject]@{ Category = "Combat"; ModuleName = "KillAura"; Pattern = "(?i)(kill[\s._-]*aura|killaura|click[\s._-]*aura|forcefield)" },
        [pscustomobject]@{ Category = "Combat"; ModuleName = "Reach"; Pattern = "(?i)(reach[\s._-]*distance|reachhack|long[\s._-]*reach)" },
        [pscustomobject]@{ Category = "Combat"; ModuleName = "AutoTotem"; Pattern = "(?i)(auto[\s._-]*totem|inventory[\s._-]*totem|hover[\s._-]*totem|force[\s._-]*totem)" },
        [pscustomobject]@{ Category = "Combat"; ModuleName = "AutoAnchor"; Pattern = "(?i)(auto[\s._-]*anchor|double[\s._-]*anchor|anchor[\s._-]*macro|safe[\s._-]*anchor)" },
        [pscustomobject]@{ Category = "Combat"; ModuleName = "ShieldBreaker"; Pattern = "(?i)(shield[\s._-]*(breaker|disabler)|auto[\s._-]*mace|mace[\s._-]*swap)" },
        [pscustomobject]@{ Category = "Movement"; ModuleName = "Freecam"; Pattern = "(?i)(free[\s._-]*cam|freecam|no[\s._-]*clip|noclip)" },
        [pscustomobject]@{ Category = "Movement"; ModuleName = "Fly"; Pattern = "(?i)(fly[\s._-]*hack|packet[\s._-]*fly|boat[\s._-]*fly|creative[\s._-]*flight)" },
        [pscustomobject]@{ Category = "Movement"; ModuleName = "Speed"; Pattern = "(?i)(speed[\s._-]*hack|bhop|bunny[\s._-]*hop|timer)" },
        [pscustomobject]@{ Category = "Movement"; ModuleName = "NoFall"; Pattern = "(?i)(no[\s._-]*fall|nofall|anti[\s._-]*fall|safe[\s._-]*fall)" },
        [pscustomobject]@{ Category = "Movement"; ModuleName = "NoSlow"; Pattern = "(?i)(no[\s._-]*slow|noslow|no[\s._-]*web|anti[\s._-]*web)" },
        [pscustomobject]@{ Category = "Movement"; ModuleName = "Scaffold"; Pattern = "(?i)(scaffold|fast[\s._-]*bridge|auto[\s._-]*bridge)" },
        [pscustomobject]@{ Category = "Render"; ModuleName = "ESP"; Pattern = "(?i)(player[\s._-]*esp|mob[\s._-]*esp|item[\s._-]*esp|storage[\s._-]*esp|chest[\s._-]*esp|block[\s._-]*esp|\besp\b)" },
        [pscustomobject]@{ Category = "Render"; ModuleName = "XRay"; Pattern = "(?i)(xray|x-ray|ore[\s._-]*finder|ore[\s._-]*esp|cave[\s._-]*finder)" },
        [pscustomobject]@{ Category = "Render"; ModuleName = "Tracers"; Pattern = "(?i)(tracers|nametags|target[\s._-]*hud)" },
        [pscustomobject]@{ Category = "World"; ModuleName = "Nuker"; Pattern = "(?i)(nuker|instant[\s._-]*break|packet[\s._-]*mine)" },
        [pscustomobject]@{ Category = "Inventory"; ModuleName = "ChestStealer"; Pattern = "(?i)(chest[\s._-]*steal|chest[\s._-]*stealer|inv[\s._-]*manager|auto[\s._-]*armor)" },
        [pscustomobject]@{ Category = "Utility"; ModuleName = "FakeLag"; Pattern = "(?i)(fake[\s._-]*lag|ping[\s._-]*spoof|fake[\s._-]*ping)" },
        [pscustomobject]@{ Category = "Utility"; ModuleName = "AutoClicker"; Pattern = "(?i)(auto[\s._-]*clicker|double[\s._-]*clicker|jitter[\s._-]*click|cps[\s._-]*boost)" },
        [pscustomobject]@{ Category = "Utility"; ModuleName = "SelfDestruct"; Pattern = "(?i)(self[\s._-]*destruct|hide[\s._-]*client)" },
        [pscustomobject]@{ Category = "Dangerous"; ModuleName = "TokenLogger"; Pattern = "(?i)(token[\s._-]*(logger|grabber)|discord[\s._-]*token|session[\s._-]*stealer|keylogger|backdoor|reverse[\s._-]*shell)" }
    )
}

function Convert-ClassNameToModuleName {
    param([string]$ClassName)

    $name = [System.IO.Path]::GetFileNameWithoutExtension($ClassName)
    if ([string]::IsNullOrWhiteSpace($name)) {
        return $null
    }

    if ($name -match "\$") {
        $name = ($name -split "\$")[0]
    }

    if ($name -match "^(Module|Modules|Category|Setting|Settings|Mode|Manager|Registry|ClickGui|ClickGUI|Hud|HUD)$") {
        return $null
    }

    return $name
}

function Add-ModuleGuess {
    param(
        [System.Collections.Generic.List[object]]$Modules,
        [string]$Category,
        [string]$Name,
        [string]$Location
    )

    if ([string]::IsNullOrWhiteSpace($Name)) {
        return
    }

    $key = "$Category|$Name"
    foreach ($module in $Modules) {
        if ($module.Key -eq $key) {
            return
        }
    }

    $Modules.Add([pscustomobject]@{
        Key = $key
        Category = $Category
        Name = $Name
        Location = $Location
    })
}

function Add-ModuleFromPattern {
    param(
        [System.Collections.Generic.List[object]]$Modules,
        [object]$Pattern,
        [string]$Location
    )

    if (-not $Pattern) {
        return
    }

    Add-ModuleGuess -Modules $Modules -Category $Pattern.Category -Name $Pattern.ModuleName -Location $Location
}

function Get-RiskFromFindings {
    param([object[]]$Findings)

    $highCount = @($Findings | Where-Object { $_.Severity -eq "High" }).Count
    $mediumCount = @($Findings | Where-Object { $_.Severity -eq "Medium" }).Count
    $lowCount = @($Findings | Where-Object { $_.Severity -eq "Low" }).Count

    if ($highCount -gt 0) {
        return "High Risk"
    }
    if ($mediumCount -ge 2 -or ($mediumCount -eq 1 -and $lowCount -ge 2)) {
        return "Suspicious"
    }
    if ($mediumCount -eq 1 -or $lowCount -gt 0) {
        return "Low Signal"
    }

    return "Clean-Looking"
}

function Get-RiskColor {
    param([string]$Risk)

    switch ($Risk) {
        "High Risk" { return "Red" }
        "Suspicious" { return "Yellow" }
        "Low Signal" { return "DarkYellow" }
        default { return "Green" }
    }
}

function Scan-ModJar {
    param([System.IO.FileInfo]$Jar)

    $moduleSignatures = Get-ModuleSignatures
    $knownClientPatterns = @(
        [pscustomobject]@{ Category = "Known Client"; Label = "known client name"; Pattern = "(?i)(^|[^a-z0-9])(meteor[\s._-]*client|wurst|liquid[\s._-]*bounce|rusher[\s._-]*hack|bleach[\s._-]*hack|impact[\s._-]*client|aristois|inertia|future[\s._-]*client|vape[\s._-]*(lite|client)?|rise[\s._-]*client|novoline|fdp[\s._-]*client)([^a-z0-9]|$)" }
    )

    $mediumPatterns = @(
        [pscustomobject]@{ Category = "Client Menu"; Label = "client menu wording"; Pattern = "(?i)(^|[^a-z0-9])(click[\s._-]*gui|array[\s._-]*list|hud[\s._-]*editor|hack[\s._-]*menu|cheat[\s._-]*menu)([^a-z0-9]|$)" },
        [pscustomobject]@{ Category = "Client Structure"; Label = "client module wording"; Pattern = "(?i)(^|[^a-z0-9])(hack|hacks|cheat|cheats|exploit|exploits)([^a-z0-9]|$)" },
        [pscustomobject]@{ Category = "Obfuscation"; Label = "hidden/stealth wording"; Pattern = "(?i)(^|[^a-z0-9])(hidden|stealth|ghost|self[\s._-]*destruct)([^a-z0-9]|$)" }
    )

    $lowPatterns = @(
        [pscustomobject]@{ Category = "Client Internals"; Label = "Minecraft client API reference"; Pattern = "(?i)net\.minecraft\.client" },
        [pscustomobject]@{ Category = "Mixin Internals"; Label = "mixin injection reference"; Pattern = "(?i)org\.spongepowered\.asm\.mixin\.injection" },
        [pscustomobject]@{ Category = "Obfuscation"; Label = "obf wording in file name"; Pattern = "(?i)(^|[^a-z0-9])obf([^a-z0-9]|$)" }
    )

    $metadataNames = @(
        "fabric.mod.json",
        "quilt.mod.json",
        "mcmod.info",
        "META-INF/mods.toml",
        "META-INF/neoforge.mods.toml",
        "META-INF/MANIFEST.MF"
    )

    $findings = New-Object System.Collections.Generic.List[object]
    $metadata = New-Object System.Collections.Generic.List[string]
    $modules = New-Object System.Collections.Generic.List[object]

    $nameClient = Test-Patterns -Text $Jar.Name -Patterns $knownClientPatterns
    if ($nameClient) {
        Add-Finding -Findings $findings -Severity "High" -Category $nameClient.Category -Evidence $nameClient.Label -Location "file name"
    }

    $nameModule = Test-Patterns -Text $Jar.Name -Patterns $moduleSignatures
    if ($nameModule) {
        Add-ModuleFromPattern -Modules $modules -Pattern $nameModule -Location "file name"
        Add-Finding -Findings $findings -Severity "High" -Category $nameModule.Category -Evidence "module signature: $($nameModule.ModuleName)" -Location "file name"
    }

    $nameMedium = Test-Patterns -Text $Jar.Name -Patterns $mediumPatterns
    if ($nameMedium) {
        Add-Finding -Findings $findings -Severity "Medium" -Category $nameMedium.Category -Evidence $nameMedium.Label -Location "file name"
    }

    $nameLow = Test-Patterns -Text $Jar.Name -Patterns $lowPatterns
    if ($nameLow) {
        Add-Finding -Findings $findings -Severity "Low" -Category $nameLow.Category -Evidence $nameLow.Label -Location "file name"
    }

    $readError = $null
    $entryCount = 0

    try {
        $zip = [System.IO.Compression.ZipFile]::OpenRead($Jar.FullName)
        try {
            foreach ($entry in $zip.Entries) {
                $entryCount++
                $entryName = $entry.FullName
                $entryPath = $entryName -replace "\\", "/"
                $entryNameLower = $entryPath.ToLowerInvariant()

                if ($entryNameLower -like "*.class") {
                    $moduleCategory = $null
                    if ($entryNameLower -match "/modules?/([^/]+)/([^/]+)\.class$") {
                        $moduleCategory = $matches[1]
                    }
                    elseif ($entryNameLower -match "/features?/([^/]+)/([^/]+)\.class$") {
                        $moduleCategory = $matches[1]
                    }
                    elseif ($entryNameLower -match "/hacks?/([^/]+)/([^/]+)\.class$") {
                        $moduleCategory = $matches[1]
                    }

                    if ($moduleCategory) {
                        $moduleName = Convert-ClassNameToModuleName -ClassName $entryPath
                        if ($moduleName) {
                            $cleanCategory = (Get-Culture).TextInfo.ToTitleCase(($moduleCategory -replace "[-_]", " "))
                            Add-ModuleGuess -Modules $modules -Category $cleanCategory -Name $moduleName -Location $entryPath
                        }
                    }
                }

                $entryClient = Test-Patterns -Text $entryPath -Patterns $knownClientPatterns
                if ($entryClient) {
                    Add-Finding -Findings $findings -Severity "High" -Category $entryClient.Category -Evidence $entryClient.Label -Location $entryPath
                }

                $entryModule = Test-Patterns -Text $entryPath -Patterns $moduleSignatures
                if ($entryModule) {
                    Add-ModuleFromPattern -Modules $modules -Pattern $entryModule -Location $entryPath
                    Add-Finding -Findings $findings -Severity "High" -Category $entryModule.Category -Evidence "module signature: $($entryModule.ModuleName)" -Location $entryPath
                }

                $entryMedium = Test-Patterns -Text $entryPath -Patterns $mediumPatterns
                if ($entryMedium) {
                    Add-Finding -Findings $findings -Severity "Medium" -Category $entryMedium.Category -Evidence $entryMedium.Label -Location $entryPath
                }

                $isReadableMetadata = ($metadataNames -contains $entryName -or $entryName -like "*.mixins.json")

                if ($isReadableMetadata) {
                    $text = Get-EntryText -Entry $entry
                    if ($text) {
                        if ($metadataNames -contains $entryName) {
                            $short = ($text -replace "\s+", " ").Trim()
                            if ($short.Length -gt 160) {
                                $short = $short.Substring(0, 160) + "..."
                            }
                            $metadata.Add("$entryName => $short")
                        }

                        if ($metadataNames -contains $entryName) {
                            $textClient = Test-Patterns -Text $text -Patterns $knownClientPatterns
                            if ($textClient) {
                                Add-Finding -Findings $findings -Severity "High" -Category $textClient.Category -Evidence $textClient.Label -Location $entryName
                            }

                            $textModule = Test-Patterns -Text $text -Patterns $moduleSignatures
                            if ($textModule) {
                                Add-ModuleFromPattern -Modules $modules -Pattern $textModule -Location $entryName
                                Add-Finding -Findings $findings -Severity "High" -Category $textModule.Category -Evidence "module signature: $($textModule.ModuleName)" -Location $entryName
                            }

                            $textMedium = Test-Patterns -Text $text -Patterns $mediumPatterns
                            if ($textMedium) {
                                Add-Finding -Findings $findings -Severity "Medium" -Category $textMedium.Category -Evidence $textMedium.Label -Location $entryName
                            }
                        }
                    }
                }
            }

            if ($entryCount -eq 0) {
                Add-Finding -Findings $findings -Severity "Medium" -Category "Archive Issue" -Evidence "jar contains no readable entries" -Location "archive"
            }
        }
        finally {
            if ($zip) { $zip.Dispose() }
        }
    }
    catch {
        $readError = $_.Exception.Message
        Add-Finding -Findings $findings -Severity "Medium" -Category "Archive Issue" -Evidence "could not open jar as a normal archive" -Location "archive"
    }

    $risk = Get-RiskFromFindings -Findings $findings
    if ($risk -eq "Clean-Looking" -and $modules.Count -ge 3) {
        Add-Finding -Findings $findings -Severity "Medium" -Category "Client Modules" -Evidence "contains a client/module class structure" -Location "jar entries"
        $risk = Get-RiskFromFindings -Findings $findings
    }
    $categories = @($findings | Select-Object -ExpandProperty Category -Unique)
    $moduleOutput = New-Object System.Collections.Generic.List[object]
    foreach ($moduleGroup in ($modules | Group-Object Name)) {
        $preferred = @($moduleGroup.Group | Where-Object { $_.Category -notin @("Misc", "Other", "Client") })
        if ($preferred.Count -eq 0) {
            $preferred = @($moduleGroup.Group | Select-Object -First 1)
        }
        foreach ($module in ($preferred | Select-Object -First 1)) {
            $moduleOutput.Add($module)
        }
    }

    return [pscustomobject]@{
        Name = $Jar.Name
        Path = $Jar.FullName
        SizeMB = [Math]::Round($Jar.Length / 1MB, 2)
        Risk = $risk
        Categories = $categories
        Findings = $findings
        Modules = @($moduleOutput | Sort-Object Category, Name)
        Metadata = $metadata
        Error = $readError
    }
}

function Show-CompactTable {
    param([object[]]$Items)

    if (-not $Items -or $Items.Count -eq 0) {
        return
    }

    $number = 1
    foreach ($item in $Items) {
        $color = Get-RiskColor -Risk $item.Risk
        $cats = if ($item.Categories.Count -gt 0) { $item.Categories -join ", " } else { "None" }
        Write-Host ("  {0,2}. {1}" -f $number, $item.Name) -ForegroundColor $color
        Write-Host ("      Risk       : {0}" -f $item.Risk) -ForegroundColor $color
        Write-Host ("      Categories : {0}" -f $cats) -ForegroundColor Gray
        if ($item.Modules.Count -gt 0) {
            Write-Host "      Modules    :" -ForegroundColor Red
            foreach ($moduleName in @($item.Modules | Select-Object -ExpandProperty Name -Unique | Sort-Object)) {
                Write-Host ("        - {0}" -f $moduleName) -ForegroundColor Red
            }
        }
        Write-Host ("      Size       : {0} MB" -f $item.SizeMB) -ForegroundColor DarkGray
        $number++
    }
}

function Show-DetailedFindings {
    param(
        [string]$Title,
        [object[]]$Items,
        [ConsoleColor]$Color
    )

    if (-not $Items -or $Items.Count -eq 0) {
        return
    }

    Write-Section -Title $Title -Color $Color
    $number = 1

    foreach ($item in $Items) {
        Write-Host ("[{0}] {1}" -f $number, $item.Name) -ForegroundColor $Color
        Write-Host ("    Risk : {0}" -f $item.Risk) -ForegroundColor $Color
        Write-Host ("    File : {0}" -f $item.Name) -ForegroundColor DarkGray

        if ($item.Modules.Count -gt 0) {
            Write-Host "    Modules found:" -ForegroundColor Red
            foreach ($group in ($item.Modules | Group-Object Category | Sort-Object Name)) {
                Write-Host ("      {0}" -f $group.Name) -ForegroundColor Red
                foreach ($moduleName in @($group.Group | Select-Object -ExpandProperty Name -Unique | Sort-Object)) {
                    Write-Host ("        - {0}" -f $moduleName) -ForegroundColor Red
                }
            }
        }
        else {
            Write-Host "    Modules found: none detected" -ForegroundColor DarkGray
        }

        if ($item.Metadata.Count -gt 0) {
            Write-Host "    Mod info:" -ForegroundColor Gray
            foreach ($meta in ($item.Metadata | Select-Object -First 1)) {
                Write-Host ("      - {0}" -f $meta) -ForegroundColor DarkGray
            }
        }

        if ($item.Error) {
            Write-Host ("    Read Error: {0}" -f $item.Error) -ForegroundColor Yellow
        }

        if ($item.Findings.Count -gt 0) {
            Write-Host "    Why flagged:" -ForegroundColor Gray
            foreach ($category in $item.Categories) {
                $catFindings = @($item.Findings | Where-Object { $_.Category -eq $category } | Select-Object -First 3)
                if ($catFindings.Count -gt 0) {
                    Write-Host ("      {0}" -f $category) -ForegroundColor Cyan
                    foreach ($finding in $catFindings) {
                        Write-Host ("        - [{0}] {1}" -f $finding.Severity, $finding.Evidence) -ForegroundColor Gray
                    }
                }
            }
        }

        Write-Host ""
        $number++
    }
}

Show-Intro

$defaultPath = Get-DefaultMinecraftPath
Write-Section -Title "Choose Folder" -Color Cyan
if ($defaultPath) {
    Write-Host "  Detected Minecraft folder:" -ForegroundColor Gray
    Write-Host ("  {0}" -f (Format-DisplayPath $defaultPath)) -ForegroundColor DarkCyan
    Write-Host ""
    Write-Host "  Press Enter to scan that folder's mods." -ForegroundColor Gray
    Write-Host "  Or paste a different mods folder path." -ForegroundColor Gray
    Write-Host "  Screenshot tip: press Enter here so no Windows username is shown." -ForegroundColor DarkGray
}
else {
    Write-Host "  Paste your .minecraft folder or your exact mods folder." -ForegroundColor Gray
    Write-Host "  Example: %APPDATA%\.minecraft\mods" -ForegroundColor DarkGray
}

Write-Host ""
$inputPath = Read-Host "  Paste path here"
$modFolder = Resolve-ModFolder -InputPath $inputPath

if (-not $modFolder) {
    Write-Host ""
    Write-Host "  Could not find that folder." -ForegroundColor Red
    Write-Host "  Example: %APPDATA%\.minecraft\mods" -ForegroundColor Gray
    Read-Host "  Press Enter to exit"
    exit 1
}

Write-Section -Title "Scan Setup" -Color Cyan
Write-Status ("Mods folder: {0}" -f (Format-DisplayPath $modFolder))
Write-Status "Looking for .jar files..."

$mods = @(Get-ChildItem -LiteralPath $modFolder -Filter "*.jar" -File -Recurse)
if ($mods.Count -eq 0) {
    Write-Host "  No .jar mod files were found." -ForegroundColor Yellow
    Read-Host "  Press Enter to exit"
    exit 0
}

Write-Status "Found $($mods.Count) mod jar(s)."
Write-Status "Scanning quietly. Progress bar will update while the report stays clean."
Write-Host ""

$results = New-Object System.Collections.Generic.List[object]
for ($i = 0; $i -lt $mods.Count; $i++) {
    $mod = $mods[$i]
    $percent = [Math]::Round((($i + 1) / $mods.Count) * 100, 0)
    Write-Progress -Activity "AfrikaSSTool" -Status "Scanning $($mod.Name)" -PercentComplete $percent
    $results.Add((Scan-ModJar -Jar $mod))
}
Write-Progress -Activity "AfrikaSSTool" -Completed
Write-Status "Scan finished. Building categorized report..."

$high = @($results | Where-Object { $_.Risk -eq "High Risk" } | Sort-Object Name)
$suspicious = @($results | Where-Object { $_.Risk -eq "Suspicious" } | Sort-Object Name)
$low = @($results | Where-Object { $_.Risk -eq "Low Signal" } | Sort-Object Name)
$clean = @($results | Where-Object { $_.Risk -eq "Clean-Looking" } | Sort-Object Name)
$categorySummary = @($results |
    ForEach-Object { $_.Categories } |
    Where-Object { $_ } |
    Group-Object |
    Sort-Object -Property @{ Expression = "Count"; Descending = $true }, "Name")

Write-Section -Title "Scan Summary" -Color Magenta
Write-Host ("  Mods scanned   : {0}" -f $results.Count) -ForegroundColor White
Write-Host ("  High Risk      : {0}" -f $high.Count) -ForegroundColor Red
Write-Host ("  Suspicious     : {0}" -f $suspicious.Count) -ForegroundColor Yellow
Write-Host ("  Low Signal     : {0}" -f $low.Count) -ForegroundColor DarkYellow
Write-Host ("  Clean-Looking  : {0}" -f $clean.Count) -ForegroundColor Green

if ($categorySummary.Count -gt 0) {
    Write-Section -Title "Category Summary" -Color Cyan
    foreach ($category in $categorySummary) {
        Write-Host ("  {0,-22} {1}" -f $category.Name, $category.Count) -ForegroundColor Gray
    }
}

Write-Section -Title "Quick Results" -Color Magenta
if ($high.Count -gt 0) {
    Write-Host "  HIGH RISK" -ForegroundColor Red
    Show-CompactTable -Items $high
}
if ($suspicious.Count -gt 0) {
    Write-Host ""
    Write-Host "  SUSPICIOUS" -ForegroundColor Yellow
    Show-CompactTable -Items $suspicious
}
if ($low.Count -gt 0) {
    Write-Host ""
    Write-Host "  LOW SIGNAL" -ForegroundColor DarkYellow
    Show-CompactTable -Items $low
}

if ($high.Count -eq 0 -and $suspicious.Count -eq 0 -and $low.Count -eq 0) {
    Write-Host "  No suspicious indicators were found." -ForegroundColor Green
}

Show-DetailedFindings -Title "High Risk Details" -Items $high -Color Red
Show-DetailedFindings -Title "Suspicious Details" -Items $suspicious -Color Yellow
Show-DetailedFindings -Title "Low Signal Details" -Items $low -Color DarkYellow

Write-Section -Title "Clean-Looking Mods" -Color Green
Write-Host ("  {0} mod(s) had no scanner hits." -f $clean.Count) -ForegroundColor Green
if ($clean.Count -gt 0) {
    foreach ($item in ($clean | Select-Object -First 15)) {
        Write-Host ("  - {0}" -f $item.Name) -ForegroundColor DarkGray
    }
    if ($clean.Count -gt 15) {
        Write-Host ("  ...and {0} more clean-looking mod(s)." -f ($clean.Count - 15)) -ForegroundColor DarkGray
    }
}

Write-Section -Title "Important" -Color Magenta
Write-Host "  High Risk means strong indicators were found. Verify the mod source before using it." -ForegroundColor Gray
Write-Host "  Suspicious/Low Signal does not automatically mean hacked. Some normal mods use client APIs." -ForegroundColor Gray

$saveReport = Read-Host "  Save neat text report next to this script? Type Y for yes"
if ($saveReport -match "(?i)^y") {
    $scriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
    if (-not $scriptDir) { $scriptDir = (Get-Location).Path }
    $reportPath = Join-Path $scriptDir ("AfrikaSSTool-Report-{0}.txt" -f (Get-Date -Format "yyyyMMdd-HHmmss"))

    $report = New-Object System.Collections.Generic.List[string]
    $report.Add("AfrikaSSTool - Minecraft Mod Scan Report")
    $report.Add("Date: $(Get-Date)")
    $report.Add("Mods folder: $(Format-DisplayPath $modFolder)")
    $report.Add("")
    $report.Add("Summary")
    $report.Add("Mods scanned: $($results.Count)")
    $report.Add("High Risk: $($high.Count)")
    $report.Add("Suspicious: $($suspicious.Count)")
    $report.Add("Low Signal: $($low.Count)")
    $report.Add("Clean-Looking: $($clean.Count)")
    $report.Add("")
    $report.Add("Categories")
    if ($categorySummary.Count -gt 0) {
        foreach ($category in $categorySummary) {
            $report.Add(" - $($category.Name): $($category.Count)")
        }
    }
    else {
        $report.Add(" - None")
    }

    foreach ($item in ($results | Sort-Object Risk, Name)) {
        $report.Add("")
        $report.Add("$($item.Name) [$($item.Risk)]")
        $report.Add("Path: $(Format-DisplayPath $item.Path)")
        if ($item.Categories.Count -gt 0) {
            $report.Add("Categories: $($item.Categories -join ', ')")
        }
        if ($item.Modules.Count -gt 0) {
            $report.Add("Possible client modules:")
            foreach ($group in ($item.Modules | Group-Object Category | Sort-Object Name)) {
                $names = @($group.Group | Select-Object -ExpandProperty Name -Unique | Sort-Object)
                $report.Add(" - $($group.Name): $($names -join ', ')")
            }
        }
        foreach ($finding in $item.Findings) {
            $report.Add(" - [$($finding.Severity)] $($finding.Category): $($finding.Evidence) ($($finding.Location))")
        }
        if ($item.Error) {
            $report.Add("Read Error: $($item.Error)")
        }
    }

    $report | Set-Content -LiteralPath $reportPath -Encoding UTF8
    Write-Host ("  Report saved: {0}" -f $reportPath) -ForegroundColor Green
}

Write-Host ""
Read-Host "  Press Enter to exit"
