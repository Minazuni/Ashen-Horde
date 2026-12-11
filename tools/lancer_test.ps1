<#
.SYNOPSIS
  Lance un test scripté d'Ashen Horde avec un délai maximal garanti.

.DESCRIPTION
  Démarre Godot (une ou plusieurs instances), recopie leur sortie avec un préfixe,
  et tue les instances qui dépassent le délai. Seuls les processus lancés par ce
  script sont touchés (par leur identifiant, avec leurs enfants) : jamais l'éditeur
  ni les jeux ou tests d'autres sessions. Les instances sont aussi rattachées à un
  « job » Windows qui les ferme si ce script est lui-même interrompu ou tué.

  Codes de sortie : 0 tout est fini proprement ; 1 erreur de script ; 3 connexion
  perdue (multijoueur) ; 124 délai dépassé ; autre : code du premier jeu en échec.

.EXAMPLE
  powershell -NoProfile -ExecutionPolicy Bypass -File tools/lancer_test.ps1 smoke
  powershell -NoProfile -ExecutionPolicy Bypass -File tools/lancer_test.ps1 mp
  powershell -NoProfile -ExecutionPolicy Bypass -File tools/lancer_test.ps1 mp-bench -Players 4 -Extra --class=pyro
  powershell -NoProfile -ExecutionPolicy Bypass -File tools/lancer_test.ps1 skills -Extra --map=snow -Timeout 200
#>
param(
	# smoke, tavern, mp, mp-bench, late, weapons, skills, maps, aim, jump-test, xp-pace,
	# creatures, hud-test, stress
	[Parameter(Mandatory = $true, Position = 0)][string]$Test,
	# Délai maximal en secondes pour tout le test (0 : valeur par défaut du test).
	[int]$Timeout = 0,
	# Options passées au jeu en plus, après `--` (ex. --map=snow --quality=2).
	[string[]]$Extra = @(),
	# Banc multijoueur : nombre de joueurs (l'hôte fenêtré + des invités sans affichage).
	[int]$Players = 4,
	# Sans fenêtre (pas de captures d'écran).
	[switch]$Headless,
	# Chemin de Godot_v4..._console.exe (sinon $env:GODOT, sinon l'installation winget).
	[string]$Godot = ""
)

$ErrorActionPreference = "Stop"
$root = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path

# ---------- Godot ----------
if ($Godot -eq "") { $Godot = $env:GODOT }
if (-not $Godot) {
	$dir = Join-Path $env:LOCALAPPDATA "Microsoft\WinGet\Packages\GodotEngine.GodotEngine_Microsoft.Winget.Source_8wekyb3d8bbwe"
	$found = Get-ChildItem -Path $dir -Filter "Godot_v4*_win64_console.exe" -ErrorAction SilentlyContinue | Select-Object -First 1
	if ($found) { $Godot = $found.FullName }
}
if (-not $Godot -or -not (Test-Path $Godot)) {
	Write-Host "LANCEUR Godot introuvable (passer -Godot <chemin du _console.exe>)."
	exit 2
}

# ---------- job Windows : tue nos instances si ce script meurt ----------
if (-not ("AshenTestJob" -as [type])) {
	Add-Type -TypeDefinition @"
using System;
using System.Runtime.InteropServices;
public static class AshenTestJob {
	[StructLayout(LayoutKind.Sequential)] struct BASIC {
		public long PerProcessUserTimeLimit; public long PerJobUserTimeLimit; public uint LimitFlags;
		public UIntPtr MinimumWorkingSetSize; public UIntPtr MaximumWorkingSetSize; public uint ActiveProcessLimit;
		public UIntPtr Affinity; public uint PriorityClass; public uint SchedulingClass; }
	[StructLayout(LayoutKind.Sequential)] struct IO {
		public ulong a, b, c, d, e, f; }
	[StructLayout(LayoutKind.Sequential)] struct EXTENDED {
		public BASIC Basic; public IO Io; public UIntPtr ProcessMemoryLimit; public UIntPtr JobMemoryLimit;
		public UIntPtr PeakProcessMemoryUsed; public UIntPtr PeakJobMemoryUsed; }
	[DllImport("kernel32.dll", CharSet = CharSet.Unicode)] static extern IntPtr CreateJobObject(IntPtr attr, string name);
	[DllImport("kernel32.dll")] static extern bool SetInformationJobObject(IntPtr job, int cls, IntPtr info, uint len);
	[DllImport("kernel32.dll")] static extern bool AssignProcessToJobObject(IntPtr job, IntPtr proc);
	static IntPtr job = IntPtr.Zero;
	public static bool Assign(IntPtr process) {
		if (job == IntPtr.Zero) {
			job = CreateJobObject(IntPtr.Zero, null);
			EXTENDED info = new EXTENDED();
			info.Basic.LimitFlags = 0x2000; // JOB_OBJECT_LIMIT_KILL_ON_JOB_CLOSE
			int size = Marshal.SizeOf(typeof(EXTENDED));
			IntPtr p = Marshal.AllocHGlobal(size);
			Marshal.StructureToPtr(info, p, false);
			SetInformationJobObject(job, 9, p, (uint)size); // JobObjectExtendedLimitInformation
			Marshal.FreeHGlobal(p);
		}
		return AssignProcessToJobObject(job, process);
	}
}
"@
}

