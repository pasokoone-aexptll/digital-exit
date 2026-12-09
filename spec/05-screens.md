# 画面：電信出口

この文書は2つの表からなる。

- **画面の項目表**（§1〜§3）：画面ごとに、出すもの・押せるもの・とりうる状態を、**項目キー**で並べる。オーナーは、これに従って Figma を作る。
- **文言の表**（§4）：画面に出す文を、すべて**文言のキー**で並べる。画面に出す文は、ここに書いたものだけ。

何ができるかは「2. 要件」、数と決まりは「3. 状態と規則」、操作は「4. 契約」、裏の処理は「6. 端末の処理」。

---

## 0. キーの決まりと、Figma での使い方

### 0-1. キーの形

| 種類 | 形 | 例 | 意味 |
| --- | --- | --- | --- |
| 画面 | `<画面>` | `map` | 画面・sheet・dialog の1つ |
| 出すもの | `<画面>.<もの>` | `map.street_count` | 画面に出す値・画像・一覧 |
| 一覧の1行 | `<画面>.<一覧>.row.<もの>` | `home.pins.row.body` | 一覧の中の1行に出すもの |
| 押せるもの | `<画面>.act.<操作>` | `map.act.create_pin` | ボタン・スイッチ・入力の欄・押せる行 |
| 状態 | `<画面>.st.<状態>` | `map.st.offline` | その画面（または部品）がとりうる見え方 |
| 文言 | `txt.<分野>.<名前>` | `txt.entry.nfc_failed` | §4 の文言の表の1行 |
| 共通の部品 | `cmp.<部品>` | `cmp.person_chip` | いくつもの画面で使う部品 |

- キーは英小文字・数字・`_`・`.` だけ。
- 1つのキーは、1つの意味にだけ使う。

### 0-2. Figma での入れ方

| キーの種類 | Figma のどこに入れるか |
| --- | --- |
| 画面 | フレームの名前（例：`map`）。状態ごとにフレームを分けるときは `map / st.offline` |
| 出すもの・一覧の1行 | そのレイヤーの名前 |
| 押せるもの | そのレイヤー（またはコンポーネントのインスタンス）の名前 |
| 状態 | コンポーネントのバリアントのプロパティ `state` の値（例：`state=offline`）。画面まるごとの状態なら、上のフレームの名前 |
| 文言 | テキストのレイヤーの名前。中の文字は見本でよい（本当の文は §4） |
| 共通の部品 | コンポーネントの名前 |

- 項目表にあるキーは、すべて Figma のどこかにあること。Figma に、項目表にないキーのレイヤーを作らないこと（飾りのレイヤーにはキーを付けない）。
- 見た目（配置、色、大きさ、動き）は Figma だけで決める。この文書には書かない。
- Figma ができたら、Figma を読んで上の2つを照らし合わせ、合ったら、この文書に Figma の対応（画面と状態のキーごとのフレーム）を足す。

### 0-3. どの画面にもある状態

画面が操作で値を取ってくるとき、次の状態を持つ（その画面の表では、ほかの状態だけを書く）。

| 状態 | 意味 |
| --- | --- |
| `st.loading` | 初めて取っている間 |
| `st.ready` | 取れた |
| `st.empty` | 取れたが、中身が0件 |
| `st.offline` | 通信できず、前に取れた内容を出している（地図は toast も） |
| `st.error` | 取れなかった（前に取れた内容もない） |

### 0-4. 一覧の並べ方

| 一覧 | 並べ方 |
| --- | --- |
| Home の各区分・地図の PIN | 作った時刻の新しい順 |
| PIN の「現地にいる人」「参加予定の人」 | 参加した時刻の早い順（ホストは「現地にいる人」の先頭） |
| チャット | 投稿の時刻の古い順に上から（新しいものが下） |
| お知らせ | 日付の新しい順、同じ日の中は新しい順 |
| 招待の履歴 | 出した時刻の新しい順 |
| ブロックの一覧 | ブロックした時刻の新しい順 |
| 名前で探した結果（`member_search`） | 名前の比べ用の形の辞書順（0文字のときは 4 §7 のとおり） |
| 運営の一覧 | 4 §14 のとおり |

---

## 1. 共通の部品

- どの sheet も、広げても後ろを黒く暗くしない（後ろの画面が見えたまま）。
- PIN の sheet（`pin`・`pin_edit`）の上の電信ロゴは、どれも同じ大きさ・同じ余白で置く。

| キー | 中身 | 元 |
| --- | --- | --- |
| `cmp.person_chip` | 人のプロフィール写真と名前（`@名前`）。押すとプロフィールの sheet（`person`）。自分のときは、押しても何も開かない | 4 の `person` |
| `cmp.person_chip.st.withdrawn` | 退会した人（`txt.common.withdrawn_person`） | |
| `cmp.avatar_stack` | プロフィール写真を重ねたもの。重ねきれない人数は `+N`（何人まで重ねるかは Figma） | `pin.arrived` |
| `cmp.avatar_stack.more` | 重ねきれない人数（`+N`） | |
| `cmp.ghost_toggle` | 上の段の「緑の点と ▾」。Apple 標準の Liquid Glass のメニューで、押すと pill がそのまま膨らんでメニューになる（黒い背景を敷かない）。メニューには、説明（`txt.map.ghost_note`。選ぶものより小さい文字）と、選ぶもの（`txt.map.mode_public`・`txt.map.mode_ghost`。今の方に印）が出る。選ぶとゴースト／通常が切り替わる | `visit_get`、`presence_mode_set` |
| `cmp.ghost_toggle.st.public` / `.st.ghost` / `.st.switching` | 通常 / ゴースト（点の色は #c9c9c9。home の白い背景でも見える） / 切り替えの途中 | 6 の状態の名前 |
| `cmp.toast` | 画面の上から出る帯（地図・Home）。PIN を作る sheet・PIN の場所を選ぶ画面で出すときも、sheet の中でなく、後ろの地図の画面の上の決まった位置に出す。中は文言のキー1つ。右端に閉じるボタン（×。読み上げに `txt.common.close`）があり、押すと消える。`cmp.toast.act.retry` のあるときは、× の代わりに同じ場所へ再読み込みのボタンを出す（ボタンは1つだけ）。文字は、`cmp.toast.act.retry` のあるときも白（Figma の暗い文字は使わない） | |
| `cmp.toast.act.retry` | 取り直せる知らせのときだけ、帯の右端（× の代わり）に出す再読み込みのボタン（アイコンだけ。読み上げに `txt.common.retry`）。押すと、その画面の取り直しをする | |
| `cmp.confirm_dialog` | 「〜しますか？」の dialog。題・説明・はい・いいえ。ログアウト・削除・ブロック・退会・停止のように、失うものがある操作の「はい」は赤で出す | |
| `cmp.tab_bar` | 下のタブ：`tab.home`・`tab.map`・`tab.inbox`・`tab.settings`。アイコンだけで、文字は出さない（読み上げに `txt.tab.*`） | |
| `cmp.tab_bar.inbox_badge` | お知らせのタブの印（一覧にお知らせがあるとき） | `notification_list` |
| `cmp.pin_marker` | 地図の上の PIN の印 | `pin` |
| `cmp.pin_marker.st.plain` / `.st.recruiting` | 募集モードでない / 募集モード | `pin.recruiting` |
| `cmp.pin_marker.photo` | ホストのプロフィール写真（募集モードでないとき） | `pin.host` |
| `cmp.pin_marker.bubble` | 本文の吹き出し | `pin.body` |
| `cmp.pin_marker.header` | ホストの名前・現地の人数/定員（募集モードのとき） | `pin.host`、`pin.counts`、`pin.capacity` |
| `cmp.pin_marker.arrived` | 現地の人のプロフィール写真（`cmp.avatar_stack`） | `pin.arrived` |
| `cmp.presence_group` | 気配のまとまり。短く押すと、触った感触と少し大きくなる動きだけ。長押しすると `map.st.presence_expanded` | `presence_get.groups` |
| `cmp.presence_group.label` | `txt.map.presence_label`（N人の気配） | members の数 |
| `cmp.presence_group.icons` | 街のアイコンを重ねたもの | members の icon |
| `cmp.presence_group.opacity` | 濃さ（3 の 1-4） | expires_at |

---

## 2. 画面の一覧と流れ

| 画面のキー | 何か | どこから |
| --- | --- | --- |
| `launch` | 起動の演出 | アプリを起動したとき |
| `welcome` | ようこそ（作成／ログインを選ぶ） | ログインしていないとき |
| `auth_email` | メールアドレスを入れる | `welcome` |
| `auth_code` | コードを入れる | `auth_email` |
| `review_login` | 審査用のログイン | `welcome.act.review_entry` |
| `consent` | 年齢と同意 | 未登録・同意待ち |
| `invite_scan` | 招待QR を読む | 同意のあと（未登録） |
| `invite_checking` | 招待を確かめている | `invite_scan` |
| `setup_name` | 名前 | 初期設定の途中 |
| `setup_avatar` | プロフィール写真 | 同上 |
| `setup_icon` | 街のアイコンの画像 | 同上 |
| `welcome_done` | 「○○さん 利用を始めましょう！」 | 初期設定が済んだとき |
| `blocked_access` | 利用停止・退会済み | `account_access` |
| `home` | Home（タブ1） | |
| `map` | 地図（タブ2）とチャット | |
| `entry` | 入街（iOS の NFC の読み取りの画面と、失敗・位置情報の拒否・審査用の alert。入街の sheet は出さない） | `map.act.entry_switch` |
| `exit_dialog` | 「出ますか？」 | `map.act.entry_switch`（入っているとき） |
| `pin` | PIN の sheet | 地図の印、Home の行、お知らせ |
| `pin_joined` | 参加確定の sheet | `pin.act.main`（`join` が成功したとき） |
| `pin_edit` | PIN を作る・直す sheet | `map.act.create_pin`、`home.act.create_pin`、`pin.act.main.st.edit` |
| `pin_place` | PIN の場所を選ぶ | `pin_edit.act.place` |
| `inbox` | お知らせの一覧（タブ3） | |
| `inbox_detail` | お知らせの詳細 | `inbox` の行 |
| `settings` | 設定（タブ4） | |
| `profile_edit` | プロフィールを直す | `settings` |
| `street_icon` | 街のアイコン | `settings` |
| `invite` | 招待QR | `settings`、`home.invite_banner` |
| `blocks` | ブロック | `settings` |
| `account` | アカウント（メールアドレスの変更、ログアウト、退会） | `settings` |
| `withdraw` | 退会の確かめ | `account`、`consent` |
| `person` | ほかの人のプロフィールの sheet | `cmp.person_chip` |
| `report` | 通報の sheet | `person`、`pin`、チャットの長押し、地図で広げた気配のアイコンの長押し |
| `op_*` | 運営の画面（§3-12） | `settings`（運営の人だけ） |

---

## 3. 画面の項目表

### 3-1. `launch`・`welcome`・`welcome_done`

| キー | 中身 | 元 |
| --- | --- | --- |
| `launch.st.playing` / `.st.done` | 演出の途中 / 終わり（演出の長さと動きは Figma） | |
| `launch.st.offline` | 起動したとき `account_access` が取れない：`txt.common.offline_read` と `launch.act.retry`（`txt.common.retry`）。取れたら、状態に合った画面へ | `account_access` |
| `welcome.title` | `txt.auth.welcome_title` | |
| `welcome.act.create` | `txt.auth.create_account` → `auth_email`（作成） | |
| `welcome.act.login` | `txt.auth.have_account` → `auth_email`（ログイン） | |
| `welcome.note` | `txt.auth.invite_required`（`welcome.act.login` の下の小さな字） | |
| `welcome_done.name` | `txt.setup.done_name`（○○さん） | `profile_get.name` |
| `welcome_done.message` | `txt.setup.done_message` | |
| `welcome_done.countdown` | `txt.setup.done_countdown`（3 の 1-1 の秒で Home へ） | |
| `welcome_done.act.go_home` | `txt.setup.go_home` | |

### 3-2. `auth_email`・`auth_code`・`review_login`

| キー | 中身 | 元 |
| --- | --- | --- |
| `auth_email.title` | 作成：`txt.auth.email_title_create`、ログイン：`txt.auth.email_title_login` | |
| `auth_email.act.email` | メールアドレスの欄（見本：`txt.auth.email_placeholder`） | |
| `auth_email.act.send` | キャラクターと吹き出し（`txt.auth.touch_to_send`）。押すとコードを送る。読み上げは `txt.auth.send_code` | Auth `otp` |
| `auth_email.st.sending` | `txt.auth.sending` | |
| `auth_email.error` | 誤りの文言（§4-2） | |
| `auth_email.act.back` | `txt.common.back` | |
| `auth_code.sent` | 見出し `txt.auth.code_title` の下に `txt.auth.code_sent` | |
| `auth_code.act.code` | コードの欄（桁は 3 の 1-1） | |
| `auth_code.act.resend` | `txt.auth.resend`。60秒たつまで `auth_code.resend_wait`（`txt.auth.resend_wait`、残り秒） | Auth `otp`、3 の 1-1 |
| `auth_code.st.verifying` | `txt.auth.verifying`（6桁がそろったら自動で確かめる。ボタンはない） | Auth `verify` |
| `auth_code.st.verified` | `txt.auth.verified`（確かめられた印。印を見せてから次の画面へ） | Auth `verify` |
| `auth_code.st.registered_notice` | 登録済みなのに作成を選んだ：`txt.auth.already_registered` | 2. 要件 1-3 |
| `auth_code.error` | 誤りの文言 | |
| `auth_code.act.change_email` | `txt.auth.change_email` | |
| `review_login.act.email` / `.act.password` / `.act.login` | 審査用のメール・パスワード・`txt.auth.login` | Auth `password` |
| `review_login.note` | `txt.auth.review_note` | |
| `welcome.act.review_entry` | `txt.auth.review_entry`（目立たない文字だけのボタン）→ `review_login` | |

### 3-3. `consent`・`withdraw`

| キー | 中身 | 元 |
| --- | --- | --- |
| `consent.title` | `txt.consent.title` | |
| `consent.age.act.under13` / `.act.13_17` / `.act.18_plus` | 年齢の区分（`txt.consent.age_under13` など） | |
| `consent.age.st.under13` | `txt.consent.under13_blocked`（進めない） | |
| `consent.guardian.act.check` | 保護者の同意（13〜17歳のときだけ出す）`txt.consent.guardian` | |
| `consent.age_private` | `txt.consent.age_private` | |
| `consent.meetup_notice` | `txt.consent.meetup_notice` | |
| `consent.act.terms` / `.act.privacy` | `txt.consent.read_terms` / `txt.consent.read_privacy`（外のページ） | `policy_get` |
| `consent.act.agree_switch` | `txt.consent.agree_label`。チェックマークで選ぶ（スイッチにしない）。`consent.guardian.act.check` を出すときは、同じ行の並びに入れる | |
| `consent.act.next` | `txt.consent.next` | `consent_accept` |
| `consent.act.decline` | 未登録：`txt.consent.decline_unregistered`、同意待ち：`txt.consent.decline_member` | `consent_decline` / `withdraw` |
| `consent.st.saving` | `consent.act.next` のボタンの中が `txt.common.saving` と回る印になる。その間、画面全体を暗くし、操作を受け付けない | |
| `consent.act.logout` | `txt.common.logout`（同意待ちのとき） | 6 §1 |
| `withdraw.title` / `.detail` | `txt.withdraw.title` / `txt.withdraw.detail` | |
| `withdraw.act.confirm` / `.act.cancel` | `txt.withdraw.confirm` / `txt.common.cancel` | `withdraw_prepare`、`withdraw_confirm` |
| `withdraw.st.working` | `txt.withdraw.working` | |

### 3-4. `invite_scan`・`invite_checking`

| キー | 中身 | 元 |
| --- | --- | --- |
| `invite_scan.title` | `txt.invite.scan_title` | |
| `invite_scan.act.open_camera` | `txt.invite.scan_button`（見出しとこたつの絵の下の青いボタン）→ カメラの画面（見出しも `txt.invite.scan_button`、下に `invite_scan.guide`） | |
| `invite_scan.guide` | `txt.invite.scan_guide` | |
| `invite_scan.camera` | カメラの画面と枠 | |
| `invite_scan.st.camera_denied` | `txt.invite.camera_denied` | |
| `invite_scan.st.not_invite` | 招待QR の形でない：`txt.invite.not_invite` | 4 の 0-2 |
| `invite_scan.act.logout` | `txt.common.other_account` | |
| `invite_checking.message` | `txt.invite.checking` | `invite_accept` |
| `invite_checking.st.accepted` | `txt.invite.accepted` | |
| `invite_checking.st.failed` | `txt.invite.failed` と `invite_checking.act.rescan`（`txt.invite.rescan` → `invite_scan`） | `invalid_input` |

