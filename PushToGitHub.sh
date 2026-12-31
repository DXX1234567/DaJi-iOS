#!/bin/sh
# 把工程推到一个新 GitHub 仓库（首次用）
# 用前先：export GH_TOKEN=ghp_xxx  （在 github.com/settings/tokens 生成，勾 repo）
set -e
OWNER="${1:?用法: sh PushToGitHub.sh <github用户名> <仓库名>}"
REPO="${2:-DaJi-iOS}"
cd "$(dirname "$0")"
git add -A
git commit -m "DaJi iOS: SwiftUI agent + tools + skills" || true
git branch -M main
git remote remove origin 2>/dev/null || true
git remote add origin "https://${GH_TOKEN}@github.com/${OWNER}/${REPO}.git"
git push -u origin main
echo "已推送: https://github.com/${OWNER}/${REPO}"
echo "Actions: https://github.com/${OWNER}/${REPO}/actions"
