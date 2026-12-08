# 18-map

凡例：→ 項目から呼ぶ・決める。← 項目へ出す・読む。四角は項目・条件、角丸は操作・型、二重枠は部品、六角形は画面。画面だけの項目には線を引かない。

自動生成：`python3 -B scripts/design/interface_map.py`。仕様は変更しない。

## map　地図（タブ2）とチャット

```mermaid
flowchart LR
  subgraph screen_map["map　地図（タブ2）とチャット"]
  n_f9a2e0c6a276f80c["map.map<br>Apple の地図（MapKit）。街の範囲と、公開中のステッカーの場所の印（入街ステッカーポイント）を出す。自分の現在地は MapKit の標準の現在地の印。アプリが視点を動かすとき（PIN を押す・現在地・PIN を置く）は、瞬時に変えずアニメーションで移る。開いたときは斜めから見る 3D の視点。街の範囲の線は地図に直接描き（視点の操作に遅れない）、外側 #101010・不透明度61%、内側 #fff・不透明度25% の2本（線の後ろはぼかさない）。角の丸みは小さく、拡大するほど小さくする。地図の上のもの（PIN の印・気配・ステッカーの印）は、押すと触った感触とともに少し大きくなる（範囲の線は押しても何もしない）。縮尺を変えると大きさが変わるが、変わり方は普段の拡大・縮小の範囲で大きく、最大・最小に近づくほど小さくなり、上限と下限がある"]
  n_da53673ca1979ef1["map.logo<br>ロゴ（home.logo と同じもの）"]
  n_317ecf56c490ba72["map.street_count<br>街の人数（紫の数字）"]
  n_29a7d3ea60703af4["map.street_count.st.unknown<br>人数が取れない（—）"]
  n_aa59e536467f6c02["map.act.entry_switch<br>入街・退出の大きなスイッチ"]
  n_eb367f8b1dfb829b["map.act.entry_switch.st.off<br>入っていない"]
  n_b83e0bbbff9b64ec["map.act.entry_switch.st.on<br>入っている"]
  n_4b7c60eb2edb8fbf["map.act.entry_switch.st.working<br>入街・退出の途中"]
  n_c19cf92f0af0a287["map.ghost_toggle<br>cmp.ghost_toggle"]
  n_8506ed8d70ad717f["map.presence_groups<br>cmp.presence_group の並び"]
  n_89b85a57e2df22e9["map.st.presence_expanded<br>気配のまとまりを長押しした見え方。ほかのものがすべてぼけ、重なっていたそのまとまりの街のアイコン（map.presence_icons.row）が、ほどけるように画面の中央へ整列する。ほかの所を押すと閉じる"]
  n_775a7e738dbaac0f["map.presence_icons.row<br>気配のまとまりを長押しした見え方。ほかのものがすべてぼけ、重なっていたそのまとまりの街のアイコン（map.presence_icons.row）が、ほどけるように画面の中央へ整列する。ほかの所を押すと閉じる"]
  n_700a99a4816a76c3["map.presence_icons.row.act.report<br>アイコンを押すと出る 通報。それを押すと → report（街のアイコンの通報）。既定の画像（txt.report.icon_id が null）には出さない"]
  n_e415e57182729d80["map.pins<br>cmp.pin_marker の並び"]
  n_f643cc6c1a7fa5c1["map.act.create_pin<br>右の「＋」→ pin_edit"]
  n_4bb4e8417ddca613["map.act.locate_me<br>右の矢印（現在地に戻る）"]
  n_82cd9b6fb43063d8["map.act.locate_me.st.failed<br>現在地を取得できませんでした"]
  n_fafab0c5f724984b["map.toast<br>cmp.toast（6 の状態の名前と通信の誤りから。§4-5）。ほかに出すものがないとき、気配を取りに行っている間は 気配を更新中… を待たずに出し、取り終わるまで出し続ける（少なくとも2秒。オーナーの指示 2026-12-08）"]
  n_0f859cc6cf933cfc["map.hidden_image_notice<br>本人の画像の公開が止められたとき：あなたの画像は運営により非公開になりました。新しい画像に差し替えてください。 と map.act.replace_image（→ profile_edit か street_icon）"]
  n_8ebd79ab8197885f["map.act.replace_image<br>本人の画像の公開が止められたとき：あなたの画像は運営により非公開になりました。新しい画像に差し替えてください。 と map.act.replace_image（→ profile_edit か street_icon）"]
  n_53f2808488caec48["map.st.not_joined<br>6 の状態の名前ごとの見え方（toast の文言は §4-5）"]
  n_3244eaf69a1e60e8["map.st.observing<br>6 の状態の名前ごとの見え方（toast の文言は §4-5）"]
  n_c2986e41382d3c9b["map.st.ghost<br>6 の状態の名前ごとの見え方（toast の文言は §4-5）"]
  n_7534849d8151312e["map.st.other_device<br>6 の状態の名前ごとの見え方（toast の文言は §4-5）"]
  n_051f0a60baa16bf5["map.st.offline<br>6 の状態の名前ごとの見え方（toast の文言は §4-5）"]
  n_75cc3030e646aa63["map.st.area_unpublished<br>範囲がまだない（この街の範囲はまだ準備中です。）"]
  n_2488fedbf0e759ee["map.st.chat_expanded<br>チャットが上へ広がった見え方。広がっていないとき、チャットの背景は地図の操作を邪魔しない（投稿のない所では地図を動かせる）。指でチャットをスクロールしている間だけ、下から上へ広がる（ディゾルブにしない）。投稿は指に吸いついて動く。指を離したら、その位置でスクロールを止め（慣性で流さない）、広がりを閉じて下半分に戻る。新しい投稿が来ても、読んでいる位置を動かさない（map.chat.act.jump_latest を出す）"]
  n_134df53aa6074232["map.chat.act.jump_latest<br>チャットが上へ広がった見え方。広がっていないとき、チャットの背景は地図の操作を邪魔しない（投稿のない所では地図を動かせる）。指でチャットをスクロールしている間だけ、下から上へ広がる（ディゾルブにしない）。投稿は指に吸いついて動く。指を離したら、その位置でスクロールを止め（慣性で流さない）、広がりを閉じて下半分に戻る。新しい投稿が来ても、読んでいる位置を動かさない（map.chat.act.jump_latest を出す）"]
  n_4964bbd0d6b32d62["map.st.keyboard<br>入力の欄を押して、キーボードが出ている見え方。チャットの広がり方は今のまま（入力だけでは広げない）。入力の欄がキーボードの上に動き、タブは隠れる。キーボードを閉じると元に戻る"]
  n_1e8f3c4d8531f49f["map.chat.title<br>街のチャット"]
  n_c1e9b2a0f6f0763d["map.chat.messages.row.author<br>cmp.person_chip（投稿の行だけ。入街の行には出さず、写真の代わりに入街のアイコンを出す。名前は （名前）が街に参加 の文の中だけ）"]
  n_f53b11c5c271bd31["map.chat.messages.row.level<br>Lv（数）（Lv（数）。level_since があるときだけ。今の時刻から計算する）"]
  n_2752fbd24cf325df["map.chat.messages.row.body<br>本文。メンションの @名前 を目立たせる"]
  n_0f73f10a444b8825["map.chat.messages.row.time<br>時刻（時:分（24時間、2桁。例 09:05））"]
  n_ff649c8fea7e7986["map.chat.messages.row.st.post<br>投稿"]
  n_42fd5baf18a4da5d["map.chat.messages.row.st.arrival<br>入街の行（（名前）が街に参加）"]
  n_5a689802c132527c["map.chat.messages.row.st.mine<br>自分の投稿"]
  n_31510fa638ffe9b5["map.chat.messages.row.act.long_press<br>長押しのメニュー。投稿：自分なら 削除、ほかの人なら 通報・ブロック。入街の行：ほかの人なら ブロック だけ、自分なら出さない"]
  n_24b5ec5361fc5ba0["map.chat.act.load_older<br>上へスクロールで前を読む"]
  n_934d081019054cc7["map.chat.st.empty<br>まだ会話はありません"]
  n_a57e68ed87d63ebd["map.chat.act.input<br>入力の欄（見本 入力…）。入力中に入力の欄の外を押すと、キーボードを閉じる。改行して2行以上になったら、欄の角の丸みを小さくし、送るボタンを欄の右下に置く。文字を消して行が減ったら、欄もその行数まで縮める（下に空白を残さない）"]
  n_7dfcaa922f8d683c["map.chat.mention_candidates<br>「@」を打つと出る候補（cmp.person_chip の並び）"]
  n_560e34e055fa50a8["map.chat.mention_selected<br>選んだメンションの相手（外す「×」付き）"]
  n_f22dc301035f7d76["map.chat.act.send<br>送信"]
  n_d31903d3d2d5b3f0["map.chat.st.sending<br>送信中（toast は出さない）"]
  n_658fd1ad5ee25aa0["map.chat.st.send_failed<br>通信できません。接続を確認して、もう一度お試しください。"]
  n_4b45a1a0b3b5398e["map.chat.st.restricted<br>投稿が制限されています（（日時）まで）。（送れなかったときの知らせだけ cmp.toast で出す）"]
  n_b805d8587dc60e36["map.chat.st.mention_limit<br>一度にメンションできるのは（数）人までです。"]
  end
  n_eaee61df0e7dae09("street_get<br>街の範囲を取る")
  n_eaee61df0e7dae09 -->|"街の範囲を取る（street_get） の 街の範囲（area）、街の範囲を取る（street_get） の ステッカー（stickers）"| n_f9a2e0c6a276f80c
  n_eaee61df0e7dae09 -->|"街の範囲を取る（street_get） の 街の範囲（area）、街の範囲を取る（street_get） の ステッカー（stickers）"| n_f9a2e0c6a276f80c
  n_1ef94ef707f6bc88("presence_get<br>気配を取る")
  n_1ef94ef707f6bc88 -->|"気配を取る（presence_get） の 街の人数（count）"| n_317ecf56c490ba72
  n_1ef94ef707f6bc88 -->|"気配を取る（presence_get） の 街の人数（count）（取得できないとき）"| n_29a7d3ea60703af4
  n_c11989db4232f698[["6 §4<br>入街<br>VisitCoordinator"]]
  n_aa59e536467f6c02 -->|"6 §4・§6"| n_c11989db4232f698
  n_a5dca83e706b4054("visit_get<br>今の滞在を取る")
  n_a5dca83e706b4054 -->|"今の滞在を取る（visit_get）"| n_eb367f8b1dfb829b
  n_a5dca83e706b4054 -->|"今の滞在を取る（visit_get）"| n_b83e0bbbff9b64ec
  n_a5dca83e706b4054 -->|"今の滞在を取る（visit_get）"| n_4b7c60eb2edb8fbf
  n_f9f4ebba1d02c418[["6 §6-1<br>ゴーストの切り替え<br>VisitCoordinator"]]
  n_f9f4ebba1d02c418 -->|"ゴーストの選び（6 §6-1）"| n_c19cf92f0af0a287
  n_69f3ed71df193f12[["6 §状態の名前<br>状態の名前<br>LocationObserver"]]
  n_69f3ed71df193f12 -->|"6 の状態の名前"| n_c19cf92f0af0a287
  n_c19cf92f0af0a287 -->|"ゴーストの切り替え（6 §6-1）"| n_f9f4ebba1d02c418
  n_1ef94ef707f6bc88 -->|"気配を取る（presence_get）"| n_8506ed8d70ad717f
  n_1ef94ef707f6bc88 -->|"気配を取る（presence_get） の 気配のまとまり（groups） の 人（members） の 街のアイコンの画像の場所（icon_path）"| n_775a7e738dbaac0f
  n_1ef94ef707f6bc88 -->|"気配を取る（presence_get） の 気配のまとまり（groups） の 人（members） の 街のアイコンの画像の版（icon_version）"| n_775a7e738dbaac0f
  n_3206795a59da5a2f{{"report<br>通報の sheet"}}
  n_700a99a4816a76c3 -->|"画面 通報の sheet（report）"| n_3206795a59da5a2f
  n_60e08acfe2d53af5("report_create<br>通報する")
  n_700a99a4816a76c3 -->|"通報する（report_create） の 対象の種類（target_kind） = 街のアイコン（street_icon）"| n_60e08acfe2d53af5
  n_a871ee8edcf58bd4{{"street_icon<br>街のアイコン"}}
  n_700a99a4816a76c3 -->|"通報する（report_create） の 対象の種類（target_kind） = 街のアイコン（street_icon）"| n_a871ee8edcf58bd4
  n_700a99a4816a76c3 -->|"通報する（report_create） の 対象の ID（target_id）（画像の ID（icon_id））"| n_60e08acfe2d53af5
  n_700a99a4816a76c3 -->|"通報する（report_create） の 版（version）（気配を取る（presence_get） の 気配のまとまり（groups） の 人（members） の 街のアイコンの画像の版（icon_version））"| n_60e08acfe2d53af5
  n_1ef94ef707f6bc88 -->|"通報する（report_create） の 版（version）（気配を取る（presence_get） の 気配のまとまり（groups） の 人（members） の 街のアイコンの画像の版（icon_version））"| n_700a99a4816a76c3
  n_a93736d32fd5d150("pin_list<br>PIN の一覧")
  n_a93736d32fd5d150 -->|"PIN の一覧（pin_list）"| n_e415e57182729d80
  n_947e510f439467dd{{"pin_edit<br>PIN を作る・直す sheet"}}
  n_f643cc6c1a7fa5c1 -->|"画面 PIN を直す（pin_edit）"| n_947e510f439467dd
  n_85206edae7c97d32[["6 §8<br>現在地に戻る（地図の矢印）<br>PhoneLocationSource / MapLocator"]]
  n_4bb4e8417ddca613 -->|"6 §8"| n_85206edae7c97d32
  n_85206edae7c97d32 -->|"現在地に戻るの時間切れ（6 §8）"| n_82cd9b6fb43063d8
  n_69f3ed71df193f12 -->|"6 の状態の名前"| n_fafab0c5f724984b
  n_4cb93f45a1941cc8["地図の toast（5 §4-5）<br>数の決まり"]
  n_4cb93f45a1941cc8 -->|"地図の 地図の上の帯（toast）（5 §4-5）"| n_fafab0c5f724984b
  n_0cad2b1cd5b96533[["6 §12<br>通信できないとき<br>HTTPTransport / StreetClient / ConnectionState"]]
  n_0cad2b1cd5b96533 -->|"通信できない（6 §12）"| n_fafab0c5f724984b
  n_862f704e2a064057[["6 §10<br>Push<br>PhonePushDevice / PushCoordinator"]]
  n_862f704e2a064057 -->|"「PIN（PIN） が変わった」の 地図の上の帯（toast）（6 §10）"| n_fafab0c5f724984b
  n_85206edae7c97d32 -->|"現在地に戻るの結果（6 §8）"| n_fafab0c5f724984b
  n_63373acb9f9582c5("account_access<br>アカウントの状態を取り直す")
  n_63373acb9f9582c5 -->|"アカウントの状態を取り直す（account_access） の 運営が公開を止めた画像（hidden_images）"| n_0f859cc6cf933cfc
  n_232f44ee8ce6a049{{"profile_edit<br>プロフィールを直す"}}
  n_0f859cc6cf933cfc -->|"押すと プロフィールを直す"| n_232f44ee8ce6a049
  n_63373acb9f9582c5 -->|"アカウントの状態を取り直す（account_access） の 運営が公開を止めた画像（hidden_images）"| n_8ebd79ab8197885f
  n_8ebd79ab8197885f -->|"押すと プロフィールを直す"| n_232f44ee8ce6a049
  n_69f3ed71df193f12 -->|"6"| n_53f2808488caec48
  n_69f3ed71df193f12 -->|"6"| n_3244eaf69a1e60e8
  n_69f3ed71df193f12 -->|"6"| n_c2986e41382d3c9b
  n_69f3ed71df193f12 -->|"6"| n_7534849d8151312e
  n_69f3ed71df193f12 -->|"6"| n_051f0a60baa16bf5
  n_eaee61df0e7dae09 -->|"街の範囲を取る（street_get） の 街の範囲（area） が なし（null）"| n_75cc3030e646aa63
  n_bc52224df8e09484("message<br>投稿")
  n_bc52224df8e09484 -->|"投稿（message） の 書いた人（author）"| n_c1e9b2a0f6f0763d
  n_bc52224df8e09484 -->|"投稿（message） の その滞在に入った時刻（level_since）、レベルの出方を今に合わせる（chat_levels）"| n_f53b11c5c271bd31
  n_8516597834d4e180("chat_levels<br>レベルの出方を今に合わせる")
  n_8516597834d4e180 -->|"投稿（message） の その滞在に入った時刻（level_since）、レベルの出方を今に合わせる（chat_levels）"| n_f53b11c5c271bd31
  n_bc52224df8e09484 -->|"投稿（message） の 本文（body）、投稿（message） の メンション（mentions）"| n_2752fbd24cf325df
  n_bc52224df8e09484 -->|"投稿（message） の 本文（body）、投稿（message） の メンション（mentions）"| n_2752fbd24cf325df
  n_bc52224df8e09484 -->|"投稿（message） の 作った時刻（created_at）"| n_0f73f10a444b8825
  n_bc52224df8e09484 -->|"投稿（message） の 種類（kind）、投稿（message） の 自分の投稿（mine）"| n_ff649c8fea7e7986
  n_bc52224df8e09484 -->|"投稿（message） の 種類（kind）、投稿（message） の 自分の投稿（mine）"| n_ff649c8fea7e7986
  n_bc52224df8e09484 -->|"投稿（message） の 種類（kind）、投稿（message） の 自分の投稿（mine）"| n_42fd5baf18a4da5d
  n_bc52224df8e09484 -->|"投稿（message） の 種類（kind）、投稿（message） の 自分の投稿（mine）"| n_42fd5baf18a4da5d
  n_bc52224df8e09484 -->|"投稿（message） の 種類（kind）、投稿（message） の 自分の投稿（mine）"| n_5a689802c132527c
  n_bc52224df8e09484 -->|"投稿（message） の 種類（kind）、投稿（message） の 自分の投稿（mine）"| n_5a689802c132527c
  n_828f0955d0b1da02("chat_delete<br>自分の投稿を消す")
  n_31510fa638ffe9b5 -->|"自分の投稿を消す（chat_delete）、通報の sheet（report）、ブロック・解除（block_set）"| n_828f0955d0b1da02
  n_31510fa638ffe9b5 -->|"自分の投稿を消す（chat_delete）、通報の sheet（report）、ブロック・解除（block_set）"| n_3206795a59da5a2f
  n_75abaf8088aab360("block_set<br>ブロック・解除")
  n_31510fa638ffe9b5 -->|"自分の投稿を消す（chat_delete）、通報の sheet（report）、ブロック・解除（block_set）"| n_75abaf8088aab360
  n_426c787416a2ebe6("chat_list<br>前の投稿を読む")
  n_24b5ec5361fc5ba0 -->|"前の投稿を読む（chat_list） の 前の投稿（before）"| n_426c787416a2ebe6
  n_426c787416a2ebe6 -->|"前の投稿を読む（chat_list） の 投稿の一覧（messages）（0件）"| n_934d081019054cc7
  n_256c463ec6f1aa26("chat_send<br>チャットの投稿")
  n_a57e68ed87d63ebd -->|"チャットの投稿（chat_send） の 本文（body）"| n_256c463ec6f1aa26
  n_33cd443b89d89a19("member_search<br>名前で探す")
  n_33cd443b89d89a19 -->|"名前で探す（member_search）（どの画面から呼んだか（for）: メンション（mention））"| n_7dfcaa922f8d683c
  n_560e34e055fa50a8 -->|"チャットの投稿（chat_send） の メンション（mentions）"| n_256c463ec6f1aa26
  n_33cd443b89d89a19 -->|"名前で探す（member_search） の 人の見え方（people）"| n_560e34e055fa50a8
  n_f22dc301035f7d76 -->|"チャットの投稿（chat_send）"| n_256c463ec6f1aa26
  n_256c463ec6f1aa26 -->|"チャットの投稿（chat_send）（受付）を送っている間"| n_d31903d3d2d5b3f0
  n_0cad2b1cd5b96533 -->|"通信できない（6 §12）"| n_658fd1ad5ee25aa0
  n_256c463ec6f1aa26 -->|"チャットの投稿（chat_send） の誤り 投稿の制限中（3 の §3）（posting_restricted）"| n_4b45a1a0b3b5398e
  n_63373acb9f9582c5 -->|"アカウントの状態を取り直す（account_access） の 投稿の制限の終わりの時刻（restricted_until）"| n_4b45a1a0b3b5398e
  n_2ea2a42c24c4db86["3 の 1-6<br>数の決まり"]
  n_2ea2a42c24c4db86 -->|"3 の 1-6（メンション人数の上限）"| n_b805d8587dc60e36
```