### 3-5. `setup_name`・`setup_avatar`・`setup_icon`

| キー | 中身 | 元 |
| --- | --- | --- |
| `setup_name.act.name` | 名前の欄（`@` 付き。見本 `txt.profile.name_placeholder`） | |
| `setup_name.title` / `setup_avatar.title` / `setup_icon.title` | `txt.setup.name_title` / `txt.setup.avatar_title` / `txt.setup.icon_title` | |
| `setup_name.act.next` | `txt.common.next` | `profile_save` |
| `setup_name.st.taken` | `txt.profile.name_taken` | `name_taken` |
| `setup_name.st.invalid` | `txt.profile.name_invalid` | `invalid_input` |
| `setup_avatar.preview` | 選んだ写真 | |
| `setup_avatar.note` | `txt.profile.avatar_note` | |
| `setup_avatar.act.pick` | `txt.profile.pick_photo` | |
| `setup_avatar.act.crop` | 正方形の枠で、位置と大きさを合わせる（iPhone の標準の切り抜き。`profile_edit`・`setup_icon`・`street_icon` でも同じ） | 2. 要件 1-5 |
| `setup_avatar.act.next` | `txt.common.next` | `profile_avatar_set` |
| `setup_avatar.st.uploading` | `txt.common.saving` | |
| `setup_avatar.st.failed` | `txt.profile.upload_failed` | |
| `setup_icon.note` | `txt.icon.pool_note` | |
| `setup_icon.preview` / `.act.pick` / `.act.next` | 選んだ画像 / `txt.profile.pick_photo` / `txt.common.next` | `street_icon_prepare`、`street_icon_publish` |
| `setup_icon.st.uploading` / `.st.failed` | `txt.common.saving` / `txt.profile.upload_failed` | |
| `setup_*.act.logout` | `txt.common.other_account` | |
| `setup_*.act.withdraw` | `txt.account.delete` → `withdraw` | |

### 3-6. `blocked_access`

| キー | 中身 | 元 |
| --- | --- | --- |
| `blocked_access.st.suspended` | `txt.access.suspended`（「banned」） | `account_access.status` |
| `blocked_access.st.withdrawn` | `txt.access.withdrawn` | |
| `blocked_access.act.logout` | `txt.common.logout` | |
| `blocked_access.act.withdraw` | `txt.account.delete`（利用停止のときだけ） | |

### 3-7. `home`

| キー | 中身 | 元 |
| --- | --- | --- |
| `home.logo` | ロゴ | |
| `home.ghost_toggle` | `cmp.ghost_toggle` | |
| `home.act.create_pin` | 「＋」（Liquid Glass のボタン）→ 地図へ移って `pin_edit` | |
| `home.act.refresh` | 一覧を下へ引いて取り直す（取れていた内容は出したまま） | `pin_list`、`invite_list` |
| `home.section.mine` / `.recruiting` / `.plain` / `.joined` | 区分の見出し `txt.home.section_mine` / `_recruiting` / `_plain` / `_joined` | 2. 要件 8-1 |
| `home.section.*.st.empty` | その区分が0件：見出しごと出さない | |
| `home.pins.row.host` | `cmp.person_chip`（押しても開かない。行を押すと PIN、行を長押しするとホストの `person`。2026-12-09、オーナーが決定） | `pin.host` |
| `home.pins.row.counts` | 現地の人数/定員（`txt.pin.count_format`） | `pin.counts`、`pin.capacity` |
| `home.pins.row.body` | 本文 | `pin.body` |
| `home.pins.row.arrived` | `cmp.avatar_stack` | `pin.arrived` |
| `home.pins.row.my_state` | 参加予定 / 現地（`txt.pin.state_planned` / `_arrived`。参加中の区分だけ） | `pin.my_state` |
| `home.pins.row.act.locate` | `txt.home.locate`（地図でその PIN へ） | |
| `home.pins.row.act.open` | 行を押す → 地図へ移り、その PIN の場所へ地図を動かして、`pin` を開く | |
| `home.invite_banner` | `txt.home.invite_banner`、`home.invite_banner.remaining`（`txt.home.invite_remaining`） | `invite_list.remaining` |
| `home.invite_banner.act.open` | → `invite` | |
| `home.st.empty` | PIN が1つもない（`txt.home.empty`） | |
| `home.st.error` | 取れなかったとき：`cmp.toast`（`txt.common.failed`）と `cmp.toast.act.retry` | `pin_list` |

### 3-8. `map`・`entry`・`exit_dialog`

**地図**

| キー | 中身 | 元 |
| --- | --- | --- |
| `map.map` | Apple の地図（MapKit）。街の範囲と、公開中のステッカーの場所の印（入街ステッカーポイント）を出す。自分の現在地は MapKit の標準の現在地の印。アプリが視点を動かすとき（PIN を押す・現在地・PIN を置く）は、瞬時に変えずアニメーションで移る。開いたときは斜めから見る 3D の視点。街の範囲の線は地図に直接描き（視点の操作に遅れない）、外側 #101010・不透明度61%、内側 #fff・不透明度25% の2本（線の後ろはぼかさない）。角の丸みは小さく、拡大するほど小さくする。地図の上のもの（PIN の印・気配・ステッカーの印）は、押すと触った感触とともに少し大きくなる（範囲の線は押しても何もしない）。縮尺を変えると大きさが変わるが、変わり方は普段の拡大・縮小の範囲で大きく、最大・最小に近づくほど小さくなり、上限と下限がある | `street_get.area`、`street_get.stickers` |
| `map.logo` | ロゴ（`home.logo` と同じもの） | |
| `map.street_count` | 街の人数（紫の数字） | `presence_get.count` |
| `map.street_count.st.unknown` | 人数が取れない（`—`） | |
| `map.act.entry_switch` | 入街・退出の大きなスイッチ | 6 §4・§6 |
| `map.act.entry_switch.st.off` / `.st.on` / `.st.working` | 入っていない / 入っている / 入街・退出の途中 | `visit_get` |
| `map.ghost_toggle` | `cmp.ghost_toggle` | |
| `map.presence_groups` | `cmp.presence_group` の並び | `presence_get` |
| `map.st.presence_expanded` | 気配のまとまりを長押しした見え方。ほかのものがすべてぼけ、重なっていたそのまとまりの街のアイコン（`map.presence_icons.row`）が、ほどけるように画面の中央へ整列する。ほかの所を押すと閉じる | |
| `map.presence_icons.row` | 広げた街のアイコン1つ（誰の画像かは出さない） | `members` の `icon_*` |
| `map.presence_icons.row.act.report` | アイコンを押すと出る `txt.report.report`。それを押すと → `report`（街のアイコンの通報）。既定の画像（`icon_id` が null）には出さない | `icon_id`、`icon_version` |
| `map.pins` | `cmp.pin_marker` の並び | `pin_list` |
| `map.act.create_pin` | 右の「＋」→ `pin_edit` | |
| `map.act.locate_me` | 右の矢印（現在地に戻る） | 6 §8 |
| `map.act.locate_me.st.failed` | `txt.map.locate_failed` | |
| `map.toast` | `cmp.toast`（6 の状態の名前と通信の誤りから。§4-5）。ほかに出すものがないとき、気配を取りに行っている間は `txt.map.presence_updating` を待たずに出し、取り終わるまで出し続ける（少なくとも2秒。オーナーの指示 2026-12-08） | |
| `map.hidden_image_notice` | 本人の画像の公開が止められたとき：`txt.icon.hidden_notice` と `map.act.replace_image`（→ `profile_edit` か `street_icon`） | `account_access.hidden_images` |
| `map.st.not_joined` / `.st.observing` / `.st.ghost` / `.st.other_device` / `.st.offline` | 6 の状態の名前ごとの見え方（toast の文言は §4-5） | 6 |
| `map.st.area_unpublished` | 範囲がまだない（`txt.map.area_unpublished`） | `street_get.area` が null |
| `map.st.chat_expanded` | チャットが上へ広がった見え方。広がっていないとき、チャットの背景は地図の操作を邪魔しない（投稿のない所では地図を動かせる）。指でチャットをスクロールしている間だけ、下から上へ広がる（ディゾルブにしない）。投稿は指に吸いついて動く。指を離したら、その位置でスクロールを止め（慣性で流さない）、広がりを閉じて下半分に戻る。新しい投稿が来ても、読んでいる位置を動かさない（`map.chat.act.jump_latest` を出す） | |
| `map.st.keyboard` | 入力の欄を押して、キーボードが出ている見え方。チャットの広がり方は今のまま（入力だけでは広げない）。入力の欄がキーボードの上に動き、タブは隠れる。キーボードを閉じると元に戻る | |

**チャット（地図の下半分）**

| キー | 中身 | 元 |
| --- | --- | --- |
| `map.chat.title` | `txt.chat.title` | |
| `map.chat.messages.row.author` | `cmp.person_chip`（投稿の行だけ。入街の行には出さず、写真の代わりに入街のアイコンを出す。名前は `txt.chat.arrival_format` の文の中だけ） | `message.author` |
| `map.chat.messages.row.level` | `Lv（数）`（`txt.chat.level_format`。`level_since` があるときだけ。今の時刻から計算する） | `message.level_since`、`chat_levels` |
| `map.chat.messages.row.body` | 本文。メンションの `@名前` を目立たせる | `message.body`、`message.mentions` |
| `map.chat.messages.row.time` | 時刻（`txt.format.time`） | `message.created_at` |
| `map.chat.messages.row.st.post` / `.st.arrival` / `.st.mine` | 投稿 / 入街の行（`txt.chat.arrival_format`） / 自分の投稿 | `message.kind`、`message.mine` |
| `map.chat.messages.row.act.long_press` | 長押しのメニュー。投稿：自分なら `txt.common.delete`、ほかの人なら `txt.report.report`・`txt.block.block`。入街の行：ほかの人なら `txt.block.block` だけ、自分なら出さない | `chat_delete`、`report`、`block_set` |
| `map.chat.act.load_older` | 上へスクロールで前を読む | `chat_list.before` |
| `map.chat.act.jump_latest` | 「∨」のアイコンだけ（読み上げに `txt.chat.jump_latest`）。新しい投稿があるとき、またはいちばん新しい投稿が見えていないときに出す。押すと、いちばん新しい投稿までアニメーションでスクロールする（瞬時に飛ばない） | |
| `map.chat.st.empty` | `txt.chat.empty` | |
| `map.chat.act.input` | 入力の欄（見本 `txt.chat.input_placeholder`）。入力中に入力の欄の外を押すと、キーボードを閉じる。改行して2行以上になったら、欄の角の丸みを小さくし、送るボタンを欄の右下に置く。文字を消して行が減ったら、欄もその行数まで縮める（下に空白を残さない） | |
| `map.chat.mention_candidates` | 「@」を打つと出る候補（`cmp.person_chip` の並び） | `member_search`（`for: mention`） |
| `map.chat.mention_selected` | 選んだメンションの相手（外す「×」付き） | |
| `map.chat.act.send` | `txt.chat.send` | `chat_send` |
| `map.chat.st.sending` / `.st.send_failed` / `.st.restricted` | 送信中（toast は出さない） / `txt.common.offline_write` / `txt.common.restricted`（送れなかったときの知らせだけ `cmp.toast` で出す） | |
| `map.chat.st.mention_limit` | `txt.chat.mention_limit` | 3 の 1-6 |

**入街（`entry`）**（オーナーの決定 2026-12-08：入街の sheet「Login city」は出さず、iOS の NFC の読み取りの画面だけで進める）

| キー | 中身 | 元 |
| --- | --- | --- |
| `entry.st.reading` | iOS の読み取りの画面：探す間は `txt.entry.nfc_prompt`、読めたあと入街の結果が出るまでは `txt.entry.reading`（読み取りの画面を開いたままにする） | 6 §9-1、6 §4 |
| `entry.st.success` | iOS の読み取りの画面に `txt.entry.success` を出して閉じる | 6 §4 |
| `entry.st.nfc_failed` | 読み取りの画面を閉じ、alert：`txt.entry.nfc_failed`、`entry.act.retry`（`txt.common.retry`。読み取りを始め直す）、`entry.act.close`（`txt.common.cancel`） | 6 §9 |
| `entry.st.network_failed` | 読み取りの画面を閉じ、alert：`txt.entry.network_failed`、`entry.act.retry`、`entry.act.close` | 6 §4 |
| `entry.st.location_denied` | alert：`txt.entry.location_denied`、`entry.act.open_settings`（`txt.common.open_settings`）、`entry.act.close` | 6 §4 |
| `entry.st.review` | 審査用：alert：`txt.entry.review_note`、`entry.act.review_enter`（`txt.entry.review_enter`。読み取りなしで入街を始める）、`entry.act.close` | `checkin_prepare_review` |
| `entry.act.close` | alert の「キャンセル」。入街の試みを受け付ける操作を呼ぶ前なら、それを止め、入街しない | |

**`exit_dialog`**：`cmp.confirm_dialog`。題 `txt.exit.title`、説明 `txt.exit.detail`、はい `txt.exit.confirm`、いいえ `txt.common.cancel`。

### 3-9. `pin`・`pin_edit`・`pin_place`

**PIN の sheet（`pin`）**

| キー | 中身 | 元 |
| --- | --- | --- |
| `pin.host` | `cmp.person_chip`（ホスト） | `pin.host` |
| `pin.body` | 本文 | `pin.body` |
| `pin.recruiting_badge` | `txt.pin.recruiting`（募集モードのとき） | `pin.recruiting` |
| `pin.counts` | 現地の人数/定員 | |
| `pin.expires` | `txt.pin.remaining_format`（残り時間。`txt.format.remaining`） | `pin.expires_at` |
| `pin.arrived_list` | 見出し `txt.pin.arrived_heading`。先頭にホスト（`txt.pin.host_mark`）、続けて `cmp.person_chip` | `pin.arrived` |
| `pin.planned_list` | 見出し `txt.pin.planned_heading`、`cmp.person_chip` の並び。参加予定の人がいないときは、見出しも出さない。`pin.arrived_list` とともに、sheet を開いた高さ（下半分）から続けて出し、人が多いときは sheet をスクロールして見る（今の実装に合わせた。オーナーの決定 2026-12-09） | `pin.planned` |
| `pin.act.main` | 右下に浮いたボタン | `pin_attend`、`pin_edit` |
| `pin.act.main.st.join` | `txt.pin.join`（参加する！） | `action: join` |
| `pin.act.main.st.full` | `txt.pin.full`（押せない） | |
| `pin.act.main.st.arrive` | `txt.pin.arrive`（緑の「現地につきました」）。取り消し（`pin.act.cancel`）はこの横に出さず、`pin.act.more` の中 | `arrive` / `cancel` |
| `pin.act.main.st.leave` | `txt.pin.leave`（現地を離れる） | `leave` |
| `pin.act.main.st.edit` | `txt.pin.edit`（ホストのとき）。押すと、アニメーションで `pin_edit` の中身に切り替わる | → `pin_edit` |
| `pin.act.main.st.none` | 募集モードでない PIN でホストでない（ボタンなし） | |
| `pin.act.main.st.working` | 送っている | |
| `pin.act.more` | その他：`txt.report.report`、`txt.block.block`（ホストでないとき）、`txt.pin.cancel`（`pin.act.main.st.arrive` のとき。`pin.act.cancel`） | |
| `pin.act.close` | 右上の「×」（読み上げに `txt.common.close`）。sheet を閉じる | |
| `pin.act.expand` | 上端のつまみ。上へ引くと sheet が広がり（`pin.st.expanded`）、下へ引くと戻る | |
| `pin.act.recruit_switch` | 募集モードのスイッチ（`txt.pin.recruit_label`。ホストのときだけ） | `pin_edit` |
| `pin.st.gone` | `txt.pin.gone`（時間切れ・消えた） | `not_found` |
| `pin.st.error` | 誤りの文言（§4-2） | |
| `pin.st.expanded` | sheet が広がった見え方。名簿（`pin.arrived_list`・`pin.planned_list`）をスクロールして読める | |

