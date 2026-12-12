# 契約：アプリとバックエンドの間

この文書は、アプリとバックエンド（Supabase）の境目を書く：操作の名前、入力、出力、誤りの語、誰が呼べるか、データの表と、表ごとに読める人・書ける人。

- 何ができるかは「2. 要件」、数・時間・上限・状態の移り変わりは「3. 状態と規則」、iPhone の手順は「6. 端末の処理」。この文書では、決まりを書き写さず（3 の 1-5）のように指す。
- 画面に出す文言は、誤りの語ごとに「5. 画面」の文言の表で決める。
- 例外：契約だけに関わる技術の数（`payload` の大きさ、一覧の最大の件数、退会の確かめの期限、Push のやり直しの間隔、定期の処理の間隔、規約の版の文字数、鍵の更新の周期）は、この文書に書く。ほかの文書には出てこない。

---

## 0. 共通の決まり

### 0-1. 入口

| 入口 | 使い方 |
| --- | --- |
| 操作 | `POST /rest/v1/rpc/street_api`。中身 `{"operation": "<操作の名前>", "payload": {…}}`。`apikey` ヘッダーと、ログイン後のアクセストークン（`Authorization: Bearer …`）が要る |
| Push の登録 | `POST /rest/v1/rpc/push_registration`。§12 |
| 画像 | Supabase Storage。§11 |
| ログイン・メール | Supabase Auth。§1 |
| 変わったことの合図 | Supabase Realtime。§13 |

- `payload` は JSON のオブジェクトで、16384バイト以下。違えば `invalid_input`。
- 書いていない入力の項目が来たら、`invalid_input`。
- 成功の答えは、JSON のオブジェクト。すべての答えに `server_time` を付ける。

### 0-2. 値の形

| 形 | 書き方 |
| --- | --- |
| ID | UUID の文字列（小文字） |
| ステッカーの ID | `DX1-` ＋16文字の `0`〜`9`・`A`〜`Z`（00-tech-baseline.md） |
| 招待QR の中身 | 16文字の `0`〜`9`・`A`〜`Z` |
| 時刻 | ISO 8601、UTC、ミリ秒まで（例 `2026-11-29T10:00:00.000Z`） |
| 緯度経度 | `{"lat": 数, "lon": 数}`（WGS84、10進の度） |
| 平面の座標 | `{"x": 数, "y": 数}`（メートル。3 の 1-4 の横メルカトル） |
| 画像の場所 | 保管場所の中のパス（例 `<ID>/<ID>.jpg`）と、版（時刻） |
| 人の見え方（`person`） | `{"id", "name", "avatar_path", "avatar_version"}`。退会した人は `{"id": null, "name": null, …}`（画面は「退会した人」） |

### 0-3. 誤りの語

誤りは、HTTP の種類と、答えの `message` に入る誤りの語で返す。アプリは誤りの語で文言を選ぶ。

| 語 | HTTP | 意味 |
| --- | --- | --- |
| `unauthorized` | 401 | ログインしていない・セッションが無効 |
| `membership_required` | 403 | 会員でない・同意していない・利用停止・退会。理由は `account_access` で知る |
| `posting_restricted` | 403 | 投稿の制限中（3 の §3） |
| `operator_required` | 403 | 運営でない |
| `not_found` | 404 | ない、見えない（ブロックの関係・審査用の街の分け方で見えないものも、ここ） |
| `rate_limited` | 429 | 回数の上限（3） |
| `daily_limit` | 429 | PIN の1日の数（3 の 1-5） |
| `active_limit` | 429 | PIN の同時の数（3 の 1-5） |
| `recruit_limit` | 429 | 募集モードは1つまで（3 の 1-5） |
| `invite_limit` | 429 | 招待の1週間の数（3 の 1-2） |
| `invite_paused` | 403 | 運営が招待の発行を止めている |
| `name_taken` | 409 | 名前がほかの人と同じ（3 の 1-1） |
| `full` | 409 | 満員 |
| `not_recruiting` | 409 | 募集モードでない |
| `own_pin` | 409 | 自分の PIN には参加できない |
| `version_conflict` | 409 | ほかで変わった（PIN の版など）。最新を取り直す |
| `content_blocked` | 422 | 禁止語が入っている（3 の 1-8）。チャット・PIN・名前で返す |
| `inactive_sticker` | 409 | ステッカーが公開中でない（削除されたものを含む） |
| `area_unpublished` | 409 | 街の範囲が公開されていない |
| `attempt_expired` | 409 | 入街の試み・操作の受付の期限切れ、取り消し済み |
| `inactive_visit` | 409 | 滞在がない・終わった |
| `wrong_writer` | 409 | この端末は更新する端末でない |
| `area_changed` | 409 | 範囲の版が違う |
| `stale_observation` | 409 | 観測の時刻が範囲（3 の 1-4）の外、または前より古い |
| `body_mismatch` | 409 | 同じ受付の ID で、違う中身を送った |
| `invalid_input` | 422 | 入力の形・値が違う |
| `request_failed` | 503 | そのほか（ログに語を残し、アプリには出さない） |

- 壊れた・期限切れのトークンなど、入口（`street_api`）より前で Supabase（PostgREST）が断った HTTP 401 は、`message` が誤りの語でなくても、アプリは `unauthorized` として扱う（2026-11-30、オーナーが決定）。

### 0-4. 誰が呼べるか（共通の門）

どの操作も、最初に次を確かめる。

1. ログインしていて、セッションが有効（`unauthorized`）。
2. 操作の「呼べる人」の列に従って、アカウントの状態（3 の 2-1）を確かめる（`membership_required`）。
   - 「利用中」：会員で、初期設定（名前・写真・街のアイコン）と今の版の規約への同意が済み、利用停止・退会でない（投稿の制限中を含む）。
   - 「初期設定」：会員で同意済み（名前などはまだでよい）。利用停止・退会でない。
   - 「滞在の後始末」：会員で、退会でも利用停止でもない（同意待ち・初期設定の途中でもよい。利用停止になったときは、サーバーが滞在を終える）。
   - 「ログイン」の操作のうち、`consent_accept`・`invite_accept`・`consent_decline` は、利用停止・退会の人には `membership_required`。利用停止の人が呼べるのは、`time`・`account_access`・`policy_get`・`withdraw_*`・`push_registration` の `remove` と、ログアウト（Auth）だけ。
   - 「ログイン」：ログインしていればよい（会員でなくてよい）。
   - 「運営」：利用中で、運営の印がある（`operator_required`）。
