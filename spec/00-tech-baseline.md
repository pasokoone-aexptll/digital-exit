# 技術の土台（2026-11-29、オーナーが決定）

## 役割

| 誰 | 何をする |
| --- | --- |
| オーナー | 決める。画面の項目表に従って Figma を作る（項目キーをコンポーネントに入れる）。実機で確かめる。Apple・Supabase の登録。審査への提出を押す |
| Claude Code（このリポジトリで動くもの） | オーナーから渡された `prompts/` のプロンプトを1つずつ行い、仕様書どおりに Codex に作らせ、確かめる。審査の提出の準備（ビルドのアップロード、掲載情報、審査メモ）まで責任を持つ。提出はオーナーが押す |
| Codex（gpt-6-astra） | 仕様書を受け取って、コードを書く |

## アプリ

- iOS だけ。SwiftUI、Swift 6（strict concurrency）、Observation、async/await。最低 iOS 18。iOS 26 以上では Liquid Glass を基本の素材にし、iOS 18〜25 では同じ形の半透明の素材で代わりに見せる（2026-12-09、オーナーが決定：iPhone SE（iOS 18）で使うため）。
- Bundle ID：`sh.dreamcloud.exit`。表示名：「電信出口」。
- アーキテクチャのフレームワーク（TCA など）は使わない。外部ライブラリは最小限。同じ部品は1つの実装にする。
- 地図：Apple の地図（MapKit）。見た目は Figma で決める。
- 位置：`CLLocationUpdate.liveUpdates` と `CLBackgroundActivitySession`、許可は「使用中のみ」。中か外かと気配の点の決まりは「3. 状態と規則」に書く。

## Android（P-40、2026-12-13）