**参加確定（`pin_joined`）**

| キー | 中身 | 元 |
| --- | --- | --- |
| `pin_joined.host_avatar` | ホストのプロフィール写真と、募集中の印 | `pin.host` |
| `pin_joined.title` | `txt.pin.joined_title` | |
| `pin_joined.message` | `txt.pin.joined_message` | |
| `pin_joined.check` | 確定の印 | |
| `pin_joined.act.close` | `txt.common.close` → `pin` に戻る | |
| `pin_joined.st.unknown` | 参加しているか確かめられない：`txt.pin.joined_unknown` | `pin_get` の `my_state` |

**作る・直す（`pin_edit`）**

作るときの初めの値：本文は空、表示時間のスイッチは切（24時間）、スイッチを入れたときの表示時間は 3 の 1-5、募集モードは切、定員のスイッチは切、定員のスイッチを入れたときの定員は 3 の 1-5、場所はなし。直すときは、今の PIN の値。

| キー | 中身 | 元 |
| --- | --- | --- |
| `pin_edit.title` | 作る：`txt.pin.create_title`、直す：`txt.pin.edit_title`。電信ロゴの右に、ロゴと下揃えで並べる（Figma のとおり） | |
| `pin_edit.act.body` | 本文の欄（見本 `txt.pin.body_placeholder`） | |
| `pin_edit.act.duration_switch` | 表示時間のスイッチ（`txt.pin.duration_label`） | |
| `pin_edit.act.duration_minus` / `.act.duration_plus` / `.duration_value` | −／＋と、選んだ表示時間（`txt.pin.duration_*`。行の見出し `txt.pin.number_label`） | 3 の 1-5 |
| `pin_edit.act.duration_expand` | 選んだ表示時間を押すと、−／＋が大きく広がる（`pin_edit.st.expanded`） | |
| `pin_edit.duration_fixed` | 直すとき：表示時間は変えられない（`txt.pin.duration_fixed`） | |
| `pin_edit.act.recruit_switch` | `txt.pin.recruit_label` | |
| `pin_edit.act.capacity_switch` | `txt.pin.capacity_label`（募集モードのときだけ出す） | |
| `pin_edit.act.capacity_minus` / `.act.capacity_plus` / `.capacity_value` | 定員（行の見出し `txt.pin.number_label`） | 3 の 1-5 |
| `pin_edit.act.capacity_expand` | 選んだ定員を押すと、−／＋が大きく広がる（`pin_edit.st.expanded`） | |
| `pin_edit.act.place` | 作る：`txt.pin.insert_map`、場所があれば `txt.pin.change_map` → `pin_place`（別の画面を開かない・画面が移ったように見せない。sheet を一時的に下へ閉じ、同じ地図の画面のまま、チャットを隠して地図だけにする）。完了で sheet がまた出る。場所を決めて戻ったら、PIN の印が sheet のすぐ上に見えるように地図を動かす | |
| `pin_edit.preview` | 場所が下書きにある間、地図にその場所の仮置きの PIN の印を出す。sheet で変えた内容（本文・募集モード・定員など）をすぐに印へ映す。作成中と分かるように、仮置きの印は不透明度を下げる。ただし吹き出しは不透明度を下げず、吹き出しの形に沿った点線で囲む。吹き出しの出口のアイコンは緑でなく白の単色。本文が空の間は吹き出しを出さない。吹き出しの上の名前は、角の丸みの分だけあけて左に寄せる | |
| `pin_edit.act.save` | 作る：`txt.pin.create`、直す：`txt.common.save`。成功したら、その PIN の `pin` を開く。本文が空（3 の 1-5 を満たさない）の間は、押せない見た目にし、押したら `txt.pin.body_required` を `cmp.toast` で出して送らない。送っている間（`pin_edit.st.saving`）は、sheet の中央で回る印を出し、sheet のほかの要素の不透明度を下げる | `pin_create`、`pin_edit` |
| `pin_edit.act.delete` | `txt.pin.delete`（直すときだけ）→ `cmp.confirm_dialog`（募集モードの PIN は `txt.pin.delete_confirm`、募集モードでない PIN は `txt.pin.delete_confirm_plain`） | `pin_delete` |
| `pin_edit.act.close` | `txt.common.close`。保存していない変更は、確かめずに捨てる | |
| `pin_edit.act.expand` | 上端のつまみ。sheet の高さは、下半分・75%・全画面の3つ。高さはアニメーションで変える（瞬時に変えない）。本文の欄でキーボードを出したときは、sheet を広げず、本文の欄のすぐ下にキーボードが来る高さにする（地図を見ながら書ける。iOS 18 では半透明の sheet のため、欄とキーボードの間に余白が残ってよい。今の実装に合わせた。オーナーの決定 2026-12-09） | |
| `pin_edit.limits_note` | `txt.pin.limits_note` | 3 の 1-5 |
| `pin_edit.st.area_unpublished` | 街の範囲がまだないとき：`txt.map.area_unpublished`（場所を選べず、作れない） | `street_get.area` |
| `pin_edit.st.saving` / `.st.restricted` / `.st.offline` | 送信中 / `txt.common.restricted` / `txt.common.offline_write` | |
| `pin_edit.st.daily_limit` / `.st.active_limit` / `.st.recruit_limit` / `.st.version_conflict` / `.st.invalid` | §4-2 の文言を `cmp.toast` で出す | 4 の誤りの語 |
| `pin_edit.st.expanded` | 表示時間か定員の数を押して、−／＋と数が大きく広がった見え方。一度に広げるのは1つ。もう一方を押すと、今のものは下へフェードアウトし、新しいものは上からフェードインする。広げた数の外（sheet のほかの所）を押すと、小さい表示に戻る。−／＋を押しても閉じない（広げた counter の中は「外」でない）。counter の見た目（−／＋のボタン・数）は Figma のとおりで、変えない。−を押すと、今の数は小さくなりながら上へ動いて消え、新しい数は下から大きくなりながら出る。＋はその逆（今の数は大きくなりながら下へ消え、新しい数は上から出る）。見出しと数の間に線を引かない。sheet の行と行の間には線を引く（Figma のとおり） | |

**場所を選ぶ（`pin_place`）**

| キー | 中身 | 元 |
| --- | --- | --- |
| `pin_place.guide` | `txt.pin.place_guide` | |
| `pin_place.map` | `map.map` と同じ地図の画面のまま、地図だけ（チャット・タブは隠す）。街の範囲とステッカーの印は `map.map` と同じ。地図を押した所に PIN の印を置き、印をドラッグして動かす。直すときは今の場所に置いた状態で開く。開いたときの中央：直すときは今の場所、作るときは現在地が街の中ならそこ、そうでなければ街の範囲の頂点の平均 | `street_get.area`、`street_get.stickers` |
| `pin_place.st.outside` | 範囲の外：`txt.pin.place_outside` を `cmp.toast` で出す（決められない） | 3 の 2-5 |
| `pin_place.act.done` | `txt.common.done`（Liquid Glass のボタン。ボタン全体で押せる。上下の余白は小さめ）。選んだ場所を下書きに入れて `pin_edit` に戻る（まだ保存しない。ほかの入力は保つ） | |

### 3-10. `inbox`・`inbox_detail`

| キー | 中身 | 元 |
| --- | --- | --- |
| `inbox.title` | `txt.inbox.title` | |
| `inbox.day_heading` | 日付の見出し（今日は `txt.inbox.today`、ほかは `月/日`） | `created_at` |
| `inbox.items.row.icon` | 種類の印、または人のプロフィール写真 | `kind`、`actor` |
| `inbox.items.row.text` | 種類ごとの文（§4-6） | `kind`、`pin_body`、`actor` |
| `inbox.items.row.time` | 時刻（`txt.format.time`） | |
| `inbox.items.row.act.open` | → `inbox_detail` | |
| `inbox.st.empty` | `txt.inbox.empty` | |
| `inbox.act.enable_push` | Push が許可されていないときに出すカード：通知のアイコン、`txt.inbox.enable_push`、横に `txt.inbox.enable_push_button` のボタン。まだ聞いていなければ許可を求め、断られていれば iPhone の設定アプリを開く | 6 §10 |
| `inbox_detail.text` | 種類ごとの文（§4-6） | |
| `inbox_detail.pin_body` | PIN の本文（消えていれば `txt.pin.deleted_body`） | `pin_body` |
| `inbox_detail.act.open_target` | `txt.inbox.open_target`（PIN・チャットを開く。PIN は `home.pins.row.act.open` と同じく、地図へ移って PIN の場所で `pin` を開く）。PIN が消えた・見えないとき、メンションの投稿が消えたとき、通報の対応の知らせのときは出さない | |
| `inbox_detail.act.ack` | `txt.inbox.ack`（了解しました） | `notification_ack` |
| `inbox_detail.act.back` | 左上の「‹」（読み上げに `txt.common.back`）→ `inbox`。了解にはしない | |

### 3-11. `settings` と、その下の画面

**`settings`**

| キー | 中身 | 元 |
| --- | --- | --- |
| `settings.me` | 自分の写真と名前 | `profile_get` |
| `settings.act.profile` | `txt.settings.profile` → `profile_edit` | |
| `settings.act.street_icon` | `txt.settings.street_icon` → `street_icon` | |
| `settings.act.invite` | `txt.settings.invite` → `invite` | |
| `settings.act.blocks` | `txt.settings.blocks` → `blocks` | |
| `settings.act.account` | `txt.settings.account` → `account` | |
| `settings.act.terms` / `.act.privacy` / `.act.support` | `txt.settings.terms` / `txt.settings.privacy` / `txt.settings.support`（外のページ。新しく作るもの） | 00-tech-baseline.md |
| `settings.act.operator` | `txt.settings.operator`（運営の人だけ）→ `op_home` | `account_access.operator` |
| `settings.act.logout` | `txt.common.logout` → `cmp.confirm_dialog`（`txt.settings.logout_confirm`） | 6 §1 |
| `settings.brand` | いちばん下に DreamCloud のロゴと著作権（`© 2026 DreamCloud`）。上に画面の高さの 1/8 をあける（オーナーの決定 2026-12-09） | |

**`profile_edit`**：`profile_edit.avatar`、`profile_edit.act.pick`（`txt.profile.change_photo`）、`profile_edit.act.name`（見本 `txt.profile.name_placeholder`）、`profile_edit.act.save`（`txt.common.save`）、`profile_edit.st.saved`（`txt.common.saved`）、`.st.taken`、`.st.invalid`、`.st.upload_failed`、`profile_edit.act.back`（左上の「‹」、読み上げに `txt.common.back` → `settings`）。

**`street_icon`**

| キー | 中身 | 元 |
| --- | --- | --- |
| `street_icon.today` | 今日の自分の街のアイコン（`txt.icon.today`）。なければ既定の画像 | `street_icon_get.today_path` |
| `street_icon.mine` | 自分が出した画像 | `contribution_path` |
| `street_icon.note` | `txt.icon.pool_note` | |
| `street_icon.act.replace` | `txt.icon.replace` | `street_icon_prepare`、`street_icon_publish` |
| `street_icon.act.back` | 左上の「‹」（読み上げに `txt.common.back`）→ `settings` | |
| `street_icon.st.uploading` / `.st.failed` | | |

**`invite`**

| キー | 中身 | 元 |
| --- | --- | --- |
| `invite.qr` | 招待QR（中央にロゴ。00-tech-baseline.md の形）。取れなかったときは、QR などを何も出さず、画面の中央に再読み込みのボタン（`txt.common.retry`）だけを出す | `invite_list.current.code` |
| `invite.expires` | `txt.invite.expires_format`（`txt.format.date`） | `current.expires_at` |
| `invite.remaining` | `txt.invite.remaining_format`（残りN） | `remaining` |
| `invite.act.reissue` | `txt.invite.reissue` | `invite_create` |
| `invite.act.back` | 左上の「‹」（読み上げに `txt.common.back`）→ 開いた元（`settings` か `home`） | |
| `invite.st.no_current` | 使える招待がない：`invite.act.issue`（`txt.invite.issue`） | |
| `invite.st.limit` / `.st.paused` | `txt.invite.limit` / `txt.invite.paused` | `invite_limit` / `invite_paused` |

**`blocks`**

| キー | 中身 | 元 |
| --- | --- | --- |
| `blocks.note` | `txt.block.note` | |
| `blocks.act.back` | 左上の「‹」（読み上げに `txt.common.back`）→ `settings` | |
| `blocks.act.search` | 名前の欄（見本 `txt.block.search_placeholder`） | `member_search`（`for: block`） |
| `blocks.results.row` | 打った字に合う人の候補の一覧（写真と `@名前`）。1人に絞れても自分からは移らない。押すと、その人をブロックする画面（写真・`@名前`・`blocks.results.row.act.block`（`txt.block.block`）・通報）が右から滑って入る。戻る・ブロックすると右へ滑って出て、一覧へ戻る（2026-12-09、オーナーが決定） | `member_search`、`block_set` |
| `blocks.results.st.empty` | `txt.block.not_found` | |
| `blocks.list.row` | `cmp.person_chip` と `blocks.list.row.act.unblock`（`txt.block.unblock`） | `block_list`、`block_set` |
| `blocks.list.st.empty` | `txt.block.list_empty` | |

**`account`**

| キー | 中身 | 元 |
| --- | --- | --- |
| `account.email` | 今のメールアドレス | Auth のユーザー |
| `account.act.change_email` | `txt.account.change_email` → 新しいメールアドレスの欄 → 今のメールアドレスに届いたコードの画面 → 新しいメールアドレスに届いたコードの画面（コードは1つずつ、別の画面で入れる。画面は横へ移って進む） | Auth |
| `account.change.act.new_email` / `.act.code_current` / `.act.code_new` / `.act.submit` | `txt.account.new_email_label` / `txt.account.code_current_label` / `txt.account.code_new_label` / `txt.common.next` | |
| `account.change.act.cancel` | `txt.common.cancel`（変更をやめる。画面を閉じるだけで、サーバーには何も送らない。両方のコードがそろわない限り、今のメールアドレスのまま。残ったコードは期限で使えなくなる） | |
| `account.change.st.pending` | 前に始めた変更が途中のとき、`account` を開くと出す：`txt.account.change_pending`（続けるか、やめるか）。「続ける」：アプリが途中の段階を覚えていれば、そのコードの画面へ戻る。覚えていなければ（アプリを閉じた、答えを失ったなど）、新しいメールアドレスの欄の画面へ戻り（欄には変更待ちのメールアドレスを入れておく）、「次へ」で変更を送り直して両方のコードを取り直す。自動では送り直さない | Auth のユーザーの変更待ちのメール |
| `account.change.st.sent` / `.st.one_left` / `.st.done` / `.st.failed` | `txt.account.codes_sent` / `txt.account.one_left` / `txt.account.changed` / 誤りの文言 | |
| `account.act.logout` | `txt.common.logout` | |
| `account.act.delete` | `txt.account.delete` → `withdraw` | |
| `account.act.back` | 左上の「‹」（読み上げに `txt.common.back`）→ `settings` | |

**`person`**

| キー | 中身 | 元 |
| --- | --- | --- |
| `person.avatar` / `person.name` | 写真 / `@名前` | `profile_view` |
| `person.act.block` | `txt.block.block`、ブロック中なら `txt.block.unblock` → `cmp.confirm_dialog`（ブロックは `txt.block.confirm`、解除は `txt.block.unblock_confirm`） | `block_set` |
| `person.act.report` | `txt.report.report` → `report`（画像の通報） | |
| `person.st.gone` | `txt.person.gone` | `not_found` |

**`report`**

| キー | 中身 | 元 |
| --- | --- | --- |
| `report.title` | `txt.report.title` | |
| `report.target` | 通報するもの（投稿の本文・PIN の本文・画像） | |
| `report.act.target_image` | プロフィールから開いたときはプロフィール写真（`txt.report.target_avatar`）。地図の気配のアイコンから開いたときは選んだ街のアイコン（`txt.report.target_street_icon`） | `target_kind`、`version` |
| `report.act.reason.spam` / `.harassment` / `.other` | `txt.report.reason_spam` / `_harassment` / `_other` | |
| `report.act.description` | 説明の欄（見本 `txt.report.description_placeholder`） | 3 の 1-8 |
| `report.privacy_note` | `txt.report.privacy_note` | |
| `report.act.send` | `txt.report.send` | `report_create` |
| `report.st.sent` / `.st.failed` / `.st.rate_limited` | `txt.report.sent` / `txt.report.failed` / `txt.common.rate_limited` | |