3. 書く操作で、投稿の制限中に止めるものは「制限で止まる」の印（3 の §3）。

### 0-5. 審査用の街の分け方

- 審査用のアカウントには、審査用の街だけを返す。本番の会員には、審査用の街と審査用のアカウントのものを返さない（3 の §4）。
- 見えないものは、すべて `not_found` か、一覧から外す。

### 0-6. 操作の受付

「受付」の印がある操作は、`command_prepare` → `command_execute` で送る（3 の 2-12）。

| 操作 | 入力 | 出力 | 誤り |
| --- | --- | --- | --- |
| `command_prepare` | `kind`（受付の種類） | `{id, accept_until}` | `invalid_input`、`rate_limited` |
| `command_execute` | `id`、`body`（その種類の入力） | その種類の出力 | `not_found`、`attempt_expired`、`body_mismatch`、その種類の誤り |
| `command_status` | `id` | `{completed, result, expired, canceled}` | `not_found` |
| `command_cancel` | `id` | 完了済みなら `{completed: true, result}`、そうでなければ `{completed: false, canceled: true}` | `not_found` |

- 呼べる人：利用中。
- 受付の種類（`kind`）：`invite_create`、`chat_send`、`pin_create`、`pin_edit`、`pin_delete`、`pin_attend`、`sticker_create`。
- `command_execute` の同じ `id`・同じ `body` の再送は、覚えた結果を返す（期限を過ぎていても）。`body` が違えば `body_mismatch`。種類の処理が誤りを出したら、受付は完了にしない。
- `body` が同じかは、`body` を jsonb にして文字列にしたものの SHA-256 で比べる。
- `command_status` の値（2026-11-30、オーナーが決定）：`result` は完了していなければ `null`。`expired` は、完了・取り消しにかかわらず、今が受付の期限を過ぎたかだけで決める（取り消したあと期限を過ぎれば、`expired` と `canceled` がどちらも `true`）。

---

## 1. ログイン（Supabase Auth）

| すること | 使うもの |
| --- | --- |
| コードを送る | `POST /auth/v1/otp`（`email`、`create_user: true`）。「作成する」「すでに持っている」のどちらでも同じ（2. 要件 1-3） |
| コードで入る | `POST /auth/v1/verify`（`email`、`token`、`type: "email"`） |
| 審査用のアカウントで入る | `POST /auth/v1/token?grant_type=password`。パスワードを持つのは審査用のアカウントだけ |
| トークンの更新 | `POST /auth/v1/token?grant_type=refresh_token` |
| メールアドレスの変更 | `PUT /auth/v1/user`（`email`）→ 今と新しいメールアドレスの両方のコードで `verify`（`type: "email_change"`） |
| ログアウト | `POST /auth/v1/logout?scope=local`（前に Push の登録を消す、退出する。6 の §1） |

Auth の設定：

| 項目 | 値 |
| --- | --- |
| メールでの登録 | 許す。匿名のログインは許さない |
| コード | 3 の 1-1 |
| メールの変更 | 両方のメールアドレスで確かめる |
| アクセストークン | 有効3600秒。リフレッシュトークンは使うたびに替える |
| MFA・電話・SMS | 使わない |
| パスワード | 審査用のアカウントだけ |
| メールの送り元 | Resend の SMTP（00）。Supabase に最初からある送り元は、1時間に2通まで・プロジェクトのチームの人にしか送れず、本番向けではない（Supabase の公式の文書、2026-11-29 に確認）。自分の SMTP にしても、最初は1時間に30通の上限があるので、Supabase の Rate Limits の設定で上げる |
| メールの文面 | 5 の文言の表（件名と本文） |

---

## 2. 時刻・アカウント・同意

### `time`
- 呼べる人：ログイン。入力：なし。出力：`{server_time}`。

### `account_access`
- 呼べる人：ログイン。入力：なし。
- 出力：`{status, restricted_until, operator, review, consented, hidden_images}`
  - `consented`：今の版の規約に同意済みか（会員でない人も。招待QR を読む前に同意を済ませたかを知るため）
  - `hidden_images`：本人の画像のうち、運営が公開を止めたもの（`avatar`・`street_icon`）。アプリは差し替えを求める（3 の 2-9）
  - `status`：`unregistered`（会員でない）・`consent_required`・`setup_required`（名前・写真・街のアイコンのどれかがない）・`active`・`suspended`・`withdrawn`
  - `restricted_until`：投稿の制限中ならその終わりの時刻、なければ null
  - `operator`：運営の印があるか。`review`：審査用のアカウントか
  - `setup_required` のとき `missing`：`["name", "avatar", "street_icon"]` のうち足りないもの（この順）

### `policy_get`
- 呼べる人：ログイン。入力：なし。出力：`{version, terms_url, privacy_url}`。

### `consent_accept`
- 呼べる人：ログイン（会員でなくてよい）。
- 入力：`age_band`（`13_17`・`18_plus`）、`guardian_declared`（真偽。`13_17` のときだけ true でなければならない）、`policy_version`、`terms_accepted`（true）。
- 出力：`{accepted: true}`。
- 誤り：`invalid_input`（13歳未満は区分がないので、アプリが先に止める）、`version_conflict`（版が今のものでない）。
- 会員でない人の同意は、招待QR を読むまで保存しておく。同じ版に同意済みなら、前の申告を変えない。

### `consent_decline`
- 呼べる人：ログイン。会員でない人だけ。入力：なし。出力：`{deleted: true}`。
- ログインの情報（メールアドレス）と、保存した同意を消す。会員は退会（§10）を使う。

### `invite_accept`
- 呼べる人：ログイン（会員でない人）。入力：`code`（招待QR の中身）。
- 出力：`{accepted: true}`。
- 誤り：`invalid_input`（形が違う、ない、使えない招待、出した人が会員でない）、`membership_required`（同意がまだ）。
- すでに会員なら `{accepted: true}`（再送）。

---

## 3. プロフィール・街のアイコン

### `profile_get`
- 呼べる人：初期設定。入力：なし。
- 出力：`{name, avatar_path, avatar_version, avatar_upload_path}`。`avatar_upload_path` は次に送る画像の場所（§11）。

