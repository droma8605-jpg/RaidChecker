#requires -Version 5.1
param([switch]$Install)

# Установка для текущего пользователя. Не меняет политики, PATH или автозапуск.
if ($Install) {
    $ErrorActionPreference = 'Stop'
    $folder = Join-Path $env:LOCALAPPDATA 'Programs\RaidChecker'
    $target = Join-Path $folder 'RaidChecker.ps1'
    $sourceHash = (Get-FileHash -LiteralPath $PSCommandPath -Algorithm SHA256).Hash
    [void][IO.Directory]::CreateDirectory($folder)
    if (![IO.File]::Exists($target)) {
        [IO.File]::Copy($PSCommandPath,$target,$false)
    }
    if ((Get-FileHash -LiteralPath $target -Algorithm SHA256).Hash -ne $sourceHash) {
        throw "Копия отличается от исходника. Существующий файл оставлен без изменений | $target"
    }
    Write-Host "RaidChecker установлен | $target" -ForegroundColor Green
    Write-Host "SHA256 | $sourceHash"
    Write-Host ('Запуск  & "' + $target + '"')
    return
}
# RaidChecker v2.0 | Аудит Windows и Minecraft.
# Слова трактуются буквально. Совпадение требует проверки человеком.
$SuspiciousKeywords = @(
    "aristois","wurst","impact","meteor","inertia","liquidbounce","doomsday",
    "celestial","nurik","nursultan","expensive","akrien","cortex","exloader",
    "inject","autoclicker","opautoclicker","hitbox","xray","baritone","vape",
    "drip","entropy","slinky","processhacker","systeminformer","cheatengine",
    "httpdebugger","fiddler","wireshark","veracrypt"
)

# Справочник открытый. Названия классов указывают на наличие кода,
# но не позволяют установить, включал ли игрок эту функцию.
$RaidClients = 'Aristois Wurst Impact Meteor Inertia LiquidBounce Doomsday Celestial Nurik Nursultan Expensive Akrien Cortex ExLoader Vape Drip Entropy Slinky Baritone Future RusherHack ThunderHack BleachHack Wolfram Sigma RavenBPlus RavenB3 RavenB4 RiseClient MoonClient AugustusClient TenacityClient FDPClient Novoline FluxClient AstolfoClient VapeLite VapeV4 PrestigeClient BozeClient MioClient ShorelineClient BlackOutClient KAMIblue PhobosClient WurstPlus SalHack LambdaClient' -split ' '
$RaidFeatures = 'KillAura MultiAura CrystalAura AnchorAura BowAimBot AimAssist AimBot TriggerBot AutoClicker Reach HitBox Criticals AutoCrystal AutoTotem AutoArmor AutoPot AutoSoup AutoGapple AutoTrap AutoWeapon AutoSword AutoShield AutoBlock ShieldBreaker AntiBot AntiKnockback Velocity NoSlow NoFall NoClip NoPush NoWeb NoRotate FastPlace FastBreak FastUse SpeedMine Nuker XRay FreeCam FullBright PlayerESP ChestESP StorageESP ItemESP EntityESP BlockESP ESP Tracers NameTags WallHack Chams SearchESP OreESP Flight Fly ElytraFly AirJump LongJump HighJump Spider Jesus WaterWalk Speed Strafe Timer Step SafeWalk Eagle Scaffold Tower Sprint AutoSprint InventoryMove InvMove InventoryCleaner ChestStealer AutoFish AutoEat AutoFarm AutoMine AutoTool AutoLoot AutoRespawn FastBow BowSpam BackTrack Blink FakeLag AntiVoid AntiAFK Phase PacketFly FastLadder NoRender NoHurtCam AutoLeave AutoBuy AutoSell AutoBridge BedAura BedBreaker TargetStrafe Surround HoleESP AutoMend AntiCrystal AutoPearl AutoMLG FastSneak AutoWalk AutoJump' -split ' '
$script:RaidClassNames = @{}
foreach ($name in ($RaidClients + $RaidFeatures)) { $script:RaidClassNames[$name] = $name }

function Read-RaidAnswer {
    param([string]$Question)
    try {
        do {
            $answer = (Read-Host "$Question [y/n]").Trim()
            if ($answer -eq 'y') { return $true }
            if ($answer -eq 'n') { return $false }
            Write-Host 'Введите y или n.' -ForegroundColor Yellow
        } while ($true)
    } catch { Write-Warning $_.Exception.Message; return $false }
}

function Add-RaidMinecraftHit {
    param([string]$Name,[string]$Evidence)
    try {
        $table = $script:RaidModuleHits
        if ($Name -in $RaidClients) { $table = $script:RaidClientHits }
        if (!$table.ContainsKey($Name)) { $table[$Name] = [Collections.Generic.HashSet[string]]::new() }
        [void]$table[$Name].Add(($Evidence -replace '[\p{Cc}\p{Cf}]',' '))
    } catch { Write-RaidLog $_.Exception.Message Warn }
}