### 3-12. 運営の画面（`op_*`）

運営の画面はオーナーだけが使う。項目キーは同じ決まりで付ける。

**作り（2026-12-04、オーナーの決定）**：運営の画面は Apple 標準の部品（`NavigationStack`・`List`・`Section`・`Form`・`swipeActions`・`Menu`・`Toggle`・`DatePicker`・`alert`・`ContentUnavailableView`）だけで作り、独自の見た目を作らない。§6 の運営の Figma のフレームは、見た目の正本にしない（項目キーの対応だけ使う）。どの画面も、今の状態で押せない操作は出さない（押せないボタンを並べない）。理由の欄はない。確かめは標準の `alert` で、ボタンは標準のキャンセルと、その操作の文言（失うものがある操作は赤。例：削除は `txt.op.sticker_delete`、停止は `txt.op.sticker_suspend`、範囲の公開は `txt.op.area_publish`）。「完了」などの別の語にしない。

| 画面のキー | 出すもの・押せるもの | 元 |
| --- | --- | --- |
| `op_home` | `op_home.act.members`（`txt.op.home_members`）・`.act.reports`（`txt.op.home_reports`）・`.act.invites`・`.act.stickers`（`txt.op.home_stickers`）・`.act.policy`・`.act.filter`（それぞれの画面へ。文言のないものは §4-10 のとおりキーの名前を出す） | |
| `op_members` | `op_members.act.search`、`op_members.list.row`（`cmp.person_chip`、状態、制限の終わり、招待の数） | `op_members` |
| `op_member` | `op_member.act.suspend`（停止・解除）、`.act.restrict`（終わりの日時を選ぶ・解除）、`.act.invite_policy`（数・止める） | `op_member_*`、`op_invite_policy` |
| `op_reports` | `op_reports.act.filter`（片付いていない・片付いた）、`op_reports.list.row`（対象の種類、理由、時刻） | `op_reports` |
| `op_report` | `op_report.evidence`（本文・場所・画像）、`.reporter`、`.target_person`、`.act.delete_message`・`.act.delete_pin`・`.act.hide_image`・`.act.resolve_handled`・`.act.resolve_no_action` | `op_report_*`、`op_message_delete`、`op_pin_delete`、`op_image_hide` |
| `op_invites` | `op_invites.list.row`（出した人 → 使った人、状態、日付）、`.row.act.disable`（行を左へスワイプ） | `op_invites`、`op_invite_disable` |
| `op_stickers` | `op_stickers.list.row`（名前、状態、場所）、`.list.row.act.select`（範囲に入れるかの印。公開中・設置済みのものだけ選べる）、`.act.create`（→ `op_sticker_new`）、`.act.preview_area`、`.act.publish_area`、`op_stickers.area_map`（今の範囲と、変えたあとの範囲） | `op_stickers`、`op_area_*` |
| `op_sticker_new` | `op_sticker_new.act.name`（名前の欄）、`.act.place`（→ `op_place`）、`.act.create` | `sticker_create` |
| `op_place` | ステッカーの場所を選ぶ地図。`pin_place` と違い、街の範囲の外も選べる。開いたときの中央：範囲があればその頂点の平均、なければ現在地。`op_place.act.done`・`.act.back` | |
| `op_sticker` | `op_sticker.act.write`（書き込み・照合・ロック。6 §9-2）、`.act.installed`、`.act.move`（→ `op_place`）、`.act.replace`、`.act.suspend`、`.act.delete`（`txt.op.sticker_delete`。`cmp.confirm_dialog` で `txt.op.sticker_delete_confirm`。消したら一覧へ戻る）、`.st.<ステッカーの状態>`（3 の 2-8）。上に名前・状態・場所の地図、その下に今の状態で次にする操作を一番上に出す（登録→`.act.write`、照合済み→`.act.installed`、設置済み・公開中→なし）。移設・交換・停止は、できる状態のときだけ下にまとめて出す。削除はどの状態でも一番下に出す | `op_sticker_*`、`sticker_create` |
| `op_filter` | `op_filter.words.row`（語）、`.words.row.act.remove`（行を左へスワイプ）、`.act.add`（語の欄）、`.act.save` | `op_filter_words`、`op_filter_words_set` |
| `op_policy` | `op_policy.current_version`、`.act.new_version`、`.act.raise` | `op_policy_raise` |

---

## 4. 文言の表

画面に出す文は、ここに書いたものだけ。`（…）` は差し込む値。数を差し込むときは、3 の数を使う（文に数を書かない）。日時は `txt.format.*` の形にする。

### 4-1. 共通

| キー | 文 |
| --- | --- |
| `txt.common.back` | 戻る |
| `txt.common.close` | 閉じる |
| `txt.common.cancel` | キャンセル |
| `txt.common.next` | 次へ |
| `txt.common.save` | 保存 |
| `txt.common.saved` | 保存しました |
| `txt.common.saving` | 保存しています… |
| `txt.common.done` | 完了 |
| `txt.common.delete` | 削除 |
| `txt.common.logout` | ログアウト |
| `txt.common.other_account` | 別のアカウントでログイン |
| `txt.common.open_settings` | 設定を開く |
| `txt.common.offline_write` | 通信できません。接続を確認して、もう一度お試しください。 |
| `txt.common.offline_read` | オフラインです。最後に取得した内容を表示しています。 |
| `txt.common.restricted` | 投稿が制限されています（（日時）まで）。 |
| `txt.common.rate_limited` | 短い時間に続けて操作しています。少し待ってからお試しください。 |
| `txt.common.failed` | うまくいきませんでした。もう一度お試しください。 |
| `txt.common.retry` | もう一度 |
| `txt.common.withdrawn_person` | 退会した人 |
| `txt.format.time` | 時:分（24時間、2桁。例 09:05） |
| `txt.format.date` | 年-月-日（例 2026-12-01） |
| `txt.format.datetime` | 月/日 時:分（例 12/1 09:05）。年が今と違うときは 年/月/日 時:分 |
| `txt.format.remaining` | 1時間以上：（時間）時間（分）分。1分以上：（分）分。1分未満：1分未満。分は切り捨て |
| `txt.tab.home` / `txt.tab.map` / `txt.tab.inbox` / `txt.tab.settings` | Home / Map / 通知 / Settings（読み上げだけ） |

### 4-2. 誤りの語ごとの文

その画面の項目表に、その誤りのための状態（`st.…`）と文があれば、それを使う。なければ、下の表の文を使う。

| 誤りの語（4 の 0-3） | キー | 文 |
| --- | --- | --- |
| `unauthorized` | `txt.err.unauthorized` | もう一度ログインしてください。 |
| `membership_required` | — | 出さない（`account_access` を取り直し、画面を移す） |
| `posting_restricted` | `txt.common.restricted` | （4-1） |
| `not_found` | `txt.err.not_found` | 見つかりませんでした。 |
| `rate_limited` | `txt.common.rate_limited` | （4-1） |
| `daily_limit` | `txt.err.daily_limit` | 今日作れる PIN は（数）個までです。 |
| `active_limit` | `txt.err.active_limit` | 同時に立てておける PIN は（数）個までです。 |
| `recruit_limit` | `txt.err.recruit_limit` | 募集は1つまでです。 |
| `invite_limit` | `txt.invite.limit` | （4-9） |
| `invite_paused` | `txt.invite.paused` | （4-9） |
| `name_taken` | `txt.profile.name_taken` | （4-4） |
| `full` | `txt.pin.full` | （4-7） |
| `not_recruiting` | `txt.err.not_recruiting` | この PIN は募集をしていません。 |
| `own_pin` | — | 出さない（ボタンを出さない） |
| `content_blocked` | `txt.err.content_blocked` | 使えない言葉が含まれています。言い方を変えてください。 |
| `version_conflict` | `txt.err.version_conflict` | ほかで変更されました。最新の内容を確認してください。 |
| `inactive_sticker`・`area_unpublished` | `txt.entry.sticker_inactive` | （4-4） |
| `attempt_expired` | `txt.err.expired` | 時間切れです。もう一度お試しください。 |
| `invalid_input` | 画面ごと（その画面の表の `st.invalid`）。なければ `txt.common.failed` | |
| `request_failed`・そのほか | `txt.common.failed` | （4-1） |
| 通信できない | `txt.common.offline_write`（書くとき）・`txt.common.offline_read`（見るとき） | （4-1） |

### 4-3. ログイン

| キー | 文 |
| --- | --- |
| `txt.auth.welcome_title` | ようこそ |
| `txt.auth.create_account` | アカウントを作成する |
| `txt.auth.have_account` | すでにアカウントを持っている |
| `txt.auth.invite_required` | アカウント作成またはログインには招待が必要です |
| `txt.auth.touch_to_send` | 僕をタッチして次へ進む |
| `txt.auth.code_title` | コードを入力 |
| `txt.auth.verified` | 認証できました |
| `txt.auth.email_title_create` | 登録するメールアドレスを入力 |
| `txt.auth.email_title_login` | 登録済みのメールアドレスを入力 |
| `txt.auth.email_placeholder` | メールアドレスを入力 |
| `txt.auth.send_code` | コードを送る |
| `txt.auth.sending` | メールを送っています… |
| `txt.auth.code_sent` | （桁）桁のコードをメールに送信しました |
| `txt.auth.resend` | メッセージを再送信 |
| `txt.auth.resend_wait` | 送信されませんでしたか？（秒）秒後に再送信 |
| `txt.auth.verifying` | 認証中 |
| `txt.auth.already_registered` | このメールは登録済みです。ログインしました |
| `txt.auth.code_wrong` | コードが違うか、期限が切れています。 |
| `txt.auth.email_invalid` | メールアドレスの形が正しくありません。 |
| `txt.auth.change_email` | メールアドレスを変更 |
| `txt.auth.login` | ログイン |
| `txt.auth.review_entry` | App Review ログイン |
| `txt.auth.review_note` | 審査専用の街に接続します。 |
| `txt.auth.review_failed` | ログインできませんでした。審査用の認証情報と接続を確認してください。 |
| `txt.mail.code_subject` | 電信出口の確認コード |
| `txt.mail.code_body` | アプリに次の確認コードを入力してください。／（コード）／このコードを他の人に渡さないでください。 |
| `txt.mail.change_subject` | メールアドレスの変更 |
| `txt.mail.change_body` | 確認コード：（コード）／アプリの確認画面で入力してください。心当たりがなければ入力しないでください。 |

Auth の失敗の振り分け：コードが違う・期限切れ → `txt.auth.code_wrong`。メールアドレスの形 → `txt.auth.email_invalid`。送る回数の上限 → `txt.common.rate_limited`。審査用のログインの失敗 → `txt.auth.review_failed`。そのほか → `txt.common.failed`。

### 4-4. 同意・招待を受け取る・初期設定・入街・退出・利用停止

| キー | 文 |
| --- | --- |
| `txt.consent.title` | 年齢の確認 |
| `txt.consent.age_under13` / `_13_17` / `_18_plus` | 13 歳未満 / 13 ～ 17 歳 / 18 歳以上 |
| `txt.consent.under13_blocked` | 13歳未満の方は利用できません。 |
| `txt.consent.guardian` | 親権者などの保護者に利用規約とプライバシーポリシーを確認してもらい、利用の同意を得ています。 |
| `txt.consent.age_private` | 年齢情報は他の利用者には表示しません。 |
| `txt.consent.meetup_notice` | 成人を含む他の利用者と現地で合流できるサービスです。 |
| `txt.consent.read_terms` / `read_privacy` | 利用規約を読む / プライバシーポリシーを読む |
| `txt.consent.agree_label` | 利用規約と、プライバシーポリシー（外国にある事業者への情報の提供を含む）に同意します |
| `txt.consent.next` | 同意して次へ |
| `txt.consent.decline_unregistered` | 同意せずにやめる |
| `txt.consent.decline_member` | 同意せず退会 |
| `txt.invite.scan_title` | 招待を受け取る |
| `txt.invite.scan_button` | QRコードをスキャンする |
| `txt.invite.scan_guide` | 友達から届いた招待QRを枠に合わせてください |
| `txt.invite.camera_denied` | 設定からカメラへのアクセスを許可してください。 |
| `txt.invite.not_invite` | 電信出口の招待QRではありません。 |
| `txt.invite.checking` | センターに問い合わせています |
| `txt.invite.accepted` | 招待を受け付けました。 |
| `txt.invite.failed` | この招待は使えません。期限・使用済みを確認してください。 |
| `txt.invite.rescan` | もう一度読み取る |
| `txt.profile.name_placeholder` | 名前を入力 |
| `txt.profile.name_taken` | この名前はすでに使われています。 |
| `txt.profile.name_invalid` | 名前は（最小）〜（最大）文字で入力してください。 |
| `txt.profile.avatar_note` | チャットや電信PINで、名前と一緒に表示されます。 |
| `txt.profile.pick_photo` | 写真を選ぶ |
| `txt.profile.change_photo` | 写真を変更 |
| `txt.profile.upload_failed` | 画像を送信できませんでした。接続を確認して、もう一度お試しください。 |
| `txt.icon.pool_note` | 匿名性を守るため、地図上の気配に表示されるアイコンはPoolの中からランダムに選ばれます |
| `txt.icon.today` | 今日の画像 |
| `txt.icon.replace` | 画像を差し替える |
| `txt.icon.hidden_notice` | あなたの画像は運営により非公開になりました。新しい画像に差し替えてください。 |
| `txt.setup.name_title` | 名前を決める |
| `txt.setup.avatar_title` | プロフィール写真 |
| `txt.setup.icon_title` | Pool Random写真を追加 |
| `txt.setup.done_name` | （名前）さん |
| `txt.setup.done_message` | 利用を始めましょう！ |
| `txt.setup.done_countdown` | （秒）秒後に自動でホームへ移ります |
| `txt.setup.go_home` | ホームへ進む |
| `txt.entry.count_format` | （回数）回目 |
| `txt.entry.nfc_prompt` | 電信出口のステッカーにiPhoneの上部を近づけてください |
| `txt.entry.reading` | ログインしています… |
| `txt.entry.success` | ログイン成功 |
| `txt.entry.nfc_failed` | NFCを読み取れませんでした。ステッカーに近づけて、もう一度お試しください。 |
| `txt.entry.network_failed` | 通信できませんでした。接続を確認して、もう一度お試しください。 |
| `txt.entry.sticker_inactive` | このステッカーは今使えません。 |
| `txt.entry.location_denied` | 街に入るには、位置情報の利用（使用中のみ）を許可してください。 |
| `txt.entry.review_note` | 審査用入口：タップして入街 |
| `txt.entry.review_enter` | 入街する |
| `txt.exit.title` | 街から出ますか？ |
| `txt.exit.detail` | 出ると、気配とレベルが消えます。 |
| `txt.exit.confirm` | 出る |
| `txt.exit.notification` | 街の範囲から出たため、街から退出しました。 |
| `txt.access.suspended` | banned |
| `txt.access.withdrawn` | 退会済みです。 |
| `txt.withdraw.title` | アカウントを削除しますか？ |
| `txt.withdraw.detail` | 投稿、PIN、プロフィール、街のアイコンなど、あなたのデータはすべて削除されます。元には戻せません。 |
| `txt.withdraw.confirm` | 削除する |
| `txt.withdraw.working` | 削除しています… |

### 4-5. 地図の toast と、端末の状態（6 の状態の名前）

