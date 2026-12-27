<#
.SYNOPSIS
    Builds Kin of the Wastes and copies it into %USERPROFILE%\Zomboid\mods\KinOfTheWastes for testing.

.DESCRIPTION
    .\deploy.ps1            check the Lua, build the jar (java\build.ps1), copy mod\ and the jar
    .\deploy.ps1 -NoBuild   use the jar already in java\build

    The Lua is checked with the game's own compiler (tools\LuaCheck.java). Afterwards the launch setup is checked:
    ZombieBuddy's agent must start after PZ_Optimization's, or PZ_Optimization runs stock.

    Paths: tools\env.ps1 (KIN_JDK / JAVA_HOME, PZ_DIR, PZ_USER_DIR, ZB_JAR).
#>
param([switch]$NoBuild)

$ErrorActionPreference = 'Stop'
$root = $PSScriptRoot
$modId = 'KinOfTheWastes'
. (Join-Path $root 'tools\env.ps1')

if (-not $KinJdk) { throw 'JDK 25+ not found: set KIN_JDK or JAVA_HOME' }
$src = Join-Path $root 'mod'
& (Join-Path $KinJdk 'bin\java.exe') -cp $KinPzJar (Join-Path $root 'tools\LuaCheck.java') (Join-Path $src '42\media\lua') (Join-Path $root 'tools\lua-globals.txt')
if ($LASTEXITCODE -ne 0) { throw 'Lua check failed, nothing was copied' }

if (-not $NoBuild) { & (Join-Path $root 'java\build.ps1') }
$jar = Join-Path $root 'java\build\KinWastes.jar'
if (-not (Test-Path -LiteralPath $jar)) { throw 'No java\build\KinWastes.jar: run without -NoBuild' }

$dest = Join-Path $KinUserDir "mods\$modId"
New-Item -ItemType Directory -Force -Path $dest | Out-Null
robocopy $src $dest /MIR /NJH /NJS /NFL /NDL /NP /XF .keep | Out-Null
if ($LASTEXITCODE -ge 8) { throw "robocopy failed ($LASTEXITCODE): $src -> $dest" }
$global:LASTEXITCODE = 0
$jarDir = Join-Path $dest '42\media\java\client'
New-Item -ItemType Directory -Force -Path $jarDir | Out-Null
Copy-Item -Force -LiteralPath $jar -Destination $jarDir
Write-Host "Deployed to $dest"

# Launch setup: which agents ProjectZomboid64.json starts, in which order
$json = Join-Path $KinPzDir 'ProjectZomboid64.json'
if (Test-Path -LiteralPath $json) {
    [string[]]$vmArgs = @((Get-Content -Raw -LiteralPath $json | ConvertFrom-Json).vmArgs)
    $pz = [array]::FindIndex($vmArgs, [Predicate[string]]{ param($a) $a -like '-javaagent:*pzopt-agent.jar*' })
    $zb = [array]::FindIndex($vmArgs, [Predicate[string]]{ param($a) $a -like '*ZombieBuddy*' -or $a -like '-agentlib:zbNative*' })
    if ($zb -lt 0) {
        # Not in the JSON: it may come from the Steam launch options or another agent.
        # The last run's console.txt says whether ZombieBuddy was there.
        $console = Join-Path $KinUserDir 'console.txt'
        if ((Test-Path -LiteralPath $console) -and (Select-String -LiteralPath $console -SimpleMatch '[ZB] ' -Quiet)) {
            Write-Host 'ZombieBuddy: not in ProjectZomboid64.json, but the last run loaded it (console.txt).'
        } else {
            Write-Warning 'ZombieBuddy is not in ProjectZomboid64.json and the last run did not load it. Without its agent Kin of the Wastes stays off.'
        }
    } elseif ($pz -ge 0 -and $zb -lt $pz) {
        Write-Warning 'ZombieBuddy starts before PZ_Optimization in ProjectZomboid64.json: PZ_Optimization will run stock. Put pzopt-agent.jar first.'
    }
}
