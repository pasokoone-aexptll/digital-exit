# 20-inbox

凡例：→ 項目から呼ぶ・決める。← 項目へ出す・読む。四角は項目・条件、角丸は操作・型、二重枠は部品、六角形は画面。画面だけの項目には線を引かない。

自動生成：`python3 -B scripts/design/interface_map.py`。仕様は変更しない。

## inbox　お知らせの一覧（タブ3）

```mermaid
flowchart LR
  subgraph screen_inbox["inbox　お知らせの一覧（タブ3）"]
  n_88a91c7a7e372c38["inbox.title<br>通知"]
  n_478cc719145c23ce["inbox.day_heading<br>日付の見出し（今日は Today、ほかは txt.inbox.月/日）"]
  n_6cc91f9f77f96213["inbox.items.row.icon<br>種類の印、または人のプロフィール写真"]
  n_183d7cbe65c258dd["inbox.items.row.text<br>種類ごとの文（§4-6）"]
  n_a2fc55ca2b9d24e2["inbox.items.row.time<br>時刻（時:分（24時間、2桁。例 09:05））"]
  n_f2c14df1043eb852["inbox.items.row.act.open<br>→ inbox_detail"]
  n_7db4169722d481ad["inbox.st.empty<br>まだ何もありません"]
  n_2c54c104cd861b9c["inbox.act.enable_push<br>Push が許可されていないときに出すカード：通知のアイコン、プッシュ通知を有効にする、横に 有効にする のボタン。まだ聞いていなければ許可を求め、断られていれば iPhone の設定アプリを開く"]
  end
  n_b170ac970d26399a("notification_list<br>お知らせの一覧")
  n_b170ac970d26399a -->|"お知らせの一覧（notification_list） の お知らせの一覧（items） の 作った時刻（created_at）"| n_478cc719145c23ce
  n_b170ac970d26399a -->|"お知らせの一覧（notification_list） の お知らせの一覧（items） の 種類（kind）"| n_6cc91f9f77f96213
  n_b170ac970d26399a -->|"お知らせの一覧（notification_list） の お知らせの一覧（items） の 参加した人・メンションした人（actor）"| n_6cc91f9f77f96213
  n_b170ac970d26399a -->|"お知らせの一覧（notification_list） の お知らせの一覧（items） の 種類（kind）"| n_183d7cbe65c258dd
  n_b170ac970d26399a -->|"お知らせの一覧（notification_list） の お知らせの一覧（items） の 参加した人・メンションした人（actor）"| n_183d7cbe65c258dd
  n_b170ac970d26399a -->|"お知らせの一覧（notification_list） の お知らせの一覧（items） の 今の PIN の本文（pin_body）"| n_183d7cbe65c258dd
  n_b170ac970d26399a -->|"お知らせの一覧（notification_list） の お知らせの一覧（items） の 作った時刻（created_at）"| n_a2fc55ca2b9d24e2
  n_bfec7032870ff298{{"inbox_detail<br>お知らせの詳細"}}
  n_f2c14df1043eb852 -->|"画面 inbox_detail"| n_bfec7032870ff298
  n_b170ac970d26399a -->|"お知らせの一覧（notification_list） の お知らせの一覧（items）（0件）"| n_7db4169722d481ad
  n_862f704e2a064057[["6 §10<br>Push<br>PhonePushDevice / PushCoordinator"]]
  n_2c54c104cd861b9c -->|"6 §10"| n_862f704e2a064057
```

## inbox_detail　お知らせの詳細

```mermaid
flowchart LR
  subgraph screen_inbox_detail["inbox_detail　お知らせの詳細"]
  n_7f9277cc1b5c3285["inbox_detail.text<br>種類ごとの文（§4-6）"]
  n_c4640e33e35acfde["inbox_detail.pin_body<br>PIN の本文（消えていれば 削除されました）"]
  n_744c0e111d7dd23c["inbox_detail.act.open_target<br>開く（PIN・チャットを開く。PIN は home.pins.row.act.open と同じく、地図へ移って PIN の場所で pin を開く）。PIN が消えた・見えないとき、メンションの投稿が消えたとき、通報の対応の知らせのときは出さない"]
  n_37c688fa925a52de["inbox_detail.act.ack<br>了解しました（了解しました）"]
  n_f2b1145963f5f4be["inbox_detail.act.back<br>左上の「‹」（読み上げに 戻る）→ inbox。了解にはしない"]
  end
  n_b170ac970d26399a("notification_list<br>お知らせの一覧")
  n_b170ac970d26399a -->|"お知らせの一覧（notification_list） の お知らせの一覧（items） の 種類（kind）"| n_7f9277cc1b5c3285
  n_b170ac970d26399a -->|"お知らせの一覧（notification_list） の お知らせの一覧（items） の 参加した人・メンションした人（actor）"| n_7f9277cc1b5c3285
  n_b170ac970d26399a -->|"お知らせの一覧（notification_list） の お知らせの一覧（items） の 今の PIN の本文（pin_body）"| n_7f9277cc1b5c3285
  n_b170ac970d26399a -->|"お知らせの一覧（notification_list） の お知らせの一覧（items） の 今の PIN の本文（pin_body）（なし（null） のとき削除済みの文）"| n_c4640e33e35acfde
  n_b170ac970d26399a -->|"お知らせの一覧（notification_list） の お知らせの一覧（items） の 種類（kind）"| n_744c0e111d7dd23c
  n_b170ac970d26399a -->|"お知らせの一覧（notification_list） の お知らせの一覧（items） の PIN の ID（pin_id）"| n_744c0e111d7dd23c
  n_b170ac970d26399a -->|"お知らせの一覧（notification_list） の お知らせの一覧（items） の 元の投稿の ID（message_id）"| n_744c0e111d7dd23c
  n_ae7fe6ce09f87204{{"map<br>地図（タブ2）とチャット"}}
  n_744c0e111d7dd23c -->|"画面 map（PIN（PIN） の 場所（place） へ）"| n_ae7fe6ce09f87204
  n_093d780581856392{{"pin<br>PIN の sheet"}}
  n_744c0e111d7dd23c -->|"画面 PIN（pin）（PIN（PIN））"| n_093d780581856392
  n_744c0e111d7dd23c -->|"画面 map（チャット）"| n_ae7fe6ce09f87204
  n_c96f4835f938be28("notification_ack<br>了解しました")
  n_37c688fa925a52de -->|"了解しました（notification_ack）"| n_c96f4835f938be28
  n_065a72e33d4a231c{{"inbox<br>お知らせの一覧（タブ3）"}}
  n_f2b1145963f5f4be -->|"画面 inbox"| n_065a72e33d4a231c
```
