# 19-pin

凡例：→ 項目から呼ぶ・決める。← 項目へ出す・読む。四角は項目・条件、角丸は操作・型、二重枠は部品、六角形は画面。画面だけの項目には線を引かない。

自動生成：`python3 -B scripts/design/interface_map.py`。仕様は変更しない。

## pin　PIN の sheet

```mermaid
flowchart LR
  subgraph screen_pin["pin　PIN の sheet"]
  n_a935838d4ecef0b0["pin.host<br>cmp.person_chip（ホスト）"]
  n_43c22e90338eda41["pin.body<br>本文"]
  n_c3a7f8ab963c5418["pin.recruiting_badge<br>募集中（募集モードのとき）"]
  n_737fc332309ff38a["pin.counts<br>現地の人数/定員"]
  n_38ccbac2c0264c52["pin.expires<br>残り（時間）（残り時間。1時間以上：（時間）時間（分）分。1分以上：（分）分。1分未満：1分未満。分は切り捨て）"]
  n_c9becc09577fd3e0["pin.arrived_list<br>見出し 現地にいる人。先頭にホスト（(ホスト)）、続けて cmp.person_chip"]
  n_20f7abe09591b8c7["pin.planned_list<br>見出し 参加予定の人、cmp.person_chip の並び。参加予定の人がいないときは、見出しも出さない。pin.arrived_list とともに、sheet を開いた高さ（下半分）から続けて出し、人が多いときは sheet をスクロールして見る（今の実装に合わせた。オーナーの決定 2026-12-09）"]
  n_aa3ef57ee71527e3["pin.act.main<br>右下に浮いたボタン"]
  n_de36278b7d58218a["pin.act.main.st.join<br>参加する！（参加する！）"]
  n_91d0106943f8b0b8["pin.act.main.st.full<br>満員です（押せない）"]
  n_0b8fd3e0b4ace0b1["pin.act.main.st.arrive<br>現地につきました（緑の「現地につきました」）。取り消し（pin.act.cancel）はこの横に出さず、pin.act.more の中"]
  n_fbfbf39f990516f3["pin.act.cancel<br>現地につきました（緑の「現地につきました」）。取り消し（pin.act.cancel）はこの横に出さず、pin.act.more の中"]
  n_ace053874f3f9ccd["pin.act.more<br>現地につきました（緑の「現地につきました」）。取り消し（pin.act.cancel）はこの横に出さず、pin.act.more の中"]
  n_d577d0d3b5b8232a["pin.act.main.st.leave<br>現地を離れる（現地を離れる）"]
  n_7ca7b602be28e6d8["pin.act.main.st.edit<br>編集（ホストのとき）。押すと、アニメーションで pin_edit の中身に切り替わる"]
  n_c196a8182da2b6af["pin.act.main.st.none<br>募集モードでない PIN でホストでない（ボタンなし）"]
  n_f3547d9a54aacb36["pin.act.main.st.working<br>送っている"]
  n_fdf07bd9bf52466c["pin.act.close<br>右上の「×」（読み上げに 閉じる）。sheet を閉じる"]
  n_6e18be708a815360["pin.act.expand<br>上端のつまみ。上へ引くと sheet が広がり（pin.st.expanded）、下へ引くと戻る"]
  n_9fa7247b49ff1264["pin.st.expanded<br>上端のつまみ。上へ引くと sheet が広がり（pin.st.expanded）、下へ引くと戻る"]
  n_7229f849c0128051["pin.act.recruit_switch<br>募集モードのスイッチ（募集モード。ホストのときだけ）"]
  n_1f73a40f42991b8d["pin.st.gone<br>この電信PINは終了したか、表示できなくなりました。（時間切れ・消えた）"]
  n_564dfa5ca43bc10b["pin.st.error<br>誤りの文言（§4-2）"]
  end
  n_bb84d9f9a9af3cba("pin<br>PIN")
  n_bb84d9f9a9af3cba -->|"PIN（pin） の ホスト（host）"| n_a935838d4ecef0b0
  n_bb84d9f9a9af3cba -->|"PIN（pin） の 本文（body）"| n_43c22e90338eda41
  n_bb84d9f9a9af3cba -->|"PIN（pin） の 募集モード（recruiting）"| n_c3a7f8ab963c5418
  n_7116777787e0dff6("pin_get<br>PIN を取る")
  n_7116777787e0dff6 -->|"PIN を取る（pin_get） の 人数（counts） の 現地（arrived）"| n_737fc332309ff38a
  n_7116777787e0dff6 -->|"PIN を取る（pin_get） の 定員（capacity）"| n_737fc332309ff38a
  n_bb84d9f9a9af3cba -->|"PIN（pin） の 期限（expires_at）"| n_38ccbac2c0264c52
  n_bb84d9f9a9af3cba -->|"PIN（pin） の 現地（arrived）"| n_c9becc09577fd3e0
  n_bb84d9f9a9af3cba -->|"PIN（pin） の 参加予定（planned）"| n_20f7abe09591b8c7
  n_af54b08ca6db89d4("pin_attend<br>PIN に参加する")
  n_aa3ef57ee71527e3 -->|"PIN に参加する（pin_attend）、PIN を直す（pin_edit）"| n_af54b08ca6db89d4
  n_fe9b12413bfcb637("pin_edit<br>PIN を直す")
  n_aa3ef57ee71527e3 -->|"PIN に参加する（pin_attend）、PIN を直す（pin_edit）"| n_fe9b12413bfcb637
  n_7116777787e0dff6 -->|"PIN を取る（pin_get） の 参加の状態（my_state）（参加していない（none））"| n_de36278b7d58218a
  n_7116777787e0dff6 -->|"PIN を取る（pin_get） の 募集モード（recruiting）"| n_de36278b7d58218a
  n_de36278b7d58218a -->|"PIN に参加する（pin_attend） の 操作（action） = 参加する（join）"| n_af54b08ca6db89d4
  n_de36278b7d58218a -->|"PIN に参加する（pin_attend）（受付）"| n_af54b08ca6db89d4
  n_7116777787e0dff6 -->|"PIN を取る（pin_get） の 定員（capacity）"| n_91d0106943f8b0b8
  n_7116777787e0dff6 -->|"PIN を取る（pin_get） の 人数（counts）（ホストを含む参加人数で判定）"| n_91d0106943f8b0b8
  n_af54b08ca6db89d4 -->|"PIN に参加する（pin_attend） の誤り 満員（full）"| n_91d0106943f8b0b8
  n_7116777787e0dff6 -->|"PIN を取る（pin_get） の 参加の状態（my_state）（参加予定（planned））"| n_0b8fd3e0b4ace0b1
  n_0b8fd3e0b4ace0b1 -->|"PIN に参加する（pin_attend） の 操作（action） = 現地につきました（arrive）"| n_af54b08ca6db89d4
  n_0b8fd3e0b4ace0b1 -->|"PIN に参加する（pin_attend）（受付）"| n_af54b08ca6db89d4
  n_fbfbf39f990516f3 -->|"PIN に参加する（pin_attend） の 操作（action） = 参加を取り消す（cancel）"| n_af54b08ca6db89d4
  n_fbfbf39f990516f3 -->|"PIN に参加する（pin_attend）（受付）"| n_af54b08ca6db89d4
  n_3206795a59da5a2f{{"report<br>通報の sheet"}}
  n_ace053874f3f9ccd -->|"画面 通報の sheet（report）"| n_3206795a59da5a2f
  n_75abaf8088aab360("block_set<br>ブロック・解除")
  n_ace053874f3f9ccd -->|"ブロック・解除（block_set）（ブロックの確認後）"| n_75abaf8088aab360
  n_7116777787e0dff6 -->|"PIN を取る（pin_get） の 参加の状態（my_state）（現地（arrived））"| n_d577d0d3b5b8232a
  n_d577d0d3b5b8232a -->|"PIN に参加する（pin_attend） の 操作（action） = 参加をやめる（leave）"| n_af54b08ca6db89d4
  n_d577d0d3b5b8232a -->|"PIN に参加する（pin_attend）（受付）"| n_af54b08ca6db89d4
  n_7ca7b602be28e6d8 -->|"PIN を直す（pin_edit）"| n_fe9b12413bfcb637
  n_7116777787e0dff6 -->|"PIN を取る（pin_get） の 募集モード（recruiting）（偽（false））"| n_c196a8182da2b6af
  n_7116777787e0dff6 -->|"PIN を取る（pin_get） の 参加の状態（my_state）（ホスト（host） 以外）"| n_c196a8182da2b6af
  n_af54b08ca6db89d4 -->|"PIN に参加する（pin_attend）（受付）を送っている間"| n_f3547d9a54aacb36
  n_7229f849c0128051 -->|"PIN を直す（pin_edit）"| n_fe9b12413bfcb637
  n_7116777787e0dff6 -->|"PIN を取る（pin_get） の誤り ない、見えない（ブロックの関係・審査用の街の分け方で見えないものも、ここ）（not_found）"| n_1f73a40f42991b8d
  n_af54b08ca6db89d4 -->|"PIN に参加する（pin_attend） の誤り ない、見えない（ブロックの関係・審査用の街の分け方で見えないものも、ここ）（not_found）"| n_1f73a40f42991b8d
  n_7116777787e0dff6 -->|"PIN を取る（pin_get）・PIN に参加する（pin_attend） の誤りの語（4 の 0-3）"| n_564dfa5ca43bc10b
  n_af54b08ca6db89d4 -->|"PIN を取る（pin_get）・PIN に参加する（pin_attend） の誤りの語（4 の 0-3）"| n_564dfa5ca43bc10b
  n_0cad2b1cd5b96533[["6 §12<br>通信できないとき<br>HTTPTransport / StreetClient / ConnectionState"]]
  n_0cad2b1cd5b96533 -->|"通信できない（6 §12）"| n_564dfa5ca43bc10b
```