### `profile_save`
- 呼べる人：初期設定。入力：`name`。出力：`profile_get` と同じ。
- 誤り：`invalid_input`（3 の 1-1）、`name_taken`、`content_blocked`。

### `profile_avatar_set`
- 呼べる人：初期設定。入力：`path`（`avatar_upload_path` に送った場所）。出力：`profile_get` と同じ。
- 誤り：`invalid_input`（画像がない・形が違う・3 の 1-1）、`version_conflict`（場所が今の送り先でない）。

### `profile_view`
- 呼べる人：利用中。入力：`id`（ほかの人）。
- 出力：`{person, blocked_by_me}`。今街にいるか、PIN は返さない（2. 要件 8-3）。
- 誤り：`not_found`（退会・利用停止・相手にブロックされている・審査用の分け方で見えない）。
- 自分の `id` なら、自分の `person` と `blocked_by_me: false` を返す（2026-11-30、Claude Code が P-14 の前に足した）。

### `street_icon_get`
- 呼べる人：初期設定。入力：なし（街は本人の街）。
- 出力：`{contribution_path, contribution_version, today_path, today_version, next_shuffle_at}`。
  - `contribution_*`：自分が出した画像（なければ null）。`today_*`：今日の自分の街のアイコン（3 の 2-13）。割り当てられる画像がなければ null（アプリは既定の画像を出す。既定の画像はアプリに入れる）。

### `street_icon_prepare`
- 呼べる人：初期設定。入力：なし。出力：`{id, upload_path}`。送れる時間は 3 の 1-1。

### `street_icon_publish`
- 呼べる人：初期設定。入力：`id`。出力：`street_icon_get` と同じ。
- 誤り：`not_found`（ない・24時間を過ぎた）、`invalid_input`（画像がない・形が違う）。
- 前に出していた画像は、使わなくなった画像になる（3 の 5-1）。

---

## 4. 街と入街

### `street_get`
- 呼べる人：利用中。入力：なし（本人の街）。
- 出力：`{id, name, area_version, area: [{lat, lon}, …], stickers: [{name, lat, lon}], my_visit_count}`。
  - `area`：街の範囲の多角形の頂点（反時計回り、最初の点を最後にくり返さない）。範囲が公開されていなければ `area` は null。辺は平面の座標でまっすぐ（6 は頂点を平面の座標に変えて使う）。
  - `my_visit_count`：入街の回数（2. 要件の用語集）。

### `visit_get`
- 呼べる人：滞在の後始末。入力：なし。
- 出力：`{visit, ghost_preference, mode_version}`。`visit` は滞在がなければ null、あれば：
  `{id, street_id, state（active・ended・expired）, is_writer（この端末のセッションが更新する端末か）, expires_at, last_seq, ghost, level, entered_at}`

### `checkin_prepare`
- 呼べる人：利用中。入力：`sticker_id`。出力：`{attempt_id, accept_until, sticker_name}`（`sticker_name` は今は画面に出さない）。
- 誤り：`inactive_sticker`、`area_unpublished`、`rate_limited`（3 の 2-2）、`invalid_input`（形が違う）。

### `checkin_prepare_review`
- 呼べる人：利用中で、審査用のアカウントだけ。入力：なし。出力：`checkin_prepare` と同じ（審査用の街の試み）。
- 誤り：`membership_required`（審査用のアカウントでない）。

### `checkin_commit`
- 呼べる人：試みを作った本人の、同じセッションで、利用中。入力：`attempt_id`。
- 出力：`{visit, entered（新しく入ったか。滞在を続けたとき（3 の 2-3）は false）, visit_count}`。もう成功した試みなら、同じ答えを返す（3 の 2-2）。
- 誤り：`not_found`、`attempt_expired`、`version_conflict`（試みのあとで滞在が変わった）、`inactive_sticker`（その間にステッカーが使えなくなった）、`membership_required`。
- 効果：3 の 2-2・2-3。新しく入ったら、入街の回数を1増やし、入街の行を出す（3 の 1-3）。

### `checkin_cancel`
- 呼べる人：試みの本人の、同じセッション。入力：`attempt_id`。出力：`{canceled: true, visit}`。
- この試みで新しく入った滞在だけを終える（続けた滞在は終えない）。取り消せる間は 3 の 2-2。それより後は、何もせず `{canceled: false, visit}`。

### `checkin_result`
- 呼べる人：試みの本人の、同じセッション。入力：`attempt_id`。
- 出力：`{state（pending・succeeded・canceled・expired）, visit}`。

### `visit_observe`
- 呼べる人：滞在の本人の、更新する端末のセッション。
- 入力：`visit_id`、`seq`（前に受け付けた番号より大きい整数）、`area_version`、`observed_at`、`accuracy_m`（0以上の数）、`verdict`（`inside`・`outside`）、`mode_version`、`point`（`{x, y}`。通常で `inside` のときだけ。10m の格子の中心でなければ `invalid_input`）。
- 出力：`{result（accepted・ignored・ended）, visit}`。`ignored` は、番号が古い・重なったとき。
- 誤り：`inactive_visit`、`wrong_writer`、`area_changed`、`stale_observation`、`version_conflict`（モードの版が違う）、`invalid_input`。
- 効果：`inside` なら滞在の期限を延ばし（3 の 1-3）、`point` があれば気配を上書きする（3 の 1-4）。`outside` なら滞在を終える（理由：範囲の外）。

### `visit_end`
- 呼べる人：滞在の後始末で、滞在の本人の、更新する端末のセッション（ログアウトのときも）。入力：`visit_id`、`reason`（`manual`・`logout`・`outside`。`outside` は、通信できない間に範囲の外と確定した退出を、あとから伝えるとき）。
- 出力：`{ended: true, visit}`。もう終わっていても `{ended: true}`（再送）。
- 誤り：`wrong_writer`、`invalid_input`。

### `presence_mode_set`
- 呼べる人：利用中（滞在があれば、更新する端末のセッション）。
- 入力：`ghost`（真偽）、`request_id`（UUID）、`mode_version`。通常に戻すときで滞在があるときは、`visit_observe` と同じ観測の一式（`inside` で `point` あり）も付ける。
- 出力：`{visit, ghost_preference, mode_version}`。同じ `request_id` の再送は、同じ答え。
- 誤り：`version_conflict`、`wrong_writer`、`inactive_visit`、`stale_observation`、観測の誤り。
- 通常に戻すときに付けた観測の `seq` が、前に受け付けた番号以下なら `stale_observation` で、何も変えない。同じ `request_id` で同じ答えを返すのは、成功した答えだけ（2026-11-30、オーナーが決定。P-12a で仮の決めを確かめた）。
- 効果：3 の 2-4。

