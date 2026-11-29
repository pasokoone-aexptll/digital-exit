# 審査と掲載情報：電信出口

この文書は、App Store に出すための情報と、審査のための準備を書く。Claude Code は、ここに書いたとおりに入れる。ここにないことを入れるときは、オーナーに聞く。

- App Store Connect に入れるのは Claude Code（Apple のアカウントの操作が要るところはオーナー）。**提出のボタンはオーナーが押す。**

## 1. アプリの情報

| 項目 | 値 |
| --- | --- |
| 名前 | 電信出口 |
| Bundle ID | `sh.dreamcloud.exit`（00-tech-baseline.md） |
| サブタイトル | Nodeを捨てよ、町へ出よう |
| カテゴリ | ソーシャルネットワーキング |
| 価格 | 無料 |
| 配信する国と地域 | 日本だけ |
| 年齢区分 | App Store Connect の質問票に、§4 のとおり答えて決まったもの（質問票の答えを変えて区分を選ばない）。出た区分が 13+ より上なら、アプリで 13〜17歳を使えるままにするかを、そのときオーナーに聞く |
| 規約・プライバシー・サポートの URL | `https://hello.dreamcloud.sh/terms/`・`/privacy/`・`/support/`（中身はこのアプリのために新しく作る。§7） |
| 著作権 | `2026 DreamCloud`。この欄に屋号を書けないと分かったら、オーナーに聞く（本名を使うことになる。本名はリポジトリに書かず、そのときオーナーから聞く） |

## 2. 説明文（下書き。オーナーが確かめる）

> 電信出口は、ある街に、今、仲間が何人いて、どのあたりにいるかを、地図で感じられるアプリです。
>
> ・街に貼られた NFC ステッカーにかざすと、その街に入れます。
> ・街に入っている間、あなたは名前のない「気配」として地図に出ます。誰なのかは分かりません。
> ・地図を開けば、街に今何人いるか、どこに集まっているかが分かります。投稿も返事もしなくてかまいません。
> ・会いたくなったら、街のチャットや「電信PIN」で、名前を出して呼びかけられます。行くかどうかは自由です。
>
> 招待制です。会員から招待QRを受け取って始めます。

- キーワード（カンマ区切り、100文字まで）：`オフ会,通話,街,地図,気配,池袋,招待制,合流,チャット,居場所,界隈,ゆるいつながり,近くの人,集まり,オフライン,散歩,NFC,匿名`
- 宣伝の文（Promotional Text）：なし。

## 3. スクリーンショット

- 大きさ：App Store Connect の「スクリーンショットの仕様」で今必須とされている iPhone の大きさ（2026-11-29 に読んだときは、Dynamic Island のある iPhone の画面の大きさのうち少なくとも1つ。提出の準備のときに、その時点の仕様を読み直して決める）。
- 枚数と順番（審査用の街で、審査用のアカウントと見本のデータで撮る。本番の会員のものを写さない）：
  1. 地図：気配のまとまりと、街の人数、PIN が見える
  2. 地図のチャット
  3. PIN の sheet（募集モード、現地の人がいる）
  4. Home
  5. 入街の sheet（成功）
- 説明の帯などの飾りを付ける。飾りはオーナーが Figma で作る（スクリーンショットの画像は Claude Code が撮って渡す）。

## 4. 年齢区分の質問票の答え方（事実だけを答える）

| 質問の中身 | 答え |
| --- | --- |
| 利用者が作る内容（投稿・画像）がある | ある（チャット、PIN、プロフィール写真、街のアイコン） |
| 利用者どうしの連絡 | ある（チャット） |
| 現実で会うこと | ある（電信PIN で合流できる） |
| 位置の共有 | ある（名前のない気配として、10m に丸めた点をまとめたもの） |
| 通報とブロック | ある |
| 成人向けの内容・暴力・賭け事など | ない（アプリとして載せない） |

## 5. App のプライバシー（App Store Connect の「データの収集」）

| データの種類 | 集める | 使い道 | 本人と結びつくか | トラッキング |
| --- | --- | --- | --- | --- |
| メールアドレス | はい | アプリの機能（ログイン） | はい | いいえ |
| 名前（表示名） | はい | アプリの機能 | はい | いいえ |
| 写真（プロフィール写真、街のアイコン） | はい | アプリの機能 | はい | いいえ |
| ほかの利用者とのやりとり（チャット、PIN） | はい | アプリの機能 | はい | いいえ |
| 正確な位置（10m に丸めた点。滞在の間だけ） | はい | アプリの機能 | はい（サーバーの中では滞在と結びつく） | いいえ |
| ユーザー ID | はい | アプリの機能 | はい | いいえ |
| デバイス ID（Push のトークン） | はい | アプリの機能 | はい | いいえ |
| 年齢の区分 | はい | アプリの機能（利用の可否） | はい | いいえ |
| 診断・使用状況・広告 | いいえ | — | — | — |

- Push のトークンを「デバイス ID」に入れるかは、Apple の説明（「その他のデバイスレベルの ID」）からの読みで、Apple が明記しているわけではない。提出の準備のときに、その時点の説明を読み直して決める。
- チャットは利用者どうしの公開の会話なので「その他のユーザコンテンツ」に入れる（Apple の説明では、利用者どうしの非公開のメッセージは「メールまたはテキストメッセージ」）。