function Find-RaidMinecraftNames {
    param([string]$Value,[string]$Evidence)
    try {
        foreach ($name in $RaidClients) {
            if ($Value -match ('(?i)(?<![a-z])' + $name + '(?:client|hack|mod)?(?![a-z])')) {
                Add-RaidMinecraftHit $name $Evidence
            }
        }
        foreach ($token in ($Value -split '[^a-zA-Z0-9]+')) {
            $key = $token -replace '(Module|Hack|Mod|Client|\d+)$',''
            if ($script:RaidClassNames.ContainsKey($key)) {
                Add-RaidMinecraftHit $script:RaidClassNames[$key] $Evidence
            }
        }
    } catch { Write-RaidLog $_.Exception.Message Warn }
}

function Read-RaidJarNames {
    param([string]$Path)
    try {
        # Читаем только каталог ZIP, не извлекая и не исполняя классы.
        $zip = [IO.Compression.ZipFile]::OpenRead($Path)
        try {
            $script:RaidJarCount++
            $seen = @{}
            foreach ($entry in $zip.Entries) {
                if (!$entry.Name.EndsWith('.class',[StringComparison]::OrdinalIgnoreCase)) { continue }
                $key = $entry.Name -replace '\.class$','' -replace '\$.*$','' -replace '(Module|Hack|Mod|Client)$',''
                if ($script:RaidClassNames.ContainsKey($key) -and !$seen.ContainsKey($key)) {
                    $seen[$key] = $true
                    Add-RaidMinecraftHit $script:RaidClassNames[$key] "$Path → $($entry.FullName)"
                }
            }
        } finally { $zip.Dispose() }
    } catch { Write-RaidLog "JAR недоступен для анализа | $Path | $($_.Exception.Message)" Warn }
}

function Get-RaidMinecraftSummary {
    try {
        '========== MINECRAFT =========='
        "Проверено JAR — $script:RaidJarCount | файлов в mods — $($script:RaidModFiles.Count)"
        foreach ($title in 'Клиенты и инструменты','Функции и модули') {
            $table = $script:RaidModuleHits
            if ($title -eq 'Клиенты и инструменты') { $table = $script:RaidClientHits }
            "--- $title | совпадений по названию — $($table.Count) ---"
            if (!$table.Count) { 'Совпадений по справочнику нет' }
            foreach ($key in ($table.Keys | Sort-Object)) {
                "  $key"
                foreach ($source in ($table[$key] | Sort-Object)) { "    • $source" }
            }
        }
        '--- Файлы в mods ---'
        foreach ($file in ($script:RaidModFiles | Sort-Object)) { "  $file" }
        'Названия могут встречаться в обычных модах. Активность функций не установлена.'
    } catch { Write-Warning $_.Exception.Message; 'Не удалось составить сводку Minecraft' }
}

function Reset-RaidReport {
    try {
        $script:RaidLines = [Collections.Generic.List[string]]::new()
        $script:RaidFindings = [Collections.Generic.List[object]]::new()
        $script:RaidSection = 'Общие сведения'
        $script:RaidSummary = @()
        $script:RaidModuleHits = @{}
        $script:RaidClientHits = @{}
        $script:RaidModFiles = [Collections.Generic.HashSet[string]]::new()
        $script:RaidJarCount = 0
        $script:RaidCritical = 0
        $script:RaidWarnings = 0
        $script:RaidOS = $null
    } catch { Write-Warning $_.Exception.Message }
}
Reset-RaidReport

function Write-RaidLog {
    param([string]$Text, [ValidateSet('Info','OK','Warn','Critical')]$Level='Info')
    try {
        $colors = @{Info='Cyan'; OK='Green'; Warn='Yellow'; Critical='Red'}
        # Исключаем управляющие последовательности и подделку строк отчёта.
        $safe = $Text -replace '[\p{Cc}\p{Cf}\u2028\u2029]', ' '
        $line = '{0:yyyy-MM-dd HH:mm:ss zzz} [{1}] {2}' -f (Get-Date),$Level,$safe
        $script:RaidLines.Add($line)
        if ($Level -in 'Critical','Warn') {
            $script:RaidFindings.Add([pscustomobject]@{
                Level = $Level
                Detail = if ($safe.StartsWith("$script:RaidSection |")) { $safe } else { "$script:RaidSection | $safe" }
            })
        }
        if ($Level -eq 'Critical') { $script:RaidCritical++ }
        if ($Level -eq 'Warn') { $script:RaidWarnings++ }
        Write-Host $line -ForegroundColor $colors[$Level]
    } catch { Write-Warning $_.Exception.Message }
}

# Локальная область ErrorActionPreference превращает ошибки отдельного
# источника в исключения и не меняет настройки интерактивного сеанса.
function Invoke-RaidCheck {
    param([string]$Title,[scriptblock]$Action)
    try {
        $ErrorActionPreference = 'Stop'
        $script:RaidSection = $Title
        Write-RaidLog "=== $Title ==="
        & $Action
    } catch { Write-RaidLog "$Title | $($_.Exception.Message)" Warn }
    finally { $script:RaidSection = 'Общие сведения' }
}

