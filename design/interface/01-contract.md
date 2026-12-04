# 01-contract

凡例：→ 項目から呼ぶ・決める。← 項目へ出す・読む。四角は項目・条件、角丸は操作・型、二重枠は部品、六角形は画面。画面だけの項目には線を引かない。

自動生成：`python3 -B scripts/design/interface_map.py`。仕様は変更しない。

## spec/04 §0　共通の決まり

```mermaid
flowchart TB
  n_9dab48165c4660ff("command_prepare　操作の受付<br>呼べる人：利用中<br>入力：種類（kind）（受付の種類）<br>出力：{ID（id）, 受付の期限（accept_until）}<br>誤り：入力の形・値が違う（invalid_input）、回数の上限（3）（rate_limited）")
  n_ee6f657cacbc36d0("command_execute　操作を送る<br>呼べる人：利用中<br>入力：ID（id）、本文（body）（その種類の入力）<br>出力：その種類の出力<br>誤り：入街の試み・操作の受付の期限切れ、取り消し済み（attempt_expired）、同じ受付の ID で、違う中身を送った（body_mismatch）、ない、見えない（ブロックの関係・審査用の街の分け方で見えないものも、ここ）（not_found）")
  n_f935a46127259290("command_status　結果を確かめる<br>呼べる人：利用中<br>入力：ID（id）<br>出力：{完了済み（completed）, 結果（result）, 期限切れ（expired）, 取り消し済み（canceled）}<br>誤り：ない、見えない（ブロックの関係・審査用の街の分け方で見えないものも、ここ）（not_found）")
  n_7e107df10e9da4c3("command_cancel　取り消し<br>呼べる人：利用中<br>入力：ID（id）<br>出力：完了済みなら {完了済み（completed）: 真（true）, 結果（result）}、そうでなければ {完了済み（completed）: 偽（false）, 取り消し済み（canceled）: 真（true）}<br>誤り：ない、見えない（ブロックの関係・審査用の街の分け方で見えないものも、ここ）（not_found）")
  n_1784c31860410b80("person（出力の型）<br>{ID（id）, 名前（name）, プロフィール写真の場所（avatar_path）, プロフィール写真の版（avatar_version）}")
```

## spec/04 §2　時刻・アカウント・同意

```mermaid
flowchart TB
  n_336074805fc85398("time　サーバーの時刻を返す<br>呼べる人：ログイン<br>入力：なし<br>出力：{サーバーの時刻（server_time）}<br>誤り：共通の門のみ")
  n_bf11f9538355c1f8("account_access　アカウントの状態を取り直す<br>呼べる人：ログイン<br>入力：なし<br>出力：{アカウントの状態（status）, 投稿の制限の終わりの時刻（restricted_until）, 運営の印（operator）, 審査用のアカウント（review）, 今の版の規約に同意済みか（consented）, 運営が公開を止めた画像（hidden_images）}<br>誤り：共通の門のみ<br>追加の項目：setup_required のとき 足りないもの（missing）：[&quot;名前（name）&quot;, &quot;プロフィール写真（avatar）&quot;, &quot;街のアイコン（street_icon）&quot;] のうち足りないもの（この順）")
  n_138c8640f16d33da("policy_get　規約の版と URL を取る<br>呼べる人：ログイン<br>入力：なし<br>出力：{版（version）, 規約の URL（terms_url）, プライバシーの URL（privacy_url）}<br>誤り：共通の門のみ")
  n_302aafe48a54e984("consent_accept　同意する<br>呼べる人：ログイン（会員でなくてよい）<br>入力：年齢の区分（age_band）（13〜17歳（13_17）・18歳以上（18_plus））、保護者の同意（guardian_declared）（真偽。13〜17歳（13_17） のときだけ 真（true） でなければならない）、同意した版（policy_version）、規約への同意（terms_accepted）（真（true））<br>出力：{受け付けた（accepted）: 真（true）}<br>誤り：入力の形・値が違う（invalid_input）、ほかで変わった（PIN の版など）。最新を取り直す（version_conflict）")
  n_5d34d12b808f8783("consent_decline　ログインの情報と保存した同意を消す<br>呼べる人：ログイン。会員でない人だけ<br>入力：なし<br>出力：{消した（deleted）: 真（true）}<br>誤り：共通の門のみ")
  n_4f5431a23d14455a("invite_accept　招待を確かめる<br>呼べる人：ログイン（会員でない人）<br>入力：招待QR の中身（code）（招待招待QR（QR） の中身）<br>出力：{受け付けた（accepted）: 真（true）}<br>誤り：入力の形・値が違う（invalid_input）、会員でない・同意していない・利用停止・退会。理由は account_access で知る（membership_required）")
```

## spec/04 §3　プロフィール・街のアイコン