- トラッキング（ATT）はしない。広告・解析の SDK は入れない。
- Info.plist の使い道の説明（位置・カメラ・写真・NFC）の文は、5 の文言の表の `txt.plist.*`。

## 6. 審査の準備

### 6-1. 審査用の街と審査用のアカウント（3 の §4）

- 本番の Supabase の中に、審査用の街を1つ作る（名前「審査用の街」、範囲は 3 の §4）。
- 審査用のアカウントを2つ作る（PIN への参加やチャットのやりとりを、2人で試せるように）。メールアドレスは `review1@dreamcloud.sh` と `review2@dreamcloud.sh`（メールを受け取れなくてよい）、パスワードは安全な乱数で作る（16文字以上）。パスワードは App Store Connect の審査情報にだけ書き、リポジトリに書かない。
- 見本のデータ（審査用の街だけ。1時間ごとに作り直し、期限で消えないようにする。3 の §4）：
  - 見本の会員3人（審査用のアカウントとは別）：名前 `sample_aoi`・`sample_ren`・`sample_mio`。プロフィール写真と街のアイコンは、オーナーが用意した見本の画像（人の顔でないもの）。
  - 気配：3人の点を、決まった点から東へ5m・西へ5m・東へ80m の所（10m の格子の中心に丸める）に置く。どれかが審査用の街の範囲の外になるなら、その点は決まった点に寄せる。
  - PIN：`sample_aoi` の募集モードの PIN（本文「公園でボードゲームしてます。途中参加OK」、定員6、`sample_ren` が現地）と、`sample_mio` の募集モードでない PIN（本文「この辺り、今日は静か」）。場所は、募集モードのものが決まった点、もう1つが決まった点から西へ30m。どちらも表示時間24時間。1時間ごとの作り直しで、期限まで1時間を切っていれば作り直す（作り直すときは、お知らせを出さない。審査担当の参加は、新しい PIN には引き継がない）。
  - チャット：見本の会員の投稿3件（「こんばんは」「公園のほう、人いますか？」「3人くらいいます」）。
- 審査用のアカウントの名前は `review_one`・`review_two`。写真と街のアイコンは見本の画像。

### 6-2. 審査メモ（App Store Connect の「メモ」。英語）

> This app is invite-only and uses NFC stickers placed in a real city district. For review, please use the demo accounts below.
>
> 1. On the welcome screen, tap "App Review ログイン" at the bottom and sign in with the demo account (email and password are provided in the Sign-In Information).
> 2. The demo account is connected to a review-only district. You can join the district without NFC: tap the large switch at the top of the Map tab, then tap "審査用入口：タップして入街" in the sheet.
> 3. While joined, your presence is shown on the map only as an anonymous, rounded marker. Location permission ("While Using the App") is requested but your real location is not used for the review district.
> 4. You can view and join Denshin PINs (map pins), use the district chat, and report or block users from a profile or a PIN.
> 5. A second demo account is provided to try joining a PIN and mentions between two users.
>
> Location is used while the user has joined a district, to decide whether they are inside it and to show an anonymous presence, and when the user taps the "current location" button on the map to center the map. Exact coordinates are not sent to the server.

### 6-3. 提出の前に確かめること

1. 7 の受け入れ条件のテストが、すべて通っている。
2. 実機の R-1〜R-11 が、すべて合格（記録がある）。
3. 審査用のアカウントで、6-2 の手順がそのとおりにできる（Claude Code がシミュレーターで確かめ、オーナーが実機で確かめる）。
4. 本番の会員から、審査用の街とアカウントが見えない（7 の §1 の 5）。
5. 規約・プライバシー・サポートのページが開ける。

## 7. 規約・プライバシーポリシー・サポートのページに書くこと

Claude Code が下書きし、オーナーが確かめて `hello.dreamcloud.sh`（Vercel）に公開する。Apple の審査の決まり（5.1.1(i)：残す期間と消し方、同意の取り消し方。1.2：連絡先、決まりに反する内容を消すこと）を満たすこと。下書きの前に、その時点の Apple の決まりを読み直す。

- 運営者（DreamCloud）と連絡先（support@dreamcloud.sh）。
- 対象の年齢と、13〜17歳の保護者の同意（2 §1-4）。
- 集める情報と使い道：メールアドレス、名前、プロフィール写真、街のアイコンの画像、チャットと PIN、年齢の区分と同意、招待、通報とブロック、Push のトークン、位置（入街している間、裏でも測る。サーバーに送るのは 10m の格子の中心の点だけで、緯度経度そのものは送らない。ゴーストのときは点を送らない）。
- ほかの人に見えるもの：名前・写真・投稿・PIN・参加、チャットのレベル（ゴーストでなければ、今街にいることが名前つきで分かる）。気配は名前なしだが、完全な匿名は約束しない。
- 残す期間と消し方：3 §5 の表のとおり（チャット72時間、PIN は表示時間、気配10分、通報30日・180日、運営の記録90日、など）。バックアップはデータベースを7日。
- 退会のしかたと、消えるもの（3 §5-2）。同意の取り消し方（退会。アプリの中でできる）。
- 外のサービス：Supabase（データベース・ログイン・画像・合図・定期の処理）、Resend（ログインのメール）、Vercel（このページ）、Apple Maps、Apple Push Notification service。
- 禁止のこと、投稿の前の禁止語、通報・ブロック、運営が消す・止めること（2 §9・§10）。
- 規約の版と、変わったときに同意し直すこと（2 §1-4）。

