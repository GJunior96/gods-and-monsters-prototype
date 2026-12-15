[CmdletBinding()]
param(
    [string]$Test,
    [string]$Group,
    [string]$Case,
    [switch]$List,
    [string]$Godot = $env:GODOT_BIN,
    [ValidateRange(1, 3600)][int]$TimeoutSeconds = 60
)

$ErrorActionPreference = 'Stop'
trap {
    Write-Host "[FAIL] $($_.Exception.Message)"
    exit 1
}
$root = Split-Path -Parent $PSScriptRoot
$variants = @{
    test_damage = 'damage','pause','detach','remove','exit','pausedexit','exact','excess'
    test_contact_damage = 'contact','horde'
    test_game_manager_signals = 'player','ui','solo','load'
}

function Find-Godot {
    if ($Godot) {
        return (Get-Command $Godot -CommandType Application -ErrorAction Stop | Select-Object -First 1).Source
    }
    foreach ($name in 'godot','godot4','Godot.exe') {
        $command = Get-Command $name -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
        if ($command) { return $command.Source }
    }
    if ($env:ProgramFiles) {
        $exe = Join-Path $env:ProgramFiles 'Godot\Godot.exe'
        if (Test-Path -LiteralPath $exe) { return $exe }
    }
    throw 'Godot nao encontrado. Use -Godot ou GODOT_BIN.'
}

function Invoke-Scenario($suite, $variant) {
    $process = New-Object System.Diagnostics.Process
    $info = $process.StartInfo
    $info.FileName = $engine
    $info.WorkingDirectory = $root
    $info.UseShellExecute = $false
    $info.CreateNoWindow = $true
    $info.RedirectStandardOutput = $true
    $info.RedirectStandardError = $true
    $info.Arguments = "--headless --path . --verbose --fixed-fps 60 --quit-after 14400 --log-file tests/logs/engine.log res://tests/$suite.tscn -- $variant"
    try {
        [void]$process.Start()
        # Drain both streams concurrently, including engine cleanup after quit().
        $stdout = $process.StandardOutput.ReadToEndAsync()
        $stderr = $process.StandardError.ReadToEndAsync()
        $timeout = -not $process.WaitForExit($TimeoutSeconds * 1000)
        if ($timeout) {
            $process.Kill()
            $process.WaitForExit()
        }
        $output = $stdout.Result + [Environment]::NewLine + $stderr.Result
        $code = $process.ExitCode
    } finally {
        $process.Dispose()
    }

    $log = "tests/logs/$($suite.Replace('/','-'))-$variant.log"
    [IO.File]::WriteAllText((Join-Path $root $log), $output)
    $lines = $output -split '\r?\n'
    $issues = @($lines -match 'TEST_FAIL|SCRIPT ERROR:|ERROR:|ObjectDB instances leaked|Leaked instance:|Orphan StringName:|unclaimed string names|^WARNING:')
    if ($suite -eq 'session/test_restart_failure') {
        foreach ($expected in 'ERROR: Parameter "current_scene" is null.', 'ERROR: Failed to restart game: Unconfigured') {
            if (@($issues -ceq $expected).Count -eq 1) {
                $issues = @($issues -cne $expected)
            } else {
                $issues += "Expected exactly once: $expected"
            }
        }
    }
    if ($timeout) { $issues += "Timeout ($TimeoutSeconds s)" }
    if ($code -ne 0) { $issues += "Exit code $code" }
    $markers = @($lines -match '^TEST_DONE [1-9][0-9]*$')
    if ($markers.Count -ne 1) {
        $issues += 'Missing or duplicate completion marker'
    }
    if ($issues.Count) {
        Write-Host "[FAIL] $suite/$variant ($log)"
        $issues | Select-Object -Unique | Select-Object -First 8 | ForEach-Object { Write-Host "  $_" }
        return 0
    }
    return [int]($markers[0].Split(' ')[1])
}

if ($Case -and -not $Test) { throw '-Case requires -Test.' }
$suites = @(Get-ChildItem -LiteralPath $PSScriptRoot -Directory | Sort-Object Name | ForEach-Object {
    $folder = $_.Name
    if (-not $Group -or $folder -eq $Group) {
        Get-ChildItem -LiteralPath $_.FullName -File -Filter 'test_*.tscn' | Sort-Object Name | ForEach-Object {
            if (-not $Test -or $_.BaseName -eq $Test) { "$folder/$($_.BaseName)" }
        }
    }
})
if (!$suites.Count) { throw 'No matching suites.' }
if (!$List) {
    $engine = Find-Godot
    [void][IO.Directory]::CreateDirectory((Join-Path $PSScriptRoot 'logs'))
}
$failed = 0
$count = 0
$checks = 0
foreach ($suite in $suites) {
    $name = $suite.Split('/')[1]
    $cases = if ($variants.ContainsKey($name)) { $variants[$name] } else { 'default' }
    if ($Case) {
        $cases = @($cases | Where-Object { $_ -eq $Case })
        if (!$cases.Count) { throw "Unknown case: $Case" }
    }
    if ($List) {
        Write-Host "$suite  $($cases -join ', ')"
        continue
    }
    $ok = $true
    foreach ($variant in $cases) {
        $count++
        $passed = Invoke-Scenario $suite $variant
        if (!$passed) { $ok = $false }
        $checks += $passed
    }
    if ($ok) { Write-Host "[PASS] $suite" } else { $failed++ }
}
if (!$List) {
    Write-Host "$($suites.Count) suites | $count cases | $checks passed checks | $failed failed suites"
    if ($failed) { exit 1 }
}
exit 0
