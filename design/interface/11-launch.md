# 11-launch

凡例：→ 項目から呼ぶ・決める。← 項目へ出す・読む。四角は項目・条件、角丸は操作・型、二重枠は部品、六角形は画面。画面だけの項目には線を引かない。

自動生成：`python3 -B scripts/design/interface_map.py`。仕様は変更しない。

## launch　起動の演出

```mermaid
flowchart LR
  subgraph screen_launch["launch　起動の演出"]
  n_a944828c2eb712e6["launch.st.playing<br>演出の途中"]
  n_7f12bb32bcbbc1b9["launch.st.done<br>終わり（演出の長さと動きは Figma）"]
  n_f58741c084a56c95["launch.st.offline<br>起動したとき account_access が取れない：オフラインです。最後に取得した内容を表示しています。 と launch.act.retry（もう一度）。取れたら、状態に合った画面へ"]
  n_a7d4dca9e218e19b["launch.act.retry<br>起動したとき account_access が取れない：オフラインです。最後に取得した内容を表示しています。 と launch.act.retry（もう一度）。取れたら、状態に合った画面へ"]
  end
  n_63373acb9f9582c5("account_access<br>アカウントの状態を取り直す")
  n_63373acb9f9582c5 -->|"アカウントの状態を取り直す（account_access）"| n_f58741c084a56c95
  n_a7d4dca9e218e19b -->|"アカウントの状態を取り直す（account_access）"| n_63373acb9f9582c5
```

## welcome　ようこそ（作成／ログインを選ぶ）

```mermaid
flowchart LR
  subgraph screen_welcome["welcome　ようこそ（作成／ログインを選ぶ）"]
  n_8b4efbf359e54b70["welcome.title<br>ようこそ"]
  n_d63a405efb1e5133["welcome.act.create<br>アカウントを作成する → auth_email（作成）"]
  n_a31d88ec4e93c99c["welcome.act.login<br>すでにアカウントを持っている → auth_email（ログイン）"]
  n_93679006dc7fb41f["welcome.note<br>アカウント作成またはログインには招待が必要です（welcome.act.login の下の小さな字）"]
  end
  n_0696b591bb5046b8{{"auth_email<br>メールアドレスを入れる"}}
  n_d63a405efb1e5133 -->|"画面 auth_email（作成）"| n_0696b591bb5046b8
  n_a31d88ec4e93c99c -->|"画面 auth_email（ログイン）"| n_0696b591bb5046b8
```

## welcome_done　「○○さん 利用を始めましょう！」

```mermaid
flowchart LR
  subgraph screen_welcome_done["welcome_done　「○○さん 利用を始めましょう！」"]
  n_aeafd0c6096f7b8f["welcome_done.name<br>（名前）さん（○○さん）"]
  n_0ce18f6724326e96["welcome_done.message<br>利用を始めましょう！"]
  n_2c401dcbef948245["welcome_done.countdown<br>（秒）秒後に自動でホームへ移ります（3 の 1-1 の秒で Home へ）"]
  n_84a11f96bfdab3f4["welcome_done.act.go_home<br>ホームへ進む"]
  end
  n_b582f9f6fe975427("profile_get<br>プロフィール")
  n_b582f9f6fe975427 -->|"プロフィール（profile_get） の 名前（name）"| n_aeafd0c6096f7b8f
  n_c98146e267b25b54["3 の 1-1<br>数の決まり"]
  n_c98146e267b25b54 -->|"3 の 1-1（Home（Home） へ自動で移るまでの秒数）"| n_2c401dcbef948245
  n_1494ae6773d99f2e{{"home<br>Home（タブ1）"}}
  n_84a11f96bfdab3f4 -->|"画面 home"| n_1494ae6773d99f2e
```