```mermaid
flowchart TB
  n_a70bdfc1044a3e2e("profile_get　プロフィール<br>呼べる人：初期設定<br>入力：なし<br>出力：{名前（name）, プロフィール写真の場所（avatar_path）, プロフィール写真の版（avatar_version）, 次に送る画像の場所（avatar_upload_path）}。次に送る画像の場所（avatar_upload_path） は次に送る画像の場所（§11）<br>誤り：共通の門のみ")
  n_e506a53cc9588abb("profile_save　名前を直す<br>呼べる人：初期設定<br>入力：名前（name）<br>出力：プロフィール（profile_get） と同じ<br>誤り：禁止語が入っている（3 の 1-8）。チャット・PIN・名前で返す（content_blocked）、入力の形・値が違う（invalid_input）、名前がほかの人と同じ（3 の 1-1）（name_taken）")
  n_9ccd66748eb3aa03("profile_avatar_set　プロフィール写真を直す<br>呼べる人：初期設定<br>入力：送った場所（path）（次に送る画像の場所（avatar_upload_path） に送った場所）<br>出力：プロフィール（profile_get） と同じ<br>誤り：入力の形・値が違う（invalid_input）、ほかで変わった（PIN の版など）。最新を取り直す（version_conflict）")
  n_e1026ec1bc02d817("profile_view　ほかの人のプロフィール<br>呼べる人：利用中<br>入力：ID（id）（ほかの人）<br>出力：{人の見え方（person）, 自分がブロックした人（blocked_by_me）}。今街にいるか、PIN（PIN） は返さない（2. 要件 8-3）<br>誤り：ない、見えない（ブロックの関係・審査用の街の分け方で見えないものも、ここ）（not_found）")
  n_0311c2bb7cc4b08d("street_icon_get　街のアイコン<br>呼べる人：初期設定<br>入力：なし（街は本人の街）<br>出力：{自分が出した画像の場所（contribution_path）, 自分が出した画像の版（contribution_version）, 今日の自分の街のアイコンの場所（today_path）, 今日の自分の街のアイコンの版（today_version）, 次の割り当ての時刻（next_shuffle_at）}<br>誤り：共通の門のみ")
  n_b6e606acd05b5c55("street_icon_prepare　画像の送り先<br>呼べる人：初期設定<br>入力：なし<br>出力：{ID（id）, 画像の送り先（upload_path）}。送れる時間は 3 の 1-1<br>誤り：共通の門のみ")
  n_1b27954f224f13aa("street_icon_publish　画像を公開する<br>呼べる人：初期設定<br>入力：ID（id）<br>出力：街のアイコン（street_icon_get） と同じ<br>誤り：入力の形・値が違う（invalid_input）、ない、見えない（ブロックの関係・審査用の街の分け方で見えないものも、ここ）（not_found）")
```

## spec/04 §4　街と入街

