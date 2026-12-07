# 外部 skill：clone 到固定位置再用 junction 連進 ~\.claude\skills（不需管理員）。可重複執行，已 clone 的會 pull 更新。
$ErrorActionPreference = 'Stop'
# 先更新設定 repo，pull 完用新版本檔重跑一次，讓新加的 skill 立刻生效
if (-not $env:SETUP_PULLED) {
  git -C "$HOME\.claude" pull --ff-only
  if ($LASTEXITCODE) { throw "git failed: .claude" }
  $env:SETUP_PULLED = 1
  & (Get-Process -Id $PID).Path -ExecutionPolicy Bypass -File $PSCommandPath
  exit $LASTEXITCODE
}
function Skill($Name, $Repo, $Dir, $Sub) {
  if (Test-Path "$Dir\.git") { git -C $Dir pull --ff-only } else { git clone $Repo $Dir }
  if ($LASTEXITCODE) { throw "git failed: $Name" }
  $Link = "$HOME\.claude\skills\$Name"
  if (-not (Test-Path $Link)) { New-Item -ItemType Junction -Path $Link -Target $(if ($Sub) { "$Dir\$Sub" } else { $Dir }) | Out-Null }
  "ok: $Name -> $Dir"
}
Skill ai-level-check https://github.com/Raymondhou0917/ai-level-check "$HOME\ai-level-check"
Skill speak-human-tw https://github.com/Raymondhou0917/speak-human-tw.git "$HOME\projects\speak-human-tw"
Skill scientific-figure-making https://github.com/ChenLiu-1996/figures4papers.git "$HOME\projects\figures4papers" scientific-figure-making
# settings.json 已啟用、這台卻還沒裝的 marketplace 與 plugin（啟動 Claude Code 不會自動補裝）。同 sync-plugins.sh
# marketplace add 會把來源寫回 settings.json（directory 還會改成絕對路徑），結束時還原，repo 才不會多出改動
if (Get-Command claude -ErrorAction SilentlyContinue) {
  $S = "$HOME\.claude\settings.json"
  $Bak = "$HOME\.claude\backups\settings.json.pre-plugins"
  New-Item -ItemType Directory -Force "$HOME\.claude\backups" | Out-Null
  Copy-Item $S $Bak -Force
  try {
    $Cfg = Get-Content $S -Raw -Encoding UTF8 | ConvertFrom-Json
    # 官方 marketplace 要等第一次開 Claude Code 才會登記，新機器上要自己補
    $Mps = [ordered]@{ 'claude-plugins-official' = 'anthropics/claude-plugins-official' }
    if ($Cfg.extraKnownMarketplaces) {
      foreach ($m in $Cfg.extraKnownMarketplaces.PSObject.Properties) {
        $Src = $m.Value.source
        $Mps[$m.Name] = @($Src.repo, $Src.url, $Src.path) | Where-Object { $_ } | Select-Object -First 1
      }
    }
    $Have = @((claude plugin marketplace list --json | Out-String | ConvertFrom-Json).name)
    foreach ($n in @($Mps.Keys)) {
      if ($n -notin $Have) {
        claude plugin marketplace add ($Mps[$n] -replace '^~', $HOME)
        if ($LASTEXITCODE) { throw "marketplace add failed: $n" }
      }
    }
    $Have = @((claude plugin list --json | Out-String | ConvertFrom-Json).id)
    if ($Cfg.enabledPlugins) {
      foreach ($p in $Cfg.enabledPlugins.PSObject.Properties) {
        if ($p.Value -and $p.Name -notin $Have) {
          # 新機器的內建 marketplace 可能還沒抓過，先 update 才找得到 plugin
          claude plugin marketplace update ($p.Name -split '@')[1]
          if (-not $LASTEXITCODE) { claude plugin install $p.Name }
          if ($LASTEXITCODE) { throw "plugin install failed: $($p.Name)" }
        }
      }
    }
    'sync-plugins: 完成'
  } finally { Copy-Item $Bak $S -Force }
} else { 'sync-plugins: 找不到 claude，略過' }