| 状態の名前 | キー | 文 | toast に出すか |
| --- | --- | --- | --- |
| `not_joined` | `txt.state.not_joined` | 未参加 | 出さない |
| `observing` | `txt.state.observing` | 気配を観測中 | 出さない |
| `ghost` | `txt.state.ghost` | ゴーストモード | 出さない |
| `switching_to_ghost` | `txt.state.switching_to_ghost` | ゴーストに切り替えています | 出さない |
| `switching_to_public` | `txt.state.switching_to_public` | 通常に切り替えています。新しい位置を確認中 | 出さない |
| `exiting` | `txt.state.exiting` | 退出を反映中 | 出す |
| `exit_pending` | `txt.state.exit_pending` | 退出は通信が戻ってから反映します | 出す |
| `other_device` | `txt.state.other_device` | 別の端末で参加中 | 出す |
| `offline` | `txt.state.offline` | 気配が更新できません。現在デバイスはオフライン | 出す |
| `location_permission_required` | `txt.entry.location_denied` | （4-4） | 出す |
| `location_permission_lost` | `txt.state.location_lost` | 位置情報が許可されていません。街への参加は期限まで続きます | 出す |
| `no_location` | `txt.state.no_location` | 現在地を取得できません | 出す |
| `expired` | `txt.state.expired` | 参加の期限が切れました。もう一度入るにはNFCが必要です | 出す |
| `ended` | `txt.state.ended` | 街から退出しました | 出す |
| `check_required` | `txt.state.check_required` | 参加状態を確認してください | 出す |
| `update_failed` | `txt.state.update_failed` | 気配を更新できませんでした。古い気配は期限で消えます | 出す |

| キー | 文 |
| --- | --- |
| `txt.map.presence_label` | ここに（人数）人の気配 |
| `txt.map.presence_updating` | 気配を更新中… |
| `txt.map.locate_failed` | 現在地を取得できませんでした |
| `txt.map.area_unpublished` | この街の範囲はまだ準備中です。 |
| `txt.map.ghost_on` | ゴーストモードに切り替えました |
| `txt.map.ghost_off` | 通常モードに切り替えました |
| `txt.map.ghost_note` | ゴースト中も人数に含まれます。気配を隠します。チャットとPINには名前が表示されます。 |
| `txt.map.mode_public` | 通常モード |
| `txt.map.mode_ghost` | ゴーストモード |
| `txt.map.pin_changed` | 参加中の電信PINが変更されました |

### 4-6. チャット・お知らせ・Push

| キー | 文 |
| --- | --- |
| `txt.chat.title` | 街のチャット |
| `txt.chat.empty` | まだ会話はありません |
| `txt.chat.input_placeholder` | 入力… |
| `txt.chat.send` | 送信 |
| `txt.chat.level_format` | Lv（数） |
| `txt.chat.arrival_format` | （名前）が街に参加 |
| `txt.chat.jump_latest` | 最新へ |
| `txt.chat.mention_limit` | 一度にメンションできるのは（数）人までです。 |
| `txt.inbox.title` | 通知 |
| `txt.inbox.today` | Today |
| `txt.inbox.empty` | まだ何もありません |
| `txt.inbox.enable_push` | プッシュ通知を有効にする |
| `txt.inbox.enable_push_button` | 有効にする |
| `txt.inbox.open_target` | 開く |
| `txt.inbox.ack` | 了解しました |
| `txt.notice.pin_joined` | （名前）があなたの電信PINに参加しました |
| `txt.notice.pin_changed` | 参加中の電信PINが変更されました |
| `txt.notice.pin_deleted` | 参加中の電信PINが削除されました |
| `txt.notice.pin_ended` | 参加中の電信PINの募集が終了しました |
| `txt.notice.pin_removed` | 定員が変わり、電信PINの参加が取り消されました |
| `txt.notice.mention` | （名前）がチャットであなたをメンションしました |
| `txt.notice.report_handled` | 通報を確認し、対応しました |
| `txt.push.pin_joined` | あなたの電信PINに参加がありました |
| `txt.push.pin_changed` | 参加中の電信PINが変更されました |
| `txt.push.pin_deleted` | 参加中の電信PINが削除されました |
| `txt.push.pin_ended` | 参加中の電信PINの募集が終了しました |
| `txt.push.pin_removed` | 電信PINの参加が取り消されました |
| `txt.push.mention` | チャットでメンションされました |
| `txt.push.report_handled` | 通報を確認し、対応しました |

（Push には人の名前と本文を入れない。3 の 2-11。）

### 4-7. Home・PIN

| キー | 文 |
| --- | --- |
| `txt.home.section_mine` | 自分が作ったPIN |
| `txt.home.section_recruiting` | 募集中 |
| `txt.home.section_plain` | 電信PIN |
| `txt.home.section_joined` | 参加中 |
| `txt.home.empty` | PINがまだありません |
| `txt.home.locate` | 位置を確認する |
| `txt.home.invite_banner` | 招待QRで友達を招待しよう！ |
| `txt.home.invite_remaining` | 残り（数）招待 |
| `txt.pin.count_format` | （現地の人数）/（定員）人。定員なしは（現地の人数）人 |
| `txt.pin.state_planned` / `state_arrived` | 参加予定 / 現地にいます |
| `txt.pin.recruiting` | 募集中 |
| `txt.pin.remaining_format` | 残り（時間） |
| `txt.pin.arrived_heading` | 現地にいる人 |
| `txt.pin.planned_heading` | 参加予定の人 |
| `txt.pin.host_mark` | (ホスト) |
| `txt.pin.join` | 参加する！ |
| `txt.pin.full` | 満員です |
| `txt.pin.joined_title` | 参加確定 |
| `txt.pin.joined_message` | ありがとうございます。お会いできるのを楽しみにしています！ |
| `txt.pin.joined_unknown` | 現在の参加状態を確認できません。詳細画面で確認してください。 |
| `txt.pin.arrive` | 現地につきました |
| `txt.pin.cancel` | 取り消し |
| `txt.pin.leave` | 現地を離れる |
| `txt.pin.edit` | 編集 |
| `txt.pin.gone` | この電信PINは終了したか、表示できなくなりました。 |
| `txt.pin.deleted_body` | 削除されました |
| `txt.pin.create_title` | 電信PINを作成 |
| `txt.pin.edit_title` | 電信PINを編集 |
| `txt.pin.body_placeholder` | ステータスメッセージ |
| `txt.pin.duration_label` | 表示時間を設定 |
| `txt.pin.duration_15m` | 15m |
| `txt.pin.duration_30m` | 30m |
| `txt.pin.duration_1h` | 01h |
| `txt.pin.duration_3h` | 03h |
| `txt.pin.duration_6h` | 06h |
| `txt.pin.duration_12h` | 12h |
| `txt.pin.duration_24h` | 24h |
| `txt.pin.body_required` | ステータスメッセージの入力が必要です |
| `txt.pin.duration_fixed` | 表示時間は作成後に変更できません |
| `txt.pin.recruit_label` | 募集モード |
| `txt.pin.capacity_label` | 最大募集人数を設定 |
| `txt.pin.number_label` | 数値 |
| `txt.pin.insert_map` | マップを挿入 |
| `txt.pin.change_map` | マップを変更する |
| `txt.pin.create` | 作成 |
| `txt.pin.delete` | 電信PINを削除 |
| `txt.pin.delete_confirm` | 電信PINを削除しますか？参加者に通知されます。 |
| `txt.pin.delete_confirm_plain` | 電信PINを削除しますか？ |
| `txt.pin.limits_note` | 1日（数）個まで・同時に（数）個まで（募集は1つまで） |
| `txt.pin.place_guide` | ピンをドラッグして場所を調整 |
| `txt.pin.place_outside` | 街の範囲の中を選んでください |

### 4-8. 設定・ブロック・通報・プロフィール

| キー | 文 |
| --- | --- |
| `txt.settings.profile` | Profile |
| `txt.settings.street_icon` | My city pool icon |
| `txt.settings.invite` | Invite friends to the app |
| `txt.settings.blocks` | Block settings |
| `txt.settings.account` | Account settings |
| `txt.settings.operator` | 運営 |
| `txt.settings.terms` | 利用規約 |
| `txt.settings.privacy` | プライバシーポリシー |
| `txt.settings.support` | サポート |
| `txt.settings.logout_confirm` | ログアウトしますか？ |
| `txt.account.change_email` | メールアドレスを変更 |
| `txt.account.codes_sent` | 今と新しいメールアドレスに、コードを送りました |
| `txt.account.one_left` | もう一方のメールのコードも入力してください |
| `txt.account.changed` | メールアドレスを変更しました |
| `txt.account.new_email_label` | 新しいメールアドレス |
| `txt.account.code_current_label` | 今のメールアドレスに届いたコード |
| `txt.account.code_new_label` | 新しいメールアドレスに届いたコード |
| `txt.account.change_pending` | メールアドレスの変更が途中です。続けるか、やめるかを選んでください。 |
| `txt.account.delete` | アカウントを削除 |
| `txt.block.block` | ブロック |
| `txt.block.unblock` | 解除 |
| `txt.block.confirm` | このユーザーをブロックしますか？ |
| `txt.block.unblock_confirm` | ブロックを解除しますか？ |
| `txt.block.note` | ブロックすると、お互いのチャット・入街の行・PINが表示されなくなります。街の人数や匿名の気配は変わりません。 |
| `txt.block.search_placeholder` | ブロックするユーザー名を入力 |
| `txt.block.not_found` | この名前のユーザーは見つかりませんでした |
| `txt.block.list_empty` | ブロックしている人はいません |
| `txt.report.report` | 通報 |
| `txt.report.title` | 通報する理由 |
| `txt.report.reason_spam` | スパム |
| `txt.report.reason_harassment` | 嫌がらせ |
| `txt.report.reason_other` | その他 |
| `txt.report.description_placeholder` | 説明（任意） |
| `txt.report.privacy_note` | 通報者の情報は相手に公開されません。 |
| `txt.report.target_avatar` | 通報するプロフィール画像 |
| `txt.report.target_street_icon` | 通報する街のアイコン |
| `txt.report.send` | 運営へ送信 |
| `txt.report.sent` | 通報を受け付けました。 |
| `txt.report.failed` | 送信できませんでした。通信を確認して、もう一度お試しください。 |
| `txt.person.gone` | このユーザーは表示できません。 |

### 4-9. 招待

| キー | 文 |
| --- | --- |
| `txt.invite.expires_format` | 期限 （年-月-日） |
| `txt.invite.remaining_format` | 残り（数）招待 |
| `txt.invite.issue` | 招待QRを発行 |
| `txt.invite.reissue` | 招待を再発行 |
| `txt.invite.limit` | 招待は（日数）日間に（数）件までです。 |
| `txt.invite.paused` | 今は招待を発行できません。 |
| `txt.invite.state_usable` / `state_expired` / `state_used` / `state_revoked` | 未使用 / 期限切れ / 登録済み / 削除済み |
| `txt.invite.revoke` | 削除 |
| `txt.invite.revoke_confirm` | 招待を削除しますか？このQRは使用できなくなります。 |
| `txt.invite.history_empty` | まだ招待していません |

### 4-10. 運営

運営の画面の文は、オーナーだけが見る。画面に項目キーの名前をそのまま出さない。すべてこの表の文を出す（2026-12-04、オーナーの決定で、Claude Code が案を書いた）。

| キー | 文 |
| --- | --- |
| `txt.op.home_members` | 参加者・招待枠・利用停止 |
| `txt.op.home_reports` | 通報対応 |
| `txt.op.home_stickers` | ステッカー管理 |
| `txt.op.home_title` | 運営 |
| `txt.op.home_invites` | 招待の一覧 |
| `txt.op.home_policy` | 規約の版 |
| `txt.op.home_filter` | 禁止語 |
| `txt.op.members_title` | 参加者 |
| `txt.op.members_search` | 名前で探す |
| `txt.op.member_status_active` / `_suspended` / `_restricted` | 利用中 / 停止中 / 制限中 |
| `txt.op.member_restricted_until_format` | （日時）まで制限 |
| `txt.op.member_invites_format` | 招待の上限（数）件 |
| `txt.op.member_invites_paused` | 招待を止めている |
| `txt.op.suspend` / `txt.op.unsuspend` | 利用を停止 / 停止を解除 |
| `txt.op.restrict` / `txt.op.unrestrict` | 制限する / 制限を解除 |
| `txt.op.restrict_until` | 制限の終わり |
| `txt.op.invite_limit` | 招待の上限の数 |
| `txt.op.invite_pause` | 招待を止める |
| `txt.op.reports_title` | 通報 |
| `txt.op.reports_open` / `txt.op.reports_closed` | 未対応 / 対応済み |
| `txt.op.report_kind_message` / `_pin` / `_avatar` / `_street_icon` | 投稿 / PIN / プロフィール画像 / 街のアイコン |
| `txt.op.report_reporter` / `txt.op.report_target` | 通報した人 / 対象の人 |
| `txt.op.report_evidence` | 通報された内容 |
| `txt.op.delete_message` / `txt.op.delete_pin` / `txt.op.hide_image` | 投稿を消す / PIN を消す / 画像を非公開にする |
| `txt.op.resolve_handled` / `txt.op.resolve_no_action` | 対応して完了 / 対応せず完了 |
| `txt.op.invites_title` | 招待 |
| `txt.op.invite_state_usable` / `_used` / `_expired` / `_revoked` | 未使用 / 登録済み / 期限切れ / 無効 |
| `txt.op.invite_disable` | 無効にする |
| `txt.op.stickers_title` | ステッカー |
| `txt.op.sticker_state_registered` / `_verified_locked` / `_installed` / `_published` / `_suspended` / `_replaced` | 登録 / 照合済み / 設置済み / 公開中 / 停止 / 交換済み |
| `txt.op.sticker_create` | ステッカーを登録 |
| `txt.op.area_section` | 街の範囲 |
| `txt.op.area_select_note` | 範囲に入れるステッカーを選ぶ（設置済み・公開中だけ） |
| `txt.op.area_preview` / `txt.op.area_publish` | 範囲を確かめる / 範囲を公開 |
| `txt.op.area_current` / `txt.op.area_next` | 今の範囲 / 公開したあとの範囲 |
| `txt.op.sticker_new_title` | 新しいステッカー |
| `txt.op.sticker_name` | 名前 |
| `txt.op.sticker_place` | 場所を選ぶ |
| `txt.op.sticker_register` | 登録する |
| `txt.op.place_done` | この場所にする |
| `txt.op.sticker_write` | 書き込み・照合・ロック |
| `txt.op.sticker_installed` | 貼ったことを確かめた |
| `txt.op.sticker_move` / `txt.op.sticker_replace` / `txt.op.sticker_suspend` | 移設する / 交換する / 停止する |
| `txt.op.filter_title` | 禁止語 |
| `txt.op.filter_add` | 語を足す |
| `txt.op.filter_save` | 保存 |
| `txt.op.policy_title` | 規約の版 |
| `txt.op.policy_current` | 今の版 |
| `txt.op.policy_new_version` | 新しい版 |
| `txt.op.policy_raise` | 版を上げる |
| `txt.op.suspend_confirm` | 利用を停止しますか？ |
| `txt.op.unsuspend_confirm` | 利用停止を解除しますか？ |
| `txt.op.sticker_suspend_confirm` | このステッカーを停止しますか？ |
| `txt.op.sticker_delete` | 削除する |
| `txt.op.sticker_delete_confirm` | このステッカーを削除しますか？元に戻せません。 |
| `txt.op.sticker_replace_confirm` | 交換用ステッカーを準備しますか？ |
| `txt.op.area_publish_confirm` | この範囲を公開しますか？ |
| `txt.op.write_guide` | ステッカーにiPhoneの上部を近づけてください（書き込み・照合・ロック） |
| `txt.op.write_done` | 書き込み・照合・ロックが完了しました |
| `txt.op.write_mismatch` | 読み直した内容が違います。もう一度書き込んでください。 |
| `txt.op.write_locked` | このステッカーは書き込めません。新しいステッカーを使ってください。 |
| `txt.op.policy_raise_confirm` | 規約の版を上げますか？会員は、同意し直すまで使えなくなります。 |

### 4-11. Info.plist の使い道の説明

| キー | 文 |
| --- | --- |
| `txt.plist.location_when_in_use` | 街に入っている間、あなたが街の中にいるかを確かめ、名前のない気配を地図に出すために使います。正確な位置はサーバーに送りません。 |
| `txt.plist.camera` | 招待QRを読み取るために使います。 |
| `txt.plist.photo_library` | プロフィール写真と街のアイコンの画像を選ぶために使います。 |
| `txt.plist.nfc` | 街に貼られた電信出口のステッカーを読むために使います。 |

---

## 5. 項目のつながる先（§1・§3 の「元」の列が空・短い項目）