```mermaid
flowchart TB
  n_da5c8b5e236463f4("street_get　街の範囲を取る<br>呼べる人：利用中<br>入力：なし（本人の街）<br>出力：{ID（id）, 名前（name）, 範囲の版（area_version）, 街の範囲（area）: [{緯度（lat）, 経度（lon）}, …], ステッカー（stickers）: [{名前（name）, 緯度（lat）, 経度（lon）}], 入街の回数（my_visit_count）}<br>誤り：共通の門のみ")
  n_41529d05d19a9291("visit_get　今の滞在を取る<br>呼べる人：滞在の後始末<br>入力：なし<br>出力：{滞在（visit）, ゴーストの選び（ghost_preference）, モードの版（mode_version）}。滞在（visit） は滞在がなければ なし（null）、あれば：<br>誤り：共通の門のみ")
  n_e33a17bf85af98bf("checkin_prepare　入街の試みを受け付ける<br>呼べる人：利用中<br>入力：ステッカーの ID（sticker_id）<br>出力：{試みの ID（attempt_id）, 受付の期限（accept_until）, ステッカーの名前（sticker_name）}（ステッカーの名前（sticker_name） は入街の 画面（sheet） に出す）<br>誤り：街の範囲が公開されていない（area_unpublished）、ステッカーが公開中でない（削除されたものを含む）（inactive_sticker）、入力の形・値が違う（invalid_input）、回数の上限（3）（rate_limited）")
  n_ab8bacb169f70950("checkin_prepare_review　NFC を読んだことにする<br>呼べる人：利用中で、審査用のアカウントだけ<br>入力：なし<br>出力：入街の試みを受け付ける（checkin_prepare） と同じ（審査用の街の試み）<br>誤り：会員でない・同意していない・利用停止・退会。理由は account_access で知る（membership_required）")
  n_7220398ca657a991("checkin_commit　入街を確かめる<br>呼べる人：試みを作った本人の、同じセッションで、利用中<br>入力：試みの ID（attempt_id）<br>出力：{滞在（visit）, 新しく入ったか（entered）（新しく入ったか。滞在を続けたとき（3 の 2-3）は 偽（false））, 入街の回数（visit_count）}。もう成功した試みなら、同じ答えを返す（3 の 2-2）<br>誤り：入街の試み・操作の受付の期限切れ、取り消し済み（attempt_expired）、ステッカーが公開中でない（削除されたものを含む）（inactive_sticker）、会員でない・同意していない・利用停止・退会。理由は account_access で知る（membership_required）、ない、見えない（ブロックの関係・審査用の街の分け方で見えないものも、ここ）（not_found）、ほかで変わった（PIN の版など）。最新を取り直す（version_conflict）")
  n_81aa2fae7ed41403("checkin_cancel　入街の試みを取り消す<br>呼べる人：試みの本人の、同じセッション<br>入力：試みの ID（attempt_id）<br>出力：{取り消し済み（canceled）: 真（true）, 滞在（visit）}<br>誤り：共通の門のみ")
  n_3424ab5fc743140b("checkin_result　入街の試みの結果を確かめる<br>呼べる人：試みの本人の、同じセッション<br>入力：試みの ID（attempt_id）<br>出力：{状態（state）（受付中（pending）・成功（succeeded）・取り消し済み（canceled）・期限切れ（expired））, 滞在（visit）}<br>誤り：共通の門のみ")
  n_be5a42d80804b02c("visit_observe　位置の観測<br>呼べる人：滞在の本人の、更新する端末のセッション<br>入力：滞在の ID（visit_id）、番号（seq）（前に受け付けた番号より大きい整数）、範囲の版（area_version）、観測の時刻（observed_at）、精度（accuracy_m）（0以上の数）、判定（verdict）（中（inside）・外（outside））、モードの版（mode_version）、気配の点（point）（{平面の座標（x）, 平面の座標（y）}。通常で 中（inside） のときだけ。10m の格子の中心でなければ 入力の形・値が違う（invalid_input））<br>出力：{結果（result）（受け付けた（accepted）・番号が古い・重なった（ignored）・滞在が終わった（ended））, 滞在（visit）}。番号が古い・重なった（ignored） は、番号が古い・重なったとき<br>誤り：範囲の版が違う（area_changed）、滞在がない・終わった（inactive_visit）、入力の形・値が違う（invalid_input）、観測の時刻が範囲（3 の 1-4）の外、または前より古い（stale_observation）、ほかで変わった（PIN の版など）。最新を取り直す（version_conflict）、この端末は更新する端末でない（wrong_writer）")
  n_9ea372c016f35c4b("visit_end　滞在を終える<br>呼べる人：滞在の後始末で、滞在の本人の、更新する端末のセッション（ログアウトのときも）<br>入力：滞在の ID（visit_id）、理由（reason）（スイッチを切ったとき（manual）・ログアウト（logout）・外（outside）。外（outside） は、通信できない間に範囲の外と確定した退出を、あとから伝えるとき）<br>出力：{滞在が終わった（ended）: 真（true）, 滞在（visit）}。もう終わっていても {滞在が終わった（ended）: 真（true）}（再送）<br>誤り：入力の形・値が違う（invalid_input）、この端末は更新する端末でない（wrong_writer）")
  n_80191076a533f2ae("presence_mode_set　ゴーストの切り替え<br>呼べる人：利用中（滞在があれば、更新する端末のセッション）<br>入力：ゴースト（ghost）（真偽）、要求の ID（request_id）（ID の文字列（UUID））、モードの版（mode_version）。通常に戻すときで滞在があるときは、位置の観測（visit_observe） と同じ観測の一式（中（inside） で 気配の点（point） あり）も付ける<br>出力：{滞在（visit）, ゴーストの選び（ghost_preference）, モードの版（mode_version）}。同じ 要求の ID（request_id） の再送は、同じ答え<br>誤り：滞在がない・終わった（inactive_visit）、観測の時刻が範囲（3 の 1-4）の外、または前より古い（stale_observation）、ほかで変わった（PIN の版など）。最新を取り直す（version_conflict）、この端末は更新する端末でない（wrong_writer）")
  n_7b22d4cd04fc004c("visit（出力の型）<br>{ID（id）, 街の ID（street_id）, 状態（state）, 更新する端末か（is_writer）, 期限（expires_at）, 最後の番号（last_seq）, ゴースト（ghost）, レベル（level）, 入った時刻（entered_at）}")
```

## spec/04 §5　地図

```mermaid
flowchart TB
  n_1f77fcd1b31b936a("presence_get　気配を取る<br>呼べる人：利用中<br>入力：なし（本人の街）<br>出力：{街の人数（count）, 気配のまとまり（groups）: [{中心（center）: {緯度（lat）, 経度（lon）}, 人（members）: [{画像の ID（icon_id）, 街のアイコンの画像の場所（icon_path）, 街のアイコンの画像の版（icon_version）, 期限（expires_at）}]}]}<br>誤り：共通の門のみ")
```

## spec/04 §6　電信PIN

