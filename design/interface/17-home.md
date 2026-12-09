# 17-home

凡例：→ 項目から呼ぶ・決める。← 項目へ出す・読む。四角は項目・条件、角丸は操作・型、二重枠は部品、六角形は画面。画面だけの項目には線を引かない。

自動生成：`python3 -B scripts/design/interface_map.py`。仕様は変更しない。

## home　Home（タブ1）

```mermaid
flowchart LR
  subgraph screen_home["home　Home（タブ1）"]
  n_2d1870346872c681["home.logo<br>ロゴ"]
  n_4412886ddffa4dc9["home.ghost_toggle<br>cmp.ghost_toggle"]
  n_e0bc08be3ea3fbe9["home.act.create_pin<br>「＋」（Liquid Glass のボタン）→ 地図へ移って pin_edit"]
  n_570d36d497d16be6["home.act.refresh<br>一覧を下へ引いて取り直す（取れていた内容は出したまま）"]
  n_fe820cc07145b48b["home.section.mine<br>区分の見出し 自分が作ったPIN"]
  n_149cc29798b0c438["home.section.recruiting<br>募集中"]
  n_b50997d9945b7fec["home.section.plain<br>電信PIN"]
  n_50afc3f839db57a9["home.section.joined<br>参加中"]
  n_693e08bc0150a996["home.section.mine.st.empty<br>その区分が0件：見出しごと出さない"]
  n_be4b8963136f6cc1["home.section.recruiting.st.empty<br>その区分が0件：見出しごと出さない"]
  n_2ba4a330758b09a5["home.section.plain.st.empty<br>その区分が0件：見出しごと出さない"]
  n_14a3bac9b36bba9b["home.section.joined.st.empty<br>その区分が0件：見出しごと出さない"]
  n_6fd7a3eb5189e1fb["home.pins.row.host<br>cmp.person_chip（押しても開かない。行を押すと PIN、行を長押しするとホストの person。2026-12-09、オーナーが決定）"]
  n_02e3e7e4c5ef3275["home.pins.row.counts<br>現地の人数/定員（（現地の人数）/（定員）人。定員なしは（現地の人数）人）"]
  n_66fbb0b331fccc37["home.pins.row.body<br>本文"]
  n_410a8b40c2e1ce46["home.pins.row.arrived<br>cmp.avatar_stack"]
  n_b6af6d6afabcded9["home.pins.row.my_state<br>参加予定 / 現地（参加予定 / 現地にいます。参加中の区分だけ）"]
  n_1b0f606d4d327cec["home.pins.row.act.locate<br>位置を確認する（地図でその PIN へ）"]
  n_7daa64eb4ae7eec7["home.pins.row.act.open<br>行を押す → 地図へ移り、その PIN の場所へ地図を動かして、pin を開く"]
  n_c6113e2f52163b21["home.invite_banner<br>招待QRで友達を招待しよう！、home.invite_banner.remaining（残り（数）招待）"]
  n_ef8ba9d0761cbb3f["home.invite_banner.remaining<br>招待QRで友達を招待しよう！、home.invite_banner.remaining（残り（数）招待）"]
  n_c8b52254a54ff57f["home.invite_banner.act.open<br>→ invite"]
  n_d21bab2da8bb30c6["home.st.empty<br>PIN が1つもない（PINがまだありません）"]
  n_2b8931ede8a194f8["home.st.error<br>取れなかったとき：cmp.toast（うまくいきませんでした。もう一度お試しください。）と cmp.toast.act.retry"]
  end
  n_f9f4ebba1d02c418[["6 §6-1<br>ゴーストの切り替え<br>VisitCoordinator"]]
  n_f9f4ebba1d02c418 -->|"ゴーストの選び（6 §6-1）"| n_4412886ddffa4dc9
  n_69f3ed71df193f12[["6 §状態の名前<br>状態の名前<br>LocationObserver"]]
  n_69f3ed71df193f12 -->|"6 の状態の名前"| n_4412886ddffa4dc9
  n_4412886ddffa4dc9 -->|"ゴーストの切り替え（6 §6-1）"| n_f9f4ebba1d02c418
  n_ae7fe6ce09f87204{{"map<br>地図（タブ2）とチャット"}}
  n_e0bc08be3ea3fbe9 -->|"画面 map"| n_ae7fe6ce09f87204
  n_947e510f439467dd{{"pin_edit<br>PIN を作る・直す sheet"}}
  n_e0bc08be3ea3fbe9 -->|"画面 PIN を直す（pin_edit）"| n_947e510f439467dd
  n_a93736d32fd5d150("pin_list<br>PIN の一覧")
  n_570d36d497d16be6 -->|"PIN の一覧（pin_list）"| n_a93736d32fd5d150
  n_dd95acbdab20d251("invite_list<br>招待の履歴")
  n_570d36d497d16be6 -->|"招待の履歴（invite_list）（Home（Home） の取り直し）"| n_dd95acbdab20d251
  n_a93736d32fd5d150 -->|"PIN の一覧（pin_list） の PIN の一覧（pins）（参加の状態（my_state） = ホスト（host） の項目が0件）"| n_693e08bc0150a996
  n_a93736d32fd5d150 -->|"PIN の一覧（pin_list） の PIN の一覧（pins）（参加の状態（my_state） = 参加していない（none） かつ 募集モード（recruiting） = 真（true） の項目が0件）"| n_be4b8963136f6cc1
  n_a93736d32fd5d150 -->|"PIN の一覧（pin_list） の PIN の一覧（pins）（参加の状態（my_state） ≠ ホスト（host） かつ 募集モード（recruiting） = 偽（false） の項目が0件）"| n_2ba4a330758b09a5
  n_a93736d32fd5d150 -->|"PIN の一覧（pin_list） の PIN の一覧（pins）（参加の状態（my_state） = 参加予定（planned） または 現地（arrived） の項目が0件）"| n_14a3bac9b36bba9b
  n_bb84d9f9a9af3cba("pin<br>PIN")
  n_bb84d9f9a9af3cba -->|"PIN（pin） の ホスト（host）"| n_6fd7a3eb5189e1fb
  n_bb84d9f9a9af3cba -->|"PIN（pin） の 人数（counts）、PIN（pin） の 定員（capacity）"| n_02e3e7e4c5ef3275
  n_bb84d9f9a9af3cba -->|"PIN（pin） の 人数（counts）、PIN（pin） の 定員（capacity）"| n_02e3e7e4c5ef3275
  n_bb84d9f9a9af3cba -->|"PIN（pin） の 本文（body）"| n_66fbb0b331fccc37
  n_bb84d9f9a9af3cba -->|"PIN（pin） の 現地（arrived）"| n_410a8b40c2e1ce46
  n_bb84d9f9a9af3cba -->|"PIN（pin） の 参加の状態（my_state）"| n_b6af6d6afabcded9
  n_1b0f606d4d327cec -->|"画面 map（選んだ PIN（PIN） の 場所（place） へ）"| n_ae7fe6ce09f87204
  n_7daa64eb4ae7eec7 -->|"画面 map（選んだ PIN（PIN） の 場所（place） へ）"| n_ae7fe6ce09f87204
  n_093d780581856392{{"pin<br>PIN の sheet"}}
  n_7daa64eb4ae7eec7 -->|"画面 PIN（pin）"| n_093d780581856392
  n_dd95acbdab20d251 -->|"招待の履歴（invite_list） の 残りの数（remaining）"| n_c6113e2f52163b21
  n_dd95acbdab20d251 -->|"招待の履歴（invite_list） の 残りの数（remaining）"| n_ef8ba9d0761cbb3f
  n_d24ccb179aece673{{"invite<br>招待QR"}}
  n_c8b52254a54ff57f -->|"画面 invite"| n_d24ccb179aece673
  n_a93736d32fd5d150 -->|"PIN の一覧（pin_list） の PIN の一覧（pins）（0件）"| n_d21bab2da8bb30c6
  n_a93736d32fd5d150 -->|"PIN の一覧（pin_list）"| n_2b8931ede8a194f8
```
