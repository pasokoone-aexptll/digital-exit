# 12-auth_email

凡例：→ 項目から呼ぶ・決める。← 項目へ出す・読む。四角は項目・条件、角丸は操作・型、二重枠は部品、六角形は画面。画面だけの項目には線を引かない。

自動生成：`python3 -B scripts/design/interface_map.py`。仕様は変更しない。

## auth_email　メールアドレスを入れる

```mermaid
flowchart LR
  subgraph screen_auth_email["auth_email　メールアドレスを入れる"]
  n_a156df0bc5c49cfd["auth_email.title<br>作成：登録するメールアドレスを入力、ログイン：登録済みのメールアドレスを入力"]
  n_6432c65dd37dd3a1["auth_email.act.email<br>メールアドレスの欄（見本：メールアドレスを入力）"]
  n_6aabc9c7ab1004f8["auth_email.act.send<br>キャラクターと吹き出し（僕をタッチして次へ進む）。押すとコードを送る。読み上げは コードを送る"]
  n_7b6815f3335689e2["auth_email.st.sending<br>メールを送っています…"]
  n_c7252b8f9f1cdd42["auth_email.error<br>誤りの文言（§4-2）"]
  n_bef8d5d60c4b7ce0["auth_email.act.back<br>戻る"]
  end
  n_ecaac44a9cd2424a("Auth<br>ログイン・メール")
  n_6432c65dd37dd3a1 -->|"ログイン・メール（Auth） コードを送る（otp）（コードを送る）の メールアドレス（email）"| n_ecaac44a9cd2424a
  n_6aabc9c7ab1004f8 -->|"ログイン・メール（Auth） コードを送る（otp）"| n_ecaac44a9cd2424a
  n_ecaac44a9cd2424a -->|"ログイン・メール（Auth） コードを送る（otp） を送っている間"| n_7b6815f3335689e2
  n_ecaac44a9cd2424a -->|"ログイン・メール（Auth） コードを送る（otp） の誤り（5 §4-3 の ログイン・メール（Auth） の失敗の振り分け）"| n_c7252b8f9f1cdd42
  n_0cad2b1cd5b96533[["6 §12<br>通信できないとき<br>HTTPTransport / StreetClient / ConnectionState"]]
  n_0cad2b1cd5b96533 -->|"通信できない（6 §12）"| n_c7252b8f9f1cdd42
  n_18751291d02753d9{{"welcome<br>ようこそ（作成／ログインを選ぶ）"}}
  n_bef8d5d60c4b7ce0 -->|"画面 welcome"| n_18751291d02753d9
```

## auth_code　コードを入れる