```mermaid
flowchart TB
  n_e6d262001f9890d4("pin_list　PIN の一覧<br>呼べる人：利用中<br>入力：なし（本人の街）<br>出力：{PIN の一覧（pins）: [PIN（pin）]}。出ている PIN（PIN） だけ。ブロックの関係にある人の PIN（PIN） は外す<br>誤り：共通の門のみ")
  n_dba88f8606b9d6d9("pin_get　PIN を取る<br>呼べる人：利用中<br>入力：ID（id）<br>出力：PIN（pin）<br>誤り：ない、見えない（ブロックの関係・審査用の街の分け方で見えないものも、ここ）（not_found）")
  n_a98de48587ab9a47("pin_create　PIN を作る（受付）<br>呼べる人：利用中<br>入力：本文（body）、表示時間を分で（duration_min）（3 の 1-5 の表示時間を分で）、場所（place）: {緯度（lat）, 経度（lon）}、募集モード（recruiting）、定員（capacity）（募集モード（recruiting） が 真（true） のときだけ。なし（null） は定員なし）<br>出力：PIN（pin）<br>誤り：PIN の同時の数（3 の 1-5）（active_limit）、禁止語が入っている（3 の 1-8）。チャット・PIN・名前で返す（content_blocked）、PIN の1日の数（3 の 1-5）（daily_limit）、入力の形・値が違う（invalid_input）、投稿の制限中（3 の §3）（posting_restricted）、募集モードは1つまで（3 の 1-5）（recruit_limit）")
  n_0c446de7c28ee8c2("pin_edit　PIN を直す（受付）<br>呼べる人：ホスト<br>入力：ID（id）、版（version）、変える項目（本文（body）、場所（place）、募集モード（recruiting）、定員（capacity））。編集の 画面（sheet） の「保存」は、変えた項目をすべて1回で送る<br>出力：PIN（pin）<br>誤り：禁止語が入っている（3 の 1-8）。チャット・PIN・名前で返す（content_blocked）、入力の形・値が違う（invalid_input）、ない、見えない（ブロックの関係・審査用の街の分け方で見えないものも、ここ）（not_found）、投稿の制限中（3 の §3）（posting_restricted）、募集モードは1つまで（3 の 1-5）（recruit_limit）、ほかで変わった（PIN の版など）。最新を取り直す（version_conflict）")
  n_0b17fafee29e7d17("pin_delete　PIN を消す（受付）<br>呼べる人：ホスト（制限中も消せる）<br>入力：ID（id）<br>出力：{消した（deleted）: 真（true）}。もう消えていても同じ。時間切れの自分の PIN（PIN） も消せる。持ち主を確かめられない ID（ID） は ない、見えない（ブロックの関係・審査用の街の分け方で見えないものも、ここ）（not_found）<br>誤り：ない、見えない（ブロックの関係・審査用の街の分け方で見えないものも、ここ）（not_found）")
  n_a3e5ba4e59a3df68("pin_attend　PIN に参加する（受付）<br>呼べる人：利用中（制限中もできる）<br>入力：ID（id）、操作（action）（参加する（join）・参加を取り消す（cancel）・現地につきました（arrive）・参加をやめる（leave））<br>出力：PIN（pin）。今の状態と同じになる操作の再送は、そのまま PIN（pin） を返す<br>誤り：満員（full）、入力の形・値が違う（invalid_input）、ない、見えない（ブロックの関係・審査用の街の分け方で見えないものも、ここ）（not_found）、募集モードでない（not_recruiting）、自分の PIN には参加できない（own_pin）")
  n_544d9fe04bf01419("pin（出力の型）<br>{ID（id）, 版（version）, ホスト（host）: {ID（id）, 名前（name）, プロフィール写真の場所（avatar_path）, プロフィール写真の版（avatar_version）}, 本文（body）, 場所（place）: {緯度（lat）, 経度（lon）}, 募集モード（recruiting）, 定員（capacity）, 人数（counts）: {現地（arrived）, 参加予定（planned）}, 現地（arrived）: {ID（id）, 名前（name）, プロフィール写真の場所（avatar_path）, プロフィール写真の版（avatar_version）}, 参加予定（planned）: {ID（id）, 名前（name）, プロフィール写真の場所（avatar_path）, プロフィール写真の版（avatar_version）}, 参加の状態（my_state）, 作った時刻（created_at）, 期限（expires_at）}")
```

## spec/04 §7　チャット

```mermaid
flowchart TB
  n_10b52a019c8ba09b("chat_list　前の投稿を読む<br>呼べる人：利用中<br>入力：前の投稿（before）（{作った時刻（created_at）, ID（id）}。省けば最新から）<br>出力：{投稿の一覧（messages）: [投稿（message）]（新しい順、最大50）, 続き（has_more）}<br>誤り：共通の門のみ")
  n_d46898e5cb34fff6("chat_send　チャットの投稿（受付）<br>呼べる人：利用中<br>入力：本文（body）、メンション（mentions）: [ID（id）]（本文の「@名前」に対応する人。重ならない）<br>出力：投稿（message）<br>誤り：禁止語が入っている（3 の 1-8）。チャット・PIN・名前で返す（content_blocked）、入力の形・値が違う（invalid_input）、投稿の制限中（3 の §3）（posting_restricted）、回数の上限（3）（rate_limited）")
  n_e6b91dccb5e16b15("chat_levels　レベルの出方を今に合わせる<br>呼べる人：利用中<br>入力：投稿の書いた人（author_ids）<br>出力：{レベル（levels）: [{ID（id）, その滞在に入った時刻（level_since）}]}（今の その滞在に入った時刻（level_since）。ブロックの関係にある人・見えない人は返さない）<br>誤り：共通の門のみ")
  n_4e4ff22f8075490f("chat_delete　自分の投稿を消す<br>呼べる人：書いた本人（制限中も）<br>入力：ID（id）<br>出力：{消した（deleted）: 真（true）}（もう消えていても）<br>誤り：ない、見えない（ブロックの関係・審査用の街の分け方で見えないものも、ここ）（not_found）")
  n_af033ede2a92326b("member_search　名前で探す<br>呼べる人：利用中<br>入力：探す名前（query）（先頭の @ と前後の空白を除いて0〜10文字）。0文字のときは、この街のチャットに消えていない投稿がある人を、最後に書いた時刻の新しい順に返す<br>出力：{人の見え方（people）: [人の見え方（person）]（最大20）}。名前の先頭が 探す名前（query） と「同じ」（3 の 1-1 の比べ方）人。自分、ブロックの関係にある人（ブロックの画面から呼ぶときは、自分がブロックした人を含める）、退会・利用停止の人、審査用の分け方で見えない人を外す<br>誤り：共通の門のみ<br>追加の項目：入力 どの画面から呼んだか（for）（メンション（mention）・ブロック（block））で、どの画面から呼んだかを示す。省いたら メンション（mention）。")
  n_3cb4c83c964aa0b6("message（出力の型）<br>{ID（id）, 種類（kind）, 書いた人（author）: {ID（id）, 名前（name）, プロフィール写真の場所（avatar_path）, プロフィール写真の版（avatar_version）}, その滞在に入った時刻（level_since）, 本文（body）, メンション（mentions）: {人の見え方（person）: {ID（id）, 名前（name）, プロフィール写真の場所（avatar_path）, プロフィール写真の版（avatar_version）}, 投稿のときの名前（name_at_send）}, 自分の投稿（mine）, 作った時刻（created_at）}")
```