function Write-RaidArtifact {
    param([string]$Value,[string]$Source,[switch]$Review)
    try {
        if ($Source -ne 'TCP' -and $Source -notmatch '^[a-z]:\\') {
            Find-RaidMinecraftNames $Value "$Source | $Value"
        }
        foreach ($word in $SuspiciousKeywords) {
            if ($word -and $Value.IndexOf($word,[StringComparison]::OrdinalIgnoreCase) -ge 0) {
                Write-RaidLog "$Source | совпадение [$word] | $Value" Critical
                return
            }
        }
        if ($Review) { Write-RaidLog "$Source | $Value" Warn }
        else { Write-RaidLog "$Source | $Value" }
    } catch { Write-RaidLog $_.Exception.Message Warn }
}

function ConvertFrom-Rot13 {
    param([string]$Value)
    try {
        $chars = $Value.ToCharArray()
        for ($i=0; $i -lt $chars.Length; $i++) {
            $n = [int]$chars[$i]
            if ($n -ge 65 -and $n -le 90) { $base = 65 }
            elseif ($n -ge 97 -and $n -le 122) { $base = 97 }
            else { continue }
            $chars[$i] = [char]($base + (($n - $base + 13) % 26))
        }
        return (-join $chars)
    } catch { Write-RaidLog $_.Exception.Message Warn }
}