§1・§3 の項目表で「元」の列が空の項目と、「元」の列が短く書かれていて、どの操作のどの項目かが決まらない項目について、その項目が、契約（4）・端末の手順（6）・数の決まり（3）のどこにつながるかを書く（2026-12-01、オーナーの依頼で、Claude Code が足した。画面と中身をつなぐ図 `design/interface/` の元）。**ここに書いた項目は、ここを使う**（「元」の列の短い書き方を、ここで詳しく書いたもの）。

書き方：

| 形 | 意味 |
| --- | --- |
| `→ 画面 <画面>` | 押すと、その画面に移る |
| `→ <操作>` | 押すと、その操作を呼ぶ（受付の操作は「（受付）」） |
| `→ <操作>.<入力>` | その操作の入力の1つを決める（`= 値` は、選んだときに入る値） |
| `← <操作>.<出力>` | その操作の出力を出す |
| `← <操作> の誤り <語>` | その誤りの語を受けたときの状態 |
| `← <操作> を送っている間` | その操作の答えを待っている間の状態 |
| `← 3 の …`・`← 6 …` | 数の決まり・端末の手順・状態の名前から決まる |
| `端末だけ（…）` | iPhone の中だけでする（カメラ、写真を選ぶ、など）。契約にはつながらない |
| `画面だけ` | 題・説明の文・閉じる・戻る、など。契約にも端末の手順にもつながらない |

| キー | つながる先 |
| --- | --- |
| `cmp.person_chip.st.withdrawn` | ← 4 の 0-2（`person.id`・name が null） |
| `cmp.avatar_stack.more` | ← `pin_get.arrived`、← `pin_list.pins.arrived`（表示しきれない人数） |
| `cmp.toast` | ← 6 の状態の名前、← 地図の toast（5 §4-5）、← 通信できない（6 §12）、← 「PIN が変わった」の toast（6 §10） |
| `cmp.confirm_dialog` | 画面だけ |
| `cmp.tab_bar` | → 画面 `home`、→ 画面 `map`、→ 画面 `inbox`、→ 画面 `settings` |
| `cmp.presence_group.label` | ← `presence_get.groups.members`（人数） |
| `cmp.presence_group.icons` | ← `presence_get.groups.members.icon_path`、← `presence_get.groups.members.icon_version` |
| `cmp.presence_group.opacity` | ← `presence_get.groups.members.expires_at`、← 3 の 1-4（濃さ） |
| `cmp.toast.act.retry` | → `pin_list`（Home の取り直し） |
| `launch.st.playing` | 画面だけ |
| `launch.st.done` | 画面だけ |
| `welcome.title` | 画面だけ |
| `welcome.act.create` | → 画面 `auth_email`（作成） |
| `welcome.act.login` | → 画面 `auth_email`（ログイン） |
| `welcome.act.review_entry` | → 画面 `review_login` |
| `welcome.note` | 画面だけ |
| `welcome_done.message` | 画面だけ |
| `welcome_done.countdown` | ← 3 の 1-1（Home へ自動で移るまでの秒数） |
| `welcome_done.act.go_home` | → 画面 `home` |
| `auth_email.title` | 画面だけ |
| `auth_email.act.email` | → Auth `otp`（コードを送る）の `email` |
| `auth_email.st.sending` | ← Auth `otp` を送っている間 |
| `auth_email.error` | ← Auth `otp` の誤り（5 §4-3 の Auth の失敗の振り分け）、← 通信できない（6 §12） |
| `auth_email.act.back` | → 画面 `welcome` |
| `auth_code.sent` | ← 3 の 1-1（コードの桁数） |
| `auth_code.act.code` | → Auth `verify`（コードで入る）の `token`、← 3 の 1-1（コードの桁数） |
| `auth_code.st.registered_notice` | ← `account_access.status`（作成を選び、認証後に登録済みと判明したとき） |
| `auth_code.error` | ← Auth `verify`・`otp` の誤り（5 §4-3 の Auth の失敗の振り分け）、← 通信できない（6 §12） |
| `auth_code.act.change_email` | → 画面 `auth_email` |
| `auth_code.st.verified` | ← Auth `verify` が通ったとき |
| `review_login.note` | 画面だけ |
| `consent.title` | 画面だけ |
| `consent.age.act.under13` | 画面だけ |
| `consent.age.act.13_17` | → `consent_accept.age_band` = 13_17 |
| `consent.age.act.18_plus` | → `consent_accept.age_band` = 18_plus |
| `consent.age.st.under13` | 画面だけ |
| `consent.guardian.act.check` | → `consent_accept.guardian_declared` |
| `consent.age_private` | 画面だけ |
| `consent.meetup_notice` | 画面だけ |
| `consent.act.agree_switch` | → `consent_accept.terms_accepted` |
| `consent.st.saving` | ← `consent_accept` を送っている間 |
| `withdraw.title` | 画面だけ |
| `withdraw.detail` | 画面だけ |
| `withdraw.st.working` | ← `withdraw_prepare`・`withdraw_confirm` を送っている間 |
| `invite_scan.title` | 画面だけ |
| `invite_scan.act.open_camera` | 画面だけ |
| `invite_scan.guide` | 画面だけ |
| `invite_scan.camera` | 端末だけ（カメラで招待QR を読む。2 の 4-2）→ `invite_accept.code` |
| `invite_scan.st.camera_denied` | 端末だけ（カメラの許可がない） |
| `invite_scan.st.not_invite` | ← 4 の 0-2（招待QR の中身の形に合わない） |
| `invite_scan.act.logout` | → ログアウト（6 §1） |
| `invite_checking.st.accepted` | ← `invite_accept.accepted` |
| `invite_checking.st.failed` | ← `invite_accept` の誤り `invalid_input` |
| `invite_checking.act.rescan` | → 画面 `invite_scan` |
| `setup_name.act.name` | → `profile_save.name` |
| `setup_name.title` | 画面だけ |
| `setup_avatar.title` | 画面だけ |
| `setup_icon.title` | 画面だけ |
| `setup_name.st.taken` | ← `profile_save` の誤り `name_taken` |
| `setup_name.st.invalid` | ← `profile_save` の誤り `invalid_input`、← 3 の 1-1（名前の文字数） |
| `setup_name.act.logout` | → ログアウト（6 §1） |
| `setup_name.act.withdraw` | → 画面 `withdraw` |
| `setup_avatar.preview` | 端末だけ（選んで切り抜いた写真。送る前） |
| `setup_avatar.note` | 画面だけ |
| `setup_avatar.act.pick` | 端末だけ（カメラロールから写真を選ぶ。2 の 1-5） |
| `setup_avatar.act.crop` | 端末だけ（正方形に切り抜く。2 の 1-5、3 の 1-1） |
| `setup_avatar.st.uploading` | ← Storage へ送っている間（4 §11）、`profile_avatar_set` を送っている間 |
| `setup_avatar.st.failed` | ← Storage へ送れなかった（4 §11）、`profile_avatar_set` の誤りの語 |
| `setup_avatar.act.logout` | → ログアウト（6 §1） |
| `setup_avatar.act.withdraw` | → 画面 `withdraw` |
| `setup_icon.note` | 画面だけ |
| `setup_icon.st.uploading` | ← `street_icon_prepare`・Storage（4 §11）・`street_icon_publish` を送っている間 |
| `setup_icon.st.failed` | ← Storage へ送れなかった（4 §11）、`street_icon_publish` の誤りの語 |
| `setup_icon.act.logout` | → ログアウト（6 §1） |
| `setup_icon.act.withdraw` | → 画面 `withdraw` |
| `blocked_access.st.withdrawn` | ← `account_access.status`（withdrawn） |
| `blocked_access.act.logout` | → ログアウト（6 §1） |
| `blocked_access.act.withdraw` | → 画面 `withdraw` |
| `home.logo` | 画面だけ |
| `home.ghost_toggle` | ← ゴーストの選び（6 §6-1）、← 6 の状態の名前、→ ゴーストの切り替え（6 §6-1） |
| `home.act.create_pin` | → 画面 `map`、→ 画面 `pin_edit` |
| `home.act.refresh` | → `pin_list`、→ `invite_list`（Home の取り直し） |
| `home.section.mine` | 画面だけ |
| `home.section.recruiting` | 画面だけ |
| `home.section.plain` | 画面だけ |
| `home.section.joined` | 画面だけ |
| `home.section.mine.st.empty` | ← `pin_list.pins`（`my_state` = host の項目が0件） |
| `home.section.recruiting.st.empty` | ← `pin_list.pins`（`my_state` = none かつ recruiting = true の項目が0件） |
| `home.section.plain.st.empty` | ← `pin_list.pins`（`my_state` ≠ host かつ recruiting = false の項目が0件） |
| `home.section.joined.st.empty` | ← `pin_list.pins`（`my_state` = planned または arrived の項目が0件） |
| `home.pins.row.act.locate` | → 画面 `map`（選んだ PIN の place へ） |
| `home.pins.row.act.open` | → 画面 `map`（選んだ PIN の place へ）、→ 画面 `pin` |
| `home.invite_banner.act.open` | → 画面 `invite` |
| `home.st.empty` | ← `pin_list.pins`（0件） |
| `map.street_count.st.unknown` | ← `presence_get.count`（取得できないとき） |
| `map.ghost_toggle` | ← ゴーストの選び（6 §6-1）、← 6 の状態の名前、→ ゴーストの切り替え（6 §6-1） |
| `map.act.create_pin` | → 画面 `pin_edit` |
| `map.act.locate_me.st.failed` | ← 現在地に戻るの時間切れ（6 §8） |
| `map.toast` | ← 6 の状態の名前、← 地図の toast（5 §4-5）、← 通信できない（6 §12）、← 「PIN が変わった」の toast（6 §10）、← 現在地に戻るの結果（6 §8） |
| `map.logo` | 画面だけ |
| `map.st.chat_expanded` | 画面だけ |
| `map.st.keyboard` | 画面だけ |
| `map.chat.title` | 画面だけ |
| `map.chat.act.jump_latest` | 画面だけ |
| `map.chat.st.empty` | ← `chat_list.messages`（0件） |
| `map.chat.act.input` | → `chat_send.body` |
| `map.chat.mention_selected` | → `chat_send.mentions`、← `member_search.people` |
| `map.chat.st.sending` | ← `chat_send`（受付）を送っている間 |
| `map.chat.st.send_failed` | ← 通信できない（6 §12）、← 通信できない（6 §12） |
| `map.chat.st.restricted` | ← `chat_send` の誤り `posting_restricted`、← `account_access.restricted_until` |
| `map.chat.st.mention_limit` | ← 3 の 1-6（メンション人数の上限） |
| `entry.act.close` | 画面だけ |
| `entry.st.reading` | ← NFC を読んでいる間（6 §9-1）、`checkin_prepare`・`checkin_commit` を送っている間（6 §4） |
| `entry.st.success` | ← 入街が受け付けられた（6 §4） |
| `pin.counts` | ← `pin_get.counts.arrived`、← `pin_get.capacity` |
| `pin.act.main.st.join` | ← `pin_get.my_state`（none）、← `pin_get.recruiting`、→ `pin_attend.action` = join、→ `pin_attend`（受付） |
| `pin.act.main.st.full` | ← `pin_get.capacity`、← `pin_get.counts`（ホストを含む参加人数で判定）、← `pin_attend` の誤り full |
| `pin.act.main.st.arrive` | ← `pin_get.my_state`（planned）、→ `pin_attend.action` = arrive、→ `pin_attend`（受付） |
| `pin.act.cancel` | → `pin_attend.action` = cancel、→ `pin_attend`（受付） |
| `pin.act.main.st.leave` | ← `pin_get.my_state`（arrived）、→ `pin_attend.action` = leave、→ `pin_attend`（受付） |
| `pin.act.main.st.none` | ← `pin_get.recruiting`（false）、← `pin_get.my_state`（host 以外） |
| `pin.act.main.st.working` | ← `pin_attend`（受付）を送っている間 |
| `pin.act.more` | → 画面 `report`、→ `block_set`（ブロックの確認後） |
| `pin.act.close` | 画面だけ |
| `pin.act.expand` | 画面だけ |
| `pin.st.expanded` | 画面だけ |
| `pin.st.gone` | ← `pin_get` の誤り `not_found`、← `pin_attend` の誤り `not_found` |
| `pin.st.error` | ← `pin_get`・`pin_attend` の誤りの語（4 の 0-3）、← 通信できない（6 §12） |
| `pin_joined.title` | ← `pin_attend.my_state`（join 成功後） |
| `pin_joined.message` | ← `pin_attend.my_state`（join 成功後） |
| `pin_joined.check` | ← `pin_attend.my_state`（join 成功後） |
| `pin_joined.act.close` | → 画面 `pin` |
| `map.st.presence_expanded` | 画面だけ |
| `map.presence_icons.row` | ← `presence_get.groups.members.icon_path`、← `presence_get.groups.members.icon_version` |
| `map.presence_icons.row.act.report` | → 画面 `report`、→ `report_create.target_kind` = `street_icon`、→ `report_create.target_id`（`icon_id`）、→ `report_create.version`（`presence_get.groups.members.icon_version`） |
| `pin_edit.title` | 画面だけ |
| `pin_edit.act.body` | → `pin_create.body`、→ `pin_edit.body` |
| `pin_edit.act.duration_switch` | → `pin_create.duration_min`、← 3 の 1-5（切の値・入れたときの初期値） |
| `pin_edit.act.duration_minus` | → `pin_create.duration_min`、← 3 の 1-5（表示時間の選択肢） |
| `pin_edit.act.duration_plus` | → `pin_create.duration_min`、← 3 の 1-5（表示時間の選択肢） |
| `pin_edit.duration_value` | → `pin_create.duration_min`、← 3 の 1-5（選んだ表示時間） |
| `pin_edit.duration_fixed` | 画面だけ |
| `pin_edit.act.recruit_switch` | → `pin_create.recruiting`、→ `pin_edit.recruiting` |
| `pin_edit.act.capacity_switch` | → `pin_create.capacity`、→ `pin_edit.capacity`、← 3 の 1-5（定員なし・初期値） |
| `pin_edit.act.capacity_minus` | → `pin_create.capacity`、→ `pin_edit.capacity`、← 3 の 1-5（定員の範囲） |
| `pin_edit.act.capacity_plus` | → `pin_create.capacity`、→ `pin_edit.capacity`、← 3 の 1-5（定員の範囲） |
| `pin_edit.capacity_value` | → `pin_create.capacity`、→ `pin_edit.capacity` |
| `pin_edit.act.place` | → 画面 `pin_place` |
| `pin_edit.act.close` | 画面だけ |
| `pin_edit.preview` | 画面だけ |
| `pin_edit.act.expand` | 画面だけ |
| `pin_edit.act.duration_expand` | 画面だけ |
| `pin_edit.act.capacity_expand` | 画面だけ |
| `pin_edit.st.expanded` | 画面だけ |
| `pin_edit.limits_note` | ← 3 の 1-5（1日の作成数・同時の数・募集の数） |
| `pin_edit.st.saving` | ← `pin_create`・`pin_edit`（受付）を送っている間 |
| `pin_edit.st.restricted` | ← `pin_create` の誤り `posting_restricted`、← `pin_edit` の誤り `posting_restricted`、← `account_access.restricted_until` |
| `pin_edit.st.offline` | ← 通信できない（6 §12）、← 通信できない（6 §12） |
| `pin_edit.st.daily_limit` | ← `pin_create` の誤り `daily_limit`、← 3 の 1-5（1日の作成数） |
| `pin_edit.st.active_limit` | ← `pin_create` の誤り `active_limit`、← 3 の 1-5（同時の数） |
| `pin_edit.st.recruit_limit` | ← `pin_create` の誤り `recruit_limit`、← `pin_edit` の誤り `recruit_limit` |
| `pin_edit.st.version_conflict` | ← `pin_edit` の誤り `version_conflict` |
| `pin_edit.st.invalid` | ← `pin_create` の誤り `invalid_input`、← `pin_edit` の誤り `invalid_input` |
| `pin_place.guide` | 画面だけ |
| `pin_place.st.outside` | ← `street_get.area`（選んだ場所が範囲外）、← 3 の 2-5（場所の条件） |
| `pin_place.act.done` | → `pin_create.place`、→ `pin_edit.place`、→ 画面 `pin_edit` |
| `inbox.title` | 画面だけ |
| `inbox.day_heading` | ← `notification_list.items.created_at` |
| `inbox.items.row.icon` | ← `notification_list.items.kind`、← `notification_list.items.actor` |
| `inbox.items.row.text` | ← `notification_list.items.kind`、← `notification_list.items.actor`、← `notification_list.items.pin_body` |
| `inbox.items.row.time` | ← `notification_list.items.created_at` |
| `inbox.items.row.act.open` | → 画面 `inbox_detail` |
| `inbox.st.empty` | ← `notification_list.items`（0件） |
| `inbox_detail.text` | ← `notification_list.items.kind`、← `notification_list.items.actor`、← `notification_list.items.pin_body` |
| `inbox_detail.pin_body` | ← `notification_list.items.pin_body`（null のとき削除済みの文） |
| `inbox_detail.act.open_target` | ← `notification_list.items.kind`、← `notification_list.items.pin_id`、← `notification_list.items.message_id`、→ 画面 `map`（PIN の place へ）、→ 画面 `pin`（PIN）、→ 画面 `map`（チャット） |
| `inbox_detail.act.back` | → 画面 `inbox` |
| `settings.act.profile` | → 画面 `profile_edit` |
| `settings.brand` | 画面だけ |
| `profile_edit.act.back` | → 画面 `settings` |
| `street_icon.act.back` | → 画面 `settings` |
| `invite.act.back` | → 画面 `settings`、→ 画面 `home` |
| `blocks.act.back` | → 画面 `settings` |
| `account.act.back` | → 画面 `settings` |
| `settings.act.street_icon` | → 画面 `street_icon` |
| `settings.act.invite` | → 画面 `invite` |
| `settings.act.blocks` | → 画面 `blocks` |
| `settings.act.account` | → 画面 `account` |
| `settings.act.terms` | ← `policy_get.terms_url`（外のページを開く） |
| `settings.act.privacy` | ← `policy_get.privacy_url`（外のページを開く） |
| `settings.act.support` | → サポートのページ `https://hello.dreamcloud.sh/support/` を開く（00-tech-baseline） |
| `profile_edit.avatar` | ← `profile_get.avatar_path`、← `profile_get.avatar_version` |
| `profile_edit.act.pick` | 端末だけ（写真を選んで正方形に切り抜く。2 の 1-5） |
| `profile_edit.act.name` | → `profile_save.name` |
| `profile_edit.act.save` | → `profile_save`、→ `profile_avatar_set`（写真を変更したときは Storage への送信後） |
| `profile_edit.st.saved` | ← `profile_save.name`、← `profile_avatar_set.avatar_path`（必要な保存がすべて成功したとき） |
| `profile_edit.st.taken` | ← `profile_save` の誤り `name_taken` |
| `profile_edit.st.invalid` | ← `profile_save` の誤り `invalid_input`、← 3 の 1-1（名前の文字数） |
| `profile_edit.st.upload_failed` | ← Storage へ送れなかった（4 §11）、`profile_avatar_set` の誤りの語 |
| `street_icon.mine` | ← `street_icon_get.contribution_path`、← `street_icon_get.contribution_version` |
| `street_icon.note` | 画面だけ |
| `street_icon.st.uploading` | ← `street_icon_prepare`・Storage（4 §11）・`street_icon_publish` を送っている間 |
| `street_icon.st.failed` | ← Storage へ送れなかった（4 §11）、`street_icon_publish` の誤りの語 |
| `invite.expires` | ← `invite_list.current.expires_at` |
| `invite.remaining` | ← `invite_list.remaining` |
| `invite.st.no_current` | ← `invite_list.current`（null） |
| `invite.act.issue` | → `invite_create`（受付） |
| `invite.st.limit` | ← `invite_create` の誤り `invite_limit`、← `invite_list.weekly_limit`、← 3 の 1-2（集計する日数） |
| `invite.st.paused` | ← `invite_list.paused`、← `invite_create` の誤り `invite_paused` |
| `blocks.note` | 画面だけ |
| `blocks.results.st.empty` | ← `member_search.people`（0件） |
| `blocks.list.st.empty` | ← `block_list.people`（0件） |
| `account.change.act.new_email` | → Auth `user`（メールアドレスの変更）の `email` |
| `account.change.act.code_current` | → Auth `verify`（`email_change`）の `token`（今のメールアドレスのコード） |
| `account.change.act.code_new` | → Auth `verify`（`email_change`）の `token`（新しいメールアドレスのコード） |
| `account.change.act.submit` | → Auth `user`（メールアドレスの変更）（新しいメールの入力後）、→ Auth `verify`（`email_change`）（各コードの入力後） |
| `account.change.act.cancel` | 画面だけ |
| `account.change.st.sent` | ← Auth `user`（メールアドレスの変更）が通った（4 §1） |
| `account.change.st.one_left` | ← Auth `verify`（`email_change`）で、片方のコードだけが通った（2 の 1-6） |
| `account.change.st.done` | ← Auth `verify`（`email_change`）で、両方のコードが通った（2 の 1-6） |
| `account.change.st.failed` | ← Auth `user`・`verify`（`email_change`）の誤り（4 §1、5 §4-3 の Auth の失敗の振り分け）、← 通信できない（6 §12） |
| `account.act.logout` | → ログアウト（6 §1） |
| `account.act.delete` | → 画面 `withdraw` |
| `person.act.report` | → 画面 `report`、→ `report_create.target_kind` = avatar、→ `report_create.target_id`（`profile_view.person.id`）、→ `report_create.version`（`profile_view.person.avatar_version`） |
| `person.st.gone` | ← `profile_view` の誤り `not_found` |
| `report.title` | 画面だけ |
| `report.target` | ← `chat_list.messages.body`（投稿）、← `pin_get.body`（PIN）、← `profile_view.person.avatar_path`（プロフィール写真）、← `presence_get.groups.members.icon_path`（街のアイコン） |
| `report.act.target_image` | → `report_create.target_kind`（avatar または `street_icon`）、→ `report_create.target_id`、→ `report_create.version` |
| `report.act.reason.spam` | → `report_create.reason` = spam |
| `report.act.reason.harassment` | → `report_create.reason` = harassment |
| `report.act.reason.other` | → `report_create.reason` = other |
| `report.act.description` | → `report_create.description`、← 3 の 1-8（説明の文字数） |
| `report.privacy_note` | 画面だけ |
| `report.st.sent` | ← `report_create.id`（受付成功時） |
| `report.st.failed` | ← `report_create` の誤りの語（4 の 0-3）、← 通信できない（6 §12） |
| `report.st.rate_limited` | ← `report_create` の誤り `rate_limited` |
| `op_home.act.members` | → 画面 `op_members` |
| `op_home.act.reports` | → 画面 `op_reports` |
| `op_home.act.invites` | → 画面 `op_invites` |
| `op_home.act.stickers` | → 画面 `op_stickers` |
| `op_home.act.policy` | → 画面 `op_policy` |
| `op_home.act.filter` | → 画面 `op_filter` |
| `op_place.act.done` | → `sticker_create.place`（新規）、→ `op_sticker_move.place`（移設）、→ 画面 `op_sticker_new`（新規）、→ 画面 `op_sticker`（移設） |
| `op_place.act.back` | → 画面 `op_sticker_new`（新規）、→ 画面 `op_sticker`（移設） |