# ---------- port libre pour les tests multijoueur ----------
function Get-FreeUdpPort {
	for ($i = 0; $i -lt 50; $i++) {
		$port = Get-Random -Minimum 30000 -Maximum 40000
		try {
			$u = New-Object System.Net.Sockets.UdpClient($port)
			$u.Close()
			return $port
		} catch { }
	}
	return 24694
}

# ---------- instances à lancer ----------
$mainTests = @("late", "weapons", "skills", "maps", "aim", "jump-test", "xp-pace", "creatures", "hud-test", "stress")
$defaults = @{ "smoke" = 300; "mp" = 180; "mp-bench" = 240; "late" = 150; "creatures" = 600; "xp-pace" = 240 }
if ($Timeout -le 0) { $Timeout = if ($defaults.ContainsKey($Test)) { $defaults[$Test] } else { 300 } }
# Le garde-fou interne du jeu s'arrête un peu avant le lanceur, pour sortir proprement.
$inner = [Math]::Max(10, $Timeout - 15)
$common = @("--test-timeout=$inner") + $Extra
$view = @()
if ($Headless) { $view = @("--headless") }
$path = @("--path", $root)

$instances = @()
switch ($Test) {
	"smoke" {
		$instances += @{ Name = "jeu"; Args = $view + $path + @("--") + @("--smoke-test") + $common }
	}
	"tavern" {
		$instances += @{ Name = "jeu"; Args = $view + $path + @("--") + @("--tavern-test") + $common }
	}
	"mp" {
		$port = Get-FreeUdpPort
		$instances += @{ Name = "hote"; Args = $view + $path + @("--", "--mp-host", "--test-port=$port") + $common }
		$instances += @{ Name = "invite"; Args = $view + $path + @("--", "--mp-join", "--test-port=$port") + $common }
	}
	"mp-bench" {
		$port = Get-FreeUdpPort
		$instances += @{ Name = "hote"; Args = $view + $path + @("--", "--mp-bench=$Players", "--test-port=$port") + $common }
		for ($i = 1; $i -lt $Players; $i++) {
			$instances += @{ Name = "invite$i"; Args = @("--headless") + $path + @("--", "--mp-bench-join", "--test-port=$port") + $common }
		}
	}
	default {
		if ($mainTests -notcontains $Test) {
			Write-Host "LANCEUR test inconnu : $Test (smoke, tavern, mp, mp-bench, $($mainTests -join ', '))"
			exit 2
		}
		$instances += @{ Name = "jeu"; Args = $view + $path + @("res://scenes/main.tscn", "--", "--$Test") + $common }
	}
}