## spec/04 §8　お知らせ

```mermaid
flowchart TB
  n_c4e940274722424c("notification_list　お知らせの一覧<br>呼べる人：利用中<br>入力：なし<br>出力：{お知らせの一覧（items）: [{ID（id）, 種類（kind）, 作った時刻（created_at）, PIN の ID（pin_id）, 今の PIN の本文（pin_body）（今の PIN（PIN） の本文。消えていれば なし（null））, 参加した人・メンションした人（actor）: 人の見え方（person）（参加した人・メンションした人。いなければ なし（null））, 元の投稿の ID（message_id）（元の投稿が消えていれば なし（null））}]}（新しい順）<br>誤り：共通の門のみ")
  n_9b76192a78b39db3("notification_ack　了解しました<br>呼べる人：受け取った本人<br>入力：ID（id）<br>出力：{了解しました（acked）: 真（true）}（もう消えていても。行がもうない ID（ID） も）。ほかの人の、今あるお知らせは ない、見えない（ブロックの関係・審査用の街の分け方で見えないものも、ここ）（not_found）（7 の §1-7）<br>誤り：ない、見えない（ブロックの関係・審査用の街の分け方で見えないものも、ここ）（not_found）")
```

## spec/04 §9　招待・ブロック・通報

```mermaid
flowchart TB
  n_e6497898c1841706("invite_list　招待の履歴<br>呼べる人：利用中<br>入力：なし<br>出力：{使える招待のうち最後に出したもの（current）: {ID（id）, 招待QR の中身（code）, 期限（expires_at）}（使える招待のうち、最後に出した・再発行した（中身を作った時刻の新しい）もの。なければ なし（null））, 残りの数（remaining）, 招待の1週間の数（weekly_limit）, 招待の発行を止めている（paused）, 招待の履歴（history）: [{ID（id）, 作った時刻（created_at）, 期限（expires_at）, 状態（state）（usable・期限切れ（expired）・used・消された（revoked））, 使った人（recipient）: 人の見え方（person）}]}<br>誤り：共通の門のみ")
  n_54ec269a0c6d5db3("invite_create　招待を出す・再発行する（受付）<br>呼べる人：利用中（制限中も）<br>入力：{}（新しく出す）か {ID（id）}（その招待を再発行する）<br>出力：{ID（id）, 招待QR の中身（code）, 期限（expires_at）}<br>誤り：招待の1週間の数（3 の 1-2）（invite_limit）、運営が招待の発行を止めている（invite_paused）、ない、見えない（ブロックの関係・審査用の街の分け方で見えないものも、ここ）（not_found）")
  n_b0576669d6d9e746("invite_revoke　招待を消す<br>呼べる人：出した本人<br>入力：ID（id）<br>出力：{消された（revoked）: 真（true）}<br>誤り：入力の形・値が違う（invalid_input）、ない、見えない（ブロックの関係・審査用の街の分け方で見えないものも、ここ）（not_found）")
  n_4973aa7538bcda20("block_list　ブロックの一覧<br>呼べる人：利用中<br>入力：なし<br>出力：{人の見え方（people）: [人の見え方（person）]}（自分がブロックした人。利用停止の人も、解除できるように出す）<br>誤り：共通の門のみ")
  n_248bb1bd1a0060a0("block_set　ブロック・解除<br>呼べる人：利用中<br>入力：ID（id）（相手）、ブロック（blocked）（真偽）<br>出力：{ブロック（blocked）}。同じ状態の再送もそのまま<br>誤り：入力の形・値が違う（invalid_input）、ない、見えない（ブロックの関係・審査用の街の分け方で見えないものも、ここ）（not_found）")
  n_34f1f567b1ae0ccc("report_create　通報する<br>呼べる人：利用中<br>入力：対象の種類（target_kind）（投稿（message）・PIN（pin）・プロフィール写真（avatar）・街のアイコン（street_icon））、対象の ID（target_id）（投稿・PIN（PIN） の ID（ID）。プロフィール写真（avatar） はその人の ID（ID）、街のアイコン（street_icon） は気配の 画像の ID（icon_id））、版（version）（画像のとき。見ていた版）、理由（reason）（スパム（spam）・嫌がらせ（harassment）・その他（other））、説明（description）（3 の 1-8）<br>出力：{ID（id）}。同じものを片付く前にもう一度通報したら、同じ ID（id）<br>誤り：入力の形・値が違う（invalid_input）、ない、見えない（ブロックの関係・審査用の街の分け方で見えないものも、ここ）（not_found）、回数の上限（3）（rate_limited）")
```

## spec/04 §10　退会