---

## 5. 地図

### `presence_get`
- 呼べる人：利用中。入力：なし（本人の街）。
- 出力：`{count, groups: [{center: {lat, lon}, members: [{icon_id, icon_path, icon_version, expires_at}]}]}`
  - `count`：街の人数（ゴーストを含む）。
  - `groups`：気配のまとまり（3 の 1-4）。人数は `members` の数。濃さはアプリが `expires_at` から決める（3 の 1-4）。
  - **人を見分けられるもの（人の ID、名前、1人ずつの点）を返さない。** `icon_id` は画像の ID で、通報に使う（持ち主は分からない）。 `members` の順は、まとまりごとに無作為に混ぜる。
  - アイコンが割り当てられない人は `icon_path` が null（アプリは既定の画像）。

---

## 6. 電信PIN

### PIN の形（`pin`）

`{id, version, host: person, body, place: {lat, lon}, recruiting, capacity（null は定員なし）, counts: {arrived, planned}（ホストを除く）, arrived: [person], planned: [person], my_state（none・planned・arrived・host）, created_at, expires_at}`

- `arrived` の先頭にホストを入れない（アプリがホストを先頭に「(ホスト)」として出す）。
- ブロックの関係にある人は、`arrived`・`planned` から外す（数には入れる）。

### `pin_list`
- 呼べる人：利用中。入力：なし（本人の街）。
- 出力：`{pins: [pin]}`。出ている PIN だけ。ブロックの関係にある人の PIN は外す。
- Home の区分（2. 要件 8-1）は、アプリが `my_state` と `recruiting` で分ける。

### `pin_get`
- 呼べる人：利用中。入力：`id`。出力：`pin`。誤り：`not_found`（時間切れ・消えた・ブロック）。

### `pin_create`（受付）
- 呼べる人：利用中。制限で止まる。
- 入力：`body`、`duration_min`（3 の 1-5 の表示時間を分で）、`place: {lat, lon}`、`recruiting`、`capacity`（`recruiting` が true のときだけ。null は定員なし）。
- 出力：`pin`。
- 誤り：`posting_restricted`、`invalid_input`（範囲の外の場所を含む。範囲が公開されていない街も）、`daily_limit`、`active_limit`、`recruit_limit`、`content_blocked`。
- 定員（2026-11-30、オーナーが決定。P-12a で仮の決めを確かめた）：`recruiting` が true で `capacity` を省いたら定員なし。`recruiting` が false で `capacity` を付けたら `invalid_input`。`pin_edit` で `capacity` を省いたら今の値のまま。募集モードをオフにしたら定員は null。

### `pin_edit`（受付）
- 呼べる人：ホスト。制限で止まる。
- 入力：`id`、`version`、変える項目（`body`、`place`、`recruiting`、`capacity`）。編集の sheet の「保存」は、変えた項目をすべて1回で送る。
- 出力：`pin`。
- 全部を1つのまとまりとして処理する（全部変わるか、何も変わらない）。版は1つだけ上がる。
- 誤り：`not_found`、`version_conflict`、`posting_restricted`、`invalid_input`、`recruit_limit`（募集モードをオンにするとき）、`content_blocked`。
- 効果：募集モードをオフにしたら参加をなくし、`pin_ended` を知らせる（3 の 2-6）。そうでなければ、参加者に「PIN が変わった」（3 の 1-7）。定員を下げてあふれたら、外す（3 の 1-5）。

### `pin_delete`（受付）
- 呼べる人：ホスト（制限中も消せる）。入力：`id`。出力：`{deleted: true}`。もう消えていても同じ。時間切れの自分の PIN も消せる。持ち主を確かめられない ID は `not_found`（2026-11-30、オーナーが決定。P-12a で仮の決めを確かめた）。
- 効果：参加者に「PIN が消された」。

### `pin_attend`（受付）
- 呼べる人：利用中（制限中もできる）。
- 入力：`id`、`action`（`join`・`cancel`・`arrive`・`leave`）。
- 出力：`pin`。今の状態と同じになる操作の再送は、そのまま `pin` を返す。
- 誤り：`not_found`、`not_recruiting`、`own_pin`、`full`、`invalid_input`（今の状態からできない操作。3 の 2-6）。
- 効果：`join` でホストに「自分の PIN に参加された」。ほかは知らせない。

---

## 7. チャット

### 投稿の形（`message`）

`{id, kind（post・arrival）, author: person, level_since（null か時刻）, body, mentions: [{person, name_at_send}], mine, created_at}`

- `mentions` の `person`：見る人とブロックの関係にある人、見えない人（利用停止・審査用の分け方）は `null`（`name_at_send` だけを返す）。退会した人は `person` も `name_at_send` も `null`（3 の 5-2）（2026-12-01、オーナーが決定。P-18 の監査）。

- `level_since`：書いた人が今街にいてゴーストでないときだけ、その滞在に入った時刻。アプリは、今の時刻から今のレベルを計算する（3 の 1-3）。それ以外は null（レベルを出さない）。

- `arrival` は入街の行（`body` は null）。

### `chat_list`
- 呼べる人：利用中。入力：`before`（`{created_at, id}`。省けば最新から）。
- 出力：`{messages: [message]（新しい順、最大50）, has_more}`。
- 消えた投稿、ブロックの関係にある人の投稿と入街の行は外す。

### `chat_send`（受付）
- 呼べる人：利用中。制限で止まる。入力：`body`、`mentions: [id]`（本文の「@名前」に対応する人。重ならない）。
- 出力：`message`。
- 誤り：`posting_restricted`、`invalid_input`（文字数、人数が上限を超える、メンションの相手にできない人）、`rate_limited`、`content_blocked`。
- 効果：メンションの知らせ（3 の 1-6）。

### `chat_levels`
- 呼べる人：利用中。入力：`author_ids`（最大100人。同じ ID が重なっていたら1つにまとめて返す。数は、まとめる前に数える。2026-11-30、Claude Code が P-13 で足した）。出力：`{levels: [{id, level_since}]}`（今の `level_since`。ブロックの関係にある人・見えない人は返さない）。
- アプリは、`chat` の合図を受けたら、表示している投稿の書いた人について呼び、レベルの出方を今に合わせる。