$logDir = Join-Path $env:TEMP ("ashen-tests\" + (Get-Date -Format "yyyyMMdd-HHmmss") + "-$PID")
New-Item -ItemType Directory -Force -Path $logDir | Out-Null

function Quote-Arg([string]$a) {
	if ($a -match '[\s"]') { return '"' + ($a -replace '"', '\"') + '"' }
	return $a
}

function Start-Godot($inst) {
	$out = Join-Path $logDir "$($inst.Name).out.txt"
	$err = Join-Path $logDir "$($inst.Name).err.txt"
	$argLine = ($inst.Args | ForEach-Object { Quote-Arg $_ }) -join " "
	$p = Start-Process -FilePath $Godot -ArgumentList $argLine -PassThru -NoNewWindow `
		-RedirectStandardOutput $out -RedirectStandardError $err
	$null = $p.Handle  # garde le handle : sinon ExitCode reste vide sous PowerShell 5.1
	$null = [AshenTestJob]::Assign($p.Handle)
	$inst.Proc = $p
	$inst.Files = @($out, $err)
	$inst.Pos = @{ $out = 0L; $err = 0L }
	$inst.Rest = @{ $out = ""; $err = "" }
	$inst.Killed = $false
	$inst.Guard = $null
	$inst.Code = $null
	Write-Host "LANCEUR [$($inst.Name)] pid $($p.Id) : $argLine"
}

# Recopie les nouvelles lignes des journaux, préfixées par le nom de l'instance.
function Read-NewOutput($inst, [bool]$flush) {
	foreach ($f in $inst.Files) {
		if (-not (Test-Path $f)) { continue }
		$fs = [System.IO.File]::Open($f, "Open", "Read", "ReadWrite")
		try {
			if ($fs.Length -gt $inst.Pos[$f]) {
				$fs.Seek($inst.Pos[$f], "Begin") | Out-Null
				$buf = New-Object byte[] ($fs.Length - $inst.Pos[$f])
				$n = $fs.Read($buf, 0, $buf.Length)
				$inst.Pos[$f] += $n
				$inst.Rest[$f] += [System.Text.Encoding]::UTF8.GetString($buf, 0, $n)
			}
		} finally { $fs.Close() }
		$lines = $inst.Rest[$f] -split "`r?`n"
		$inst.Rest[$f] = $lines[-1]
		foreach ($l in $lines[0..($lines.Count - 2)]) {
			if ($lines.Count -ge 2 -and $l -ne "") {
				Write-Host "[$($inst.Name)] $l"
				if ($l -match "TESTGUARD ECHEC code=(\d+)" -and $null -eq $inst.Guard) { $inst.Guard = [int]$Matches[1] }
			}
		}
		if ($flush -and $inst.Rest[$f] -ne "") {
			Write-Host "[$($inst.Name)] $($inst.Rest[$f])"
			$inst.Rest[$f] = ""
		}
	}
}

function Stop-Instance($inst, [string]$why) {
	if ($inst.Proc.HasExited) { return }
	Write-Host "LANCEUR [$($inst.Name)] $why : arrêt forcé du pid $($inst.Proc.Id) et de ses enfants"
	& taskkill.exe /PID $inst.Proc.Id /T /F 2>&1 | Out-Null
	$inst.Killed = $true
	try { $inst.Proc.WaitForExit(5000) | Out-Null } catch { }
}

# ---------- import des ressources si le dossier .godot manque (clone ou worktree neuf) ----------
if (-not (Test-Path (Join-Path $root ".godot"))) {
	Write-Host "LANCEUR premier lancement dans ce dossier : import des ressources (180 s au plus)"
	$imp = @{ Name = "import"; Args = @("--headless", "--path", $root, "--import") }
	Start-Godot $imp
	if (-not $imp.Proc.WaitForExit(180000)) { Stop-Instance $imp "import trop long" }
	Write-Host "LANCEUR import terminé (journal : $($imp.Files[0]))"
}

$start = Get-Date
$deadline = $start.AddSeconds($Timeout)
$hostDoneAt = $null
$status = 0
try {
	for ($i = 0; $i -lt $instances.Count; $i++) {
		Start-Godot $instances[$i]
		# L'hôte doit écouter avant que les invités ne rejoignent.
		if ($instances.Count -gt 1 -and $i -eq 0) { Start-Sleep -Milliseconds 1500 }
	}
	while ($true) {
		foreach ($inst in $instances) { Read-NewOutput $inst $false }
		$running = @($instances | Where-Object { -not $_.Proc.HasExited })
		if ($running.Count -eq 0) { break }
		$now = Get-Date
		if ($now -ge $deadline) {
			foreach ($inst in $running) { Stop-Instance $inst "délai de $Timeout s dépassé" }
			break
		}
		# Multijoueur : une fois l'hôte fermé, les invités ont 20 s pour finir.
		if ($instances.Count -gt 1 -and $instances[0].Proc.HasExited) {
			if ($null -eq $hostDoneAt) { $hostDoneAt = $now }
			elseif (($now - $hostDoneAt).TotalSeconds -ge 20) {
				foreach ($inst in $running) { Stop-Instance $inst "toujours ouvert 20 s après l'hôte" }
				break
			}
		}
		Start-Sleep -Milliseconds 300
	}
} finally {
	# Ctrl+C ou erreur du lanceur : on ne laisse aucune instance derrière nous.
	foreach ($inst in $instances) {
		if ($inst.Proc -and -not $inst.Proc.HasExited) { Stop-Instance $inst "fin du lanceur" }
	}
}

foreach ($inst in $instances) { Read-NewOutput $inst $true }
$elapsed = [int]((Get-Date) - $start).TotalSeconds
foreach ($inst in $instances) {
	$code = if ($inst.Killed) { 124 } else { $inst.Proc.ExitCode }
	if ($null -eq $code) { $code = 0 }
	# Le garde-fou a pu terminer le processus lui-même (code 0 sous Windows) : sa ligne fait foi.
	if ($code -eq 0 -and $null -ne $inst.Guard) { $code = $inst.Guard }
	$what = switch ($code) { 0 { "terminé" } 1 { "erreur de script" } 3 { "connexion perdue" } 124 { "délai dépassé" } default { "échec" } }
	Write-Host "LANCEUR [$($inst.Name)] code $code ($what)"
	if ($status -eq 0 -and $code -ne 0) { $status = $code }
}
$verdict = if ($status -eq 0) { "OK" } else { "ECHEC" }
Write-Host "LANCEUR $verdict test=$Test durée=${elapsed}s journaux=$logDir"
exit $status