```mermaid
flowchart TB
  n_074760b4ef5414ea("withdraw_prepare　退会の確かめ<br>呼べる人：ログイン（同意待ち・利用停止でも）<br>入力：なし<br>出力：{退会の確かめ（ticket）, 期限（expires_at）}（10分）。もう一度呼ぶと、前の 退会の確かめ（ticket） は使えなくなり、新しいものになる<br>誤り：共通の門のみ")
  n_eb3ce66beb550fe7("withdraw_confirm　退会する<br>呼べる人：同じ人<br>入力：退会の確かめ（ticket）<br>出力：{退会（withdrawn）: 真（true）}<br>誤り：入街の試み・操作の受付の期限切れ、取り消し済み（attempt_expired）、ない、見えない（ブロックの関係・審査用の街の分け方で見えないものも、ここ）（not_found）")
```

## spec/04 §12　Push の登録

```mermaid
flowchart TB
  n_e3bc9928ebd6af9f("push_registration　Push の登録<br>呼べる人：登録（register） は利用中、消す（remove） はログイン（ログアウトの前に、どの状態でも消せるように）<br>入力：操作（action）（登録（register）・消す（remove））、登録（register） のとき 環境（environment）（開発（development）・本番（production））と コード・トークン（token）（16進の文字列）<br>出力：{登録（registered）}<br>誤り：入力の形・値が違う（invalid_input）")
```

## spec/04 §14　運営