## pin_joined　参加確定の sheet

```mermaid
flowchart LR
  subgraph screen_pin_joined["pin_joined　参加確定の sheet"]
  n_23d316a5724001b7["pin_joined.host_avatar<br>ホストのプロフィール写真と、募集中の印"]
  n_a15fdfc1273af722["pin_joined.title<br>参加確定"]
  n_e2a9cc9c4434b53c["pin_joined.message<br>ありがとうございます。お会いできるのを楽しみにしています！"]
  n_0ded5fa460785a24["pin_joined.check<br>確定の印"]
  n_36597e13e2f9cb2d["pin_joined.act.close<br>閉じる → pin に戻る"]
  n_e7df6d82a79ca1a1["pin_joined.st.unknown<br>参加しているか確かめられない：現在の参加状態を確認できません。詳細画面で確認してください。"]
  end
  n_bb84d9f9a9af3cba("pin<br>PIN")
  n_bb84d9f9a9af3cba -->|"PIN（pin） の ホスト（host）"| n_23d316a5724001b7
  n_af54b08ca6db89d4("pin_attend<br>PIN に参加する")
  n_af54b08ca6db89d4 -->|"PIN に参加する（pin_attend） の 参加の状態（my_state）（参加する（join） 成功後）"| n_a15fdfc1273af722
  n_af54b08ca6db89d4 -->|"PIN に参加する（pin_attend） の 参加の状態（my_state）（参加する（join） 成功後）"| n_e2a9cc9c4434b53c
  n_af54b08ca6db89d4 -->|"PIN に参加する（pin_attend） の 参加の状態（my_state）（参加する（join） 成功後）"| n_0ded5fa460785a24
  n_093d780581856392{{"pin<br>PIN の sheet"}}
  n_36597e13e2f9cb2d -->|"画面 PIN（pin）"| n_093d780581856392
  n_7116777787e0dff6("pin_get<br>PIN を取る")
  n_7116777787e0dff6 -->|"PIN を取る（pin_get） の 参加の状態（my_state）"| n_e7df6d82a79ca1a1
```