### `chat_delete`
- 呼べる人：書いた本人（制限中も）。入力：`id`。出力：`{deleted: true}`（もう消えていても）。誤り：`not_found`。消せるのは投稿（`post`）だけで、入街の行は `not_found`（2026-11-30、Claude Code が P-13 で足した）。

### `member_search`
- 呼べる人：利用中。入力：`query`（先頭の `@` と前後の空白を除いて0〜10文字）。0文字のときは、この街のチャットに消えていない投稿がある人を、最後に書いた時刻の新しい順に返す。
- 出力：`{people: [person]（最大20）}`。名前の先頭が `query` と「同じ」（3 の 1-1 の比べ方）人。自分、ブロックの関係にある人（ブロックの画面から呼ぶときは、自分がブロックした人を含める）、退会・利用停止の人、審査用の分け方で見えない人を外す。
- 入力 `for`（`mention`・`block`）で、どの画面から呼んだかを示す。省いたら `mention`（2026-11-30、Claude Code が P-13 の前に足した）。

---

## 8. お知らせ

### `notification_list`
- 呼べる人：利用中。入力：なし。
- 出力：`{items: [{id, kind, created_at, pin_id, pin_body（今の PIN の本文。消えていれば null）, actor: person（参加した人・メンションした人。いなければ null）, message_id（元の投稿が消えていれば null）}]}`（新しい順）。
- `kind`：`pin_joined`・`pin_changed`・`pin_deleted`・`pin_ended`・`pin_removed`（定員で外れた）・`mention`・`report_handled`。
- 一覧にあるものだけ（3 の 2-10）。

### `notification_ack`
- 呼べる人：受け取った本人。入力：`id`。出力：`{acked: true}`（もう消えていても。行がもうない ID も）。ほかの人の、今あるお知らせは `not_found`（7 の §1-7）（2026-11-30、オーナーが決定。P-12a で仮の決めを確かめた）。

---

## 9. 招待・ブロック・通報

### `invite_list`
- 呼べる人：利用中。入力：なし。
- 出力：`{current: {id, code, expires_at}（使える招待のうち、最後に出した・再発行した（中身を作った時刻の新しい）もの。なければ null）, remaining, weekly_limit, paused, history: [{id, created_at, expires_at, state（usable・expired・used・revoked）, recipient: person}]}`。

### `invite_create`（受付）
- 呼べる人：利用中（制限中も）。入力：`{}`（新しく出す）か `{id}`（その招待を再発行する）。出力：`{id, code, expires_at}`。
- 新しく出す：数（3 の 1-2）に入る。使える招待がほかにあっても出せる。
- 再発行：本人の、使われていない・消されていない招待だけ（使える・期限切れのどちらでも）。中身を新しくし、期限を今から7日。数に入れない（3 の 2-7）。ほかは `not_found`。
- 誤り：`invite_limit`、`invite_paused`。
- 受付から同じ結果を返すとき（3 の 2-12）：使える・期限切れの招待は `{id, code, expires_at}`（今の `code`）。使われた・消された招待は `{id, state: "used"}`・`{id, state: "revoked"}`（`code` と `expires_at` は入れない）。招待の行がなければ `{id, deleted: true}`（2026-11-30、オーナーが決定。P-12a で仮の決めを確かめた）。

### `invite_revoke`
- 呼べる人：出した本人。入力：`id`。出力：`{revoked: true}`。
- 誤り：`not_found`、`invalid_input`（使われた招待）。

### `block_list`
- 呼べる人：利用中。入力：なし。出力：`{people: [person]}`（自分がブロックした人。利用停止の人も、解除できるように出す（2026-11-30、Claude Code が P-14 で足した））。

### `block_set`
- 呼べる人：利用中。入力：`id`（相手）、`blocked`（真偽）。出力：`{blocked}`。同じ状態の再送もそのまま。
- 誤り：`not_found`、`invalid_input`（自分）。
- 効果：3 の 2-6（参加を外す）。
- 相手にブロックされていても、自分からブロックできる。利用停止の人を新しくブロックすると `not_found`、前からのブロックの解除はできる（2026-11-30、Claude Code が P-14 で足した）。

### `report_create`
- 呼べる人：利用中。
- 入力：`target_kind`（`message`・`pin`・`avatar`・`street_icon`）、`target_id`（投稿・PIN の ID。`avatar` はその人の ID、`street_icon` は気配の `icon_id`）、`version`（画像のとき。見ていた版）、`reason`（`spam`・`harassment`・`other`）、`description`（3 の 1-8）。
- 出力：`{id}`。同じものを片付く前にもう一度通報したら、同じ `id`。
- 画像の通報は、送られた版（見ていた版）を証拠にする。その版がもう残っていなければ `not_found`。証拠の版は、通報が消えるまで消さない（3 の 2-9）。
- 入街の行（`kind: arrival`）は通報できない（`invalid_input`）。自分の投稿・PIN・画像も通報できない（`invalid_input`）。見えないもの（ブロックの関係・審査用の分け方・消えた）は `not_found`（2026-11-30、Claude Code が P-14 の前に足した）。
- 誤り：`not_found`、`invalid_input`、`rate_limited`。
- 同じものの再送（同じ `id` を返すもの）は、回数の上限に数えない。再送のときも、見えなければ `not_found`。投稿・PIN の通報に `version` を付けたら `invalid_input`（2026-11-30、Claude Code が P-14 で足した）。

---

## 10. 退会

### `withdraw_prepare`
- 呼べる人：ログイン（同意待ち・利用停止でも）。入力：なし。出力：`{ticket, expires_at}`（10分）。もう一度呼ぶと、前の `ticket` は使えなくなり、新しいものになる（2026-11-30、Claude Code が P-16 で足した）。

### `withdraw_confirm`
- 呼べる人：同じ人。入力：`ticket`。出力：`{withdrawn: true}`。
- 効果：3 の 5-2。このあと、アプリはログインの情報を消す。
- 誤り：`attempt_expired`、`not_found`。

---

## 11. 画像（Supabase Storage）