```mermaid
flowchart TB
  n_6f2777982fc03c37("op_members　会員の一覧<br>呼べる人：運営<br>入力：探す名前（query）（名前、省略可）、続き（after）（{作った時刻（created_at）, ID（id）}、省略可。会員になった時刻の古い順）<br>出力：{人（members）: [{人の見え方（person）, アカウントの状態（status）, 投稿の制限の終わりの時刻（restricted_until）, 招待の1週間の数（weekly_limit）, 運営が招待の発行を止めている（invite_paused）, 作った時刻（created_at）}]（最大100）}<br>誤り：ない、見えない（ブロックの関係・審査用の街の分け方で見えないものも、ここ）（not_found）")
  n_379c2bde7dd81db2("op_member_suspend　利用停止と解除<br>呼べる人：運営<br>入力：ID（id）、停止（suspended）（真偽）<br>出力：{変わった（updated）: 真（true）}。自分は停止できない（入力の形・値が違う（invalid_input））。効果は 3 の 2-1<br>誤り：入力の形・値が違う（invalid_input）")
  n_ed710ab01e8c94e8("op_member_restrict　投稿の制限と解除<br>呼べる人：運営<br>入力：ID（id）、終わりの時刻（until）（時刻。なし（null） で解除）<br>出力：{変わった（updated）: 真（true）}<br>誤り：共通の門のみ")
  n_9fb76534578ca152("op_invite_policy　招待の上限・発行を止める・再開する<br>呼べる人：運営<br>入力：ID（id）、招待の1週間の数（weekly_limit）（3 の 1-2）、招待の発行を止めている（paused）<br>出力：{変わった（updated）: 真（true）}<br>誤り：共通の門のみ")
  n_1b588c5d6542e0ce("op_invites　すべての招待<br>呼べる人：運営<br>入力：前の投稿（before）（{作った時刻（created_at）, ID（id）}、省略可。出した時刻の新しい順）<br>出力：{招待（invites）: [{ID（id）, 出した人（issuer）: 人の見え方（person）, 使った人（recipient）: 人の見え方（person）, 状態（state）, 作った時刻（created_at）, 期限（expires_at）}]（新しい順、最大100）}<br>誤り：共通の門のみ")
  n_15dc22a9839c40ea("op_invite_disable　招待を無効にする<br>呼べる人：運営<br>入力：ID（id）<br>出力：{消された（revoked）: 真（true）}<br>誤り：入力の形・値が違う（invalid_input）")
  n_d4e5ef49542b6073("op_reports　通報の一覧<br>呼べる人：運営<br>入力：状態（state）（片付いていない（open）・片付いた（closed））、続き（after）（{作った時刻（created_at）, ID（id）}、省略可）<br>出力：{通報（reports）: [{ID（id）, 対象の種類（target_kind）, 対象の ID（target_id）, 理由（reason）, 説明（description）, 通報した人（reporter）: 人の見え方（person）, 通報された人（target_person）: 人の見え方（person）, 作った時刻（created_at）, 状態（state）}]（古い順、最大100）, 続き（has_more）}。続きは、最後の行の {作った時刻（created_at）, ID（id）} を 続き（after） に入れて取る<br>誤り：共通の門のみ")
  n_625285423f931177("op_report_get　通報されたもの<br>呼べる人：運営<br>入力：ID（id）<br>出力：上の1行に、投稿の本文・PIN の本文と場所・画像の場所と版（evidence）（投稿の本文・PIN（PIN） の本文と場所・通報されたときの画像の場所と版）を足したもの<br>誤り：共通の門のみ")
  n_9d33e213f5cc8469("op_report_resolve　対応済み・対応不要<br>呼べる人：運営<br>入力：ID（id）、対応済み・対応不要（resolution）（対応済み（handled）・対応不要（no_action））<br>出力：{対応した（resolved）: 真（true）}。対応済み（handled） で通報した人に知らせる（3 の 2-9）<br>誤り：共通の門のみ")
  n_e446286fc26a93e4("op_message_delete　投稿を消す<br>呼べる人：運営<br>入力：通報の ID（report_id）<br>出力：{消した（deleted）: 真（true）}<br>誤り：入力の形・値が違う（invalid_input）")
  n_0e4786c109864649("op_pin_delete　PIN を消す<br>呼べる人：運営<br>入力：通報の ID（report_id）<br>出力：{消した（deleted）: 真（true）}（参加者に「PIN（PIN） が消された」）<br>誤り：入力の形・値が違う（invalid_input）")
  n_363af86466360208("op_image_hide　画像の公開を止める<br>呼べる人：運営<br>入力：通報の ID（report_id）<br>出力：{公開から外す（hidden）: 真（true）}（その版を公開から外す）<br>誤り：入力の形・値が違う（invalid_input）")
  n_2f65cf5a59aa5f9c("op_filter_words　禁止語の一覧<br>呼べる人：運営<br>入力：なし<br>出力：{禁止語（words）: [文字列]}<br>誤り：共通の門のみ")
  n_b08295ae74da1068("op_filter_words_set　禁止語を足す・消す<br>呼べる人：運営<br>入力：足す（add）（文字列の並び）、消す（remove）（文字列の並び）<br>出力：{禁止語（words）}<br>誤り：入力の形・値が違う（invalid_input）")
  n_d899803435e1e044("op_policy_raise　規約の版を上げる<br>呼べる人：運営<br>入力：版（version）（これまでに使ったどの版とも違う1〜100文字。使ったことのある版は 入力の形・値が違う（invalid_input））<br>出力：{版（version）}（3 の 2-1）<br>誤り：入力の形・値が違う（invalid_input）")
  n_560d61ebdf57b2da("op_stickers　ステッカーの一覧<br>呼べる人：運営<br>入力：なし<br>出力：{ステッカー（stickers）: [{ID（id）, ステッカーの ID（sticker_id）, 名前（name）, 場所（place）, 状態（state）, 変えた時刻（updated_at）}], 範囲の版（area_version）}。状態（state） は 登録（registered）（登録）・照合済み（verified_locked）（照合済み）・設置済み（installed）（設置済み）・公開中（published）（公開中）・停止（suspended）（停止）・交換済み（replaced）（交換済み）。削除したステッカーは出さない<br>誤り：共通の門のみ")
  n_9f5cbc577744c8a5("sticker_create　ステッカーの登録（受付）<br>呼べる人：運営<br>入力：名前（name）（3 の 1-8）、場所（place）: {緯度（lat）, 経度（lon）}<br>出力：{ID（id）, ステッカーの ID（sticker_id）}（ID（ID） はサーバーが作る）<br>誤り：共通の門のみ")
  n_fedccd8178d9e1ee("op_sticker_step　照合・設置の確認<br>呼べる人：運営<br>入力：ID（id）、段（step）（照合済み（verified_locked）・設置済み（installed））<br>出力：1行（3 の 2-8 の順でなければ 入力の形・値が違う（invalid_input）。もうその段まで進んでいれば、同じ1行を返す（再送））<br>誤り：入力の形・値が違う（invalid_input）")
  n_dd32e3113124c612("op_sticker_move　移設<br>呼べる人：運営<br>入力：ID（id）、場所（place）<br>出力：1行（場所を変える。範囲は作り直して公開するまで変わらない）<br>誤り：共通の門のみ")
  n_01cfbd3ca7f9525c("op_sticker_replace　交換<br>呼べる人：運営<br>入力：ID（id）<br>出力：新しい行 {ID（id）, ステッカーの ID（sticker_id）}（名前と場所を写し、「登録」から。古いものは交換済み。3 の 2-8）<br>誤り：共通の門のみ")
  n_5151536aea99aeb1("op_sticker_suspend　停止<br>呼べる人：運営<br>入力：ID（id）<br>出力：1行<br>誤り：共通の門のみ")
  n_db5897704c914f53("op_sticker_delete　op_sticker_delete<br>呼べる人：運営<br>入力：ID（id）<br>出力：{消した（deleted）: 真（true）}（3 の 2-8 の削除。もう削除済みなら同じ答え）<br>誤り：共通の門のみ")
  n_cd7c81e7f68aafc4("op_area_preview　範囲の仮の表示<br>呼べる人：運営<br>入力：公開中にするステッカー（ids）（公開中にするステッカー）<br>出力：{街の範囲（area）: [{緯度（lat）, 経度（lon）}]}。3つ未満・一直線なら 入力の形・値が違う（invalid_input）<br>誤り：入力の形・値が違う（invalid_input）")
  n_eee654f403957898("op_area_publish　範囲の公開<br>呼べる人：運営<br>入力：公開中にするステッカー（ids）<br>出力：{範囲の版（area_version）, 街の範囲（area）}<br>誤り：共通の門のみ")
```

## spec/04 §1　Auth

