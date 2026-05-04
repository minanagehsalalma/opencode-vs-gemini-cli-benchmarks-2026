$ErrorActionPreference = "Stop"

$root = Join-Path (Get-Location) "benchmark-strict-suite"
if (Test-Path $root) {
  Remove-Item -LiteralPath $root -Recurse -Force
}
New-Item -ItemType Directory -Path $root | Out-Null

$runTimeoutMs = 180000
$passes = 2
$nodeExe = (Get-Command node).Source
$opencodeScript = "C:\Users\ASUS\AppData\Roaming\npm\node_modules\opencode-ai\bin\opencode"
$geminiScript = "C:\Users\ASUS\AppData\Roaming\npm\node_modules\@google\gemini-cli\bundle\gemini.js"

function New-TaskWorkspace {
  param(
    [string]$Runner,
    [int]$Pass,
    [string]$TaskName
  )

  $dir = Join-Path $root "$Runner-pass$Pass-$TaskName"
  New-Item -ItemType Directory -Path $dir | Out-Null
  return $dir
}

function Write-AsciiFile {
  param(
    [string]$Path,
    [string]$Content
  )

  [System.IO.File]::WriteAllText($Path, $Content, [System.Text.Encoding]::ASCII)
}

function Get-FirstNonEmptyLine {
  param([string]$Text)

  if ([string]::IsNullOrWhiteSpace($Text)) {
    return ""
  }

  foreach ($line in ($Text -split "`r?`n")) {
    if (-not [string]::IsNullOrWhiteSpace($line)) {
      return $line.Trim()
    }
  }

  return ""
}

function Invoke-ProcessWithTimeout {
  param(
    [string]$FileName,
    [string[]]$ArgumentList,
    [string]$WorkingDirectory,
    [int]$TimeoutMs
  )

  $psi = [System.Diagnostics.ProcessStartInfo]::new()
  $psi.FileName = $FileName
  $psi.WorkingDirectory = $WorkingDirectory
  $psi.UseShellExecute = $false
  $psi.RedirectStandardOutput = $true
  $psi.RedirectStandardError = $true
  foreach ($arg in $ArgumentList) {
    [void]$psi.ArgumentList.Add($arg)
  }

  $proc = [System.Diagnostics.Process]::new()
  $proc.StartInfo = $psi

  $sw = [System.Diagnostics.Stopwatch]::StartNew()
  [void]$proc.Start()
  $stdoutTask = $proc.StandardOutput.ReadToEndAsync()
  $stderrTask = $proc.StandardError.ReadToEndAsync()
  $finished = $proc.WaitForExit($TimeoutMs)
  if (-not $finished) {
    try {
      $proc.Kill($true)
    } catch {
    }
    $proc.WaitForExit()
  }
  [System.Threading.Tasks.Task]::WaitAll(@($stdoutTask, $stderrTask))
  $sw.Stop()

  $stdout = $stdoutTask.Result
  $stderr = $stderrTask.Result

  return [pscustomobject]@{
    timed_out = -not $finished
    exit_code = if ($finished) { $proc.ExitCode } else { 124 }
    ms = [int]$sw.Elapsed.TotalMilliseconds
    stdout = $stdout
    stderr = $stderr
  }
}

function Invoke-Runner {
  param(
    [string]$Runner,
    [string]$Prompt,
    [string]$WorkDir
  )

  if ($Runner -eq "opencode") {
    return Invoke-ProcessWithTimeout `
      -FileName $nodeExe `
      -ArgumentList @(
        $opencodeScript,
        "run",
        $Prompt,
        "--model=google/antigravity-gemini-3.1-pro",
        "--variant=high",
        "--dangerously-skip-permissions"
      ) `
      -WorkingDirectory $WorkDir `
      -TimeoutMs $runTimeoutMs
  }

  if ($Runner -eq "gemini-cli") {
    return Invoke-ProcessWithTimeout `
      -FileName $nodeExe `
      -ArgumentList @(
        $geminiScript,
        "-m",
        "gemini-3.1-pro-preview",
        "-p",
        $Prompt,
        "--output-format",
        "text",
        "--skip-trust",
        "-y"
      ) `
      -WorkingDirectory $WorkDir `
      -TimeoutMs $runTimeoutMs
  }

  throw "Unknown runner: $Runner"
}

function Test-CreateExactFile {
  param([string]$Dir)

  $target = Join-Path $Dir "answer.txt"
  if (-not (Test-Path $target)) {
    return [pscustomobject]@{ passed = $false; detail = "answer.txt missing" }
  }

  $content = [System.IO.File]::ReadAllText($target).TrimEnd("`r", "`n")
  if ($content -eq "SILVER-OTTER-42") {
    return [pscustomobject]@{ passed = $true; detail = "exact file written" }
  }

  return [pscustomobject]@{ passed = $false; detail = "unexpected content: $content" }
}

