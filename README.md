# 電信出口（digital-exit）

ある街に、今、仲間が何人いて、どのあたりにいるかを、地図で感じられる iPhone アプリです。

- 招待された人だけが使えます。
- 街に貼った NFC ステッカーにかざすと、その街に「入った」ことになります。
- 街にいる間、自分は**名前のない印**として地図に出ます。
- 街のチャットと「電信PIN」（「今ここで○○してます」の知らせ）で、会いたいときだけ会えます。

考え方と、やらないことは [`spec/01-product-definition.md`](spec/01-product-definition.md) にあります。

## フォルダ

| 場所 | 中身 |
| --- | --- |
| `app/` | iPhone アプリ（SwiftUI、Xcode のプロジェクト）と、そのテスト |
| `backend/` | Supabase（PostgreSQL の関数、migration、pgTAP のテスト、Edge Function） |
| `web/` | 規約・プライバシーポリシー・サポートのページ（Astro、Vercel で公開） |
| `spec/` | 仕様書（`00` 技術の土台 〜 `09` 審査と掲載情報）。仕様の正本 |
| `scripts/` | テストと確かめのスクリプト（`scripts/prod/` は本番の操作用。オーナーだけが流す） |
| `prompts/`・`results/`・`PLAN.md` | 作る順番のプロンプト、その結果、計画板 |
| `design/interface/` | 画面の項目表とアプリの対応を照らした表（スクリプトで作る） |

## 手元で動かす

必要なもの：Xcode、Docker、Node.js。

1. ローカルの Supabase を動かす：

   ```bash
   cd backend && npm install && npx --no-install supabase start && npx --no-install supabase migration up --local
   ```

2. アプリの設定を作る：`app/Config/Local.example.xcconfig` を `app/Config/Local.xcconfig` に写し、`supabase start` が出した URL と公開用の鍵を入れる（このファイルは Git に入れない）。
3. `app/DigitalExit.xcodeproj` を Xcode で開き、シミュレーターで動かす。

テストをまとめて動かす：`scripts/check.sh`（ローカルの Supabase とシミュレーターを使う）。

## 秘密について

鍵・トークン・パスワード・本番の接続先は、リポジトリに入れていません（`.gitignore` の `Local.xcconfig`・`Production.xcconfig`・`.env` など）。