## pin_edit　PIN を作る・直す sheet

```mermaid
flowchart LR
  subgraph screen_pin_edit["pin_edit　PIN を作る・直す sheet"]
  n_2829f46e5f3fd2a2["pin_edit.title<br>作る：電信PINを作成、直す：電信PINを編集。電信ロゴの右に、ロゴと下揃えで並べる（Figma のとおり）"]
  n_3451f71cb59963a7["pin_edit.act.body<br>本文の欄（見本 ステータスメッセージ）"]
  n_5782fc861c3fa87c["pin_edit.act.duration_switch<br>表示時間のスイッチ（表示時間を設定）"]
  n_b206423d9ef78e56["pin_edit.act.duration_minus<br>−／＋と、選んだ表示時間（txt.pin.duration_*。行の見出し 数値）"]
  n_aee6e39301775697["pin_edit.act.duration_plus<br>−／＋と、選んだ表示時間（txt.pin.duration_*。行の見出し 数値）"]
  n_527a9fa8431e3007["pin_edit.duration_value<br>−／＋と、選んだ表示時間（txt.pin.duration_*。行の見出し 数値）"]
  n_1fa07bc882329035["pin_edit.act.duration_expand<br>選んだ表示時間を押すと、−／＋が大きく広がる（pin_edit.st.expanded）"]
  n_4bd1f89d9a7b1405["pin_edit.st.expanded<br>選んだ表示時間を押すと、−／＋が大きく広がる（pin_edit.st.expanded）"]
  n_f2bb1108dc09c64e["pin_edit.duration_fixed<br>直すとき：表示時間は変えられない（表示時間は作成後に変更できません）"]
  n_206fbe5b0c575d51["pin_edit.act.recruit_switch<br>募集モード"]
  n_aa048281b5d282bb["pin_edit.act.capacity_switch<br>最大募集人数を設定（募集モードのときだけ出す）"]
  n_4627b7e43b4baf0a["pin_edit.act.capacity_minus<br>定員（行の見出し 数値）"]
  n_bccdc922c848c371["pin_edit.act.capacity_plus<br>定員（行の見出し 数値）"]
  n_288ff02081afff82["pin_edit.capacity_value<br>定員（行の見出し 数値）"]
  n_a7fdf8878346fade["pin_edit.act.capacity_expand<br>選んだ定員を押すと、−／＋が大きく広がる（pin_edit.st.expanded）"]
  n_0fa6206d2763a0c4["pin_edit.act.place<br>作る：マップを挿入、場所があれば マップを変更する → pin_place（別の画面を開かない・画面が移ったように見せない。sheet を一時的に下へ閉じ、同じ地図の画面のまま、チャットを隠して地図だけにする）。完了で sheet がまた出る。場所を決めて戻ったら、PIN の印が sheet のすぐ上に見えるように地図を動かす"]
  n_e513e85db718ceb8["pin_edit.preview<br>場所が下書きにある間、地図にその場所の仮置きの PIN の印を出す。sheet で変えた内容（本文・募集モード・定員など）をすぐに印へ映す。作成中と分かるように、仮置きの印は不透明度を下げる。ただし吹き出しは不透明度を下げず、吹き出しの形に沿った点線で囲む。吹き出しの出口のアイコンは緑でなく白の単色。本文が空の間は吹き出しを出さない。吹き出しの上の名前は、角の丸みの分だけあけて左に寄せる"]
  n_2121d68b46abc077["pin_edit.act.save<br>作る：作成、直す：保存。成功したら、その PIN の pin を開く。本文が空（3 の 1-5 を満たさない）の間は、押せない見た目にし、押したら ステータスメッセージの入力が必要です を cmp.toast で出して送らない。送っている間（pin_edit.st.saving）は、sheet の中央で回る印を出し、sheet のほかの要素の不透明度を下げる"]
  n_5ac7b09e92fc73c8["pin_edit.st.saving<br>作る：作成、直す：保存。成功したら、その PIN の pin を開く。本文が空（3 の 1-5 を満たさない）の間は、押せない見た目にし、押したら ステータスメッセージの入力が必要です を cmp.toast で出して送らない。送っている間（pin_edit.st.saving）は、sheet の中央で回る印を出し、sheet のほかの要素の不透明度を下げる"]
  n_9564847c33d9325d["pin_edit.act.delete<br>電信PINを削除（直すときだけ）→ cmp.confirm_dialog（募集モードの PIN は 電信PINを削除しますか？参加者に通知されます。、募集モードでない PIN は 電信PINを削除しますか？）"]
  n_b908c97aedba5529["pin_edit.act.close<br>閉じる。保存していない変更は、確かめずに捨てる"]
  n_53a014dbd5f4580b["pin_edit.act.expand<br>上端のつまみ。sheet の高さは、下半分・75%・全画面の3つ。高さはアニメーションで変える（瞬時に変えない）。本文の欄でキーボードを出したときは、sheet を広げず、本文の欄のすぐ下にキーボードが来る高さにする（地図を見ながら書ける。iOS 18 では半透明の sheet のため、欄とキーボードの間に余白が残ってよい。今の実装に合わせた。オーナーの決定 2026-12-09）"]
  n_29903f05ae936c38["pin_edit.limits_note<br>1日（数）個まで・同時に（数）個まで（募集は1つまで）"]
  n_737ef48775e5039f["pin_edit.st.area_unpublished<br>街の範囲がまだないとき：この街の範囲はまだ準備中です。（場所を選べず、作れない）"]
  n_8fd05a61f3f32610["pin_edit.st.restricted<br>投稿が制限されています（（日時）まで）。"]
  n_4a44e0de2961c7c1["pin_edit.st.offline<br>通信できません。接続を確認して、もう一度お試しください。"]
  n_8847e6d26a101d26["pin_edit.st.daily_limit<br>§4-2 の文言を cmp.toast で出す"]
  n_4db586af90c4ed7d["pin_edit.st.active_limit<br>§4-2 の文言を cmp.toast で出す"]
  n_e98dcc451f921d9e["pin_edit.st.recruit_limit<br>§4-2 の文言を cmp.toast で出す"]
  n_c2b2e96dc8d816e0["pin_edit.st.version_conflict<br>§4-2 の文言を cmp.toast で出す"]
  n_7d53555a45eb06b0["pin_edit.st.invalid<br>§4-2 の文言を cmp.toast で出す"]
  end
  n_0109dda17b22ed66("pin_create<br>PIN を作る")
  n_3451f71cb59963a7 -->|"PIN を作る（pin_create） の 本文（body）"| n_0109dda17b22ed66
  n_fe9b12413bfcb637("pin_edit<br>PIN を直す")
  n_3451f71cb59963a7 -->|"PIN を直す（pin_edit） の 本文（body）"| n_fe9b12413bfcb637
  n_5782fc861c3fa87c -->|"PIN を作る（pin_create） の 表示時間を分で（duration_min）"| n_0109dda17b22ed66
  n_618d027cca1b8c7a["3 の 1-5<br>数の決まり"]
  n_618d027cca1b8c7a -->|"3 の 1-5（切の値・入れたときの初期値）"| n_5782fc861c3fa87c
  n_b206423d9ef78e56 -->|"PIN を作る（pin_create） の 表示時間を分で（duration_min）"| n_0109dda17b22ed66
  n_618d027cca1b8c7a -->|"3 の 1-5（表示時間の選択肢）"| n_b206423d9ef78e56
  n_aee6e39301775697 -->|"PIN を作る（pin_create） の 表示時間を分で（duration_min）"| n_0109dda17b22ed66
  n_618d027cca1b8c7a -->|"3 の 1-5（表示時間の選択肢）"| n_aee6e39301775697
  n_527a9fa8431e3007 -->|"PIN を作る（pin_create） の 表示時間を分で（duration_min）"| n_0109dda17b22ed66
  n_618d027cca1b8c7a -->|"3 の 1-5（選んだ表示時間）"| n_527a9fa8431e3007
  n_206fbe5b0c575d51 -->|"PIN を作る（pin_create） の 募集モード（recruiting）"| n_0109dda17b22ed66
  n_206fbe5b0c575d51 -->|"PIN を直す（pin_edit） の 募集モード（recruiting）"| n_fe9b12413bfcb637
  n_aa048281b5d282bb -->|"PIN を作る（pin_create） の 定員（capacity）"| n_0109dda17b22ed66
  n_aa048281b5d282bb -->|"PIN を直す（pin_edit） の 定員（capacity）"| n_fe9b12413bfcb637
  n_618d027cca1b8c7a -->|"3 の 1-5（定員なし・初期値）"| n_aa048281b5d282bb
  n_4627b7e43b4baf0a -->|"PIN を作る（pin_create） の 定員（capacity）"| n_0109dda17b22ed66
  n_4627b7e43b4baf0a -->|"PIN を直す（pin_edit） の 定員（capacity）"| n_fe9b12413bfcb637
  n_618d027cca1b8c7a -->|"3 の 1-5（定員の範囲）"| n_4627b7e43b4baf0a
  n_bccdc922c848c371 -->|"PIN を作る（pin_create） の 定員（capacity）"| n_0109dda17b22ed66
  n_bccdc922c848c371 -->|"PIN を直す（pin_edit） の 定員（capacity）"| n_fe9b12413bfcb637
  n_618d027cca1b8c7a -->|"3 の 1-5（定員の範囲）"| n_bccdc922c848c371
  n_288ff02081afff82 -->|"PIN を作る（pin_create） の 定員（capacity）"| n_0109dda17b22ed66
  n_288ff02081afff82 -->|"PIN を直す（pin_edit） の 定員（capacity）"| n_fe9b12413bfcb637
  n_7a2749cd28e5e69d{{"pin_place<br>PIN の場所を選ぶ"}}
  n_0fa6206d2763a0c4 -->|"画面 pin_place"| n_7a2749cd28e5e69d
  n_2121d68b46abc077 -->|"PIN を作る（pin_create）、PIN を直す（pin_edit）"| n_0109dda17b22ed66
  n_2121d68b46abc077 -->|"PIN を作る（pin_create）、PIN を直す（pin_edit）"| n_fe9b12413bfcb637
  n_0109dda17b22ed66 -->|"PIN を作る（pin_create）・PIN を直す（pin_edit）（受付）を送っている間"| n_5ac7b09e92fc73c8
  n_fe9b12413bfcb637 -->|"PIN を作る（pin_create）・PIN を直す（pin_edit）（受付）を送っている間"| n_5ac7b09e92fc73c8
  n_f8e879d21608e4ad("pin_delete<br>PIN を消す")
  n_9564847c33d9325d -->|"PIN を消す（pin_delete）"| n_f8e879d21608e4ad
  n_618d027cca1b8c7a -->|"3 の 1-5（1日の作成数・同時の数・募集の数）"| n_29903f05ae936c38
  n_eaee61df0e7dae09("street_get<br>街の範囲を取る")
  n_eaee61df0e7dae09 -->|"街の範囲を取る（street_get） の 街の範囲（area）"| n_737ef48775e5039f
  n_0109dda17b22ed66 -->|"PIN を作る（pin_create） の誤り 投稿の制限中（3 の §3）（posting_restricted）"| n_8fd05a61f3f32610
  n_fe9b12413bfcb637 -->|"PIN を直す（pin_edit） の誤り 投稿の制限中（3 の §3）（posting_restricted）"| n_8fd05a61f3f32610
  n_63373acb9f9582c5("account_access<br>アカウントの状態を取り直す")
  n_63373acb9f9582c5 -->|"アカウントの状態を取り直す（account_access） の 投稿の制限の終わりの時刻（restricted_until）"| n_8fd05a61f3f32610
  n_0cad2b1cd5b96533[["6 §12<br>通信できないとき<br>HTTPTransport / StreetClient / ConnectionState"]]
  n_0cad2b1cd5b96533 -->|"通信できない（6 §12）"| n_4a44e0de2961c7c1
  n_0109dda17b22ed66 -->|"PIN を作る（pin_create） の誤り PIN の1日の数（3 の 1-5）（daily_limit）"| n_8847e6d26a101d26
  n_618d027cca1b8c7a -->|"3 の 1-5（1日の作成数）"| n_8847e6d26a101d26
  n_0109dda17b22ed66 -->|"PIN を作る（pin_create） の誤り PIN の同時の数（3 の 1-5）（active_limit）"| n_4db586af90c4ed7d
  n_618d027cca1b8c7a -->|"3 の 1-5（同時の数）"| n_4db586af90c4ed7d
  n_0109dda17b22ed66 -->|"PIN を作る（pin_create） の誤り 募集モードは1つまで（3 の 1-5）（recruit_limit）"| n_e98dcc451f921d9e
  n_fe9b12413bfcb637 -->|"PIN を直す（pin_edit） の誤り 募集モードは1つまで（3 の 1-5）（recruit_limit）"| n_e98dcc451f921d9e
  n_fe9b12413bfcb637 -->|"PIN を直す（pin_edit） の誤り ほかで変わった（PIN の版など）。最新を取り直す（version_conflict）"| n_c2b2e96dc8d816e0
  n_0109dda17b22ed66 -->|"PIN を作る（pin_create） の誤り 入力の形・値が違う（invalid_input）"| n_7d53555a45eb06b0
  n_fe9b12413bfcb637 -->|"PIN を直す（pin_edit） の誤り 入力の形・値が違う（invalid_input）"| n_7d53555a45eb06b0
```