## entry　入街（iOS の NFC の読み取りの画面と、失敗・位置情報の拒否・審査用の alert。入街の sheet は出さない）

```mermaid
flowchart LR
  subgraph screen_entry["entry　入街（iOS の NFC の読み取りの画面と、失敗・位置情報の拒否・審査用の alert。入街の sheet は出さない）"]
  n_f10f57ec5220b4a5["entry.st.reading<br>iOS の読み取りの画面：探す間は 電信出口のステッカーにiPhoneの上部を近づけてください、読めたあと入街の結果が出るまでは ログインしています…（読み取りの画面を開いたままにする）"]
  n_69c9b635207ef05f["entry.st.success<br>iOS の読み取りの画面に ログイン成功 を出して閉じる"]
  n_0e4a1cd4b395365a["entry.st.nfc_failed<br>読み取りの画面を閉じ、alert：NFCを読み取れませんでした。ステッカーに近づけて、もう一度お試しください。、entry.act.retry（もう一度。読み取りを始め直す）、entry.act.close（キャンセル）"]
  n_1f6c2b44c401cbfd["entry.act.retry<br>読み取りの画面を閉じ、alert：NFCを読み取れませんでした。ステッカーに近づけて、もう一度お試しください。、entry.act.retry（もう一度。読み取りを始め直す）、entry.act.close（キャンセル）"]
  n_7dd3260f6cc41588["entry.act.close<br>読み取りの画面を閉じ、alert：NFCを読み取れませんでした。ステッカーに近づけて、もう一度お試しください。、entry.act.retry（もう一度。読み取りを始め直す）、entry.act.close（キャンセル）"]
  n_43f36212fcc2d6ec["entry.st.network_failed<br>読み取りの画面を閉じ、alert：通信できませんでした。接続を確認して、もう一度お試しください。、entry.act.retry、entry.act.close"]
  n_bc7b6b2478b1dcb9["entry.st.location_denied<br>alert：街に入るには、位置情報の利用（使用中のみ）を許可してください。、entry.act.open_settings（設定を開く）、entry.act.close"]
  n_4b0ce76545632d0b["entry.act.open_settings<br>alert：街に入るには、位置情報の利用（使用中のみ）を許可してください。、entry.act.open_settings（設定を開く）、entry.act.close"]
  n_a67f24f439bb5b21["entry.st.review<br>審査用：alert：審査用入口：タップして入街、entry.act.review_enter（入街する。読み取りなしで入街を始める）、entry.act.close"]
  n_c6bb1b3b4710d3f7["entry.act.review_enter<br>審査用：alert：審査用入口：タップして入街、entry.act.review_enter（入街する。読み取りなしで入街を始める）、entry.act.close"]
  end
  n_97c95e641417cb0a[["6 §9-1<br>読む（入街）<br>PhoneNFCReader"]]
  n_97c95e641417cb0a -->|"NFC（NFC） を読んでいる間（6 §9-1）、入街の試みを受け付ける（checkin_prepare）・入街を確かめる（checkin_commit） を送っている間（6 §4）"| n_f10f57ec5220b4a5
  n_c11989db4232f698[["6 §4<br>入街<br>VisitCoordinator"]]
  n_c11989db4232f698 -->|"NFC（NFC） を読んでいる間（6 §9-1）、入街の試みを受け付ける（checkin_prepare）・入街を確かめる（checkin_commit） を送っている間（6 §4）"| n_f10f57ec5220b4a5
  n_7a313d508713e853("checkin_prepare<br>入街の試みを受け付ける")
  n_7a313d508713e853 -->|"NFC（NFC） を読んでいる間（6 §9-1）、入街の試みを受け付ける（checkin_prepare）・入街を確かめる（checkin_commit） を送っている間（6 §4）"| n_f10f57ec5220b4a5
  n_e0b0c754d1c54c85("checkin_commit<br>入街を確かめる")
  n_e0b0c754d1c54c85 -->|"NFC（NFC） を読んでいる間（6 §9-1）、入街の試みを受け付ける（checkin_prepare）・入街を確かめる（checkin_commit） を送っている間（6 §4）"| n_f10f57ec5220b4a5
  n_c11989db4232f698 -->|"入街が受け付けられた（6 §4）"| n_69c9b635207ef05f
  n_1df1ec6b14bfcb4c[["6 §9<br>NFC<br>PhoneNFCReader"]]
  n_1df1ec6b14bfcb4c -->|"6 §9"| n_0e4a1cd4b395365a
  n_1f6c2b44c401cbfd -->|"6 §9"| n_1df1ec6b14bfcb4c
  n_c11989db4232f698 -->|"6 §4"| n_43f36212fcc2d6ec
  n_c11989db4232f698 -->|"6 §4"| n_bc7b6b2478b1dcb9
  n_4b0ce76545632d0b -->|"6 §4"| n_c11989db4232f698
  n_eed901e7da8fb5b4("checkin_prepare_review<br>NFC を読んだことにする")
  n_eed901e7da8fb5b4 -->|"NFC を読んだことにする（checkin_prepare_review）"| n_a67f24f439bb5b21
  n_c6bb1b3b4710d3f7 -->|"NFC を読んだことにする（checkin_prepare_review）"| n_eed901e7da8fb5b4
```

## exit_dialog　「出ますか？」

```mermaid
flowchart LR
  subgraph screen_exit_dialog["exit_dialog　退出の確認"]
  n_bf2eea7d4bd998c4[["cmp.confirm_dialog<br>退出の題・説明・はい・いいえ（spec/05 §3-8）"]]
  end
```