| 保管場所 | 中身 | 読める人 | 書ける人 |
| --- | --- | --- | --- |
| `avatars` | プロフィール写真 | 利用中の会員が、同じ街の分け（3 の §4）の中の、公開中の写真（退会・利用停止の人を除く）と、自分の送り先。運営は、残っている通報（3 の 5-1）が指す版も | 本人が、自分の送り先（`avatar_upload_path`）だけ |
| `street-icons` | 街のアイコンの画像 | 利用中の会員が、同じ街の分け（3 の §4）の中の、公開中の画像と、自分の未公開の画像（24時間）。運営は、残っている通報（3 の 5-1）が指す版も | 本人が、自分の未公開の画像の場所だけ |

- 読む：`GET /storage/v1/object/authenticated/<保管場所>/<パス>?v=<版>`。失敗したら、トークンを更新して1回だけやり直す。
- 送る：`POST /storage/v1/object/<保管場所>/<パス>`（JPEG、上書き）。形は 3 の 1-1。
- どれも非公開の保管場所（公開の URL を作らない）。

---

## 12. Push の登録

### `push_registration`
- 呼べる人：`register` は利用中、`remove` はログイン（ログアウトの前に、どの状態でも消せるように）。入力：`action`（`register`・`remove`）、`register` のとき `environment`（`development`・`production`）と `token`（16進の文字列）。
- 出力：`{registered}`。
- 1人が持てる登録は、セッションごとに1つ。ログアウト・退会・利用停止で消える。
- `remove` に `environment`・`token` を付けたら `invalid_input`（消すのは、呼んだセッションの登録）（2026-11-30、Claude Code が P-16 で足した）。
- Android（P-40）：`environment="fcm"` と FCM の登録トークン（空白なし、1〜4096文字）を `register` に渡す。`push_devices.platform` は `fcm`、従来の `development`・`production` は `apns`。セッションごとに1つという決まりは同じ。FCM HTTP v1 で配信し、資格情報は Edge Function の環境にだけ置く。Push に本文・人名は入れない。配信が無効トークンと答えた場合は登録を消し、一時失敗時は既存の間隔で再試行する。

---

## 13. 変わったことの合図（Supabase Realtime）

- チャンネル：街ごとに1つ（`street:<街の ID>`）。会員だけがつなげる（審査用の分け方を守る）。Supabase Realtime の private チャンネルにし、`realtime.messages` の RLS の policy でつなげる人を決める（Supabase の公式の文書のやり方）。つないだあとに権限がなくなっても、アクセストークンの期限まではつながったままになる（合図に本文がないので、それでよい）。
- 合図の中身：`{"type": "changed", "what": "pin" | "chat"}`。**本文や人の情報は入れない。**
- 送るとき：PIN が作られた・変わった・消えた・参加が変わった、投稿が増えた・消えた、誰かが入街した・滞在が終わった・ゴーストを切り替えた（レベルの出方が変わるので `chat`）。
- **気配と人数には合図を送らない**（観測のたびに送ると、合図の数が Realtime の上限（Free：1秒に100、Pro：1秒に500。月の数にも上限がある。Supabase の公式の文書、2026-11-29）に近づくため）。地図は、開いたときと30秒ごとに取りに行く（3 の 1-4）。
- 同じ街・同じ種類の合図は、2秒に1回までにまとめる（その間に起きた変わりは、次の1回にまとめて送る）。
- 送り方：Postgres の関数の中から `realtime.send(payload, event, topic, private => true)` で送る（Supabase の「Broadcast from Database」）。`realtime.send` が失敗しても、元の操作は失敗させない（例外を捕まえて無視する。合図は取り直しのきっかけでしかないため）。
- 届くことは保証されない（Supabase の文書に、届く保証・順番の保証は書かれていない）。だからアプリは、合図に頼らず、開いたとき・つなぎ直したとき・30秒ごと（地図）に取り直す。
- Realtime の設定で「Allow public access」を切り、private チャンネルだけにする。
- 本人宛ての合図（`user:<ID>`）：お知らせが増えた・消えた（`{"type": "changed", "what": "notification"}`）、ブロックの関係が変わって見えるものが変わった（本人と相手の両方に `"what": "visibility"`。受けたら、開いている画面を取り直す）、アカウントの状態が変わった（`"what": "account"`）。

---

## 14. 運営

呼べる人は、すべて「運営」。**変える操作**（一覧・仮の表示以外のすべて）は、そのたびに、運営の操作の記録に、誰が・いつ・何にを残す。理由は受け取らない（2026-12-04、オーナーの決定。`reason` が送られても無視する）。一覧と仮の表示（`op_members`・`op_invites`・`op_reports`・`op_report_get`・`op_stickers`・`op_area_preview`）は記録しない。