```mermaid
flowchart TB
  n_3ad4079236a1bf6c("&#124; すること &#124; 使うもの &#124;")
  n_ca784f000d38bb36("&#124; コードを送る &#124; POST /auth/v1/コードを送る（otp）（メールアドレス（email）、create_user: 真（true））。「作成する」「すでに持っている」のどちらでも同じ（2. 要件 1-3） &#124;")
  n_449f296b001accda("&#124; コードで入る &#124; POST /auth/v1/コードで入る（verify）（メールアドレス（email）、コード・トークン（token）、type: &quot;メールアドレス（email）&quot;） &#124;")
  n_c3916c1ea092fca7("&#124; 審査用のアカウントで入る &#124; POST /auth/v1/コード・トークン（token）?grant_type=審査用のアカウントで入る（password）。パスワードを持つのは審査用のアカウントだけ &#124;")
  n_b75a9c2c8f6cce5c("&#124; トークンの更新 &#124; POST /auth/v1/コード・トークン（token）?grant_type=refresh_token &#124;")
  n_08685a8e3bb57cac("&#124; メールアドレスの変更 &#124; PUT /auth/v1/メールアドレスの変更（user）（メールアドレス（email））→ 今と新しいメールアドレスの両方のコードで コードで入る（verify）（type: &quot;メールアドレスの変更（email_change）&quot;） &#124;")
  n_32aa0aaebf08e2cb("&#124; ログアウト &#124; POST /auth/v1/ログアウト（logout）?scope=local（前に Push の登録を消す、退出する。6 の §1） &#124;")
```

## spec/04 §11　Storage

```mermaid
flowchart TB
  n_6edb78283ca60dde("&#124; 保管場所 &#124; 中身 &#124; 読める人 &#124; 書ける人 &#124;")
  n_80bca0c0b4ae0d76("&#124; avatars &#124; プロフィール写真 &#124; 利用中の会員が、同じ街の分け（3 の §4）の中の、公開中の写真（退会・利用停止の人を除く）と、自分の送り先。運営は、残っている通報（3 の 5-1）が指す版も &#124; 本人が、自分の送り先（次に送る画像の場所（avatar_upload_path））だけ &#124;")
  n_a5e33a697a30286c("&#124; street-icons &#124; 街のアイコンの画像 &#124; 利用中の会員が、同じ街の分け（3 の §4）の中の、公開中の画像と、自分の未公開の画像（24時間）。運営は、残っている通報（3 の 5-1）が指す版も &#124; 本人が、自分の未公開の画像の場所だけ &#124;")
  n_22f5505da9d9b1e7("- 読む：GET /storage/v1/object/authenticated/&lt;保管場所&gt;/&lt;パス&gt;?v=&lt;版&gt;。失敗したら、トークンを更新して1回だけやり直す。")
  n_72534e006c74be4f("- 送る：POST /storage/v1/object/&lt;保管場所&gt;/&lt;パス&gt;（JPEG、上書き）。形は 3 の 1-1。")
  n_58dbe3bedbdd61b9("- どれも非公開の保管場所（公開の URL（URL） を作らない）。")
```

## spec/04 §13　Realtime

```mermaid
flowchart TB
  n_7ecee5ae424c51f0("- チャンネル：街ごとに1つ（street:&lt;街の ID（ID）&gt;）。会員だけがつなげる（審査用の分け方を守る）。Supabase 変わったことの合図（Realtime） の private チャンネルにし、realtime の 投稿の一覧（messages） の RLS の policy でつなげる人を決める（Supabase の公式の文書のやり方）。つないだあとに権限がなくなっても、アクセストークンの期限まではつながったままになる（合図に本文がないので、それでよい）。")
  n_353111dce119d112("- 合図の中身：{&quot;type&quot;: &quot;changed&quot;, &quot;what&quot;: &quot;PIN（pin）&quot; &#124; &quot;chat&quot;}。本文や人の情報は入れない。")
  n_77ff8f382011225e("- 送るとき：PIN（PIN） が作られた・変わった・消えた・参加が変わった、投稿が増えた・消えた、誰かが入街した・滞在が終わった・ゴーストを切り替えた（レベルの出方が変わるので chat）。")
  n_ed36170cde8dad61("- 気配と人数には合図を送らない（観測のたびに送ると、合図の数が 変わったことの合図（Realtime） の上限（Free：1秒に100、Pro：1秒に500。月の数にも上限がある。Supabase の公式の文書、2026-11-29）に近づくため）。地図は、開いたときと30秒ごとに取りに行く（3 の 1-4）。")
  n_df51f6f2b283326e("- 同じ街・同じ種類の合図は、2秒に1回までにまとめる（その間に起きた変わりは、次の1回にまとめて送る）。")
  n_a4e9f9a82c9596eb("- 送り方：Postgres の関数の中から realtime の send(payload, event, topic, private =&gt; 真（true）) で送る（Supabase の「Broadcast from Database」）。realtime の send が失敗しても、元の操作は失敗させない（例外を捕まえて無視する。合図は取り直しのきっかけでしかないため）。")
  n_0d97fda2df86084f("- 届くことは保証されない（Supabase の文書に、届く保証・順番の保証は書かれていない）。だからアプリは、合図に頼らず、開いたとき・つなぎ直したとき・30秒ごと（地図）に取り直す。")
  n_abc10df8d88b898a("- 変わったことの合図（Realtime） の設定で「Allow public access」を切り、private チャンネルだけにする。")
  n_027bc3d72ce07207("- 本人宛ての合図（メールアドレスの変更（user）:&lt;ID（ID）&gt;）：お知らせが増えた・消えた（{&quot;type&quot;: &quot;changed&quot;, &quot;what&quot;: &quot;notification&quot;}）、ブロックの関係が変わって見えるものが変わった（本人と相手の両方に &quot;what&quot;: &quot;visibility&quot;。受けたら、開いている画面を取り直す）、アカウントの状態が変わった（&quot;what&quot;: &quot;account&quot;）。")
```
