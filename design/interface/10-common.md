# 10-common

凡例：→ 項目から呼ぶ・決める。← 項目へ出す・読む。四角は項目・条件、角丸は操作・型、二重枠は部品、六角形は画面。画面だけの項目には線を引かない。

自動生成：`python3 -B scripts/design/interface_map.py`。仕様は変更しない。

## cmp　共通の部品

```mermaid
flowchart LR
  subgraph screen_cmp["cmp　共通の部品"]
  n_c69eb08470ba712e["cmp.person_chip<br>人のプロフィール写真と名前（@名前）。押すとプロフィールの sheet（person）。自分のときは、押しても何も開かない"]
  n_bf60eef8091e50cb["cmp.person_chip.st.withdrawn<br>退会した人（退会した人）"]
  n_833e6b112f666c00["cmp.avatar_stack<br>プロフィール写真を重ねたもの。重ねきれない人数は +N（何人まで重ねるかは Figma）"]
  n_4aa7f7622ac65709["cmp.avatar_stack.more<br>重ねきれない人数（+N）"]
  n_067b378c79b496a1["cmp.ghost_toggle<br>上の段の「緑の点と ▾」。Apple 標準の Liquid Glass のメニューで、押すと pill がそのまま膨らんでメニューになる（黒い背景を敷かない）。メニューには、説明（ゴースト中も人数に含まれます。気配を隠します。チャットとPINには名前が表示されます。。選ぶものより小さい文字）と、選ぶもの（通常モード・ゴーストモード。今の方に印）が出る。選ぶとゴースト／通常が切り替わる"]
  n_e6553c9f446fa291["cmp.ghost_toggle.st.public<br>通常"]
  n_f2e52cc73c7e32e8["cmp.ghost_toggle.st.ghost<br>ゴースト（点の色は #c9c9c9。home の白い背景でも見える）"]
  n_0f1d4c10ff60420e["cmp.ghost_toggle.st.switching<br>切り替えの途中"]
  n_cae38faa0f13e14c["cmp.toast<br>画面の上から出る帯（地図・Home）。PIN を作る sheet・PIN の場所を選ぶ画面で出すときも、sheet の中でなく、後ろの地図の画面の上の決まった位置に出す。中は文言のキー1つ。右端に閉じるボタン（×。読み上げに 閉じる）があり、押すと消える。cmp.toast.act.retry のあるときは、× の代わりに同じ場所へ再読み込みのボタンを出す（ボタンは1つだけ）。文字は、cmp.toast.act.retry のあるときも白（Figma の暗い文字は使わない）"]
  n_9fa4338673941fde["cmp.toast.act.retry<br>画面の上から出る帯（地図・Home）。PIN を作る sheet・PIN の場所を選ぶ画面で出すときも、sheet の中でなく、後ろの地図の画面の上の決まった位置に出す。中は文言のキー1つ。右端に閉じるボタン（×。読み上げに 閉じる）があり、押すと消える。cmp.toast.act.retry のあるときは、× の代わりに同じ場所へ再読み込みのボタンを出す（ボタンは1つだけ）。文字は、cmp.toast.act.retry のあるときも白（Figma の暗い文字は使わない）"]
  n_3f8aa3772024a090["cmp.confirm_dialog<br>「〜しますか？」の dialog。題・説明・はい・いいえ。ログアウト・削除・ブロック・退会・停止のように、失うものがある操作の「はい」は赤で出す"]
  n_5589cc52e3ce4004["cmp.tab_bar<br>下のタブ：tab.home・tab.map・tab.inbox・tab.settings。アイコンだけで、文字は出さない（読み上げに txt.tab.*）"]
  n_1e0883fb2cdb2538["cmp.tab_bar.inbox_badge<br>お知らせのタブの印（一覧にお知らせがあるとき）"]
  n_7ee43ac683e29bb9["cmp.pin_marker<br>地図の上の PIN の印"]
  n_571a6c2cc7e12a44["cmp.pin_marker.st.plain<br>募集モードでない"]
  n_3fbdec4fbda33556["cmp.pin_marker.st.recruiting<br>募集モード"]
  n_4c368892b09e885a["cmp.pin_marker.photo<br>ホストのプロフィール写真（募集モードでないとき）"]
  n_4907836ee183a5a5["cmp.pin_marker.bubble<br>本文の吹き出し"]
  n_54037e7305587725["cmp.pin_marker.header<br>ホストの名前・現地の人数/定員（募集モードのとき）"]
  n_3fb4c0897f081622["cmp.pin_marker.arrived<br>現地の人のプロフィール写真（cmp.avatar_stack）"]
  n_d7cbfd3b24023fa9["cmp.presence_group<br>気配のまとまり。短く押すと、触った感触と少し大きくなる動きだけ。長押しすると map.st.presence_expanded"]
  n_c0eae8d7e6637304["cmp.presence_group.label<br>ここに（人数）人の気配（N人の気配）"]
  n_cf5f18d7bc52a59d["cmp.presence_group.icons<br>街のアイコンを重ねたもの"]
  n_14410bf3ebdd6b03["cmp.presence_group.opacity<br>濃さ（3 の 1-4）"]
  end
  n_4f8ebf5bdf12667e("person<br>人の見え方")
  n_4f8ebf5bdf12667e -->|"4 の 人の見え方（person）"| n_c69eb08470ba712e
  n_8d1e9679c2d654cd["4 の 0-2<br>数の決まり"]
  n_8d1e9679c2d654cd -->|"4 の 0-2（人の見え方（person） の ID（id）・名前（name） が なし（null））"| n_bf60eef8091e50cb
  n_4f8ebf5bdf12667e -->|"4 の 0-2（人の見え方（person） の ID（id）・名前（name） が なし（null））"| n_bf60eef8091e50cb
  n_bb84d9f9a9af3cba("pin<br>PIN")
  n_bb84d9f9a9af3cba -->|"PIN（pin） の 現地（arrived）"| n_833e6b112f666c00
  n_7116777787e0dff6("pin_get<br>PIN を取る")
  n_7116777787e0dff6 -->|"PIN を取る（pin_get） の 現地（arrived）"| n_4aa7f7622ac65709
  n_a93736d32fd5d150("pin_list<br>PIN の一覧")
  n_a93736d32fd5d150 -->|"PIN の一覧（pin_list） の PIN の一覧（pins） の 現地（arrived）（表示しきれない人数）"| n_4aa7f7622ac65709
  n_a5dca83e706b4054("visit_get<br>今の滞在を取る")
  n_a5dca83e706b4054 -->|"今の滞在を取る（visit_get）、ゴーストの切り替え（presence_mode_set）"| n_067b378c79b496a1
  n_92ebf3135fc31edb("presence_mode_set<br>ゴーストの切り替え")
  n_92ebf3135fc31edb -->|"今の滞在を取る（visit_get）、ゴーストの切り替え（presence_mode_set）"| n_067b378c79b496a1
  n_69f3ed71df193f12[["6 §状態の名前<br>状態の名前<br>LocationObserver"]]
  n_69f3ed71df193f12 -->|"6 の状態の名前"| n_e6553c9f446fa291
  n_69f3ed71df193f12 -->|"6 の状態の名前"| n_f2e52cc73c7e32e8
  n_69f3ed71df193f12 -->|"6 の状態の名前"| n_0f1d4c10ff60420e
  n_69f3ed71df193f12 -->|"6 の状態の名前"| n_cae38faa0f13e14c
  n_4cb93f45a1941cc8["地図の toast（5 §4-5）<br>数の決まり"]
  n_4cb93f45a1941cc8 -->|"地図の 地図の上の帯（toast）（5 §4-5）"| n_cae38faa0f13e14c
  n_0cad2b1cd5b96533[["6 §12<br>通信できないとき<br>HTTPTransport / StreetClient / ConnectionState"]]
  n_0cad2b1cd5b96533 -->|"通信できない（6 §12）"| n_cae38faa0f13e14c
  n_862f704e2a064057[["6 §10<br>Push<br>PhonePushDevice / PushCoordinator"]]
  n_862f704e2a064057 -->|"「PIN（PIN） が変わった」の 地図の上の帯（toast）（6 §10）"| n_cae38faa0f13e14c
  n_9fa4338673941fde -->|"PIN の一覧（pin_list）（Home（Home） の取り直し）"| n_a93736d32fd5d150
  n_1494ae6773d99f2e{{"home<br>Home（タブ1）"}}
  n_5589cc52e3ce4004 -->|"画面 home"| n_1494ae6773d99f2e
  n_ae7fe6ce09f87204{{"map<br>地図（タブ2）とチャット"}}
  n_5589cc52e3ce4004 -->|"画面 map"| n_ae7fe6ce09f87204
  n_065a72e33d4a231c{{"inbox<br>お知らせの一覧（タブ3）"}}
  n_5589cc52e3ce4004 -->|"画面 inbox"| n_065a72e33d4a231c
  n_5f5e6ebb55169502{{"settings<br>設定（タブ4）"}}
  n_5589cc52e3ce4004 -->|"画面 settings"| n_5f5e6ebb55169502
  n_b170ac970d26399a("notification_list<br>お知らせの一覧")
  n_b170ac970d26399a -->|"お知らせの一覧（notification_list）"| n_1e0883fb2cdb2538
  n_bb84d9f9a9af3cba -->|"PIN（pin）"| n_7ee43ac683e29bb9
  n_bb84d9f9a9af3cba -->|"PIN（pin） の 募集モード（recruiting）"| n_571a6c2cc7e12a44
  n_bb84d9f9a9af3cba -->|"PIN（pin） の 募集モード（recruiting）"| n_3fbdec4fbda33556
  n_bb84d9f9a9af3cba -->|"PIN（pin） の ホスト（host）"| n_4c368892b09e885a
  n_bb84d9f9a9af3cba -->|"PIN（pin） の 本文（body）"| n_4907836ee183a5a5
  n_bb84d9f9a9af3cba -->|"PIN（pin） の ホスト（host）、PIN（pin） の 人数（counts）、PIN（pin） の 定員（capacity）"| n_54037e7305587725
  n_bb84d9f9a9af3cba -->|"PIN（pin） の ホスト（host）、PIN（pin） の 人数（counts）、PIN（pin） の 定員（capacity）"| n_54037e7305587725
  n_bb84d9f9a9af3cba -->|"PIN（pin） の ホスト（host）、PIN（pin） の 人数（counts）、PIN（pin） の 定員（capacity）"| n_54037e7305587725
  n_bb84d9f9a9af3cba -->|"PIN（pin） の 現地（arrived）"| n_3fb4c0897f081622
  n_1ef94ef707f6bc88("presence_get<br>気配を取る")
  n_1ef94ef707f6bc88 -->|"気配を取る（presence_get） の 気配のまとまり（groups）"| n_d7cbfd3b24023fa9
  n_1ef94ef707f6bc88 -->|"気配を取る（presence_get） の 気配のまとまり（groups） の 人（members）（人数）"| n_c0eae8d7e6637304
  n_1ef94ef707f6bc88 -->|"気配を取る（presence_get） の 気配のまとまり（groups） の 人（members） の 街のアイコンの画像の場所（icon_path）"| n_cf5f18d7bc52a59d
  n_1ef94ef707f6bc88 -->|"気配を取る（presence_get） の 気配のまとまり（groups） の 人（members） の 街のアイコンの画像の版（icon_version）"| n_cf5f18d7bc52a59d
  n_1ef94ef707f6bc88 -->|"気配を取る（presence_get） の 気配のまとまり（groups） の 人（members） の 期限（expires_at）"| n_14410bf3ebdd6b03
  n_b426fb314f338c32["3 の 1-4<br>数の決まり"]
  n_b426fb314f338c32 -->|"3 の 1-4（濃さ）"| n_14410bf3ebdd6b03
```
