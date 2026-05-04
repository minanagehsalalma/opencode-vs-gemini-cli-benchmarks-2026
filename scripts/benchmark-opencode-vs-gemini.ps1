$ErrorActionPreference = "Stop"

$tests = @(
  [pscustomobject]@{
    Name = "gemini-cli-2.5-flash"
    Cmd = 'gemini -m gemini-2.5-flash -p "Reply with exactly OK." --output-format text --skip-trust'
    Iterations = 3
  },
  [pscustomobject]@{
    Name = "opencode-antigravity-3-flash"
    Cmd = 'opencode run "Reply with exactly OK." --model=google/antigravity-gemini-3-flash'
    Iterations = 3
  },
  [pscustomobject]@{
    Name = "opencode-antigravity-3.1-pro"
    Cmd = 'opencode run "Reply with exactly OK." --model=google/antigravity-gemini-3.1-pro'
    Iterations = 3
  },
  [pscustomobject]@{
    Name = "gemini-cli-3-flash-preview"
    Cmd = 'gemini -m gemini-3-flash-preview -p "Reply with exactly OK." --output-format text --skip-trust'
    Iterations = 2
  },
  [pscustomobject]@{
    Name = "gemini-cli-3.1-pro-preview"
    Cmd = 'gemini -m gemini-3.1-pro-preview -p "Reply with exactly OK." --output-format text --skip-trust'
    Iterations = 2
  },
  [pscustomobject]@{
    Name = "opencode-raw-gemini-2.5-flash"
    Cmd = 'opencode run "Reply with exactly OK." --model=google/gemini-2.5-flash'
    Iterations = 1
  }
)

$results = @()
foreach ($test in $tests) {
  for ($i = 1; $i -le $test.Iterations; $i++) {
    $sw = [System.Diagnostics.Stopwatch]::StartNew()
    $output = ""
    $success = $false
    $exitCode = 0

    try {
      $output = Invoke-Expression $test.Cmd 2>&1 | Out-String
      $success = $true
    } catch {
      $output = ($_ | Out-String)
      $success = $false
      if ($LASTEXITCODE) {
        $exitCode = $LASTEXITCODE
      } else {
        $exitCode = 1
      }
    }

    $sw.Stop()
    $trimmed = $output.Trim()
    if ([string]::IsNullOrWhiteSpace($trimmed)) {
      $firstLine = ""
    } else {
      $firstLine = ($trimmed -split "`r?`n")[0]
    }

    $results += [pscustomobject]@{
      name = $test.Name
      iteration = $i
      success = $success
      exit_code = $exitCode
      ms = [int]$sw.Elapsed.TotalMilliseconds
      first_line = $firstLine
    }

    Start-Sleep -Seconds 2
  }
}

$results | ConvertTo-Json -Depth 4
