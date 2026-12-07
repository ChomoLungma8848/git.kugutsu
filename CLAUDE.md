# CLAUDE.md

## 概要

- [Kugutsu](https://github.com/myuron/kugutsu) の plugin
- アクティブなペインのリポジトリについて、ブランチや worktree などの git の情報を表示する

## 開発

- 開発環境は Nix の devShell（`flake.nix`）で用意している。コマンドは `nix develop --command` を付けて実行する
- 変更したら `nix fmt` で整形し、`nix flake check` が通ることを確認する
- 必要な API が Kugutsu 本体に無ければ、`myuron/kugutsu` に API ごとに issue を立てる

## コミット規約

- Conventional Commits に準拠する
- コミットメッセージは英語で書く
