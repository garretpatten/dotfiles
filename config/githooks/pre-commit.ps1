#Requires -Version 7
# Pre-commit hook: scan staged changes with betterleaks for verified secrets.
# betterleaks is provisioned by the setup scripts (winget on Windows) — never
# installed from this hook. A missing betterleaks fails the commit; set
# DOTFILES_SKIP_SECRET_SCAN=1 to skip the scan explicitly.

function Test-Command([string]$Name) {
  $null -ne (Get-Command $Name -ErrorAction SilentlyContinue)
}

if ($env:DOTFILES_SKIP_SECRET_SCAN -eq "1") {
  Write-Host "Pre-commit hook: DOTFILES_SKIP_SECRET_SCAN=1 set; skipping secret scan."
  exit 0
}

if (-not (Test-Command betterleaks)) {
  Write-Host "Pre-commit hook failed: betterleaks is not installed."
  Write-Host "Provision it with the setup scripts, or install it via winget (winget install --id Betterleaks.Betterleaks)."
  Write-Host "To skip the scan explicitly, set DOTFILES_SKIP_SECRET_SCAN=1."
  exit 1
}

$reportFile = [System.IO.Path]::GetTempFileName()
$stderrFile = [System.IO.Path]::GetTempFileName()

try {
  betterleaks git . `
    --pre-commit `
    --staged `
    --validation `
    --validation-status valid `
    --report-format json `
    --report-path $reportFile 2>$stderrFile
  $exitCode = $LASTEXITCODE

  if ($exitCode -eq 0) {
    Write-Host "Pre-commit hook: no verified secrets detected."
    exit 0
  }

  if ((Test-Path $reportFile) -and ((Get-Item $reportFile).Length -gt 0)) {
    Write-Host "Pre-commit hook failed: a verified secret was detected."
    Write-Host "The secret must be removed before the commit can be made."
    Write-Host "Affected file(s):"

    try {
      $data = Get-Content $reportFile | ConvertFrom-Json
      $paths = [System.Collections.Generic.HashSet[string]]::new()
      foreach ($item in $data) {
        $path = $item.Attributes.path
        if (-not $path) { $path = $item.Fragment.FilePath }
        if ($path) { $paths.Add($path) | Out-Null }
      }
      $paths | Sort-Object | Get-Unique
    } catch {
      Write-Host "Could not parse betterleaks report; install jq or python3 to see exact file path(s)."
    }

    exit 1
  }

  Write-Host "Pre-commit hook: betterleaks did not run correctly."
  if ((Test-Path $stderrFile) -and ((Get-Item $stderrFile).Length -gt 0)) {
    Write-Host "Error output:"
    Get-Content $stderrFile
  }
  exit 0
} finally {
  Remove-Item $reportFile -ErrorAction SilentlyContinue
  Remove-Item $stderrFile -ErrorAction SilentlyContinue
}
