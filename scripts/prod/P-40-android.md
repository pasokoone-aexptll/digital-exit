# Android 向け配信の追加手順（オーナー用、未実行）

M5 の試験を完了し、配布対象を決めてから行う。ルートで実行し、入力するプロジェクト参照とバックアップを事前に確認する。パスワードや秘密はコマンド行や Git に残さない。

1. Firebase で対象プロジェクトの Cloud Messaging API を有効にする。対象プロジェクトへの送信権限を持つサービスアカウントの JSON とプロジェクト ID を Supabase の Edge Functions の Secrets にそれぞれ `FCM_SERVICE_ACCOUNT_JSON`、`FCM_PROJECT_ID` として登録する。ローカル試験用の URL 上書きは設定しない。APNs 設定は維持する。
2. `bash scripts/prod/deploy.sh --step 1` で CLI ログインを確認し、必要なら `--step 2` で対象をリンクする。
3. `bash scripts/prod/deploy.sh --step 3` の dry-run 一覧がレビューした `20261213000000_p40_android_push.sql` のみであることを確認してから反映を承認する。対象や一覧が違う場合は中止する。seed と初期データ投入は不要。
4. `bash scripts/prod/deploy.sh --step 5` で maintenance を配備する。承認済みのテスト用端末で Android と iOS の双方に通知が届き、タップでお知らせが開くこと、配信エラーが繰り返されないことを確認する。異常時は Android 配布を止め、配備前の maintenance への復帰を検討する。