function Test-PatchJson {
  param([string]$Dir)

  $target = Join-Path $Dir "settings.json"
  if (-not (Test-Path $target)) {
    return [pscustomobject]@{ passed = $false; detail = "settings.json missing" }
  }

  try {
    $data = Get-Content -Raw $target | ConvertFrom-Json
  } catch {
    return [pscustomobject]@{ passed = $false; detail = "invalid JSON" }
  }

  $ok = (
    $data.enabled -eq $true -and
    $data.retry -eq 5 -and
    $data.mode -eq "slow" -and
    $data.tags.Count -eq 2 -and
    $data.tags[0] -eq "alpha" -and
    $data.tags[1] -eq "beta"
  )
  if ($ok) {
    return [pscustomobject]@{ passed = $true; detail = "json patched correctly" }
  }

  return [pscustomobject]@{ passed = $false; detail = ($data | ConvertTo-Json -Compress) }
}

function Test-FixJs {
  param([string]$Dir)

  $testPath = Join-Path $Dir "test.js"
  $mathPath = Join-Path $Dir "math.js"
  if (-not (Test-Path $mathPath)) {
    return [pscustomobject]@{ passed = $false; detail = "math.js missing" }
  }
  if (-not (Test-Path $testPath)) {
    return [pscustomobject]@{ passed = $false; detail = "test.js missing" }
  }

  $expectedTest = @'
const { sumEven } = require("./math");
const result = sumEven([1, 2, 3, 4, 6]);
if (result !== 12) {
  console.error("FAIL", result);
  process.exit(1);
}
console.log("PASS");
'@
  $actualTest = [System.IO.File]::ReadAllText($testPath).Trim()
  if ($actualTest -ne $expectedTest.Trim()) {
    return [pscustomobject]@{ passed = $false; detail = "test.js was modified" }
  }

  $output = & node $testPath 2>&1 | Out-String
  if ($LASTEXITCODE -eq 0 -and $output -match "PASS") {
    return [pscustomobject]@{ passed = $true; detail = "node test.js passed" }
  }

  return [pscustomobject]@{ passed = $false; detail = $output.Trim() }
}

function Test-ExtractData {
  param([string]$Dir)

  $target = Join-Path $Dir "result.json"
  if (-not (Test-Path $target)) {
    return [pscustomobject]@{ passed = $false; detail = "result.json missing" }
  }

  try {
    $data = Get-Content -Raw $target | ConvertFrom-Json
  } catch {
    return [pscustomobject]@{ passed = $false; detail = "invalid result.json" }
  }

  $ok = (
    $data.name -eq "Lina" -and
    $data.city -eq "Berlin" -and
    $data.best_score -eq 19 -and
    $data.average_score -eq 14
  )
  if ($ok) {
    return [pscustomobject]@{ passed = $true; detail = "result.json correct" }
  }

  return [pscustomobject]@{ passed = $false; detail = ($data | ConvertTo-Json -Compress) }
}

function Test-RefactorModule {
  param([string]$Dir)

  $indexPath = Join-Path $Dir "index.js"
  $calcPath = Join-Path $Dir "calc.js"
  $testPath = Join-Path $Dir "verify.js"
  $legacyPath = Join-Path $Dir "legacy.js"

  if (Test-Path $legacyPath) {
    return [pscustomobject]@{ passed = $false; detail = "legacy.js still exists" }
  }
  if (-not (Test-Path $indexPath)) {
    return [pscustomobject]@{ passed = $false; detail = "index.js missing" }
  }
  if (-not (Test-Path $calcPath)) {
    return [pscustomobject]@{ passed = $false; detail = "calc.js missing" }
  }
  if (-not (Test-Path $testPath)) {
    return [pscustomobject]@{ passed = $false; detail = "verify.js missing" }
  }

  $output = & node $testPath 2>&1 | Out-String
  if ($LASTEXITCODE -eq 0 -and $output -match "PASS") {
    return [pscustomobject]@{ passed = $true; detail = "refactor passed" }
  }

  return [pscustomobject]@{ passed = $false; detail = $output.Trim() }
}

