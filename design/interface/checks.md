# つながりの照合

凡例：→ 項目から呼ぶ・決める。← 項目へ出す・読む。四角は項目・条件、角丸は操作・型、二重枠は部品、六角形は画面。画面だけの項目には線を引かない。

自動生成：`python3 -B scripts/design/interface_map.py`。仕様は変更しない。

不一致・接続先を特定できない参照を一覧にする。仕様の正誤は決めない。

A: 全キーの接続先、B: 入出力の各段、C: 誤りの語、D: アカウントの状態、E: 画面キー、F: Core の直接呼出し・端末の手順。

§5 にあるキーは §5 を使い、§5 にないキーは元の列を使う。省略された操作名は推測しない。D はアカウントの状態を照合し、本人・ホスト・同じセッション・投稿制限・審査用など実行時の条件を満たすかは未確認。Core 図はコメントを除いた直接呼び出しだけを載せ、注入された処理の呼出先は推測しない。Mermaid は生成構文と参照整合性をテストする。外部レンダラーでの表示は未確認。

A: 1 | B: 0 | C: 0 | D: 1 | E: 0 | F: 0

| 番号 | 確かめ | キー | つながる先 | 何が合わないか | spec のどこ |
| --- | --- | --- | --- | --- | --- |
| 1 | D | auth_code.st.registered_notice | account_access | 画面の状態 signed_out は呼べる人「ログイン」に含まれない | spec/05 §3-2・§5 / spec/04 §2 / spec/05 §2 / AccountRouter |
| 2 | A | pin_edit.preview | なし | 元・§5 に接続先がない | spec/05 §1・§3・§5 |

## 図の数

| ファイル | 図 | ノード | 線 |
| --- | --- | --- | --- |
| 00-flow.md | 画面の流れ | 67 | 134 |
| 01-contract.md | spec/04 §0　共通の決まり | 5 | 0 |
| 01-contract.md | spec/04 §2　時刻・アカウント・同意 | 6 | 0 |
| 01-contract.md | spec/04 §3　プロフィール・街のアイコン | 7 | 0 |
| 01-contract.md | spec/04 §4　街と入街 | 11 | 0 |
| 01-contract.md | spec/04 §5　地図 | 1 | 0 |
| 01-contract.md | spec/04 §6　電信PIN | 7 | 0 |
| 01-contract.md | spec/04 §7　チャット | 6 | 0 |
| 01-contract.md | spec/04 §8　お知らせ | 2 | 0 |
| 01-contract.md | spec/04 §9　招待・ブロック・通報 | 6 | 0 |
| 01-contract.md | spec/04 §10　退会 | 2 | 0 |
| 01-contract.md | spec/04 §12　Push の登録 | 1 | 0 |
| 01-contract.md | spec/04 §14　運営 | 24 | 0 |
| 01-contract.md | spec/04 §1　Auth | 7 | 0 |
| 01-contract.md | spec/04 §11　Storage | 6 | 0 |
| 01-contract.md | spec/04 §13　Realtime | 9 | 0 |
| 02-app-core.md | Core の直接呼び出し | 41 | 27 |
| 10-common.md | cmp　共通の部品 | 42 | 36 |
| 11-launch.md | launch　起動の演出 | 5 | 2 |
| 11-launch.md | welcome　ようこそ（作成／ログインを選ぶ） | 4 | 2 |
| 11-launch.md | welcome_done　「○○さん 利用を始めましょう！」 | 7 | 3 |
| 12-auth_email.md | auth_email　メールアドレスを入れる | 9 | 6 |
| 12-auth_email.md | auth_code　コードを入れる | 13 | 10 |
| 12-auth_email.md | review_login　審査用のログイン | 5 | 3 |
| 12-auth_email.md | welcome　ようこそ（作成／ログインを選ぶ） | 2 | 1 |
| 13-consent.md | consent　年齢と同意 | 20 | 11 |
| 13-consent.md | withdraw　退会の確かめ | 7 | 6 |
| 14-invite_scan.md | invite_scan　招待QR を読む | 11 | 5 |
| 14-invite_scan.md | invite_checking　招待を確かめている | 6 | 5 |
| 15-setup_name.md | setup_name　名前 | 10 | 7 |
| 15-setup_name.md | setup_avatar　プロフィール写真 | 17 | 11 |
| 15-setup_name.md | setup_icon　街のアイコンの画像 | 13 | 13 |
| 16-blocked_access.md | blocked_access　利用停止・退会済み | 7 | 4 |
| 17-home.md | home　Home（タブ1） | 33 | 25 |
| 18-map.md | map　地図（タブ2）とチャット | 73 | 66 |
| 18-map.md | entry　入街の sheet | 19 | 13 |
| 18-map.md | exit_dialog　「出ますか？」 | 1 | 0 |
| 19-pin.md | pin　PIN の sheet | 30 | 37 |
| 19-pin.md | pin_joined　参加確定の sheet | 10 | 6 |
| 19-pin.md | pin_edit　PIN を作る・直す sheet | 39 | 44 |
| 19-pin.md | pin_place　PIN の場所を選ぶ | 10 | 8 |
| 20-inbox.md | inbox　お知らせの一覧（タブ3） | 11 | 10 |
| 20-inbox.md | inbox_detail　お知らせの詳細 | 10 | 12 |
| 21-settings.md | settings　設定（タブ4） | 22 | 12 |
| 21-settings.md | profile_edit　プロフィールを直す | 16 | 23 |
| 21-settings.md | street_icon　街のアイコン | 12 | 11 |
| 21-settings.md | invite　招待QR | 20 | 18 |
| 21-settings.md | blocks　ブロック | 13 | 10 |
| 21-settings.md | account　アカウント（メールアドレスの変更、ログアウト、退会） | 20 | 16 |
| 21-settings.md | person　ほかの人のプロフィールの sheet | 9 | 10 |
| 21-settings.md | report　通報の sheet | 20 | 18 |
| 22-op_home.md | op_home　運営の画面（§3-12） | 12 | 6 |
| 22-op_home.md | op_members　運営の画面（§3-12） | 3 | 2 |
| 22-op_home.md | op_member　運営の画面（§3-12） | 6 | 9 |
| 22-op_home.md | op_reports　運営の画面（§3-12） | 3 | 2 |
| 22-op_home.md | op_report　運営の画面（§3-12） | 13 | 40 |
| 22-op_home.md | op_invites　運営の画面（§3-12） | 4 | 4 |
| 22-op_home.md | op_stickers　運営の画面（§3-12） | 10 | 19 |
| 22-op_home.md | op_sticker_new　運営の画面（§3-12） | 5 | 4 |
| 22-op_home.md | op_place　運営の画面（§3-12） | 6 | 6 |
| 22-op_home.md | op_sticker　運営の画面（§3-12） | 20 | 74 |
| 22-op_home.md | op_filter　運営の画面（§3-12） | 6 | 8 |
| 22-op_home.md | op_policy　運営の画面（§3-12） | 4 | 3 |