## 6. Figma の対応

- Figma のファイル：オーナーの「電信出口」（ファイルキー `RPfItvzY0j8AO2Vg2IMdPa`）のページ「UI 案（Codex）」。原本のページ「(触るな)完成イメージ非コンポーネント化シリーズ」は、見た目の手本で、キーは付いていない。
- §0-2 の決まりで照らし合わせ、§1・§3 のキー（415）がすべて1回ずつあり、項目表にないキーのレイヤーがないことを確かめた（2026-12-04、`results/P-27a.md`）。
- 「仮 / …」の名前のフレームは、操作の途中の見た目の見本（確かめの dialog、メールアドレスの変更の段階、PIN の場所を選ぶ途中、PIN を直すときなど）。キーはない。
- `<画面> / st.error` のフレームは、§0-3 のどの画面にもある状態の見本。

### 6-1. 画面と、画面まるごとの状態

| 画面 | フレーム | 状態のフレーム |
| --- | --- | --- |
| `launch` | [launch](https://www.figma.com/design/RPfItvzY0j8AO2Vg2IMdPa/?node-id=15-908) | [st.playing](https://www.figma.com/design/RPfItvzY0j8AO2Vg2IMdPa/?node-id=16-896)、[st.done](https://www.figma.com/design/RPfItvzY0j8AO2Vg2IMdPa/?node-id=16-907)、[st.offline](https://www.figma.com/design/RPfItvzY0j8AO2Vg2IMdPa/?node-id=16-918) |
| `welcome` | [welcome](https://www.figma.com/design/RPfItvzY0j8AO2Vg2IMdPa/?node-id=15-925) |  |
| `welcome_done` | [welcome_done](https://www.figma.com/design/RPfItvzY0j8AO2Vg2IMdPa/?node-id=15-950) |  |
| `auth_email` | [auth_email](https://www.figma.com/design/RPfItvzY0j8AO2Vg2IMdPa/?node-id=15-974) | [st.sending](https://www.figma.com/design/RPfItvzY0j8AO2Vg2IMdPa/?node-id=16-931) |
| `auth_code` | [auth_code](https://www.figma.com/design/RPfItvzY0j8AO2Vg2IMdPa/?node-id=15-999) | [st.verifying](https://www.figma.com/design/RPfItvzY0j8AO2Vg2IMdPa/?node-id=16-950)、[st.registered_notice](https://www.figma.com/design/RPfItvzY0j8AO2Vg2IMdPa/?node-id=16-973) |
| `review_login` | [review_login](https://www.figma.com/design/RPfItvzY0j8AO2Vg2IMdPa/?node-id=15-1030) |  |
| `consent` | [consent](https://www.figma.com/design/RPfItvzY0j8AO2Vg2IMdPa/?node-id=17-896) | [st.saving](https://www.figma.com/design/RPfItvzY0j8AO2Vg2IMdPa/?node-id=248-21347) |
| `withdraw` | [withdraw](https://www.figma.com/design/RPfItvzY0j8AO2Vg2IMdPa/?node-id=17-948) | [st.working](https://www.figma.com/design/RPfItvzY0j8AO2Vg2IMdPa/?node-id=17-1063) |
| `invite_scan` | [invite_scan](https://www.figma.com/design/RPfItvzY0j8AO2Vg2IMdPa/?node-id=17-971) | [st.camera_denied](https://www.figma.com/design/RPfItvzY0j8AO2Vg2IMdPa/?node-id=17-1082)、[st.not_invite](https://www.figma.com/design/RPfItvzY0j8AO2Vg2IMdPa/?node-id=17-1104) |
| `invite_checking` | [invite_checking](https://www.figma.com/design/RPfItvzY0j8AO2Vg2IMdPa/?node-id=17-999) | [st.accepted](https://www.figma.com/design/RPfItvzY0j8AO2Vg2IMdPa/?node-id=17-1126)、[st.failed](https://www.figma.com/design/RPfItvzY0j8AO2Vg2IMdPa/?node-id=17-1141) |
| `setup_name` | [setup_name](https://www.figma.com/design/RPfItvzY0j8AO2Vg2IMdPa/?node-id=17-1156) | [st.taken](https://www.figma.com/design/RPfItvzY0j8AO2Vg2IMdPa/?node-id=17-1263)、[st.invalid](https://www.figma.com/design/RPfItvzY0j8AO2Vg2IMdPa/?node-id=17-1282) |
| `setup_avatar` | [setup_avatar](https://www.figma.com/design/RPfItvzY0j8AO2Vg2IMdPa/?node-id=17-1179) | [st.uploading](https://www.figma.com/design/RPfItvzY0j8AO2Vg2IMdPa/?node-id=17-1301)、[st.failed](https://www.figma.com/design/RPfItvzY0j8AO2Vg2IMdPa/?node-id=17-1328) |
| `setup_icon` | [setup_icon](https://www.figma.com/design/RPfItvzY0j8AO2Vg2IMdPa/?node-id=17-1212) | [st.uploading](https://www.figma.com/design/RPfItvzY0j8AO2Vg2IMdPa/?node-id=17-1355)、[st.failed](https://www.figma.com/design/RPfItvzY0j8AO2Vg2IMdPa/?node-id=17-1383) |
| `blocked_access` | [blocked_access](https://www.figma.com/design/RPfItvzY0j8AO2Vg2IMdPa/?node-id=17-1246) | [st.suspended](https://www.figma.com/design/RPfItvzY0j8AO2Vg2IMdPa/?node-id=17-1411)、[st.withdrawn](https://www.figma.com/design/RPfItvzY0j8AO2Vg2IMdPa/?node-id=17-1424) |
| `home` | [home](https://www.figma.com/design/RPfItvzY0j8AO2Vg2IMdPa/?node-id=18-896) | [st.empty](https://www.figma.com/design/RPfItvzY0j8AO2Vg2IMdPa/?node-id=18-982)、[st.error](https://www.figma.com/design/RPfItvzY0j8AO2Vg2IMdPa/?node-id=24-1435) |
| `map` | [map](https://www.figma.com/design/RPfItvzY0j8AO2Vg2IMdPa/?node-id=18-1073) | [st.not_joined](https://www.figma.com/design/RPfItvzY0j8AO2Vg2IMdPa/?node-id=18-1219)、[st.observing](https://www.figma.com/design/RPfItvzY0j8AO2Vg2IMdPa/?node-id=18-1269)、[st.ghost](https://www.figma.com/design/RPfItvzY0j8AO2Vg2IMdPa/?node-id=18-1319)、[st.other_device](https://www.figma.com/design/RPfItvzY0j8AO2Vg2IMdPa/?node-id=18-1369)、[st.offline](https://www.figma.com/design/RPfItvzY0j8AO2Vg2IMdPa/?node-id=18-1419)、[st.area_unpublished](https://www.figma.com/design/RPfItvzY0j8AO2Vg2IMdPa/?node-id=18-1509)、[st.chat_expanded](https://www.figma.com/design/RPfItvzY0j8AO2Vg2IMdPa/?node-id=23-1322)、[st.keyboard](https://www.figma.com/design/RPfItvzY0j8AO2Vg2IMdPa/?node-id=23-1411)、[st.presence_expanded](https://www.figma.com/design/RPfItvzY0j8AO2Vg2IMdPa/?node-id=193-21228) |
| `exit_dialog` | [exit_dialog](https://www.figma.com/design/RPfItvzY0j8AO2Vg2IMdPa/?node-id=18-1824) |  |
| `entry` | [entry](https://www.figma.com/design/RPfItvzY0j8AO2Vg2IMdPa/?node-id=179-26754) | [st.reading](https://www.figma.com/design/RPfItvzY0j8AO2Vg2IMdPa/?node-id=18-1846)、[st.success](https://www.figma.com/design/RPfItvzY0j8AO2Vg2IMdPa/?node-id=18-1871)、[st.nfc_failed](https://www.figma.com/design/RPfItvzY0j8AO2Vg2IMdPa/?node-id=18-1896)、[st.network_failed](https://www.figma.com/design/RPfItvzY0j8AO2Vg2IMdPa/?node-id=18-1921)、[st.location_denied](https://www.figma.com/design/RPfItvzY0j8AO2Vg2IMdPa/?node-id=18-1946)、[st.review](https://www.figma.com/design/RPfItvzY0j8AO2Vg2IMdPa/?node-id=18-1971) |
| `pin` | [pin](https://www.figma.com/design/RPfItvzY0j8AO2Vg2IMdPa/?node-id=20-1207) | [st.gone](https://www.figma.com/design/RPfItvzY0j8AO2Vg2IMdPa/?node-id=20-1334)、[st.error](https://www.figma.com/design/RPfItvzY0j8AO2Vg2IMdPa/?node-id=20-1368)、[st.expanded](https://www.figma.com/design/RPfItvzY0j8AO2Vg2IMdPa/?node-id=23-1529) |
| `pin_joined` | [pin_joined](https://www.figma.com/design/RPfItvzY0j8AO2Vg2IMdPa/?node-id=20-1275) | [st.unknown](https://www.figma.com/design/RPfItvzY0j8AO2Vg2IMdPa/?node-id=20-1414) |
| `pin_edit` | [pin_edit](https://www.figma.com/design/RPfItvzY0j8AO2Vg2IMdPa/?node-id=20-1461) | [st.area_unpublished](https://www.figma.com/design/RPfItvzY0j8AO2Vg2IMdPa/?node-id=20-1562)、[st.saving](https://www.figma.com/design/RPfItvzY0j8AO2Vg2IMdPa/?node-id=20-1617)、[st.restricted](https://www.figma.com/design/RPfItvzY0j8AO2Vg2IMdPa/?node-id=20-1672)、[st.offline](https://www.figma.com/design/RPfItvzY0j8AO2Vg2IMdPa/?node-id=20-1727)、[st.daily_limit](https://www.figma.com/design/RPfItvzY0j8AO2Vg2IMdPa/?node-id=20-1782)、[st.active_limit](https://www.figma.com/design/RPfItvzY0j8AO2Vg2IMdPa/?node-id=20-1837)、[st.recruit_limit](https://www.figma.com/design/RPfItvzY0j8AO2Vg2IMdPa/?node-id=20-1892)、[st.version_conflict](https://www.figma.com/design/RPfItvzY0j8AO2Vg2IMdPa/?node-id=20-1947)、[st.invalid](https://www.figma.com/design/RPfItvzY0j8AO2Vg2IMdPa/?node-id=20-2002)、[st.expanded](https://www.figma.com/design/RPfItvzY0j8AO2Vg2IMdPa/?node-id=23-1576) |
| `pin_place` | [pin_place](https://www.figma.com/design/RPfItvzY0j8AO2Vg2IMdPa/?node-id=20-1536) | [st.outside](https://www.figma.com/design/RPfItvzY0j8AO2Vg2IMdPa/?node-id=20-2057) |
| `inbox` | [inbox](https://www.figma.com/design/RPfItvzY0j8AO2Vg2IMdPa/?node-id=20-2073) | [st.empty](https://www.figma.com/design/RPfItvzY0j8AO2Vg2IMdPa/?node-id=20-2142)、[st.error](https://www.figma.com/design/RPfItvzY0j8AO2Vg2IMdPa/?node-id=24-1483) |
| `inbox_detail` | [inbox_detail](https://www.figma.com/design/RPfItvzY0j8AO2Vg2IMdPa/?node-id=20-2118) |  |
| `settings` | [settings](https://www.figma.com/design/RPfItvzY0j8AO2Vg2IMdPa/?node-id=20-2179) |  |
| `profile_edit` | [profile_edit](https://www.figma.com/design/RPfItvzY0j8AO2Vg2IMdPa/?node-id=20-2238) | [st.saved](https://www.figma.com/design/RPfItvzY0j8AO2Vg2IMdPa/?node-id=20-2300)、[st.taken](https://www.figma.com/design/RPfItvzY0j8AO2Vg2IMdPa/?node-id=20-2321)、[st.invalid](https://www.figma.com/design/RPfItvzY0j8AO2Vg2IMdPa/?node-id=20-2342)、[st.upload_failed](https://www.figma.com/design/RPfItvzY0j8AO2Vg2IMdPa/?node-id=20-2363) |
| `street_icon` | [street_icon](https://www.figma.com/design/RPfItvzY0j8AO2Vg2IMdPa/?node-id=20-2267) | [st.uploading](https://www.figma.com/design/RPfItvzY0j8AO2Vg2IMdPa/?node-id=20-2384)、[st.failed](https://www.figma.com/design/RPfItvzY0j8AO2Vg2IMdPa/?node-id=20-2411) |
| `invite` | [invite](https://www.figma.com/design/RPfItvzY0j8AO2Vg2IMdPa/?node-id=20-2438) | [st.no_current](https://www.figma.com/design/RPfItvzY0j8AO2Vg2IMdPa/?node-id=21-1294)、[st.limit](https://www.figma.com/design/RPfItvzY0j8AO2Vg2IMdPa/?node-id=21-1430)、[st.paused](https://www.figma.com/design/RPfItvzY0j8AO2Vg2IMdPa/?node-id=21-1566)、[st.error](https://www.figma.com/design/RPfItvzY0j8AO2Vg2IMdPa/?node-id=24-1511) |
| `blocks` | [blocks](https://www.figma.com/design/RPfItvzY0j8AO2Vg2IMdPa/?node-id=20-2586) | [st.error](https://www.figma.com/design/RPfItvzY0j8AO2Vg2IMdPa/?node-id=24-1651) |
| `account` | [account](https://www.figma.com/design/RPfItvzY0j8AO2Vg2IMdPa/?node-id=20-2625) |  |
| `person` | [person](https://www.figma.com/design/RPfItvzY0j8AO2Vg2IMdPa/?node-id=21-1734) | [st.gone](https://www.figma.com/design/RPfItvzY0j8AO2Vg2IMdPa/?node-id=21-1793) |
| `report` | [report](https://www.figma.com/design/RPfItvzY0j8AO2Vg2IMdPa/?node-id=21-1759) | [st.sent](https://www.figma.com/design/RPfItvzY0j8AO2Vg2IMdPa/?node-id=21-1812)、[st.failed](https://www.figma.com/design/RPfItvzY0j8AO2Vg2IMdPa/?node-id=21-1840)、[st.rate_limited](https://www.figma.com/design/RPfItvzY0j8AO2Vg2IMdPa/?node-id=21-1868) |
| `op_home` | [op_home](https://www.figma.com/design/RPfItvzY0j8AO2Vg2IMdPa/?node-id=21-1896) |  |
| `op_members` | [op_members](https://www.figma.com/design/RPfItvzY0j8AO2Vg2IMdPa/?node-id=21-1924) | [st.error](https://www.figma.com/design/RPfItvzY0j8AO2Vg2IMdPa/?node-id=24-1678) |
| `op_member` | [op_member](https://www.figma.com/design/RPfItvzY0j8AO2Vg2IMdPa/?node-id=21-1943) |  |
| `op_reports` | [op_reports](https://www.figma.com/design/RPfItvzY0j8AO2Vg2IMdPa/?node-id=21-1969) | [st.error](https://www.figma.com/design/RPfItvzY0j8AO2Vg2IMdPa/?node-id=24-1699) |
| `op_report` | [op_report](https://www.figma.com/design/RPfItvzY0j8AO2Vg2IMdPa/?node-id=21-1988) |  |
| `op_invites` | [op_invites](https://www.figma.com/design/RPfItvzY0j8AO2Vg2IMdPa/?node-id=21-2021) | [st.error](https://www.figma.com/design/RPfItvzY0j8AO2Vg2IMdPa/?node-id=24-1720) |
| `op_stickers` | [op_stickers](https://www.figma.com/design/RPfItvzY0j8AO2Vg2IMdPa/?node-id=21-2042) | [st.error](https://www.figma.com/design/RPfItvzY0j8AO2Vg2IMdPa/?node-id=24-1741) |
| `op_sticker_new` | [op_sticker_new](https://www.figma.com/design/RPfItvzY0j8AO2Vg2IMdPa/?node-id=21-2077) |  |
| `op_place` | [op_place](https://www.figma.com/design/RPfItvzY0j8AO2Vg2IMdPa/?node-id=21-2101) |  |
| `op_sticker` | [op_sticker](https://www.figma.com/design/RPfItvzY0j8AO2Vg2IMdPa/?node-id=21-2121) | [st.registered](https://www.figma.com/design/RPfItvzY0j8AO2Vg2IMdPa/?node-id=21-2157)、[st.verified_locked](https://www.figma.com/design/RPfItvzY0j8AO2Vg2IMdPa/?node-id=21-2181)、[st.installed](https://www.figma.com/design/RPfItvzY0j8AO2Vg2IMdPa/?node-id=21-2205)、[st.published](https://www.figma.com/design/RPfItvzY0j8AO2Vg2IMdPa/?node-id=21-2229)、[st.suspended](https://www.figma.com/design/RPfItvzY0j8AO2Vg2IMdPa/?node-id=21-2253)、[st.replaced](https://www.figma.com/design/RPfItvzY0j8AO2Vg2IMdPa/?node-id=21-2277) |
| `op_filter` | [op_filter](https://www.figma.com/design/RPfItvzY0j8AO2Vg2IMdPa/?node-id=21-2301) | [st.error](https://www.figma.com/design/RPfItvzY0j8AO2Vg2IMdPa/?node-id=24-1772) |
| `op_policy` | [op_policy](https://www.figma.com/design/RPfItvzY0j8AO2Vg2IMdPa/?node-id=21-2326) |  |

### 6-2. 部品の状態（コンポーネントのバリアント `state`）

| 状態のキー | バリアント |
| --- | --- |
| `cmp.person_chip.st.withdrawn` | [state=withdrawn](https://www.figma.com/design/RPfItvzY0j8AO2Vg2IMdPa/?node-id=14-901) |
| `cmp.ghost_toggle.st.public` | [state=public](https://www.figma.com/design/RPfItvzY0j8AO2Vg2IMdPa/?node-id=14-922) |
| `cmp.ghost_toggle.st.ghost` | [state=ghost](https://www.figma.com/design/RPfItvzY0j8AO2Vg2IMdPa/?node-id=14-925) |
| `cmp.ghost_toggle.st.switching` | [state=switching](https://www.figma.com/design/RPfItvzY0j8AO2Vg2IMdPa/?node-id=14-928) |
| `cmp.pin_marker.st.plain` | [state=plain](https://www.figma.com/design/RPfItvzY0j8AO2Vg2IMdPa/?node-id=14-950) |
| `cmp.pin_marker.st.recruiting` | [state=recruiting](https://www.figma.com/design/RPfItvzY0j8AO2Vg2IMdPa/?node-id=14-957) |
| `consent.age.st.under13` | [state=under13](https://www.figma.com/design/RPfItvzY0j8AO2Vg2IMdPa/?node-id=17-1060) |
| `home.section.mine.st.empty` | [state=empty](https://www.figma.com/design/RPfItvzY0j8AO2Vg2IMdPa/?node-id=18-1056) |
| `home.section.recruiting.st.empty` | [state=empty](https://www.figma.com/design/RPfItvzY0j8AO2Vg2IMdPa/?node-id=18-1059) |
| `home.section.plain.st.empty` | [state=empty](https://www.figma.com/design/RPfItvzY0j8AO2Vg2IMdPa/?node-id=18-1062) |
| `home.section.joined.st.empty` | [state=empty](https://www.figma.com/design/RPfItvzY0j8AO2Vg2IMdPa/?node-id=18-1065) |
| `map.street_count.st.unknown` | [state=unknown](https://www.figma.com/design/RPfItvzY0j8AO2Vg2IMdPa/?node-id=18-1559) |
| `map.act.entry_switch.st.off` | [state=off](https://www.figma.com/design/RPfItvzY0j8AO2Vg2IMdPa/?node-id=18-1562) |
| `map.act.entry_switch.st.on` | [state=on](https://www.figma.com/design/RPfItvzY0j8AO2Vg2IMdPa/?node-id=18-1564) |
| `map.act.entry_switch.st.working` | [state=working](https://www.figma.com/design/RPfItvzY0j8AO2Vg2IMdPa/?node-id=18-1566) |
| `map.act.locate_me.st.failed` | [state=failed](https://www.figma.com/design/RPfItvzY0j8AO2Vg2IMdPa/?node-id=18-1569) |
| `map.chat.messages.row.st.post` | [state=post](https://www.figma.com/design/RPfItvzY0j8AO2Vg2IMdPa/?node-id=18-1572) |
| `map.chat.messages.row.st.arrival` | [state=arrival](https://www.figma.com/design/RPfItvzY0j8AO2Vg2IMdPa/?node-id=18-1574) |
| `map.chat.messages.row.st.mine` | [state=mine](https://www.figma.com/design/RPfItvzY0j8AO2Vg2IMdPa/?node-id=18-1576) |
| `map.chat.st.empty` | [state=empty](https://www.figma.com/design/RPfItvzY0j8AO2Vg2IMdPa/?node-id=18-1579) |
| `map.chat.st.sending` | [state=sending](https://www.figma.com/design/RPfItvzY0j8AO2Vg2IMdPa/?node-id=18-1581) |
| `map.chat.st.send_failed` | [state=send_failed](https://www.figma.com/design/RPfItvzY0j8AO2Vg2IMdPa/?node-id=18-1583) |
| `map.chat.st.restricted` | [state=restricted](https://www.figma.com/design/RPfItvzY0j8AO2Vg2IMdPa/?node-id=18-1585) |
| `map.chat.st.mention_limit` | [state=mention_limit](https://www.figma.com/design/RPfItvzY0j8AO2Vg2IMdPa/?node-id=18-1587) |
| `pin.act.main.st.join` | [state=join](https://www.figma.com/design/RPfItvzY0j8AO2Vg2IMdPa/?node-id=20-1400) |
| `pin.act.main.st.full` | [state=full](https://www.figma.com/design/RPfItvzY0j8AO2Vg2IMdPa/?node-id=20-1402) |
| `pin.act.main.st.arrive` | [state=arrive](https://www.figma.com/design/RPfItvzY0j8AO2Vg2IMdPa/?node-id=20-1404) |
| `pin.act.main.st.leave` | [state=leave](https://www.figma.com/design/RPfItvzY0j8AO2Vg2IMdPa/?node-id=20-1406) |
| `pin.act.main.st.edit` | [state=edit](https://www.figma.com/design/RPfItvzY0j8AO2Vg2IMdPa/?node-id=20-1408) |
| `pin.act.main.st.none` | [state=none](https://www.figma.com/design/RPfItvzY0j8AO2Vg2IMdPa/?node-id=20-1410) |
| `pin.act.main.st.working` | [state=working](https://www.figma.com/design/RPfItvzY0j8AO2Vg2IMdPa/?node-id=20-1411) |
| `blocks.results.st.empty` | [state=empty](https://www.figma.com/design/RPfItvzY0j8AO2Vg2IMdPa/?node-id=21-1705) |
| `blocks.list.st.empty` | [state=empty](https://www.figma.com/design/RPfItvzY0j8AO2Vg2IMdPa/?node-id=21-1708) |
| `account.change.st.pending` | [state=pending](https://www.figma.com/design/RPfItvzY0j8AO2Vg2IMdPa/?node-id=21-1711) |
| `account.change.st.sent` | [state=sent](https://www.figma.com/design/RPfItvzY0j8AO2Vg2IMdPa/?node-id=21-1713) |
| `account.change.st.one_left` | [state=one_left](https://www.figma.com/design/RPfItvzY0j8AO2Vg2IMdPa/?node-id=21-1715) |
| `account.change.st.done` | [state=done](https://www.figma.com/design/RPfItvzY0j8AO2Vg2IMdPa/?node-id=21-1717) |
| `account.change.st.failed` | [state=failed](https://www.figma.com/design/RPfItvzY0j8AO2Vg2IMdPa/?node-id=21-1719) |

- 入街の sheet の状態（`entry.st.*`）は、6-1 のフレームと、部品「部品 / 入街sheet」のバリアントの両方にある（オーナーの決定 2026-12-08 で、アプリは入街の sheet を出さない。Figma の入街の sheet は使わない）。

### 6-3. 素材の置き場所

| 素材 | 置き場所 |
| --- | --- |
| 共通の部品（`cmp.*`） | 同じページの、名前が `cmp.` で始まるコンポーネント |
| タブのアイコン | [cmp.tab_bar](https://www.figma.com/design/RPfItvzY0j8AO2Vg2IMdPa/?node-id=70-4223)（見た目 × 選択） |
| アプリのロゴ | [部品 / Home / ロゴ](https://www.figma.com/design/RPfItvzY0j8AO2Vg2IMdPa/?node-id=70-4119) |
| 招待QR の中央のロゴ | [部品 / お知らせ設定 / 中央ロゴ付きQR](https://www.figma.com/design/RPfItvzY0j8AO2Vg2IMdPa/?node-id=110-10633) |
| 入街ステッカーポイント（地図のステッカーの印） | [入街ステッカーポイント](https://www.figma.com/design/RPfItvzY0j8AO2Vg2IMdPa/?node-id=179-27351)（オーナーの素材。地図の部品の中で使う） |
| 既定の街のアイコン | オーナーの灰色のアイコン（`icon-art-2`。City pool icon の見本と同じ素材を使う）を、背景 `#E3E3E3` の正方形に描く。縁は白のまま（オーナーの決定 2026-12-09） |
| 起動の演出 | まだない（オーナーの素材を待つ。それまでは仮の素材で作る） |
| 審査の見本の画像 | まだない（オーナーの素材を待つ。それまでは仮の素材で作る） |