function Show-RaidMenu {
    try {
        try { Clear-Host -ErrorAction Stop } catch { Write-Warning $_.Exception.Message }
        try { $Host.UI.RawUI.WindowTitle = 'RaidChecker v2.0 | Deep System & Client Audit' }
        catch { Write-Warning $_.Exception.Message }
        Write-Host @'
 ____       _     _  ____ _               _
|  _ \ __ _(_) __| |/ ___| |__   ___  ___| | _____ _ __
| |_) / _' | |/ _' | |   | '_ \ / _ \/ __| |/ / _ \ '__|
|  _ < (_| | | (_| | |___| | | |  __/ (__|   <  __/ |
|_| \_\__,_|_|\__,_|\____|_| |_|\___|\___|_|\_\___|_|  v2.0

[1] Полная глубокая проверка (рекомендуется)
[2] Целостность системы, подписи, VM, службы и время
[3] BAM, UserAssist, Prefetch, Recent и история команд
[4] Minecraft, Java и моды
[5] USB и Корзина
[6] Поиск файлов на всех локальных дисках
[0] Выход
'@ -ForegroundColor Cyan
        $script:RaidAdmin = $false
        try {
            $principal = [Security.Principal.WindowsPrincipal]::new([Security.Principal.WindowsIdentity]::GetCurrent())
            $script:RaidAdmin = $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
        } catch { Write-RaidLog $_.Exception.Message Warn }
        if (!$script:RaidAdmin) {
            Write-RaidLog 'Без прав администратора доступ к Prefetch, BAM и журналам может быть ограничен.' Warn
        }
        return (Read-Host 'Выберите пункт').Trim()
    } catch { Write-Warning $_.Exception.Message; return '0' }
}

function Test-SystemIntegrity {
    try {
        # Sysnative обходит перенаправление WOW64 в 32-разрядной консоли.
        $dir = "$env:SystemRoot\System32"
        if ([Environment]::Is64BitOperatingSystem -and ![Environment]::Is64BitProcess) {
            $dir = "$env:SystemRoot\Sysnative"
        }
        foreach ($file in 'netstat.exe','ipconfig.exe','tasklist.exe','cmd.exe','WindowsPowerShell\v1.0\powershell.exe','reg.exe','sc.exe','fsutil.exe') {
            Invoke-RaidCheck "Подпись $file" {
                $sig = Get-AuthenticodeSignature -LiteralPath "$dir\$file"
                $subject = $sig.SignerCertificate.Subject
                $level = 'Critical'
                if ($sig.Status -eq 'Valid' -and $subject -match '(?:^|,\s*)O="?Microsoft Corporation"?(?:,|$)') {
                    $level = 'OK'
                }
                Write-RaidLog "$file | $($sig.Status) | $subject" $level
            }
        }
        Invoke-RaidCheck 'Последняя загрузка' {
            $script:RaidOS = Get-CimInstance Win32_OperatingSystem
            $boot = $script:RaidOS.LastBootUpTime
            $up = (Get-Date) - $boot
            $level = 'Info'
            if ($up.TotalMinutes -lt 15) { $level = 'Warn' }
            Write-RaidLog "Загрузка $boot | время работы $up" $level
        }
        foreach ($log in 'System','Security') {
            Invoke-RaidCheck "Очистка $log за 24 часа" {
                $id = if ($log -eq 'System') { 104 } else { 1102 }
                $filter = @{LogName=$log; Id=$id; ProviderName='Microsoft-Windows-Eventlog'; StartTime=(Get-Date).AddHours(-24)}
                try {
                    Get-WinEvent -FilterHashtable $filter | ForEach-Object {
                        Write-RaidLog "$log ID $id | $($_.TimeCreated) | $($_.Message)" Warn
                    }
                } catch {
                    if ($_.FullyQualifiedErrorId -like 'NoMatchingEventsFound*') {
                        Write-RaidLog 'Событий очистки не найдено' OK
                    } else { throw }
                }
            }
        }
        foreach ($service in 'SysMain','EventLog','DiagTrack','PcaSvc') {
            Invoke-RaidCheck "Служба $service" {
                $s = Get-CimInstance Win32_Service -Filter "Name='$service'"
                if (!$s) { throw 'Служба не найдена' }
                $level = 'OK'
                if ($s.State -eq 'Stopped' -or $s.StartMode -eq 'Disabled') { $level = 'Critical' }
                elseif ($s.State -ne 'Running') { $level = 'Warn' }
                Write-RaidLog "$service | $($s.State) | $($s.StartMode)" $level
            }
        }
        foreach ($class in 'Win32_ComputerSystem','Win32_BIOS','Win32_VideoController') {
            Invoke-RaidCheck "Признаки виртуализации $class" {
                foreach ($device in (Get-CimInstance $class)) {
                    $desc = "$($device.Manufacturer) $($device.Model) $($device.Name) $($device.SMBIOSBIOSVersion) $($device.VideoProcessor)"
                    $level = 'Info'
                    if ($desc -match 'VMware|VirtualBox|VBox|QEMU|KVM|Hyper-V|Parallels|Microsoft Corporation\s+Virtual Machine') { $level = 'Warn' }
                    Write-RaidLog $desc $level
                }
            }
        }
    } catch { Write-RaidLog $_.Exception.Message Warn }
}

function Get-DeepExecutionTraces {
    try {
        $basePath = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer'
        Invoke-RaidCheck 'BAM' {
            $root = 'HKLM:\SYSTEM\CurrentControlSet\Services\bam\State\UserSettings'
            foreach ($key in (Get-ChildItem -LiteralPath $root)) {
                try {
                    foreach ($path in $key.GetValueNames()) {
                        if ($path -in 'SequenceNumber','Version') { continue }
                        $stamp = 'нет времени'
                        try {
                            # Первые восемь байтов содержат Windows FILETIME.
                            $data = $key.GetValue($path)
                            if ($data -is [byte[]] -and $data.Length -ge 8) {
                                $ticks = [BitConverter]::ToInt64($data,0)
                                if ($ticks -gt 0) { $stamp = [datetime]::FromFileTimeUtc($ticks).ToString('u') }
                            }
                        } catch { Write-RaidLog "$path | $($_.Exception.Message)" Warn }
                        # Номер HarddiskVolume не определяет букву или тип диска.
                        $review = $path -match '\\(Temp|Downloads)\\|(?:^|\\)[ABD-Z]:\\'
                        Write-RaidArtifact $path "BAM $($key.PSChildName) $stamp" -Review:$review
                    }
                } catch { Write-RaidLog "$key | $($_.Exception.Message)" Warn }
            }
        }
        Invoke-RaidCheck 'UserAssist' {
            foreach ($group in (Get-ChildItem -LiteralPath "$basePath\UserAssist")) {
                try {
                    $key = Get-Item -LiteralPath "$($group.PSPath)\Count"
                    foreach ($name in $key.GetValueNames()) {
                        Write-RaidArtifact (ConvertFrom-Rot13 $name) "UserAssist $($group.PSChildName)"
                    }
                } catch { Write-RaidLog "$group | $($_.Exception.Message)" Warn }
            }
        }
        # Время изменения файла является косвенным признаком активности.
        # Цели ярлыков Recent не открываются.
        $sources = @(
            @{Label='Prefetch'; Path="$env:SystemRoot\Prefetch"; Filter='*.pf'; Hours=48}
            @{Label='Recent'; Path="$env:APPDATA\Microsoft\Windows\Recent"; Filter='*'; Hours=24}
        )
        foreach ($src in $sources) {
            Invoke-RaidCheck "$($src.Label) за $($src.Hours) ч" {
                $cutoff = [datetime]::UtcNow.AddHours(-$src.Hours)
                $total = 0
                Get-ChildItem -LiteralPath $src.Path -Filter $src.Filter -Force -File |
                    Where-Object { $_.LastWriteTimeUtc -ge $cutoff } |
                    ForEach-Object {
                        $total++
                        Write-RaidArtifact $_.Name "$($src.Label) $($_.LastWriteTimeUtc.ToString('u'))"
                    }
                Write-RaidLog "Файлов за период $total"
            }
        }
        # Согласие запрашивается до чтения обоих источников.
        Write-Host 'История команд может содержать секреты и будет видна в консоли.' -ForegroundColor Yellow
        if (!(Read-RaidAnswer 'Включить Win+R и PowerShell?')) {
            Write-RaidLog 'История команд пропущена' Warn
            return
        }
        Invoke-RaidCheck 'Win+R от новых записей к старым' {
            $mru = Get-Item -LiteralPath "$basePath\RunMRU"
            foreach ($letter in ([string]$mru.GetValue('MRUList')).ToCharArray()) {
                $command = $mru.GetValue([string]$letter,$null,[Microsoft.Win32.RegistryValueOptions]::DoNotExpandEnvironmentNames)
                if ($command) { Write-RaidArtifact ($command -replace '\\1$','') 'RunMRU' }
            }
        }
        Invoke-RaidCheck 'PowerShell последние 30 строк' {
            $historyPath = "$env:APPDATA\Microsoft\Windows\PowerShell\PSReadLine\ConsoleHost_history.txt"
            try {
                $configured = (Get-PSReadLineOption -ErrorAction Stop).HistorySavePath
                if ($configured) { $historyPath = $configured }
            } catch { Write-RaidLog 'PSReadLine недоступен, проверяется стандартный путь' Warn }
            Write-RaidLog $historyPath
            Get-Content -LiteralPath $historyPath -Encoding UTF8 -Tail 30 |
                ForEach-Object { Write-RaidArtifact $_ 'PSReadLine' }
        }
    } catch { Write-RaidLog $_.Exception.Message Warn }
}


# Обход без перехода по ссылкам и точкам подключения. Ошибка в одном
# каталоге не прерывает обработку остальных. Объекты выдаются потоком.
function Get-RaidTree {
    param([string]$Root,[switch]$Directories)
    try {
        $stack = [Collections.Generic.Stack[IO.DirectoryInfo]]::new()
        $stack.Push([IO.DirectoryInfo]::new($Root))
        $skipped = 0
        while ($stack.Count) {
            $folder = $stack.Pop()
            try {
                if ($folder.Attributes -band [IO.FileAttributes]::ReparsePoint) { $skipped++; continue }
                if ($Directories) { $folder }
                foreach ($entry in $folder.EnumerateFileSystemInfos()) {
                    if ($entry.Attributes -band [IO.FileAttributes]::ReparsePoint) { $skipped++; continue }
                    if ($entry -is [IO.DirectoryInfo]) { $stack.Push($entry) }
                    else { $entry }
                }
            } catch {
                $skipped++
                if ($skipped -le 3) { Write-RaidLog "$folder | $($_.Exception.Message)" Warn }
            }
        }
        if ($skipped) { Write-RaidLog "$Root | пропущено ссылок или недоступных объектов $skipped" Warn }
    } catch { Write-RaidLog $_.Exception.Message Warn }
}

function Test-RaidGameFolder {
    param([string]$Root)
    try {
        Add-Type -AssemblyName System.IO.Compression.FileSystem -ErrorAction Continue
        Write-RaidLog "Каталог игры | $Root"
        $hashCount = 0
        Get-RaidTree $Root -Directories | ForEach-Object {
            $item = $_
            try {
                if ($item -is [IO.DirectoryInfo]) {
                    if ($item.Name -in 'mods','versions') {
                        $level = 'Info'
                        if ($item.LastWriteTimeUtc -ge [datetime]::UtcNow.AddMinutes(-30)) { $level = 'Warn' }
                        Write-RaidLog "$($item.FullName) | изменение $($item.LastWriteTimeUtc.ToString('u'))" $level
                    }
                } else {
                    $inMods = $item.DirectoryName -match '(?:^|\\)mods(?:\\|$)'
                    $inVersions = $item.DirectoryName -match '(?:^|\\)versions(?:\\|$)'
                    $inLib = $item.DirectoryName -match '(?:^|\\)libraries(?:\\|$)'
                    if (($inMods -or $inVersions -or $inLib) -and $item.Extension -in '.jar','.dll','.exe','.json') {
                        Write-RaidArtifact $item.Name $item.DirectoryName
                        Find-RaidMinecraftNames $item.Name $item.FullName
                    }
                    if ($inMods) { [void]$script:RaidModFiles.Add($item.FullName) }
                    if (($inMods -or $inVersions) -and $item.Extension -eq '.jar') {
                        Read-RaidJarNames $item.FullName
                    }
                    if ($inMods -or ($inVersions -and $item.Extension -eq '.jar')) {
                        $digest = Get-FileHash -LiteralPath $item.FullName -Algorithm SHA256 -ErrorAction Stop
                        if (!$digest.Hash) { throw 'Не удалось прочитать файл' }
                        Write-RaidLog "SHA256 $($digest.Hash) | $($item.FullName)"
                        $hashCount++
                    }
                }
            } catch { Write-RaidLog "$($item.FullName) | $($_.Exception.Message)" Warn }
        }
        Write-RaidLog "Вычислено SHA256 | $hashCount"
    } catch { Write-RaidLog $_.Exception.Message Warn }
}

function Invoke-MinecraftDeepAudit {
    try {
        $processMap = @{}
        Invoke-RaidCheck 'Java и параметры запуска' {
            # Полная строка может содержать действующий токен Minecraft.
            # По умолчанию показываем только диагностические параметры.
            $full = Read-RaidAnswer 'Полные команды Java могут показать токены в консоли. Включить?'
            $javaCount = 0
            foreach ($proc in (Get-CimInstance Win32_Process)) {
                $processMap[[int]$proc.ProcessId] = @($proc.Name,$proc.ExecutablePath)
                if ($proc.Name -notin 'java.exe','javaw.exe') { continue }
                $javaCount++
                $label = "$($proc.Name) PID $($proc.ProcessId) | $($proc.ExecutablePath)"
                $cmdLine = $proc.CommandLine
                if (!$cmdLine) { Write-RaidLog "$label | строка недоступна" Warn; continue }
                if (!$full) {
                    $parts = [regex]::Matches($cmdLine,'(?i)(?:^|\s)("-javaagent:[^"]*"|-javaagent:(?:"[^"]*"|[^\s"])+|"-Djava\.library\.path=[^"]*"|-Djava\.library\.path=(?:"[^"]*"|[^\s"])+|-Xm[sx]\d+[kmg]?|-jar\s+(?:"[^"]*"|\S+)|"[^"]+\.jar"|\S+\.jar)(?=\s|$)')
                    $cmdLine = ($parts | ForEach-Object { $_.Value.Trim() }) -join ' '
                }
                Write-RaidArtifact "$label | $cmdLine" 'Java' -Review:($cmdLine -match '-javaagent:')
            }
            Write-RaidLog "Процессов Java | $javaCount"
        }
        Invoke-RaidCheck 'Установленные TCP-соединения вне loopback' {
            # Частные адреса сохраняем для анализа подключений в локальной сети.
            Get-NetTCPConnection -State Established | ForEach-Object {
                $ip = [ipaddress]$_.RemoteAddress
                if ($ip.IsIPv4MappedToIPv6) { $ip = $ip.MapToIPv4() }
                if (![ipaddress]::IsLoopback($ip)) {
                    $owner = [int]$_.OwningProcess
                    $meta = $processMap[$owner]
                    if (!$meta) { $meta = @('не определён','') }
                    $flag = $meta[0] -in 'java.exe','javaw.exe' -or $meta[1] -match '\\(AppData|Temp)\\'
                    Write-RaidArtifact "$owner $($meta[0]) $($meta[1]) -> [$ip]:$($_.RemotePort)" 'TCP' -Review:$flag
                }
            }
        }
        Invoke-RaidCheck 'Каталоги Minecraft и лаунчеров' {
            $roots = @()
            foreach ($parent in $env:APPDATA,$env:LOCALAPPDATA,$env:USERPROFILE,$env:ProgramFiles,${env:ProgramFiles(x86)}) {
                if (!$parent) { continue }
                foreach ($name in '.minecraft','.tlauncher','TLauncher','PrismLauncher','ModrinthApp','com.modrinth.theseus','MultiMC','LegacyLauncher','.legacylauncher','Cristalix','.cristalix','curseforge\minecraft','ATLauncher','GDLauncher','.lunarclient') {
                    $path = [IO.Path]::Combine($parent,$name)
                    if ([IO.Directory]::Exists($path)) { $roots += $path }
                }
            }
            $custom = (Read-Host 'Дополнительная локальная папка игры (Enter для пропуска)').Trim().Trim('"')
            if ($custom) {
                if ($custom -match '^[a-z]:\\' -and [IO.Directory]::Exists($custom)) {
                    $roots += [IO.Path]::GetFullPath($custom)
                } else { Write-RaidLog 'Дополнительный каталог недоступен или путь не абсолютный' Warn }
            }
            if (!$roots) { Write-RaidLog 'В стандартных местах каталоги игры не найдены' Warn }
            $visited = @()
            foreach ($root in ($roots | Sort-Object -Unique)) {
                $prefix = $root.TrimEnd('\') + '\'
                if ($visited | Where-Object { $prefix.StartsWith($_,[StringComparison]::OrdinalIgnoreCase) }) { continue }
                $visited += $prefix
                Test-RaidGameFolder $root
            }
        }
    } catch { Write-RaidLog $_.Exception.Message Warn }
}

function Get-RaidDrives {
    try {
        foreach ($disk in [IO.DriveInfo]::GetDrives()) {
            try {
                if ($disk.DriveType -in 'Fixed','Removable','Ram' -and $disk.IsReady) { $disk.Name }
            } catch { Write-RaidLog $_.Exception.Message Warn }
        }
    } catch { Write-RaidLog $_.Exception.Message Warn }
}

function Invoke-StorageAndSearch {
    param([switch]$Search)
    try {
        if ($Search) {
            $mask = (Read-Host 'Слово или маска имени файла (* и ?)').Trim()
            if (!$mask) { Write-RaidLog 'Поиск отменён'; return }
            # Квадратные скобки в именах считаем обычными символами.
            $pattern = [WildcardPattern]::Escape($mask).Replace('`*','*').Replace('`?','?')
            if ($mask -notmatch '[*?]') { $pattern = "*$pattern*" }
            $matcher = [WildcardPattern]::new($pattern,'IgnoreCase')
            $hits = 0
            foreach ($drive in (Get-RaidDrives)) {
                Write-RaidLog "Поиск $mask | $drive"
                Get-RaidTree $drive | ForEach-Object {
                    if ($matcher.IsMatch($_.Name)) {
                        $hits++
                        Write-RaidArtifact $_.Name $_.DirectoryName
                        Write-RaidLog $_.FullName
                    }
                }
            }
            Write-RaidLog "Найдено файлов | $hits"
            return
        }
        Invoke-RaidCheck 'История USBSTOR' {
            $usb = 'HKLM:\SYSTEM\CurrentControlSet\Enum\USBSTOR'
            foreach ($model in (Get-ChildItem -LiteralPath $usb)) {
                try {
                    foreach ($device in (Get-ChildItem -LiteralPath $model.PSPath)) {
                        $instance = "USBSTOR\$($model.PSChildName)\$($device.PSChildName)"
                        $label = "$instance | $($device.GetValue('FriendlyName'))"
                        try {
                            # Дата регистрации экземпляра не заменяет дату подключения.
                            $property = Get-PnpDeviceProperty -InstanceId $instance -KeyName 'DEVPKEY_Device_LastArrivalDate' -ErrorAction Stop
                            if (!$property.Data) { throw 'Дата отсутствует' }
                            $date = ([datetime]$property.Data).ToUniversalTime().ToString('u')
                            Write-RaidLog "$label | последнее подключение $date"
                        } catch { Write-RaidLog "$label | дата недоступна | $($_.Exception.Message)" Warn }
                    }
                } catch { Write-RaidLog "$model | $($_.Exception.Message)" Warn }
            }
        }
        foreach ($drive in (Get-RaidDrives)) {
            Invoke-RaidCheck "Корзина $drive за 48 часов" {
                $bin = Join-Path $drive '$Recycle.Bin'
                if (![IO.Directory]::Exists($bin)) { Write-RaidLog 'Корзина отсутствует или недоступна' Warn; return }
                $latest = $null
                $since = [datetime]::UtcNow.AddHours(-48)
                Get-RaidTree $bin | ForEach-Object {
                    $file = $_
                    if (!$latest -or $file.LastWriteTimeUtc -gt $latest) { $latest = $file.LastWriteTimeUtc }
                    if ($file.Extension -in '.jar','.exe','.dll','.zip') {
                        try {
                            # Метаданные $I содержат FILETIME удаления со смещением 16.
                            # У $R дата изменения может предшествовать удалению на годы.
                            if ($file.Name.StartsWith('$I')) {
                                $stream = $file.OpenRead()
                                try {
                                    $reader = [IO.BinaryReader]::new($stream)
                                    $version = $reader.ReadInt64()
                                    if ($version -notin 1,2) { throw 'Неизвестный формат $I' }
                                    $stream.Position = 16
                                    $deleted = [datetime]::FromFileTimeUtc($reader.ReadInt64())
                                    if ($version -eq 2) { $stream.Position = 28 }
                                    $original = [Text.Encoding]::Unicode.GetString($reader.ReadBytes(65536)).TrimEnd([char]0)
                                    if ($deleted -ge $since) {
                                        Write-RaidArtifact $original "Удаление $($deleted.ToString('u')) | $($file.FullName)" -Review
                                    }
                                } finally { $stream.Dispose() }
                            } elseif ($file.LastWriteTimeUtc -ge $since) {
                                Write-RaidArtifact $file.FullName "Изменение $($file.LastWriteTimeUtc.ToString('u'))" -Review
                            }
                        } catch { Write-RaidLog "$file | $($_.Exception.Message)" Warn }
                    }
                }
                if ($latest) { Write-RaidLog "Последнее изменение доступного файла $($latest.ToString('u'))" }
                else { Write-RaidLog 'Доступных файлов нет. Факт очистки не установлен.' }
            }
        }
    } catch { Write-RaidLog $_.Exception.Message Warn }
}

# Сводка не проходит через Write-RaidLog, чтобы не удвоить счётчики.
function Show-RaidSummary {
    try {
        $rows = [Collections.Generic.List[string]]::new()
        $rows.Add('========== ИТОГИ ПРОВЕРКИ ==========')
        $color = 'Green'
        $verdict = 'В проверенных данных совпадений и предупреждений нет'
        if ($script:RaidCritical -gt 0) {
            $color = 'Red'
            $verdict = 'Есть совпадения или системные аномалии. Требуется ручная проверка'
        } elseif ($script:RaidWarnings -gt 0) {
            $color = 'Yellow'
            $verdict = 'Критических совпадений нет. Проверьте предупреждения и полноту проверки'
        }
        if ($script:RaidClientHits.Count -or $script:RaidModuleHits.Count) {
            if (!$script:RaidCritical) { $color = 'Yellow' }
            $verdict = "Minecraft — клиентов и инструментов по названию $($script:RaidClientHits.Count), функций $($script:RaidModuleHits.Count). Требуется проверка источников"
        }
        foreach ($kind in 'Critical','Warn') {
            $group = @($script:RaidFindings | Where-Object { $_.Level -eq $kind })
            if (!$group.Count) { continue }
            if ($kind -eq 'Critical') {
                $heading = 'Совпадения и системные аномалии'
                $shade = 'Red'
            } else {
                $heading = 'Предупреждения и ограничения проверки'
                $shade = 'Yellow'
            }
            $rows.Add("--- $heading ($($group.Count)) ---")
            $number = 0
            foreach ($finding in $group) {
                $number++
                $rows.Add("[$number] $($finding.Detail)")
            }
        }
        foreach ($mcLine in (Get-RaidMinecraftSummary)) { $rows.Add($mcLine) }
        $rows.Add("Критических записей — $script:RaidCritical | Предупреждений — $script:RaidWarnings")
        $rows.Add('Отдельное совпадение не доказывает использование читов.')
        $rows.Add("ВЕРДИКТ — $verdict")
        $script:RaidSummary = $rows.ToArray()
        $shade = 'Cyan'
        foreach ($row in $rows) {
            if ($row.StartsWith('--- Совпадения')) { $shade = 'Red' }
            if ($row.StartsWith('--- Предупреждения')) { $shade = 'Yellow' }
            if ($row.StartsWith('========== MINECRAFT')) { $shade = 'Cyan' }
            if ($row.StartsWith('Критических записей')) { $shade = 'Cyan' }
            if ($row.StartsWith('ВЕРДИКТ')) { $shade = $color }
            Write-Host $row -ForegroundColor $shade
        }
    } catch { Write-Warning "Не удалось показать сводку | $($_.Exception.Message)" }
}

function Export-RaidReport {
    param([string]$Directory = [Environment]::GetFolderPath('DesktopDirectory'))
    try {
        $ErrorActionPreference = 'Stop'
        $osText = [Environment]::OSVersion.VersionString
        $uptime = 'нет данных'
        try {
            if (!$script:RaidOS) { $script:RaidOS = Get-CimInstance Win32_OperatingSystem }
            $osText = "$($script:RaidOS.Caption) $($script:RaidOS.Version)"
            $uptime = (Get-Date) - $script:RaidOS.LastBootUpTime
        } catch { Write-RaidLog $_.Exception.Message Warn }
        $header = @(
            'RaidChecker v2.0 | Локальный отчёт'
            "ПК | $env:COMPUTERNAME"
            "Пользователь | $env:USERDOMAIN\$env:USERNAME"
            "ОС | $osText"
            "Время работы | $uptime"
            "Администратор | $script:RaidAdmin"
            "Критические совпадения и аномалии | $script:RaidCritical"
            "Предупреждения | $script:RaidWarnings"
            'Счётчики относятся к строкам. Совпадения не доказывают нарушение.'
            'Отчёт может содержать личные данные. Проверьте содержимое перед передачей.'
            ''
        )
        $stem = 'RaidChecker_Report_' + (Get-Date -Format 'yyyy-MM-dd_HH-mm')
        $path = Join-Path $Directory "$stem.txt"
        $n = 0
        while ([IO.File]::Exists($path)) {
            $n++
            $path = Join-Path $Directory "${stem}_$n.txt"
        }
        # CreateNew исключает перезапись отчёта при одновременных запусках.
        $stream = [IO.File]::Open($path,'CreateNew','Write','None')
        try {
            $writer = [IO.StreamWriter]::new($stream,[Text.UTF8Encoding]::new($true))
            try {
                foreach ($line in $header) { $writer.WriteLine($line) }
                foreach ($line in $script:RaidSummary) { $writer.WriteLine($line) }
                $writer.WriteLine("========== ПОДРОБНЫЙ ЖУРНАЛ ==========")
                foreach ($line in $script:RaidLines) { $writer.WriteLine($line) }
            } finally { $writer.Dispose() }
        } finally { $stream.Dispose() }
        Write-Host "Отчёт сохранён | $path" -ForegroundColor Green
        return $path
    } catch { Write-Warning "Ошибка сохранения отчёта | $($_.Exception.Message)" }
}

function Start-RaidChecker {
    try {
        while ($true) {
            Reset-RaidReport
            $choice = Show-RaidMenu
            if ($choice -eq '0') { return }
            if ($choice -notmatch '^[1-6]$') { continue }
            Write-RaidLog "Выбран пункт $choice"
            if ($choice -in '1','2') { Test-SystemIntegrity }
            if ($choice -in '1','3') { Get-DeepExecutionTraces }
            if ($choice -in '1','4') { Invoke-MinecraftDeepAudit }
            if ($choice -in '1','5') { Invoke-StorageAndSearch }
            if ($choice -eq '6') { Invoke-StorageAndSearch -Search }
            if ($choice -in '1','4') { Show-RaidSummary }
            [void](Read-Host 'Нажмите Enter для возврата в меню')
        }
    } catch { Write-Warning $_.Exception.Message }
}

# Подключение через точку загружает функции без интерактивного меню.
if ($MyInvocation.InvocationName -ne '.') { Start-RaidChecker }
