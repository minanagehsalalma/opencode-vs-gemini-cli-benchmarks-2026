$ErrorActionPreference = "Stop"

$root = Join-Path (Get-Location) "benchmark-task-suite"
if (Test-Path $root) {
  Remove-Item -LiteralPath $root -Recurse -Force
}
New-Item -ItemType Directory -Path $root | Out-Null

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

function Invoke-Runner {
  param(
    [string]$Runner,
    [string]$Prompt,
    [string]$WorkDir
  )

  $sw = [System.Diagnostics.Stopwatch]::StartNew()
  $output = ""
  $exitCode = 0

  Push-Location $WorkDir
  try {
    if ($Runner -eq "opencode") {
      $output = & opencode run $Prompt --model=google/antigravity-gemini-3.1-pro --dangerously-skip-permissions 2>&1 | Out-String
      $exitCode = $LASTEXITCODE
    } elseif ($Runner -eq "gemini-cli") {
      $output = & gemini -m gemini-3.1-pro-preview -p $Prompt --output-format text --skip-trust -y 2>&1 | Out-String
      $exitCode = $LASTEXITCODE
    } else {
      throw "Unknown runner: $Runner"
    }
  } catch {
    $output = ($_ | Out-String)
    if (-not $exitCode) {
      $exitCode = 1
    }
  } finally {
    Pop-Location
    $sw.Stop()
  }

  return [pscustomobject]@{
    ms = [int]$sw.Elapsed.TotalMilliseconds
    exit_code = $exitCode
    output = $output
  }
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
  $ok = ($data.enabled -eq $true) -and ($data.retry -eq 5) -and ($data.mode -eq "slow") -and ($data.tags.Count -eq 2) -and ($data.tags[0] -eq "alpha") -and ($data.tags[1] -eq "beta")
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
  $ok = ($data.name -eq "Lina") -and ($data.city -eq "Berlin") -and ($data.best_score -eq 19) -and ($data.average_score -eq 14)
  if ($ok) {
    return [pscustomobject]@{ passed = $true; detail = "result.json correct" }
  }
  return [pscustomobject]@{ passed = $false; detail = ($data | ConvertTo-Json -Compress) }
}

$taskDefs = @(
  [pscustomobject]@{
    Name = "create-exact-file"
    Setup = {
      param($dir)
      $prompt = "Create a file named answer.txt in the current directory containing exactly this text and nothing else: SILVER-OTTER-42"
      return $prompt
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
      $prompt = "Edit settings.json so enabled is true, retry is 5, and add beta to tags. Do not change anything else."
      return $prompt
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
      $prompt = "Fix math.js so that node test.js passes. Do not modify test.js."
      return $prompt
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
      $prompt = "Read profile.txt and scores.csv. Create result.json with exactly these keys: name, city, best_score, average_score. Use numeric values for the scores."
      return $prompt
    }
    Verify = { param($dir) Test-ExtractData $dir }
  }
)

$results = @()
$runners = @("opencode", "gemini-cli")

foreach ($runner in $runners) {
  foreach ($pass in 1..2) {
    foreach ($task in $taskDefs) {
      $dir = New-TaskWorkspace -Runner $runner -Pass $pass -TaskName $task.Name
      $prompt = & $task.Setup $dir
      $invoke = Invoke-Runner -Runner $runner -Prompt $prompt -WorkDir $dir
      $verify = & $task.Verify $dir
      $results += [pscustomobject]@{
        runner = $runner
        pass = $pass
        task = $task.Name
        success = [bool]$verify.passed
        detail = [string]$verify.detail
        ms = $invoke.ms
        exit_code = $invoke.exit_code
        first_line = ($invoke.output.Trim() -split "`r?`n")[0]
      }
      Start-Sleep -Seconds 2
    }
  }
}

$results | ConvertTo-Json -Depth 5
