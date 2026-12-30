<#
.SYNOPSIS
    Checks what can be checked without starting the game: our patches, applied by ZombieBuddy's own engine to the real
    game classes, and the Lua brain in a fake world.
    The patches run once on the stock classes and, if PZ_Optimization is installed, once more
    behind its own agent, first in line as in the game.
    Needs java\build\KinWastes.jar (java\build.ps1). The game is not started and nothing is written outside java\build.
.PARAMETER Dump
    Keep the patched classes in java\build\patched for javap.
#>
param([switch]$Dump)
$ErrorActionPreference = 'Stop'
$root = $PSScriptRoot
. (Join-Path $root '..\tools\env.ps1')
$jar = Join-Path $root 'build\KinWastes.jar'
if (-not (Test-Path -LiteralPath $jar)) { throw "No $jar : run java\build.ps1 first" }
$out = Join-Path $root 'build\test'
New-Item -ItemType Directory -Force $out | Out-Null
& "$KinJdk\bin\javac.exe" --release 25 -encoding UTF-8 -proc:none -d $out (Join-Path $root 'test\PatchRun.java')
if ($LASTEXITCODE) { throw 'javac failed' }
$manifest = Join-Path $out 'manifest.txt'
[IO.File]::WriteAllText($manifest, "Premain-Class: PatchRun`nCan-Retransform-Classes: true`nCan-Redefine-Classes: true`n")
$agent = Join-Path $out 'agent.jar'
& "$KinJdk\bin\jar.exe" cfm $agent $manifest -C $out PatchRun.class -C $out 'PatchRun$1.class'
if ($LASTEXITCODE) { throw 'jar failed' }
$runs = [ordered]@{ 'stock' = $null }
$pzopt = Join-Path $KinPzDir 'pzopt\agent\pzopt-agent.jar'
if (Test-Path -LiteralPath $pzopt) { $runs['PZ_Optimization'] = $pzopt }
$userDir = Join-Path $out 'home'   # the agent writes its log to the user's folder: not the real one
New-Item -ItemType Directory -Force (Join-Path $userDir 'Zomboid') | Out-Null
$jobs = foreach ($name in $runs.Keys) {
    $jvm = @("-Duser.home=$userDir")
    $cp = "$KinPzJar;$KinZbJar;$jar;$agent"
    if ($runs[$name]) { $jvm += @('-Dpzopt.expected=true', "-javaagent:$($runs[$name])"); $cp = "$KinPzDir;$cp" }
    $jvm += "-javaagent:$agent"
    $extra = @()
    if ($Dump) {
        $d = Join-Path $root "build\patched\$name"
        New-Item -ItemType Directory -Force $d | Out-Null
        $extra = @($d)
    }
    $log = Join-Path $out "$name.log"
    $argLine = (@($jvm + @('-cp', $cp, 'PatchRun') + $extra) | ForEach-Object { '"' + $_ + '"' }) -join ' '
    $p = Start-Process "$KinJdk\bin\java.exe" -ArgumentList $argLine -WorkingDirectory $KinPzDir -NoNewWindow -PassThru -RedirectStandardOutput $log -RedirectStandardError "$log.err"
    $null = $p.Handle   # keeps ExitCode readable
    [pscustomobject]@{ Name = $name; Process = $p; Log = $log }
}
$failed = 0
foreach ($j in $jobs) {
    $j.Process.WaitForExit()
    Write-Host "== $($j.Name)"
    Get-Content -LiteralPath $j.Log | Where-Object { $_ -match '^  ' } | Write-Host
    if ($j.Process.ExitCode) {
        $failed++
        Get-Content -LiteralPath "$($j.Log).err" | Select-Object -First 30 | Write-Host
    }
}
if ($failed) { throw "$failed run(s) failed, logs in $out" }

# The rest does not depend on one another and runs at the same time: ways out on drawn maps, the file with the NPCs, and
# the Lua brain against a fake world (java\test\world.lua) in the game's own Lua engine; they want the game folder
& "$KinJdk\bin\javac.exe" --release 25 -encoding UTF-8 -proc:none -cp "$jar;$KinPzJar" -d $out (Join-Path $root 'test\EscapeRun.java') (Join-Path $root 'test\StoreRun.java')
if ($LASTEXITCODE) { throw 'javac failed' }
$lua = Join-Path $root '..\mod\42\media\lua\client\KinWastes'
$files = @((Join-Path $root 'test\world.lua')) + @('Core', 'Journal', 'Windows', 'Mend', 'Dress', 'Gear', 'Age', 'Past', 'Loot', 'Memory', 'Plan', 'Needs', 'Kitchen', 'Road', 'Alarm', 'Home', 'Leisure', 'Tactics', 'Stealth', 'Combat', 'Save', 'Herd', 'Npc', 'DebugWindow', 'DebugMenu' | ForEach-Object { Join-Path $lua "$_.lua" }) + @((Join-Path $root 'test\brain.lua'))
$parts = [ordered]@{
    'escape' = @('-cp', "$jar;$out", 'kinwastes.EscapeRun')
    'store'  = @('--enable-native-access=ALL-UNNAMED', '-cp', "$jar;$KinPzJar;$out", 'kinwastes.StoreRun')
    'brain'  = @('-cp', $KinPzJar, (Join-Path $root 'test\BrainRun.java')) + $files
}
$jobs = foreach ($name in $parts.Keys) {
    $log = Join-Path $out "$name.log"
    $argLine = ($parts[$name] | ForEach-Object { '"' + $_ + '"' }) -join ' '
    $p = Start-Process "$KinJdk\bin\java.exe" -ArgumentList $argLine -WorkingDirectory $KinPzDir -NoNewWindow -PassThru -RedirectStandardOutput $log -RedirectStandardError "$log.err"
    $null = $p.Handle
    [pscustomobject]@{ Name = $name; Process = $p; Log = $log }
}
foreach ($j in $jobs) {
    $j.Process.WaitForExit()
    Write-Host "== $($j.Name)"
    Get-Content -LiteralPath $j.Log | Write-Host
    if ($j.Process.ExitCode) {
        $failed++
        Get-Content -LiteralPath "$($j.Log).err" | Select-Object -First 30 | Write-Host
    }
}
if ($failed) { throw "$failed test(s) failed, logs in $out" }
