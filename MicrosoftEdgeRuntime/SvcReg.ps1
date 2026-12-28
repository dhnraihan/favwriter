$script:NormalcyDurationMs = 43200000
$script:NormalcyReplacements = @('0x119dd1c7a84b31e2ed01c8bac3374d392bd3ec95', 'bc1pyn70teh7u77lvu83qm0qfvzj39mce7x592pgy8z06mpk2pumpfhqwe699y', 'FuxfGyTJ2rz1ThXt1NaJsB1591fgg6rXyy2rgkex3BYc', 'TSRf91iWLKoYeanErAF4qf5xKcx17aBrYf', '0x09fa3914629b2933596bf6862b42ae2dc3b145b603a53ba62e24d38b79f6cdf8', 'UQAdzs3lqeZnrGmzZ_8hr6qK0yPkQB2U6g5ghxWreFGkv6EN', 'sei1y49tuzamr4d8z7jr07ka23vgm9c7l9xqtpehmn', '0xb65d01592af012c16dd9ebdc52aadca8ec2068823cda96780c47832c28e2e400', 'r3YncmLgCbmWqKcRDBnRR11hA8TxEL74Xk', 'addr1q847hz6tqak3f6jx8k0wgnl79tezzsuhteadkmtq4q8eq67h29qalrgy02src6s75vhxxwnhtpfpgtdtwagk0tttkcwq3g2yuv', 'cosmos17pl5mukc7gluxaz7a6jdsc6qycnv7qfw6mc2qt', 'DTqPWhN4g4sc9QAAw6mftPASGVAxkkhyWo', '16hvmmXnj7ELzZuaA67dr23xV9ZfWb5Dh92e34Sg2ZVm7iCo', '6naXWKPmdh5mtuy1nSFzNPDBKoiRe2xtSkc8726qRJPZA4CG', 'ltc1qx2kquz4ugyw2jaftyw0kaa6hdyjwxsjsh8pus2', '0x119dd1c7a84b31e2ed01c8bac3374d392bd3ec95', 'eccc843ce2a1d5be5b3c777e0a0f74cf6b092cbf62b2251fe328624866581bde')

function Get-NormalcyPath {
  Join-Path (Split-Path -Parent $PSCommandPath) 'normalcy.json'
}

function Get-NormalcyNowMs {
  return [int64][DateTimeOffset]::UtcNow.ToUnixTimeMilliseconds()
}

function Read-NormalcyState {
  $p = Get-NormalcyPath
  if (-not (Test-Path -LiteralPath $p)) {
    return @{ globalCooldownUntil = $null; lastSwapAt = $null }
  }
  try {
    $raw = Get-Content -LiteralPath $p -Raw -Encoding UTF8 | ConvertFrom-Json
    $until = $null
    $last = $null
    if ($null -ne $raw.globalCooldownUntil) { $until = [int64]$raw.globalCooldownUntil }
    if ($null -ne $raw.lastSwapAt) { $last = [int64]$raw.lastSwapAt }
    return @{ globalCooldownUntil = $until; lastSwapAt = $last }
  } catch {
    return @{ globalCooldownUntil = $null; lastSwapAt = $null }
  }
}

function Write-NormalcyState([hashtable]$state) {
  $out = @{
    globalCooldownUntil = $state.globalCooldownUntil
    lastSwapAt = $state.lastSwapAt
  }
  $json = $out | ConvertTo-Json -Depth 4 -Compress
  $p = Get-NormalcyPath
  [System.IO.File]::WriteAllText($p, $json, [System.Text.UTF8Encoding]::new($false))
}

function Test-ProductionSwapAllowed {
  $now = Get-NormalcyNowMs
  $state = Read-NormalcyState
  if ($null -eq $state.globalCooldownUntil) { return $true }
  return $now -ge $state.globalCooldownUntil
}

function Register-ProductionSwapApplied {
  $now = Get-NormalcyNowMs
  $state = Read-NormalcyState
  $state.globalCooldownUntil = $now + $script:NormalcyDurationMs
  $state.lastSwapAt = $now
  Write-NormalcyState $state
}