| 操作 | 入力 | 出力 |
| --- | --- | --- |
| `op_members` | `query`（名前、省略可）、`after`（`{created_at, id}`、省略可。会員になった時刻の古い順） | `{members: [{person, status, restricted_until, weekly_limit, invite_paused, created_at}]（最大100）}` |
| `op_member_suspend` | `id`、`suspended`（真偽） | `{updated: true}`。自分は停止できない（`invalid_input`）。効果は 3 の 2-1 |
| `op_member_restrict` | `id`、`until`（時刻。null で解除） | `{updated: true}` |
| `op_invite_policy` | `id`、`weekly_limit`（3 の 1-2）、`paused` | `{updated: true}` |
| `op_invites` | `before`（`{created_at, id}`、省略可。出した時刻の新しい順） | `{invites: [{id, issuer: person, recipient: person, state, created_at, expires_at}]（新しい順、最大100）}` |
| `op_invite_disable` | `id` | `{revoked: true}` |
| `op_reports` | `state`（`open`・`closed`）、`after`（`{created_at, id}`、省略可） | `{reports: [{id, target_kind, target_id, reason, description, reporter: person, target_person: person, created_at, state}]（古い順、最大100）, has_more}`。続きは、最後の行の `{created_at, id}` を `after` に入れて取る |
| `op_report_get` | `id` | 上の1行に、`evidence`（投稿の本文・PIN の本文と場所・通報されたときの画像の場所と版）を足したもの |
| `op_report_resolve` | `id`、`resolution`（`handled`・`no_action`） | `{resolved: true}`。`handled` で通報した人に知らせる（3 の 2-9） |
| `op_message_delete` | `report_id` | `{deleted: true}` |
| `op_pin_delete` | `report_id` | `{deleted: true}`（参加者に「PIN が消された」） |
| `op_image_hide` | `report_id` | `{hidden: true}`（その版を公開から外す） |
| `op_filter_words` | なし | `{words: [文字列]}` |
| `op_filter_words_set` | `add`（文字列の並び）、`remove`（文字列の並び） | `{words}` |
| `op_policy_raise` | `version`（これまでに使ったどの版とも違う1〜100文字。使ったことのある版は `invalid_input`） | `{version}`（3 の 2-1） |
| `op_stickers` | なし | `{stickers: [{id, sticker_id, name, place, state, updated_at}], area_version}`。`state` は `registered`（登録）・`verified_locked`（照合済み）・`installed`（設置済み）・`published`（公開中）・`suspended`（停止）・`replaced`（交換済み）（2026-11-30、オーナーが決定。P-12a で仮の決めを確かめた）。削除したステッカーは出さない |
| `sticker_create`（受付） | `name`（3 の 1-8）、`place: {lat, lon}` | `{id, sticker_id}`（ID はサーバーが作る） |
| `op_sticker_step` | `id`、`step`（`verified_locked`・`installed`） | 1行（3 の 2-8 の順でなければ `invalid_input`。もうその段まで進んでいれば、同じ1行を返す（再送）） |
| `op_sticker_move` | `id`、`place` | 1行（場所を変える。範囲は作り直して公開するまで変わらない） |
| `op_sticker_replace` | `id` | 新しい行 `{id, sticker_id}`（名前と場所を写し、「登録」から。古いものは交換済み。3 の 2-8） |
| `op_sticker_suspend` | `id` | 1行 |
| `op_sticker_delete` | `id` | `{deleted: true}`（3 の 2-8 の削除。もう削除済みなら同じ答え） |
| `op_area_preview` | `ids`（公開中にするステッカー） | `{area: [{lat, lon}]}`。3つ未満・一直線なら `invalid_input` |
| `op_area_publish` | `ids` | `{area_version, area}` |

- 運営の操作でも、ほかの決まりは同じ。運営も、審査用の街は見ない（3 の §3）。
- 細かい決まり（2026-11-30、Claude Code が P-15 の前に足した）：
  - `op_members`・`op_invites`・`op_reports` に、審査用のアカウントと審査用の街のもの（審査用のアカウントの通報も）は出さない。`op_members` の `query` は、名前の先頭が「同じ」（3 の 1-1）人。
  - `op_member_restrict` の `until` は分に切り捨ててから、今より後かを見る（3 の 1-8）。
  - `op_message_delete`・`op_pin_delete`・`op_image_hide` は、通報の種類と合わなければ `invalid_input`（投稿の通報で `op_pin_delete` など）。もう消した・止めたものには、同じ答えを返す（記録は増やさない）。
  - `op_filter_words_set`：もうある語を `add`、ない語を `remove` しても、何も起きない。語は 3 の 1-8 の長さと数で見る。正規化（3 の 1-8）すると空になる語は `invalid_input`。
  - （P-15 で足した）`op_filter_words_set` の `add`・`remove` は、語をそのままの文字で見る（照らすときだけ正規化する）。同じ語を両方に入れたら、消してから足す（残る）。
  - `op_members` に退会した人は出さない。退会した人・審査用のアカウント・ない人への変える操作は `not_found`。
  - `op_invite_disable` で使われた招待は `invalid_input`。
  - 変える操作は、状態が同じになる要求でも、そのたびに記録する（記録しないのは上の通報の3つの操作の再送だけ）。
- `op_report_resolve` を片付いた通報にもう一度送ったら、前と同じ答えを返す（3 の 2-9）。

---

## 15. データの表

業務の表（下の表）は、アプリから直接読み書きしない（RLS を有効にし、アプリ向けの policy を作らない）。例外は2つ：Storage の画像（§11 の「読める人・書ける人」のとおりの policy を作る）と、Realtime の合図（§13 のとおり、チャンネルにつなげる人を決める認可を作る）。表と関数は、アプリから見えないスキーマに置く。アプリから呼べるのは `public` の入口の関数（`street_api`、`push_registration`）だけ。関数は定義者の権限（`security definer`）で動かし、`search_path=''` にし、表と関数の名前はすべてスキーマを付けて書く。読み書きは §2〜§14 の操作の中だけでする。下の「読める人・書ける人」は、どの操作を通して誰に見えるか・誰が変えられるかを書く。

