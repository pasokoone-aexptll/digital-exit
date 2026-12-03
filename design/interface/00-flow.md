# 00-flow

凡例：→ 項目から呼ぶ・決める。← 項目へ出す・読む。四角は項目・条件、角丸は操作・型、二重枠は部品、六角形は画面。画面だけの項目には線を引かない。

自動生成：`python3 -B scripts/design/interface_map.py`。仕様は変更しない。

## 画面の流れ

```mermaid
flowchart TB
  n_abfc412ce6e530df{{"launch<br>起動の演出"}}
  n_280d44ab1e9f79b5{{"welcome<br>ようこそ（作成／ログインを選ぶ）"}}
  n_86edb792a4479789{{"auth_email<br>メールアドレスを入れる"}}
  n_2335715a5e836135{{"auth_code<br>コードを入れる"}}
  n_1ac5c23e8a4188d3{{"review_login<br>審査用のログイン"}}
  n_12423e0482f3e81c{{"consent<br>年齢と同意"}}
  n_f8345ad9bc55196d{{"invite_scan<br>招待QR を読む"}}
  n_25aebacee4b52a9e{{"invite_checking<br>招待を確かめている"}}
  n_190f378765676377{{"setup_name<br>名前"}}
  n_3c1a54414eb6fd80{{"setup_avatar<br>プロフィール写真"}}
  n_767097d80168d8cd{{"setup_icon<br>街のアイコンの画像"}}
  n_e386233799e7cbec{{"welcome_done<br>「○○さん 利用を始めましょう！」"}}
  n_d8b0ea8308be7ecc{{"blocked_access<br>利用停止・退会済み"}}
  n_4ea140588150773c{{"home<br>Home（タブ1）"}}
  n_60be9861750facbf{{"map<br>地図（タブ2）とチャット"}}
  n_923fe53966c6cd93{{"entry<br>入街の sheet"}}
  n_2ee4b3b58408ee7d{{"exit_dialog<br>「出ますか？」"}}
  n_64f46a7526a186d2{{"pin<br>PIN の sheet"}}
  n_0db4657ae7c9adf8{{"pin_joined<br>参加確定の sheet"}}
  n_0c446de7c28ee8c2{{"pin_edit<br>PIN を作る・直す sheet"}}
  n_32972c52c180b8c9{{"pin_place<br>PIN の場所を選ぶ"}}
  n_caadbcffec903811{{"inbox<br>お知らせの一覧（タブ3）"}}
  n_7a68cf2791b99dba{{"inbox_detail<br>お知らせの詳細"}}
  n_cde0fb0dec1400c5{{"settings<br>設定（タブ4）"}}
  n_aec53280c4c1a902{{"profile_edit<br>プロフィールを直す"}}
  n_d9d99aba9e7d5b10{{"street_icon<br>街のアイコン"}}
  n_5014f9af3a684fdd{{"invite<br>招待QR"}}
  n_2a12da17d27cd05a{{"blocks<br>ブロック"}}
  n_9af211329b2fc82e{{"account<br>アカウント（メールアドレスの変更、ログアウト、退会）"}}
  n_c26f22db83dc51ce{{"withdraw<br>退会の確かめ"}}
  n_38a81e87e79631e6{{"person<br>ほかの人のプロフィールの sheet"}}
  n_845e91831319e89c{{"report<br>通報の sheet"}}
  n_62988705510e33bd{{"op_home<br>運営の画面（§3-12）"}}
  n_6f2777982fc03c37{{"op_members<br>運営の画面（§3-12）"}}
  n_1c66aaa105f7bed3{{"op_member<br>運営の画面（§3-12）"}}
  n_d4e5ef49542b6073{{"op_reports<br>運営の画面（§3-12）"}}
  n_e000e53567a38dc0{{"op_report<br>運営の画面（§3-12）"}}
  n_1b588c5d6542e0ce{{"op_invites<br>運営の画面（§3-12）"}}
  n_560d61ebdf57b2da{{"op_stickers<br>運営の画面（§3-12）"}}
  n_630e9a0774d85579{{"op_sticker_new<br>運営の画面（§3-12）"}}
  n_0b683ea080d0024f{{"op_place<br>運営の画面（§3-12）"}}
  n_270d774589247ce1{{"op_sticker<br>運営の画面（§3-12）"}}
  n_f097a1d781aa4e7b{{"op_filter<br>運営の画面（§3-12）"}}
  n_345e192b5d1975bb{{"op_policy<br>運営の画面（§3-12）"}}
  n_7fd029beae7f6afd["アカウントの状態 signed_out"]
  n_7fd029beae7f6afd -->|"ログイン情報なし / unauthorized で消去"| n_280d44ab1e9f79b5
  n_046d06d7d29c65c3["アカウントの状態 consent_required, unregistered"]
  n_046d06d7d29c65c3 -->|"unregistered かつ consented=false、または consent_required"| n_12423e0482f3e81c
  n_dec9d56c58169b89["アカウントの状態 unregistered"]
  n_dec9d56c58169b89 -->|"unregistered かつ consented=true"| n_f8345ad9bc55196d
  n_96866f54d7fc4877["アカウントの状態 setup_required"]
  n_96866f54d7fc4877 -->|"setup_required / missing.first=name"| n_190f378765676377
  n_56a90d9030e768c9["アカウントの状態 setup_required"]
  n_56a90d9030e768c9 -->|"setup_required / missing.first=avatar"| n_3c1a54414eb6fd80
  n_673151bcc436185e["アカウントの状態 setup_required"]
  n_673151bcc436185e -->|"setup_required / missing.first=street_icon"| n_767097d80168d8cd
  n_e931a0e2c94cfc6c["アカウントの状態 active"]
  n_e931a0e2c94cfc6c -->|"active / 前の状態が setup_required"| n_e386233799e7cbec
  n_092ef7037635029c["アカウントの状態 suspended, withdrawn"]
  n_092ef7037635029c -->|"suspended または withdrawn"| n_d8b0ea8308be7ecc
  n_cfbe686a77435f3d["アカウントの状態 active"]
  n_cfbe686a77435f3d -->|"active / 前が setup_required でなく、welcome_done の表示中でもない"| n_4ea140588150773c
  n_d6cc0a088c07683c["起動・foreground・account 合図・membership_required・ログイン／同意／設定成功で account_access を取り直す"]
  n_abfc412ce6e530df -->|"起動"| n_d6cc0a088c07683c
  n_2335715a5e836135 -->|"ログイン・同意・設定の操作が成功したら再取得"| n_d6cc0a088c07683c
  n_1ac5c23e8a4188d3 -->|"ログイン・同意・設定の操作が成功したら再取得"| n_d6cc0a088c07683c
  n_12423e0482f3e81c -->|"ログイン・同意・設定の操作が成功したら再取得"| n_d6cc0a088c07683c
  n_190f378765676377 -->|"ログイン・同意・設定の操作が成功したら再取得"| n_d6cc0a088c07683c
  n_3c1a54414eb6fd80 -->|"ログイン・同意・設定の操作が成功したら再取得"| n_d6cc0a088c07683c
  n_767097d80168d8cd -->|"ログイン・同意・設定の操作が成功したら再取得"| n_d6cc0a088c07683c
  n_d6cc0a088c07683c -->|"取得成功時の状態"| n_046d06d7d29c65c3
  n_d6cc0a088c07683c -->|"取得成功時の状態"| n_dec9d56c58169b89
  n_d6cc0a088c07683c -->|"取得成功時の状態"| n_96866f54d7fc4877
  n_d6cc0a088c07683c -->|"取得成功時の状態"| n_56a90d9030e768c9
  n_d6cc0a088c07683c -->|"取得成功時の状態"| n_673151bcc436185e
  n_d6cc0a088c07683c -->|"取得成功時の状態"| n_e931a0e2c94cfc6c
  n_d6cc0a088c07683c -->|"取得成功時の状態"| n_092ef7037635029c
  n_d6cc0a088c07683c -->|"取得成功時の状態"| n_cfbe686a77435f3d
  n_5d28a90f4498a814["取得失敗：行き先を保持して st.offline。unauthorized はログイン情報を消す"]
  n_d6cc0a088c07683c -->|"取得失敗"| n_5d28a90f4498a814
  n_e386233799e7cbec -->|"待機完了（DeviceRules.welcomeDuration）"| n_4ea140588150773c
  n_c0d1af0140022945["アプリを起動したとき"]
  n_c0d1af0140022945 -->|"spec/05 §2 の入口・条件"| n_abfc412ce6e530df
  n_200dce193ea73564["ログインしていないとき"]
  n_200dce193ea73564 -->|"spec/05 §2 の入口・条件"| n_280d44ab1e9f79b5
  n_280d44ab1e9f79b5 -->|"spec/05 §2：welcome"| n_86edb792a4479789
  n_86edb792a4479789 -->|"spec/05 §2：auth_email"| n_2335715a5e836135
  n_280d44ab1e9f79b5 -->|"spec/05 §2：welcome.act.review_entry"| n_1ac5c23e8a4188d3
  n_49d9fb7db91d72c3["未登録・同意待ち"]
  n_49d9fb7db91d72c3 -->|"spec/05 §2 の入口・条件"| n_12423e0482f3e81c
  n_448d507efa7e4b81["同意のあと（未登録）"]
  n_448d507efa7e4b81 -->|"spec/05 §2 の入口・条件"| n_f8345ad9bc55196d
  n_f8345ad9bc55196d -->|"spec/05 §2：invite_scan"| n_25aebacee4b52a9e
  n_af3316a1d52cb530["初期設定の途中"]
  n_af3316a1d52cb530 -->|"spec/05 §2 の入口・条件"| n_190f378765676377
  n_890e5f08e9504779["同上"]
  n_890e5f08e9504779 -->|"spec/05 §2 の入口・条件"| n_3c1a54414eb6fd80
  n_eb3d67c8de624084["同上"]
  n_eb3d67c8de624084 -->|"spec/05 §2 の入口・条件"| n_767097d80168d8cd
  n_e125475413b9f767["初期設定が済んだとき"]
  n_e125475413b9f767 -->|"spec/05 §2 の入口・条件"| n_e386233799e7cbec
  n_88b440f7dba474c9["account_access"]
  n_88b440f7dba474c9 -->|"spec/05 §2 の入口・条件"| n_d8b0ea8308be7ecc
  n_60be9861750facbf -->|"spec/05 §2：map.act.entry_switch"| n_923fe53966c6cd93
  n_60be9861750facbf -->|"spec/05 §2：map.act.entry_switch（入っているとき）"| n_2ee4b3b58408ee7d
  n_a0f6d28df823b3d0["地図の印、Home の行、お知らせ"]
  n_a0f6d28df823b3d0 -->|"spec/05 §2 の入口・条件"| n_64f46a7526a186d2
  n_64f46a7526a186d2 -->|"spec/05 §2：pin.act.main（join が成功したとき）"| n_0db4657ae7c9adf8
  n_60be9861750facbf -->|"spec/05 §2：map.act.create_pin、home.act.create_pin、pin.act.main.st.edit"| n_0c446de7c28ee8c2
  n_4ea140588150773c -->|"spec/05 §2：map.act.create_pin、home.act.create_pin、pin.act.main.st.edit"| n_0c446de7c28ee8c2
  n_64f46a7526a186d2 -->|"spec/05 §2：map.act.create_pin、home.act.create_pin、pin.act.main.st.edit"| n_0c446de7c28ee8c2
  n_0c446de7c28ee8c2 -->|"spec/05 §2：pin_edit.act.place"| n_32972c52c180b8c9
  n_caadbcffec903811 -->|"spec/05 §2：inbox の行"| n_7a68cf2791b99dba
  n_cde0fb0dec1400c5 -->|"spec/05 §2：settings"| n_aec53280c4c1a902
  n_cde0fb0dec1400c5 -->|"spec/05 §2：settings"| n_d9d99aba9e7d5b10
  n_cde0fb0dec1400c5 -->|"spec/05 §2：settings、home.invite_banner"| n_5014f9af3a684fdd
  n_4ea140588150773c -->|"spec/05 §2：settings、home.invite_banner"| n_5014f9af3a684fdd
  n_cde0fb0dec1400c5 -->|"spec/05 §2：settings"| n_2a12da17d27cd05a
  n_cde0fb0dec1400c5 -->|"spec/05 §2：settings"| n_9af211329b2fc82e
  n_9af211329b2fc82e -->|"spec/05 §2：account、consent"| n_c26f22db83dc51ce
  n_12423e0482f3e81c -->|"spec/05 §2：account、consent"| n_c26f22db83dc51ce
  n_adff47b404972c62["cmp.person_chip"]
  n_adff47b404972c62 -->|"spec/05 §2 の入口・条件"| n_38a81e87e79631e6
  n_38a81e87e79631e6 -->|"spec/05 §2：person、pin、チャットの長押し、地図で広げた気配のアイコンの長押し"| n_845e91831319e89c
  n_64f46a7526a186d2 -->|"spec/05 §2：person、pin、チャットの長押し、地図で広げた気配のアイコンの長押し"| n_845e91831319e89c
  n_c614281386cda888{{"cmp"}}
  n_c614281386cda888 -->|"cmp.tab_bar / 画面 home"| n_4ea140588150773c
  n_c614281386cda888 -->|"cmp.tab_bar / 画面 map"| n_60be9861750facbf
  n_c614281386cda888 -->|"cmp.tab_bar / 画面 inbox"| n_caadbcffec903811
  n_c614281386cda888 -->|"cmp.tab_bar / 画面 settings"| n_cde0fb0dec1400c5
  n_280d44ab1e9f79b5 -->|"welcome.act.create / 画面 auth_email（作成）"| n_86edb792a4479789
  n_280d44ab1e9f79b5 -->|"welcome.act.login / 画面 auth_email（ログイン）"| n_86edb792a4479789
  n_e386233799e7cbec -->|"welcome_done.act.go_home / 画面 home"| n_4ea140588150773c
  n_86edb792a4479789 -->|"auth_email.act.back / 画面 welcome"| n_280d44ab1e9f79b5
  n_2335715a5e836135 -->|"auth_code.act.change_email / 画面 auth_email"| n_86edb792a4479789
  n_280d44ab1e9f79b5 -->|"welcome.act.review_entry / 画面 review_login"| n_1ac5c23e8a4188d3
  n_12423e0482f3e81c -->|"consent.act.decline / ログインの情報と保存した同意を消す（consent_decline） / 退会の確かめ（withdraw）"| n_c26f22db83dc51ce
  n_25aebacee4b52a9e -->|"invite_checking.st.failed / 押すと 招待QR を読む"| n_f8345ad9bc55196d
  n_25aebacee4b52a9e -->|"invite_checking.act.rescan / 画面 invite_scan"| n_f8345ad9bc55196d
  n_190f378765676377 -->|"setup_name.act.withdraw / 画面 退会の確かめ（withdraw）"| n_c26f22db83dc51ce
  n_3c1a54414eb6fd80 -->|"setup_avatar.act.withdraw / 画面 退会の確かめ（withdraw）"| n_c26f22db83dc51ce
  n_767097d80168d8cd -->|"setup_icon.act.withdraw / 画面 退会の確かめ（withdraw）"| n_c26f22db83dc51ce
  n_d8b0ea8308be7ecc -->|"blocked_access.act.withdraw / 画面 退会の確かめ（withdraw）"| n_c26f22db83dc51ce
  n_4ea140588150773c -->|"home.act.create_pin / 画面 map"| n_60be9861750facbf
  n_4ea140588150773c -->|"home.act.create_pin / 画面 PIN を直す（pin_edit）"| n_0c446de7c28ee8c2
  n_4ea140588150773c -->|"home.pins.row.act.locate / 画面 map（選んだ PIN（PIN） の 場所（place） へ）"| n_60be9861750facbf
  n_4ea140588150773c -->|"home.pins.row.act.open / 画面 map（選んだ PIN（PIN） の 場所（place） へ）"| n_60be9861750facbf
  n_4ea140588150773c -->|"home.pins.row.act.open / 画面 PIN（pin）"| n_64f46a7526a186d2
  n_4ea140588150773c -->|"home.invite_banner.act.open / 画面 invite"| n_5014f9af3a684fdd
  n_60be9861750facbf -->|"map.presence_icons.row.act.report / 画面 通報の sheet（report）"| n_845e91831319e89c
  n_60be9861750facbf -->|"map.presence_icons.row.act.report / 通報する（report_create） の 対象の種類（target_kind） = 街のアイコン（street_icon）"| n_d9d99aba9e7d5b10
  n_60be9861750facbf -->|"map.act.create_pin / 画面 PIN を直す（pin_edit）"| n_0c446de7c28ee8c2
  n_60be9861750facbf -->|"map.hidden_image_notice / 押すと プロフィールを直す"| n_aec53280c4c1a902
  n_60be9861750facbf -->|"map.act.replace_image / 押すと プロフィールを直す"| n_aec53280c4c1a902
  n_60be9861750facbf -->|"map.chat.messages.row.act.long_press / 自分の投稿を消す（chat_delete）、通報の sheet（report）、ブロック・解除（block_set）"| n_845e91831319e89c
  n_64f46a7526a186d2 -->|"pin.act.more / 画面 通報の sheet（report）"| n_845e91831319e89c
  n_0db4657ae7c9adf8 -->|"pin_joined.act.close / 画面 PIN（pin）"| n_64f46a7526a186d2
  n_0c446de7c28ee8c2 -->|"pin_edit.act.place / 画面 pin_place"| n_32972c52c180b8c9
  n_32972c52c180b8c9 -->|"pin_place.act.done / 画面 PIN を直す（pin_edit）"| n_0c446de7c28ee8c2
  n_32972c52c180b8c9 -->|"pin_place.act.back / 画面 PIN を直す（pin_edit）"| n_0c446de7c28ee8c2
  n_caadbcffec903811 -->|"inbox.items.row.act.open / 画面 inbox_detail"| n_7a68cf2791b99dba
  n_7a68cf2791b99dba -->|"inbox_detail.act.open_target / 画面 map（PIN（PIN） の 場所（place） へ）"| n_60be9861750facbf
  n_7a68cf2791b99dba -->|"inbox_detail.act.open_target / 画面 PIN（pin）（PIN（PIN））"| n_64f46a7526a186d2
  n_7a68cf2791b99dba -->|"inbox_detail.act.open_target / 画面 map（チャット）"| n_60be9861750facbf
  n_7a68cf2791b99dba -->|"inbox_detail.act.back / 画面 inbox"| n_caadbcffec903811
  n_cde0fb0dec1400c5 -->|"settings.act.profile / 画面 profile_edit"| n_aec53280c4c1a902
  n_cde0fb0dec1400c5 -->|"settings.act.street_icon / 画面 街のアイコン（street_icon）"| n_d9d99aba9e7d5b10
  n_cde0fb0dec1400c5 -->|"settings.act.invite / 画面 invite"| n_5014f9af3a684fdd
  n_cde0fb0dec1400c5 -->|"settings.act.blocks / 画面 blocks"| n_2a12da17d27cd05a
  n_cde0fb0dec1400c5 -->|"settings.act.account / 画面 account"| n_9af211329b2fc82e
  n_cde0fb0dec1400c5 -->|"settings.act.operator / 押すと 運営の画面（§3-12）"| n_62988705510e33bd
  n_aec53280c4c1a902 -->|"profile_edit.avatar / 押すと 設定（タブ4）"| n_cde0fb0dec1400c5
  n_aec53280c4c1a902 -->|"profile_edit.act.pick / 押すと 設定（タブ4）"| n_cde0fb0dec1400c5
  n_aec53280c4c1a902 -->|"profile_edit.act.name / 押すと 設定（タブ4）"| n_cde0fb0dec1400c5
  n_aec53280c4c1a902 -->|"profile_edit.act.save / 押すと 設定（タブ4）"| n_cde0fb0dec1400c5
  n_aec53280c4c1a902 -->|"profile_edit.st.saved / 押すと 設定（タブ4）"| n_cde0fb0dec1400c5
  n_aec53280c4c1a902 -->|"profile_edit.st.taken / 押すと 設定（タブ4）"| n_cde0fb0dec1400c5
  n_aec53280c4c1a902 -->|"profile_edit.st.invalid / 押すと 設定（タブ4）"| n_cde0fb0dec1400c5
  n_aec53280c4c1a902 -->|"profile_edit.st.upload_failed / 押すと 設定（タブ4）"| n_cde0fb0dec1400c5
  n_aec53280c4c1a902 -->|"profile_edit.act.back / 画面 settings"| n_cde0fb0dec1400c5
  n_d9d99aba9e7d5b10 -->|"street_icon.act.back / 画面 settings"| n_cde0fb0dec1400c5
  n_5014f9af3a684fdd -->|"invite.act.back / 画面 settings"| n_cde0fb0dec1400c5
  n_5014f9af3a684fdd -->|"invite.act.back / 画面 home"| n_4ea140588150773c
  n_2a12da17d27cd05a -->|"blocks.act.back / 画面 settings"| n_cde0fb0dec1400c5
  n_9af211329b2fc82e -->|"account.act.delete / 画面 退会の確かめ（withdraw）"| n_c26f22db83dc51ce
  n_9af211329b2fc82e -->|"account.act.back / 画面 settings"| n_cde0fb0dec1400c5
  n_38a81e87e79631e6 -->|"person.act.report / 画面 通報の sheet（report）"| n_845e91831319e89c
  n_845e91831319e89c -->|"report.act.target_image / 通報する（report_create） の 対象の種類（target_kind）（プロフィール写真（avatar） または 街のアイコン（street_icon））"| n_d9d99aba9e7d5b10
  n_62988705510e33bd -->|"op_home.act.members / 画面 会員の一覧（op_members）"| n_6f2777982fc03c37
  n_62988705510e33bd -->|"op_home.act.reports / 画面 通報の一覧（op_reports）"| n_d4e5ef49542b6073
  n_62988705510e33bd -->|"op_home.act.invites / 画面 すべての招待（op_invites）"| n_1b588c5d6542e0ce
  n_62988705510e33bd -->|"op_home.act.stickers / 画面 ステッカーの一覧（op_stickers）"| n_560d61ebdf57b2da
  n_62988705510e33bd -->|"op_home.act.policy / 画面 op_policy"| n_345e192b5d1975bb
  n_62988705510e33bd -->|"op_home.act.filter / 画面 op_filter"| n_f097a1d781aa4e7b
  n_560d61ebdf57b2da -->|"op_stickers.act.create / 押すと 運営の画面（§3-12）"| n_630e9a0774d85579
  n_630e9a0774d85579 -->|"op_sticker_new.act.place / 押すと 運営の画面（§3-12）"| n_0b683ea080d0024f
  n_0b683ea080d0024f -->|"op_place.act.done / 画面 op_sticker_new（新規）"| n_630e9a0774d85579
  n_0b683ea080d0024f -->|"op_place.act.done / 画面 op_sticker（移設）"| n_270d774589247ce1
  n_0b683ea080d0024f -->|"op_place.act.back / 画面 op_sticker_new（新規）"| n_630e9a0774d85579
  n_0b683ea080d0024f -->|"op_place.act.back / 画面 op_sticker（移設）"| n_270d774589247ce1
  n_270d774589247ce1 -->|"op_sticker.act.move / 押すと 運営の画面（§3-12）"| n_0b683ea080d0024f
```
