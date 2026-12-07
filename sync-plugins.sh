#!/bin/sh
# 裝上 settings.json 已啟用、這台卻還沒裝的 marketplace 與 plugin（啟動 Claude Code 不會自動補裝，只會標成孤兒）。需要 jq。
set -e
command -v claude >/dev/null || { echo "sync-plugins: 找不到 claude，略過"; exit 0; }
S="$HOME/.claude/settings.json"
# marketplace add 會把來源寫回 settings.json（directory 還會改成絕對路徑），結束時還原，repo 才不會多出改動
mkdir -p "$HOME/.claude/backups"
cp "$S" "$HOME/.claude/backups/settings.json.pre-plugins"
trap 'cp "$HOME/.claude/backups/settings.json.pre-plugins" "$S"' EXIT
have=$(claude plugin marketplace list --json | jq -r '.[].name')
# 官方 marketplace 要等第一次開 Claude Code 才會登記，新機器上要自己補
{ echo "claude-plugins-official anthropics/claude-plugins-official"
  jq -r '.extraKnownMarketplaces // {} | to_entries[] | "\(.key) \(.value.source | .repo // .url // .path)"' "$S"; } |
while read -r name src; do
  echo "$have" | grep -qxF "$name" || claude plugin marketplace add "$(echo "$src" | sed "s|^~|$HOME|")"
done
have=$(claude plugin list --json | jq -r '.[].id')
jq -r '.enabledPlugins // {} | to_entries[] | select(.value) | .key' "$S" |
while read -r p; do
  # 新機器的內建 marketplace 可能還沒抓過，先 update 才找得到 plugin
  echo "$have" | grep -qxF "$p" || { claude plugin marketplace update "${p#*@}" && claude plugin install "$p"; }
done
echo "sync-plugins: 完成"