- Kotlin + Jetpack Compose + Material 3、minSdk 29、compileSdk/targetSdk 36。アプリ ID は iOS と同じ `sh.dreamcloud.exit`。
- JDK 21、Android Gradle Plugin 8.13.1、Gradle 8.14.3、Kotlin と Compose Compiler 2.2.10。Gradle wrapper で固定する。
- 地図は MapLibre を使用する。配信元の URL と鍵は `android/local.properties` から読み、無いときは空の背景にする。Push の Firebase 設定も Git に入れず、無いときは Push 無効で動かす。
- 位置は使用中だけ許可を求め、入街中は foreground service で測る。NFC は reader mode を使う。
- Android 35 Google APIs arm64 の `exit-android` エミュレーターでテストする。
- 公式資料：[Android 16 SDK](https://developer.android.com/about/versions/16/setup-sdk)、[Compose の設定](https://developer.android.com/develop/ui/compose/setup-compose-dependencies-and-compiler)、[AGP と Gradle の互換性](https://developer.android.com/build/releases/about-agp)、[Gradle wrapper](https://docs.gradle.org/current/userguide/gradle_wrapper.html)、[avdmanager](https://developer.android.com/tools/avdmanager)。

## バックエンド

（2026-11-29、オーナーが候補から選んだ）

| 役割 | 使うもの | 確かめたこと・注意 |
| --- | --- | --- |
| データベース・操作の入口 | Supabase の PostgreSQL（関数を `street_api` から呼ぶ） | PostGIS は `extensions` スキーマに入れる |
| ログイン | Supabase Auth（メールのコード） | |
| メールの送り元 | Resend（Supabase Auth の SMTP として使う。`smtp.resend.com`、ポート465） | Free は1日100通・月3000通。足りなくなったら Pro。Supabase 側の送る数の上限（自前の SMTP にしても最初は1時間30通）を上げる |
| 画像 | Supabase Storage | 権限は `storage.objects` の RLS |
| 変わったことの合図 | Supabase Realtime（private チャンネル。Postgres の関数から `realtime.send`） | 届く保証はない。上限：Pro で同時500接続・1秒500通。権限をなくしても、アクセストークンの期限まで合図は届く（合図に中身がないので、それでよい） |
| Push | Supabase Edge Functions から APNs に直接（HTTP/2、ES256 のトークン） | 2026-11-27 に、Edge Function から実機に届くことを確かめてある。注意：送ったあと HTTP/2 の接続を閉じる（閉じないと、Edge Function の時間切れの警告と強制終了が出た）。Edge Function の中の `SUPABASE_SERVICE_ROLE_KEY` は古い JWT の形と同じではなかったので、古い形の鍵に頼らない |
| 定期の処理 | Supabase Cron（pg_cron）。Edge Function は `pg_net` で呼ぶ | 同時に走る処理は8つまでがすすめ |
| バックアップ | 当面の Supabase Free にはない | 本番のデータを消す・まとめて書き換える操作は、事前にオーナーの了承を得る。Pro に移ると決めたとき、公式文書で有無と保持期間を確かめる（オーナーの決定 2026-12-10） |
| 規約・プライバシーポリシー・サポートのページ | Vercel（`hello.dreamcloud.sh`）。中身は新しく作る（09 §7） | Vercel の無料の Hobby は個人・非商用の利用だけ。商用になるなら Pro |
| プラン | 当面 Supabase Free。利用者が増えてオーナーが決めるときまで Pro は先に回す | オーナーが毎日ダッシュボードで停止していないか確認する。Free は1週間使われないと止まる（オーナーの決定 2026-12-10） |

- 別のサーバー（常に動くサーバー）は持たない。

## 既にあるもの

- Apple Developer と App Store Connect の登録、Supabase のアカウントとプロジェクト、ドメイン `dreamcloud.sh`。
- アカウントとドメインは使い回す。**中身は使い回さない**（Supabase のプロジェクトは新しく作る。`hello.dreamcloud.sh` は使うが、規約・プライバシーポリシー・サポートのページの中身は、このアプリのために新しく作る）。ページの中身は、Claude Code が下書きし、オーナーが確かめて公開する（09 §7）。パスは `/terms/`・`/privacy/`・`/support/`。

## NFC ステッカーと招待QR

- **ステッカー**：貼ってあるものは貼り替える。中身（2026-11-29、オーナーが決定）：
  - NDEF のレコード1つ。Well-known の Text（言語 `en`、UTF-8）。
  - 本文は `DX1-` に続けて、安全な乱数で作った16文字の英大文字と数字（`0`〜`9`、`A`〜`Z`）。合わせて20文字。例：`DX1-7K3Q9M2X4B8N1R5T`。
  - この形以外のものは、電信出口のステッカーとして扱わない。サーバーはこの ID でステッカーを照合する。
  - 書き込み → 読み直して照合が合ったら、ステッカーをロックする（二度と書き換えられない）。移設は同じステッカーを貼り直す。壊れたら交換（新しい ID）。
  - URL は書かない（iPhone にかざしても何も開かない。入り方は地図のスイッチだけ）。署名つきのタグ（読むたびに変わる署名）は使わない。中身を写した偽のステッカーで街の外から入っても、位置で外と確定すると街から出る。それで足りるとする。
- **招待QR**：中身は、安全な乱数で作った16文字の英大文字と数字（`0`〜`9`、`A`〜`Z`）だけ。QR は Alphanumeric モード、Version 2（25×25マス）、誤り訂正 H。中央にロゴを重ねる（オーナーの素材）。アプリの中のスキャナで読む。16文字の英大文字と数字以外は、招待として扱わない。実機2台で、ロゴを重ねても読めることを確かめてある。

## Supabase のプロジェクト

- （2026-11-30、オーナーが決定）既にあるプロジェクト（Free、地域は Oceania（Sydney））は使わない。クラウドに反映するとき（P-21）に、オーナーが**地域を東京（Northeast Asia (Tokyo)、ap-northeast-1）にした新しいプロジェクト**を作る。地域はあとから変えられない（Supabase の公式の文書）。それまではローカルだけで作り、クラウドのプロジェクトに触らない。既にあるプロジェクトには触らない。