## pin_place　PIN の場所を選ぶ

```mermaid
flowchart LR
  subgraph screen_pin_place["pin_place　PIN の場所を選ぶ"]
  n_9e76060733b8d1c8["pin_place.guide<br>ピンをドラッグして場所を調整"]
  n_10bca5157325aa7f["pin_place.map<br>map.map と同じ地図の画面のまま、地図だけ（チャット・タブは隠す）。街の範囲とステッカーの印は map.map と同じ。地図を押した所に PIN の印を置き、印をドラッグして動かす。直すときは今の場所に置いた状態で開く。開いたときの中央：直すときは今の場所、作るときは現在地が街の中ならそこ、そうでなければ街の範囲の頂点の平均"]
  n_7ca527fa075b4249["pin_place.st.outside<br>範囲の外：街の範囲の中を選んでください を cmp.toast で出す（決められない）"]
  n_64a0288a2207165d["pin_place.act.done<br>完了（Liquid Glass のボタン。ボタン全体で押せる。上下の余白は小さめ）。選んだ場所を下書きに入れて pin_edit に戻る（まだ保存しない。ほかの入力は保つ）"]
  end
  n_eaee61df0e7dae09("street_get<br>街の範囲を取る")
  n_eaee61df0e7dae09 -->|"街の範囲を取る（street_get） の 街の範囲（area）、街の範囲を取る（street_get） の ステッカー（stickers）"| n_10bca5157325aa7f
  n_eaee61df0e7dae09 -->|"街の範囲を取る（street_get） の 街の範囲（area）、街の範囲を取る（street_get） の ステッカー（stickers）"| n_10bca5157325aa7f
  n_eaee61df0e7dae09 -->|"街の範囲を取る（street_get） の 街の範囲（area）（選んだ場所が範囲外）"| n_7ca527fa075b4249
  n_d3e2f15bd351453d["3 の 2-5<br>数の決まり"]
  n_d3e2f15bd351453d -->|"3 の 2-5（場所の条件）"| n_7ca527fa075b4249
  n_0109dda17b22ed66("pin_create<br>PIN を作る")
  n_64a0288a2207165d -->|"PIN を作る（pin_create） の 場所（place）"| n_0109dda17b22ed66
  n_fe9b12413bfcb637("pin_edit<br>PIN を直す")
  n_64a0288a2207165d -->|"PIN を直す（pin_edit） の 場所（place）"| n_fe9b12413bfcb637
  n_947e510f439467dd{{"pin_edit<br>PIN を作る・直す sheet"}}
  n_64a0288a2207165d -->|"画面 PIN を直す（pin_edit）"| n_947e510f439467dd
```