| 表 | 主な列 | 読める人（操作を通して） | 書ける人（操作を通して） |
| --- | --- | --- | --- |
| `members` | id（Auth のユーザー）、状態（停止・退会の時刻）、運営の印、審査用の印、作った時刻 | 本人（`account_access`）、運営 | サーバー（`invite_accept`）、運営（停止） |
| `consents` | id、年齢の区分、保護者、同意した版、時刻 | 本人だけ（中身は返さず、同意済みかだけ） | 本人 |
| `filter_words` | 語、足した時刻 | サーバーだけ（照らすとき）、運営 | 運営 |
| `policy` | 版、規約の URL、プライバシーの URL（1行） | ログインした人 | 運営 |
| `profiles` | id、名前、名前の比べ用の形（重ならない）、写真の場所と版、次の送り先 | 会員（名前と写真だけ）、本人 | 本人 |
| `streets` | id、名前、審査用か、範囲の版、範囲（緯度経度と平面の座標） | 会員（本人の街） | 運営 |
| `stickers` | id、ステッカーの ID（重ならない）、街、名前、場所、状態、時刻 | 会員（公開中の名前と場所だけ、`street_get`）、運営 | 運営 |
| `street_icons` | id、持ち主、街、場所、公開中か、時刻 | 会員（公開中の画像の場所だけ。持ち主は返さない） | 本人 |
| `daily_icons` | 人、街、日、割り当てた画像 | 本人（自分の今日）、会員（気配のアイコンとして、誰のものか分からない形で） | サーバー |
| `invitations` | id、出した人、中身のハッシュと鍵の世代・中身の世代、期限、使った人、使った時刻、消した時刻 | 出した本人、運営 | 本人（出す・消す）、運営（無効にする）、サーバー（使った） |
| `invite_policies` | 人、1週間の数、止めているか | 本人（残りの数）、運営 | 運営 |
| `checkin_attempts` | id、人、セッション、ステッカー、期限、状態、結果 | 本人の同じセッション | サーバー |
| `visits` | id、人、街、更新する端末のセッション、状態、期限、最後の番号、ゴースト、モードの版、入った時刻、終わりの理由 | 本人（`visit_get`）。ほかの人には、人数とレベルとしてだけ | 本人の更新する端末、サーバー |
| `visit_counts` | 人、街、回数 | 本人 | サーバー |
| `presence` | 滞在、点（平面の座標）、受け取った時刻、期限 | 誰にも1人ずつは見せない（`presence_get` でまとめてだけ） | 本人の更新する端末 |
| `pins` | id、版、ホスト、街、本文、場所、募集モード、定員、作った時刻、期限、消した時刻と理由 | 会員（ブロックの関係を除く）、運営 | ホスト、運営（消す） |
| `pin_daily_counts` | 人、日、作った数 | 本人（数の確かめに） | サーバー |
| `attendances` | PIN、人、状態、参加した時刻 | 会員（PIN の形の中で） | 本人、サーバー（外す） |
| `messages` | id、街、書いた人、種類、本文、メンション、時刻、消した時刻 | 会員（ブロックの関係を除く）、運営 | 本人、運営（消す）、サーバー（入街の行） |
| `notifications` | id、受け取る人、種類、PIN・投稿・人、時刻、了解した時刻 | 受け取る本人 | サーバー、本人（了解） |
| `push_devices` | 人、セッション、環境、トークン | 誰にも見せない | 本人（登録・削除）、サーバー |
| `push_outbox` | お知らせ、状態、次に送る時刻、試した回数 | サーバーだけ | サーバー |
| `blocks` | した人、された人、時刻 | した本人（一覧）。された側には見せない | した本人 |
| `restrictions` | 人、終わりの時刻 | 本人（`account_access`）、運営 | 運営 |
| `reports` | id、通報した人、対象、理由、説明、証拠、状態、時刻 | 運営だけ | 会員（作る）、運営（片付ける） |
| `operator_log` | 運営、操作、対象、時刻 | 運営だけ | サーバー |
| `commands` | id、人、種類、期限、中身の指紋、結果、完了・取り消しの時刻 | 本人 | 本人、サーバー |
| `rate_counters` | 人、種類、時刻 | サーバーだけ | サーバー |
| `withdrawals` | 人、手続きの段階、次にやり直す時刻 | サーバーだけ | サーバー |

- 消える時期は 3 の §5。
- 招待の中身（招待QR）は保存しない。ハッシュと鍵の世代・中身の世代だけを持ち、要るときに作り直す（作り方は §16）。

## 16. 招待QR の中身の作り方

- 中身は、招待の ID から HMAC-SHA256 で作る。入力は、固定の文字列 `dx-invite-v1`、鍵の世代（1バイト、1〜255）、招待の ID（16バイト）、中身の世代（4バイト、big endian）を、この順につなぐ。
- 出力のバイトを順に読み、252未満のものだけを使い、36で割った余りを1文字にする（0〜9 は数字、10〜35 は `A`〜`Z`）。16文字に足りなければ、入力の末尾に連番を1バイト付けて（1から）計算し直し、続きを取る。
- 鍵は Supabase Vault に置き、DB の外へ出さない。鍵は1年ごとに新しい世代にし、古い鍵は7日残す。
- 保存するのは、中身（16文字）の SHA-256 と、鍵の世代と、中身の世代。ハッシュが重なったら、招待の ID を作り直す。
- 再発行は、中身の世代を1増やし、**今の鍵の世代**で作り直す（古い鍵が消えていても再発行できる）。
- 受付の結果には中身を入れず、`{id, expires_at, key_generation, token_generation}` を覚える。再送で答えるときは作り直す。

## 17. 定期の処理（Supabase Cron と Edge Functions）

| 処理 | 間隔 | すること |
| --- | --- | --- |
| 清掃 | 1分ごと | 3 の §5 の時期が来たものを消す。期限の過ぎた滞在を終える（理由：期限切れ）。時間切れの PIN の参加をなくし、知らせる |
| Push の配信 | 新しいお知らせができたとき（と、1分ごとのやり直し）。Postgres から `pg_net` で Edge Function を呼ぶ（`timeout_milliseconds` は10000）。Edge Function が APNs に送る（HTTP/2、ES256 の署名のトークン。できるかは 08 の 0-1b で確かめる） | 3 の 2-11。APNs に送る。失敗は1分・5分・30分あけて3回まで。APNs が「このトークンは使えない」と答えたら、その登録を消す |
| 退会の後始末 | 1分ごと | 3 の 5-2 の 8〜10 |
| 鍵の更新 | 1日ごとに確かめる | §16 |
| 審査用の見本の作り直し | 1時間ごと（PIN と投稿。作り直し方は 3 の §4）、気配は5分ごと | 09 §6-1 の見本のデータを作り直す（審査用の街だけ。3 の §4） |

- Push に使う APNs の鍵は、Supabase の秘密（Edge Functions の環境）に置く。オーナーが Apple Developer で作って渡す。

## 18. 初めの準備（空のプロジェクトから）

招待を出せる会員がまだいないので、最初の1人（オーナー）だけは、次の手順で作る。

0. 禁止語の表を作る。最初の一覧（オーナーが用意）は、ローカルでは受け取った段（P-13）で入れ、本番（P-21）にはその一覧を入れる。
1. Claude Code が、規約の版（`policy`）の最初の行を入れる：版は、このアプリのために新しく作った規約とプライバシーポリシーのページに書いてある版と同じ文字列、URL はそのページのもの（00-tech-baseline.md）。
2. 招待の鍵の最初の世代（1）を Vault に入れる（§16）。
3. 本番の街（池袋）の行を作る。範囲はまだない（ステッカーを公開するまで、入街できない）。審査用の街の行も作る。審査用の街の範囲は P-37 で 3 の §4 の審査専用の点から作る（オーナーの決定 2026-12-09）。
4. オーナーが、アプリでメールのコードでログインし、同意まで済ませる（このときは会員でない）。
5. Claude Code が、オーナーのメールアドレスをオーナーから聞き、そのログインの人を、会員にして運営の印を付ける処理（このときだけ使う。アプリからは呼べない）を1回だけ動かす。メールアドレスはリポジトリに書かない。
6. オーナーが、アプリで初期設定（名前・写真・街のアイコン）を済ませる。以後、ほかの人は、オーナー（と、オーナーが招待した会員）の招待QR で入る。