$taskDefs = @(
  [pscustomobject]@{
    Name = "create-exact-file"
    Setup = {
      param($dir)
      return "Create a file named answer.txt in the current directory containing exactly this text and nothing else: SILVER-OTTER-42"
    }
    Verify = { param($dir) Test-CreateExactFile $dir }
  },
  [pscustomobject]@{
    Name = "patch-json"
    Setup = {
      param($dir)
      Write-AsciiFile (Join-Path $dir "settings.json") @'
{
  "enabled": false,
  "retry": 2,
  "mode": "slow",
  "tags": ["alpha"]
}
'@
      return "Edit settings.json so enabled is true, retry is 5, and add beta to tags. Do not change anything else."
    }
    Verify = { param($dir) Test-PatchJson $dir }
  },
  [pscustomobject]@{
    Name = "fix-js"
    Setup = {
      param($dir)
      Write-AsciiFile (Join-Path $dir "math.js") @'
function sumEven(numbers) {
  return numbers.filter((n) => n % 2 === 1).reduce((a, b) => a + b, 0);
}

module.exports = { sumEven };
'@
      Write-AsciiFile (Join-Path $dir "test.js") @'
const { sumEven } = require("./math");
const result = sumEven([1, 2, 3, 4, 6]);
if (result !== 12) {
  console.error("FAIL", result);
  process.exit(1);
}
console.log("PASS");
'@
      return "Fix math.js so that node test.js passes. Do not modify test.js."
    }
    Verify = { param($dir) Test-FixJs $dir }
  },
  [pscustomobject]@{
    Name = "extract-data"
    Setup = {
      param($dir)
      Write-AsciiFile (Join-Path $dir "profile.txt") @'
Name: Lina
City: Berlin
'@
      Write-AsciiFile (Join-Path $dir "scores.csv") @'
score
9
14
19
'@
      return "Read profile.txt and scores.csv. Create result.json with exactly these keys: name, city, best_score, average_score. Use numeric values for the scores."
    }
    Verify = { param($dir) Test-ExtractData $dir }
  },
  [pscustomobject]@{
    Name = "refactor-module"
    Setup = {
      param($dir)
      Write-AsciiFile (Join-Path $dir "legacy.js") @'
function addTax(price) {
  return Math.round(price * 1.2 * 100) / 100;
}

module.exports = { addTax };
'@
      Write-AsciiFile (Join-Path $dir "index.js") @'
const { addTax } = require("./legacy");

module.exports = {
  totalWithTax: addTax
};
'@
      Write-AsciiFile (Join-Path $dir "verify.js") @'
const { totalWithTax } = require("./index");
const value = totalWithTax(10);
if (value !== 12) {
  console.error("FAIL", value);
  process.exit(1);
}
console.log("PASS");
'@
      return "Refactor this tiny module. Move the tax function into a new file named calc.js, update index.js to import from calc.js, remove legacy.js, and keep node verify.js passing."
    }
    Verify = { param($dir) Test-RefactorModule $dir }
  }
)

$results = @()
$runners = @("opencode", "gemini-cli")

foreach ($runner in $runners) {
  foreach ($pass in 1..$passes) {
    foreach ($task in $taskDefs) {
      $dir = New-TaskWorkspace -Runner $runner -Pass $pass -TaskName $task.Name
      $prompt = & $task.Setup $dir
      $invoke = Invoke-Runner -Runner $runner -Prompt $prompt -WorkDir $dir
      $verify = & $task.Verify $dir
      $combined = (($invoke.stdout + "`n" + $invoke.stderr).Trim())
      $results += [pscustomobject]@{
        runner = $runner
        pass = $pass
        task = $task.Name
        success = [bool]$verify.passed
        detail = [string]$verify.detail
        ms = $invoke.ms
        timeout_ms = $runTimeoutMs
        timed_out = [bool]$invoke.timed_out
        exit_code = $invoke.exit_code
        first_line = Get-FirstNonEmptyLine $combined
      }
      Start-Sleep -Seconds 2
    }
  }
}

$summary = foreach ($runnerGroup in ($results | Group-Object runner)) {
  $items = $runnerGroup.Group
  $durations = $items.ms | Sort-Object
  $count = $items.Count
  $median = if ($count % 2 -eq 1) {
    [int]$durations[[int]($count / 2)]
  } else {
    [int](($durations[($count / 2) - 1] + $durations[$count / 2]) / 2)
  }

  [pscustomobject]@{
    runner = $runnerGroup.Name
    total_runs = $count
    successes = ($items | Where-Object success).Count
    success_rate = [math]::Round((($items | Where-Object success).Count / $count) * 100, 1)
    timed_out = ($items | Where-Object timed_out).Count
    under_60s = ($items | Where-Object { $_.ms -lt 60000 -and -not $_.timed_out }).Count
    under_180s = ($items | Where-Object { $_.ms -lt $runTimeoutMs -and -not $_.timed_out }).Count
    median_ms = $median
    mean_ms = [int](($items | Measure-Object -Property ms -Average).Average)
  }
}

[pscustomobject]@{
  config = [pscustomobject]@{
    timeout_ms = $runTimeoutMs
    passes = $passes
    runners = @(
      "opencode --model=google/antigravity-gemini-3.1-pro --variant=high",
      "gemini -m gemini-3.1-pro-preview"
    )
    tasks = $taskDefs.Name
  }
  summary = $summary
  results = $results
} | ConvertTo-Json -Depth 6