```mermaid
flowchart LR
  subgraph screen_auth_code["auth_code　コードを入れる"]
  n_31d9269207af458c["auth_code.sent<br>見出し コードを入力 の下に （桁）桁のコードをメールに送信しました"]
  n_badd2a591bdba612["auth_code.act.code<br>コードの欄（桁は 3 の 1-1）"]
  n_ddb72cd53a09d27b["auth_code.act.resend<br>メッセージを再送信。60秒たつまで auth_code.resend_wait（送信されませんでしたか？（秒）秒後に再送信、残り秒）"]
  n_6eee1dcabc7ee3bf["auth_code.resend_wait<br>メッセージを再送信。60秒たつまで auth_code.resend_wait（送信されませんでしたか？（秒）秒後に再送信、残り秒）"]
  n_9a8d558f106b3fd3["auth_code.st.verifying<br>認証中（6桁がそろったら自動で確かめる。ボタンはない）"]
  n_a8742dae34c959c3["auth_code.st.verified<br>認証できました（確かめられた印。印を見せてから次の画面へ）"]
  n_595a34f4677feec4["auth_code.st.registered_notice<br>登録済みなのに作成を選んだ：このメールは登録済みです。ログインしました"]
  n_2773f9f32821a0a5["auth_code.error<br>誤りの文言"]
  n_336d56edaced7d07["auth_code.act.change_email<br>メールアドレスを変更"]
  end
  n_c98146e267b25b54["3 の 1-1<br>数の決まり"]
  n_c98146e267b25b54 -->|"3 の 1-1（コードの桁数）"| n_31d9269207af458c
  n_ecaac44a9cd2424a("Auth<br>ログイン・メール")
  n_badd2a591bdba612 -->|"ログイン・メール（Auth） コードで入る（verify）（コードで入る）の コード・トークン（token）"| n_ecaac44a9cd2424a
  n_c98146e267b25b54 -->|"3 の 1-1（コードの桁数）"| n_badd2a591bdba612
  n_ddb72cd53a09d27b -->|"ログイン・メール（Auth） コードを送る（otp）、3 の 1-1"| n_ecaac44a9cd2424a
  n_ecaac44a9cd2424a -->|"ログイン・メール（Auth） コードを送る（otp）、3 の 1-1"| n_6eee1dcabc7ee3bf
  n_ecaac44a9cd2424a -->|"ログイン・メール（Auth） コードで入る（verify）"| n_9a8d558f106b3fd3
  n_ecaac44a9cd2424a -->|"ログイン・メール（Auth） コードで入る（verify） が通ったとき"| n_a8742dae34c959c3
  n_63373acb9f9582c5("account_access<br>アカウントの状態を取り直す")
  n_63373acb9f9582c5 -->|"アカウントの状態を取り直す（account_access） の アカウントの状態（status）（作成を選び、認証後に登録済みと判明したとき）"| n_595a34f4677feec4
  n_ecaac44a9cd2424a -->|"ログイン・メール（Auth） コードで入る（verify）・コードを送る（otp） の誤り（5 §4-3 の ログイン・メール（Auth） の失敗の振り分け）"| n_2773f9f32821a0a5
  n_0cad2b1cd5b96533[["6 §12<br>通信できないとき<br>HTTPTransport / StreetClient / ConnectionState"]]
  n_0cad2b1cd5b96533 -->|"通信できない（6 §12）"| n_2773f9f32821a0a5
  n_0696b591bb5046b8{{"auth_email<br>メールアドレスを入れる"}}
  n_336d56edaced7d07 -->|"画面 auth_email"| n_0696b591bb5046b8
```

## review_login　審査用のログイン

```mermaid
flowchart LR
  subgraph screen_review_login["review_login　審査用のログイン"]
  n_66a9f9fb8010a7de["review_login.act.email<br>審査用のメール・パスワード・ログイン"]
  n_86da687345d5714a["review_login.act.password<br>審査用のメール・パスワード・ログイン"]
  n_09ea0dc4bd0e9862["review_login.act.login<br>審査用のメール・パスワード・ログイン"]
  n_dde905fd3b68e23d["review_login.note<br>審査専用の街に接続します。"]
  end
  n_ecaac44a9cd2424a("Auth<br>ログイン・メール")
  n_66a9f9fb8010a7de -->|"ログイン・メール（Auth） 審査用のアカウントで入る（password）"| n_ecaac44a9cd2424a
  n_86da687345d5714a -->|"ログイン・メール（Auth） 審査用のアカウントで入る（password）"| n_ecaac44a9cd2424a
  n_09ea0dc4bd0e9862 -->|"ログイン・メール（Auth） 審査用のアカウントで入る（password）"| n_ecaac44a9cd2424a
```

## welcome　ようこそ（作成／ログインを選ぶ）

```mermaid
flowchart LR
  subgraph screen_welcome["welcome　ようこそ（作成／ログインを選ぶ）"]
  n_1c9e53ea0d940ef6["welcome.act.review_entry<br>App Review ログイン（目立たない文字だけのボタン）→ review_login"]
  end
  n_0bd80fa323661558{{"review_login<br>審査用のログイン"}}
  n_1c9e53ea0d940ef6 -->|"画面 review_login"| n_0bd80fa323661558
```
