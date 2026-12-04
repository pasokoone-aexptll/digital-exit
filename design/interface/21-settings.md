# 21-settings

凡例：→ 項目から呼ぶ・決める。← 項目へ出す・読む。四角は項目・条件、角丸は操作・型、二重枠は部品、六角形は画面。画面だけの項目には線を引かない。

自動生成：`python3 -B scripts/design/interface_map.py`。仕様は変更しない。

## settings　設定（タブ4）

```mermaid
flowchart LR
  subgraph screen_settings["settings　設定（タブ4）"]
  n_03614466f8694d7d["settings.me<br>自分の写真と名前"]
  n_2e18e752178992fd["settings.act.profile<br>Profile → profile_edit"]
  n_a29216823ccf902a["settings.act.street_icon<br>My city pool icon → street_icon"]
  n_79d0244937cff2fc["settings.act.invite<br>Invite friends to the app → invite"]
  n_160debac05a167d8["settings.act.blocks<br>Block settings → blocks"]
  n_9fdb155381602091["settings.act.account<br>Account settings → account"]
  n_95fa795b7b26dedb["settings.act.terms<br>利用規約"]
  n_355336785423fa99["settings.act.privacy<br>プライバシーポリシー"]
  n_55fb8362e14e07cb["settings.act.support<br>サポート（外のページ。新しく作るもの）"]
  n_138d7d2511ff897c["settings.act.operator<br>運営（運営の人だけ）→ op_home"]
  n_5150f1d9dbec8aaa["settings.act.logout<br>ログアウト → cmp.confirm_dialog（ログアウトしますか？）"]
  end
  n_b582f9f6fe975427("profile_get<br>プロフィール")
  n_b582f9f6fe975427 -->|"プロフィール（profile_get）"| n_03614466f8694d7d
  n_232f44ee8ce6a049{{"profile_edit<br>プロフィールを直す"}}
  n_2e18e752178992fd -->|"画面 profile_edit"| n_232f44ee8ce6a049
  n_a871ee8edcf58bd4{{"street_icon<br>街のアイコン"}}
  n_a29216823ccf902a -->|"画面 街のアイコン（street_icon）"| n_a871ee8edcf58bd4
  n_d24ccb179aece673{{"invite<br>招待QR"}}
  n_79d0244937cff2fc -->|"画面 invite"| n_d24ccb179aece673
  n_a37f60ae1fe26551{{"blocks<br>ブロック"}}
  n_160debac05a167d8 -->|"画面 blocks"| n_a37f60ae1fe26551
  n_f17e2ad51301c406{{"account<br>アカウント（メールアドレスの変更、ログアウト、退会）"}}
  n_9fdb155381602091 -->|"画面 account"| n_f17e2ad51301c406
  n_3681e6638fb04146("policy_get<br>規約の版と URL を取る")
  n_3681e6638fb04146 -->|"規約の版と URL を取る（policy_get） の 規約の URL（terms_url）（外のページを開く）"| n_95fa795b7b26dedb
  n_3681e6638fb04146 -->|"規約の版と URL を取る（policy_get） の プライバシーの URL（privacy_url）（外のページを開く）"| n_355336785423fa99
  n_f8839b88fcca7855["00-tech-baseline<br>数の決まり"]
  n_55fb8362e14e07cb -->|"サポートのページ https://hello の dreamcloud の sh/support/ を開く（00-tech-baseline）"| n_f8839b88fcca7855
  n_63373acb9f9582c5("account_access<br>アカウントの状態を取り直す")
  n_63373acb9f9582c5 -->|"アカウントの状態を取り直す（account_access） の 運営の印（operator）"| n_138d7d2511ff897c
  n_f81309b44a1b541d{{"op_home<br>運営の画面（§3-12）"}}
  n_138d7d2511ff897c -->|"押すと 運営の画面（§3-12）"| n_f81309b44a1b541d
  n_5aca27e6c0ceb7ad[["6 §1<br>サーバーとの通信と、ログインの情報<br>LogoutCoordinator"]]
  n_5150f1d9dbec8aaa -->|"6 §1"| n_5aca27e6c0ceb7ad
```

## profile_edit　プロフィールを直す

```mermaid
flowchart LR
  subgraph screen_profile_edit["profile_edit　プロフィールを直す"]
  n_30058ba98bda4299["profile_edit.avatar<br>profile_edit.avatar、profile_edit.act.pick（写真を変更）、profile_edit.act.name（見本 名前を入力）、profile_edit.act.save（保存）、profile_edit.st.saved（保存しました）、.st.taken、.st.invalid、.st.upload_failed、profile_edit.act.back（左上の「‹」、読み上げに 戻る → settings）。"]
  n_21a014ada693414b["profile_edit.act.pick<br>profile_edit.avatar、profile_edit.act.pick（写真を変更）、profile_edit.act.name（見本 名前を入力）、profile_edit.act.save（保存）、profile_edit.st.saved（保存しました）、.st.taken、.st.invalid、.st.upload_failed、profile_edit.act.back（左上の「‹」、読み上げに 戻る → settings）。"]
  n_50dd1293b9f753cc["profile_edit.act.name<br>profile_edit.avatar、profile_edit.act.pick（写真を変更）、profile_edit.act.name（見本 名前を入力）、profile_edit.act.save（保存）、profile_edit.st.saved（保存しました）、.st.taken、.st.invalid、.st.upload_failed、profile_edit.act.back（左上の「‹」、読み上げに 戻る → settings）。"]
  n_635e0cc9dc1e6267["profile_edit.act.save<br>profile_edit.avatar、profile_edit.act.pick（写真を変更）、profile_edit.act.name（見本 名前を入力）、profile_edit.act.save（保存）、profile_edit.st.saved（保存しました）、.st.taken、.st.invalid、.st.upload_failed、profile_edit.act.back（左上の「‹」、読み上げに 戻る → settings）。"]
  n_ceafff331a93237e["profile_edit.st.saved<br>profile_edit.avatar、profile_edit.act.pick（写真を変更）、profile_edit.act.name（見本 名前を入力）、profile_edit.act.save（保存）、profile_edit.st.saved（保存しました）、.st.taken、.st.invalid、.st.upload_failed、profile_edit.act.back（左上の「‹」、読み上げに 戻る → settings）。"]
  n_18e78375b522664c["profile_edit.st.taken<br>profile_edit.avatar、profile_edit.act.pick（写真を変更）、profile_edit.act.name（見本 名前を入力）、profile_edit.act.save（保存）、profile_edit.st.saved（保存しました）、.st.taken、.st.invalid、.st.upload_failed、profile_edit.act.back（左上の「‹」、読み上げに 戻る → settings）。"]
  n_708f5b7c0a944e44["profile_edit.st.invalid<br>profile_edit.avatar、profile_edit.act.pick（写真を変更）、profile_edit.act.name（見本 名前を入力）、profile_edit.act.save（保存）、profile_edit.st.saved（保存しました）、.st.taken、.st.invalid、.st.upload_failed、profile_edit.act.back（左上の「‹」、読み上げに 戻る → settings）。"]
  n_91d3494c5e726649["profile_edit.st.upload_failed<br>profile_edit.avatar、profile_edit.act.pick（写真を変更）、profile_edit.act.name（見本 名前を入力）、profile_edit.act.save（保存）、profile_edit.st.saved（保存しました）、.st.taken、.st.invalid、.st.upload_failed、profile_edit.act.back（左上の「‹」、読み上げに 戻る → settings）。"]
  n_3ab0b3b2149684e1["profile_edit.act.back<br>profile_edit.avatar、profile_edit.act.pick（写真を変更）、profile_edit.act.name（見本 名前を入力）、profile_edit.act.save（保存）、profile_edit.st.saved（保存しました）、.st.taken、.st.invalid、.st.upload_failed、profile_edit.act.back（左上の「‹」、読み上げに 戻る → settings）。"]
  end
  n_b582f9f6fe975427("profile_get<br>プロフィール")
  n_b582f9f6fe975427 -->|"プロフィール（profile_get） の プロフィール写真の場所（avatar_path）"| n_30058ba98bda4299
  n_b582f9f6fe975427 -->|"プロフィール（profile_get） の プロフィール写真の版（avatar_version）"| n_30058ba98bda4299
  n_5f5e6ebb55169502{{"settings<br>設定（タブ4）"}}
  n_30058ba98bda4299 -->|"押すと 設定（タブ4）"| n_5f5e6ebb55169502
  n_d2361fb7d9e25abe["端末だけ（写真を選んで正方形に切り抜く。2 の 1-5）<br>端末だけ"]
  n_21a014ada693414b -->|"端末だけ（写真を選んで正方形に切り抜く。2 の 1-5）"| n_d2361fb7d9e25abe
  n_21a014ada693414b -->|"押すと 設定（タブ4）"| n_5f5e6ebb55169502
  n_edd9d37a856f35ef("profile_save<br>名前を直す")
  n_50dd1293b9f753cc -->|"名前を直す（profile_save） の 名前（name）"| n_edd9d37a856f35ef
  n_50dd1293b9f753cc -->|"押すと 設定（タブ4）"| n_5f5e6ebb55169502
  n_635e0cc9dc1e6267 -->|"名前を直す（profile_save）"| n_edd9d37a856f35ef
  n_0dc220d13364d7a5("Storage<br>画像")
  n_635e0cc9dc1e6267 -->|"プロフィール写真を直す（profile_avatar_set）（写真を変更したときは 画像（Storage） への送信後）"| n_0dc220d13364d7a5
  n_fb66cf22c8bd2410("profile_avatar_set<br>プロフィール写真を直す")
  n_635e0cc9dc1e6267 -->|"プロフィール写真を直す（profile_avatar_set）（写真を変更したときは 画像（Storage） への送信後）"| n_fb66cf22c8bd2410
  n_635e0cc9dc1e6267 -->|"押すと 設定（タブ4）"| n_5f5e6ebb55169502
  n_edd9d37a856f35ef -->|"名前を直す（profile_save） の 名前（name）"| n_ceafff331a93237e
  n_fb66cf22c8bd2410 -->|"プロフィール写真を直す（profile_avatar_set） の プロフィール写真の場所（avatar_path）（必要な保存がすべて成功したとき）"| n_ceafff331a93237e
  n_ceafff331a93237e -->|"押すと 設定（タブ4）"| n_5f5e6ebb55169502
  n_edd9d37a856f35ef -->|"名前を直す（profile_save） の誤り 名前がほかの人と同じ（3 の 1-1）（name_taken）"| n_18e78375b522664c
  n_18e78375b522664c -->|"押すと 設定（タブ4）"| n_5f5e6ebb55169502
  n_edd9d37a856f35ef -->|"名前を直す（profile_save） の誤り 入力の形・値が違う（invalid_input）"| n_708f5b7c0a944e44
  n_c98146e267b25b54["3 の 1-1<br>数の決まり"]
  n_c98146e267b25b54 -->|"3 の 1-1（名前の文字数）"| n_708f5b7c0a944e44
  n_708f5b7c0a944e44 -->|"押すと 設定（タブ4）"| n_5f5e6ebb55169502
  n_0dc220d13364d7a5 -->|"画像（Storage） へ送れなかった（4 §11）、プロフィール写真を直す（profile_avatar_set） の誤りの語"| n_91d3494c5e726649
  n_fb66cf22c8bd2410 -->|"画像（Storage） へ送れなかった（4 §11）、プロフィール写真を直す（profile_avatar_set） の誤りの語"| n_91d3494c5e726649
  n_91d3494c5e726649 -->|"押すと 設定（タブ4）"| n_5f5e6ebb55169502
  n_3ab0b3b2149684e1 -->|"画面 settings"| n_5f5e6ebb55169502
```

## street_icon　街のアイコン

```mermaid
flowchart LR
  subgraph screen_street_icon["street_icon　街のアイコン"]
  n_318fe132fe5c723e["street_icon.today<br>今日の自分の街のアイコン（今日の画像）。なければ既定の画像"]
  n_811cc828e1a26f04["street_icon.mine<br>自分が出した画像"]
  n_aa0aa3766d234c54["street_icon.note<br>匿名性を守るため、地図上の気配に表示されるアイコンはPoolの中からランダムに選ばれます"]
  n_bb6028c9c4c1b674["street_icon.act.replace<br>画像を差し替える"]
  n_8ed1938f696245f8["street_icon.act.back<br>左上の「‹」（読み上げに 戻る）→ settings"]
  n_e166bf19178a1810["street_icon.st.uploading<br>送っている間"]
  n_a17d9457f5492cfd["street_icon.st.failed<br>失敗した"]
  end
  n_e8a8da42d7592960("street_icon_get<br>街のアイコン")
  n_e8a8da42d7592960 -->|"街のアイコン（street_icon_get） の 今日の自分の街のアイコンの場所（today_path）"| n_318fe132fe5c723e
  n_e8a8da42d7592960 -->|"街のアイコン（street_icon_get） の 自分が出した画像の場所（contribution_path）"| n_811cc828e1a26f04
  n_e8a8da42d7592960 -->|"街のアイコン（street_icon_get） の 自分が出した画像の版（contribution_version）"| n_811cc828e1a26f04
  n_21c0eaacd12bb356("street_icon_prepare<br>画像の送り先")
  n_bb6028c9c4c1b674 -->|"画像の送り先（street_icon_prepare）、画像を公開する（street_icon_publish）"| n_21c0eaacd12bb356
  n_7985c5c922841144("street_icon_publish<br>画像を公開する")
  n_bb6028c9c4c1b674 -->|"画像の送り先（street_icon_prepare）、画像を公開する（street_icon_publish）"| n_7985c5c922841144
  n_5f5e6ebb55169502{{"settings<br>設定（タブ4）"}}
  n_8ed1938f696245f8 -->|"画面 settings"| n_5f5e6ebb55169502
  n_0dc220d13364d7a5("Storage<br>画像")
  n_0dc220d13364d7a5 -->|"画像の送り先（street_icon_prepare）・画像（Storage）（4 §11）・画像を公開する（street_icon_publish） を送っている間"| n_e166bf19178a1810
  n_21c0eaacd12bb356 -->|"画像の送り先（street_icon_prepare）・画像（Storage）（4 §11）・画像を公開する（street_icon_publish） を送っている間"| n_e166bf19178a1810
  n_7985c5c922841144 -->|"画像の送り先（street_icon_prepare）・画像（Storage）（4 §11）・画像を公開する（street_icon_publish） を送っている間"| n_e166bf19178a1810
  n_0dc220d13364d7a5 -->|"画像（Storage） へ送れなかった（4 §11）、画像を公開する（street_icon_publish） の誤りの語"| n_a17d9457f5492cfd
  n_7985c5c922841144 -->|"画像（Storage） へ送れなかった（4 §11）、画像を公開する（street_icon_publish） の誤りの語"| n_a17d9457f5492cfd
```

## invite　招待QR

```mermaid
flowchart LR
  subgraph screen_invite["invite　招待QR"]
  n_0866f375a1d3b9fa["invite.qr<br>招待QR（中央にロゴ。00-tech-baseline.md の形）"]
  n_dc2c3f38c4a85b94["invite.expires<br>期限 （年-月-日）（年-月-日（例 2026-12-01））"]
  n_5870835407a74804["invite.remaining<br>残り（数）招待（残りN）"]
  n_60f972180a8b2712["invite.act.reissue<br>招待を再発行"]
  n_ec8c469a9de50347["invite.act.back<br>左上の「‹」（読み上げに 戻る）→ 開いた元（settings か home）"]
  n_b0152fc2a965ee58["invite.st.no_current<br>使える招待がない：invite.act.issue（招待QRを発行）"]
  n_85bc37de7c686c31["invite.act.issue<br>使える招待がない：invite.act.issue（招待QRを発行）"]
  n_4357f820ce60389f["invite.st.limit<br>招待は（日数）日間に（数）件までです。"]
  n_e634579192cda00c["invite.st.paused<br>今は招待を発行できません。"]
  n_9d12f8b0bcee21eb["invite.history.row.date<br>出した日"]
  n_68eb82068afaba48["invite.history.row.state<br>状態（txt.invite.state_*）"]
  n_35d8f643cb2f9148["invite.history.row.recipient<br>使った人（cmp.person_chip）"]
  n_e8a1dada0baa54a1["invite.history.row.act.reissue<br>使われていない・消されていない招待だけ：招待を再発行（その招待を再発行）"]
  n_31600024ad2ab742["invite.history.row.act.revoke<br>使われていない招待だけ：削除 → cmp.confirm_dialog（招待を削除しますか？このQRは使用できなくなります。）"]
  n_da721f199bbb57e2["invite.history.st.empty<br>まだ招待していません"]
  end
  n_dd95acbdab20d251("invite_list<br>招待の履歴")
  n_dd95acbdab20d251 -->|"招待の履歴（invite_list） の 使える招待のうち最後に出したもの（current） の 招待QR の中身（code）"| n_0866f375a1d3b9fa
  n_dd95acbdab20d251 -->|"招待の履歴（invite_list） の 使える招待のうち最後に出したもの（current） の 期限（expires_at）"| n_dc2c3f38c4a85b94
  n_dd95acbdab20d251 -->|"招待の履歴（invite_list） の 残りの数（remaining）"| n_5870835407a74804
  n_5e6ec8c95266bb12("invite_create<br>招待を出す・再発行する")
  n_60f972180a8b2712 -->|"招待を出す・再発行する（invite_create）"| n_5e6ec8c95266bb12
  n_5f5e6ebb55169502{{"settings<br>設定（タブ4）"}}
  n_ec8c469a9de50347 -->|"画面 settings"| n_5f5e6ebb55169502
  n_1494ae6773d99f2e{{"home<br>Home（タブ1）"}}
  n_ec8c469a9de50347 -->|"画面 home"| n_1494ae6773d99f2e
  n_dd95acbdab20d251 -->|"招待の履歴（invite_list） の 使える招待のうち最後に出したもの（current）（なし（null））"| n_b0152fc2a965ee58
  n_85bc37de7c686c31 -->|"招待を出す・再発行する（invite_create）（受付）"| n_5e6ec8c95266bb12
  n_5e6ec8c95266bb12 -->|"招待を出す・再発行する（invite_create） の誤り 招待の1週間の数（3 の 1-2）（invite_limit）"| n_4357f820ce60389f
  n_dd95acbdab20d251 -->|"招待の履歴（invite_list） の 招待の1週間の数（weekly_limit）"| n_4357f820ce60389f
  n_86b98f58101df237["3 の 1-2<br>数の決まり"]
  n_86b98f58101df237 -->|"3 の 1-2（集計する日数）"| n_4357f820ce60389f
  n_dd95acbdab20d251 -->|"招待の履歴（invite_list） の 招待の発行を止めている（paused）"| n_e634579192cda00c
  n_5e6ec8c95266bb12 -->|"招待を出す・再発行する（invite_create） の誤り 運営が招待の発行を止めている（invite_paused）"| n_e634579192cda00c
  n_dd95acbdab20d251 -->|"招待の履歴（invite_list） の 招待の履歴（history） の 作った時刻（created_at）"| n_9d12f8b0bcee21eb
  n_dd95acbdab20d251 -->|"招待の履歴（invite_list） の 招待の履歴（history） の 状態（state）"| n_68eb82068afaba48
  n_dd95acbdab20d251 -->|"招待の履歴（invite_list） の 招待の履歴（history） の 使った人（recipient）"| n_35d8f643cb2f9148
  n_e8a1dada0baa54a1 -->|"招待を出す・再発行する（invite_create）（ID（id））"| n_5e6ec8c95266bb12
  n_194ba1eac80a0093("invite_revoke<br>招待を消す")
  n_31600024ad2ab742 -->|"招待を消す（invite_revoke）"| n_194ba1eac80a0093
  n_dd95acbdab20d251 -->|"招待の履歴（invite_list） の 招待の履歴（history）（0件）"| n_da721f199bbb57e2
```

## blocks　ブロック

```mermaid
flowchart LR
  subgraph screen_blocks["blocks　ブロック"]
  n_f92345b4d14302d7["blocks.note<br>ブロックすると、お互いのチャット・入街の行・PINが表示されなくなります。街の人数や匿名の気配は変わりません。"]
  n_6bf26d1cc1727643["blocks.act.back<br>左上の「‹」（読み上げに 戻る）→ settings"]
  n_f4e8f6b530ef1a46["blocks.act.search<br>名前の欄（見本 ブロックするユーザー名を入力）"]
  n_10d525023315e66a["blocks.results.row<br>cmp.person_chip と blocks.results.row.act.block（ブロック）"]
  n_e990c25d3629218e["blocks.results.row.act.block<br>cmp.person_chip と blocks.results.row.act.block（ブロック）"]
  n_d2ddee844a8f2f0b["blocks.results.st.empty<br>この名前のユーザーは見つかりませんでした"]
  n_60b7f3efa1eaf301["blocks.list.row<br>cmp.person_chip と blocks.list.row.act.unblock（解除）"]
  n_4c73e24d1b9d6c88["blocks.list.row.act.unblock<br>cmp.person_chip と blocks.list.row.act.unblock（解除）"]
  n_22f9781a9859a52b["blocks.list.st.empty<br>ブロックしている人はいません"]
  end
  n_5f5e6ebb55169502{{"settings<br>設定（タブ4）"}}
  n_6bf26d1cc1727643 -->|"画面 settings"| n_5f5e6ebb55169502
  n_33cd443b89d89a19("member_search<br>名前で探す")
  n_f4e8f6b530ef1a46 -->|"名前で探す（member_search）（どの画面から呼んだか（for）: ブロック（block））"| n_33cd443b89d89a19
  n_75abaf8088aab360("block_set<br>ブロック・解除")
  n_75abaf8088aab360 -->|"ブロック・解除（block_set）"| n_10d525023315e66a
  n_e990c25d3629218e -->|"ブロック・解除（block_set）"| n_75abaf8088aab360
  n_33cd443b89d89a19 -->|"名前で探す（member_search） の 人の見え方（people）（0件）"| n_d2ddee844a8f2f0b
  n_8d98cbf55f468a26("block_list<br>ブロックの一覧")
  n_8d98cbf55f468a26 -->|"ブロックの一覧（block_list）、ブロック・解除（block_set）"| n_60b7f3efa1eaf301
  n_75abaf8088aab360 -->|"ブロックの一覧（block_list）、ブロック・解除（block_set）"| n_60b7f3efa1eaf301
  n_4c73e24d1b9d6c88 -->|"ブロックの一覧（block_list）、ブロック・解除（block_set）"| n_8d98cbf55f468a26
  n_4c73e24d1b9d6c88 -->|"ブロックの一覧（block_list）、ブロック・解除（block_set）"| n_75abaf8088aab360
  n_8d98cbf55f468a26 -->|"ブロックの一覧（block_list） の 人の見え方（people）（0件）"| n_22f9781a9859a52b
```

## account　アカウント（メールアドレスの変更、ログアウト、退会）

```mermaid
flowchart LR
  subgraph screen_account["account　アカウント（メールアドレスの変更、ログアウト、退会）"]
  n_0e85cd5f62a9bb2c["account.email<br>今のメールアドレス"]
  n_d3f60e4fab6b2cfa["account.act.change_email<br>メールアドレスを変更 → 新しいメールアドレスの欄 → 今のメールアドレスに届いたコードの画面 → 新しいメールアドレスに届いたコードの画面（コードは1つずつ、別の画面で入れる。画面は横へ移って進む）"]
  n_a5d5862aa8914d98["account.change.act.new_email<br>新しいメールアドレス"]
  n_a723d4acdaedcba3["account.change.act.code_current<br>今のメールアドレスに届いたコード"]
  n_d647285e41c12834["account.change.act.code_new<br>新しいメールアドレスに届いたコード"]
  n_574408df06f56dce["account.change.act.submit<br>次へ"]
  n_a0ecfb6b51c76074["account.change.act.cancel<br>キャンセル（変更をやめる。画面を閉じるだけで、サーバーには何も送らない。両方のコードがそろわない限り、今のメールアドレスのまま。残ったコードは期限で使えなくなる）"]
  n_d02abbf34db70eb8["account.change.st.pending<br>前に始めた変更が途中のとき、account を開くと出す：メールアドレスの変更が途中です。続けるか、やめるかを選んでください。（続けるか、やめるか）。「続ける」：アプリが途中の段階を覚えていれば、そのコードの画面へ戻る。覚えていなければ（アプリを閉じた、答えを失ったなど）、新しいメールアドレスの欄の画面へ戻り（欄には変更待ちのメールアドレスを入れておく）、「次へ」で変更を送り直して両方のコードを取り直す。自動では送り直さない"]
  n_4a3f73d7fda63c19["account.change.st.sent<br>今と新しいメールアドレスに、コードを送りました"]
  n_f0544c3994db5375["account.change.st.one_left<br>もう一方のメールのコードも入力してください"]
  n_3ce9065314a3ba1a["account.change.st.done<br>メールアドレスを変更しました"]
  n_8952d466edd8e909["account.change.st.failed<br>誤りの文言"]
  n_27ed6c6ce5356a07["account.act.logout<br>ログアウト"]
  n_53f0279e699cb125["account.act.delete<br>アカウントを削除 → withdraw"]
  n_c79b7256e7a150cf["account.act.back<br>左上の「‹」（読み上げに 戻る）→ settings"]
  end
  n_ecaac44a9cd2424a("Auth<br>ログイン・メール")
  n_ecaac44a9cd2424a -->|"ログイン・メール（Auth） のユーザー"| n_0e85cd5f62a9bb2c
  n_d3f60e4fab6b2cfa -->|"ログイン・メール（Auth）"| n_ecaac44a9cd2424a
  n_a5d5862aa8914d98 -->|"ログイン・メール（Auth） メールアドレスの変更（user）（メールアドレスの変更）の メールアドレス（email）"| n_ecaac44a9cd2424a
  n_a723d4acdaedcba3 -->|"ログイン・メール（Auth） コードで入る（verify）（メールアドレスの変更（email_change））の コード・トークン（token）（今のメールアドレスのコード）"| n_ecaac44a9cd2424a
  n_d647285e41c12834 -->|"ログイン・メール（Auth） コードで入る（verify）（メールアドレスの変更（email_change））の コード・トークン（token）（新しいメールアドレスのコード）"| n_ecaac44a9cd2424a
  n_574408df06f56dce -->|"ログイン・メール（Auth） メールアドレスの変更（user）（メールアドレスの変更）（新しいメールの入力後）"| n_ecaac44a9cd2424a
  n_574408df06f56dce -->|"ログイン・メール（Auth） コードで入る（verify）（メールアドレスの変更（email_change））（各コードの入力後）"| n_ecaac44a9cd2424a
  n_ecaac44a9cd2424a -->|"ログイン・メール（Auth） のユーザーの変更待ちのメール"| n_d02abbf34db70eb8
  n_ecaac44a9cd2424a -->|"ログイン・メール（Auth） メールアドレスの変更（user）（メールアドレスの変更）が通った（4 §1）"| n_4a3f73d7fda63c19
  n_ecaac44a9cd2424a -->|"ログイン・メール（Auth） コードで入る（verify）（メールアドレスの変更（email_change））で、片方のコードだけが通った（2 の 1-6）"| n_f0544c3994db5375
  n_ecaac44a9cd2424a -->|"ログイン・メール（Auth） コードで入る（verify）（メールアドレスの変更（email_change））で、両方のコードが通った（2 の 1-6）"| n_3ce9065314a3ba1a
  n_ecaac44a9cd2424a -->|"ログイン・メール（Auth） メールアドレスの変更（user）・コードで入る（verify）（メールアドレスの変更（email_change））の誤り（4 §1、5 §4-3 の ログイン・メール（Auth） の失敗の振り分け）"| n_8952d466edd8e909
  n_0cad2b1cd5b96533[["6 §12<br>通信できないとき<br>HTTPTransport / StreetClient / ConnectionState"]]
  n_0cad2b1cd5b96533 -->|"通信できない（6 §12）"| n_8952d466edd8e909
  n_5aca27e6c0ceb7ad[["6 §1<br>サーバーとの通信と、ログインの情報<br>LogoutCoordinator"]]
  n_27ed6c6ce5356a07 -->|"ログアウト（6 §1）"| n_5aca27e6c0ceb7ad
  n_2ff69d5af427cf89{{"withdraw<br>退会の確かめ"}}
  n_53f0279e699cb125 -->|"画面 退会の確かめ（withdraw）"| n_2ff69d5af427cf89
  n_5f5e6ebb55169502{{"settings<br>設定（タブ4）"}}
  n_c79b7256e7a150cf -->|"画面 settings"| n_5f5e6ebb55169502
```

## person　ほかの人のプロフィールの sheet

```mermaid
flowchart LR
  subgraph screen_person["person　ほかの人のプロフィールの sheet"]
  n_f9ee52bcbc227129["person.avatar<br>写真"]
  n_c48b720ef75eaafd["person.name<br>@名前"]
  n_cb62eb2e77ddc1f6["person.act.block<br>ブロック、ブロック中なら 解除 → cmp.confirm_dialog（ブロックは このユーザーをブロックしますか？、解除は ブロックを解除しますか？）"]
  n_7d6d0abbefdc560c["person.act.report<br>通報 → report（画像の通報）"]
  n_2438b9fcb8976a85["person.st.gone<br>このユーザーは表示できません。"]
  end
  n_49007d21fafad76a("profile_view<br>ほかの人のプロフィール")
  n_49007d21fafad76a -->|"ほかの人のプロフィール（profile_view）"| n_f9ee52bcbc227129
  n_49007d21fafad76a -->|"ほかの人のプロフィール（profile_view）"| n_c48b720ef75eaafd
  n_75abaf8088aab360("block_set<br>ブロック・解除")
  n_cb62eb2e77ddc1f6 -->|"ブロック・解除（block_set）"| n_75abaf8088aab360
  n_3206795a59da5a2f{{"report<br>通報の sheet"}}
  n_7d6d0abbefdc560c -->|"画面 通報の sheet（report）"| n_3206795a59da5a2f
  n_60e08acfe2d53af5("report_create<br>通報する")
  n_7d6d0abbefdc560c -->|"通報する（report_create） の 対象の種類（target_kind） = プロフィール写真（avatar）"| n_60e08acfe2d53af5
  n_7d6d0abbefdc560c -->|"通報する（report_create） の 対象の ID（target_id）（ほかの人のプロフィール（profile_view） の 人の見え方（person） の ID（id））"| n_60e08acfe2d53af5
  n_49007d21fafad76a -->|"通報する（report_create） の 対象の ID（target_id）（ほかの人のプロフィール（profile_view） の 人の見え方（person） の ID（id））"| n_7d6d0abbefdc560c
  n_7d6d0abbefdc560c -->|"通報する（report_create） の 版（version）（ほかの人のプロフィール（profile_view） の 人の見え方（person） の プロフィール写真の版（avatar_version））"| n_60e08acfe2d53af5
  n_49007d21fafad76a -->|"通報する（report_create） の 版（version）（ほかの人のプロフィール（profile_view） の 人の見え方（person） の プロフィール写真の版（avatar_version））"| n_7d6d0abbefdc560c
  n_49007d21fafad76a -->|"ほかの人のプロフィール（profile_view） の誤り ない、見えない（ブロックの関係・審査用の街の分け方で見えないものも、ここ）（not_found）"| n_2438b9fcb8976a85
```

## report　通報の sheet

```mermaid
flowchart LR
  subgraph screen_report["report　通報の sheet"]
  n_e50ba648c27e9509["report.title<br>通報する理由"]
  n_20740a166680f87b["report.target<br>通報するもの（投稿の本文・PIN の本文・画像）"]
  n_71d2adc6410ca358["report.act.target_image<br>プロフィールから開いたときはプロフィール写真（通報するプロフィール画像）。地図の気配のアイコンから開いたときは選んだ街のアイコン（通報する街のアイコン）"]
  n_d75c04a2fe7933fe["report.act.reason.spam<br>スパム"]
  n_d044b3a8a671f0bc["report.act.reason.harassment<br>嫌がらせ"]
  n_cb51ecd94762e6a6["report.act.reason.other<br>その他"]
  n_01057842cbd5038f["report.act.description<br>説明の欄（見本 説明（任意））"]
  n_304019f1fea29b23["report.privacy_note<br>通報者の情報は相手に公開されません。"]
  n_476a66d0da30931a["report.act.send<br>運営へ送信"]
  n_60b6cf010aaf0093["report.st.sent<br>通報を受け付けました。"]
  n_209c49d9ee9d6c30["report.st.failed<br>送信できませんでした。通信を確認して、もう一度お試しください。"]
  n_8aa32c974f67545b["report.st.rate_limited<br>短い時間に続けて操作しています。少し待ってからお試しください。"]
  end
  n_426c787416a2ebe6("chat_list<br>前の投稿を読む")
  n_426c787416a2ebe6 -->|"前の投稿を読む（chat_list） の 投稿の一覧（messages） の 本文（body）（投稿）"| n_20740a166680f87b
  n_7116777787e0dff6("pin_get<br>PIN を取る")
  n_7116777787e0dff6 -->|"PIN を取る（pin_get） の 本文（body）（PIN（PIN））"| n_20740a166680f87b
  n_49007d21fafad76a("profile_view<br>ほかの人のプロフィール")
  n_49007d21fafad76a -->|"ほかの人のプロフィール（profile_view） の 人の見え方（person） の プロフィール写真の場所（avatar_path）（プロフィール写真）"| n_20740a166680f87b
  n_1ef94ef707f6bc88("presence_get<br>気配を取る")
  n_1ef94ef707f6bc88 -->|"気配を取る（presence_get） の 気配のまとまり（groups） の 人（members） の 街のアイコンの画像の場所（icon_path）（街のアイコン）"| n_20740a166680f87b
  n_60e08acfe2d53af5("report_create<br>通報する")
  n_71d2adc6410ca358 -->|"通報する（report_create） の 対象の種類（target_kind）（プロフィール写真（avatar） または 街のアイコン（street_icon））"| n_60e08acfe2d53af5
  n_a871ee8edcf58bd4{{"street_icon<br>街のアイコン"}}
  n_71d2adc6410ca358 -->|"通報する（report_create） の 対象の種類（target_kind）（プロフィール写真（avatar） または 街のアイコン（street_icon））"| n_a871ee8edcf58bd4
  n_71d2adc6410ca358 -->|"通報する（report_create） の 対象の ID（target_id）"| n_60e08acfe2d53af5
  n_71d2adc6410ca358 -->|"通報する（report_create） の 版（version）"| n_60e08acfe2d53af5
  n_d75c04a2fe7933fe -->|"通報する（report_create） の 理由（reason） = スパム（spam）"| n_60e08acfe2d53af5
  n_d044b3a8a671f0bc -->|"通報する（report_create） の 理由（reason） = 嫌がらせ（harassment）"| n_60e08acfe2d53af5
  n_cb51ecd94762e6a6 -->|"通報する（report_create） の 理由（reason） = その他（other）"| n_60e08acfe2d53af5
  n_01057842cbd5038f -->|"通報する（report_create） の 説明（description）"| n_60e08acfe2d53af5
  n_cb665f4d3588e32a["3 の 1-8<br>数の決まり"]
  n_cb665f4d3588e32a -->|"3 の 1-8（説明の文字数）"| n_01057842cbd5038f
  n_476a66d0da30931a -->|"通報する（report_create）"| n_60e08acfe2d53af5
  n_60e08acfe2d53af5 -->|"通報する（report_create） の ID（id）（受付成功時）"| n_60b6cf010aaf0093
  n_60e08acfe2d53af5 -->|"通報する（report_create） の誤りの語（4 の 0-3）"| n_209c49d9ee9d6c30
  n_0cad2b1cd5b96533[["6 §12<br>通信できないとき<br>HTTPTransport / StreetClient / ConnectionState"]]
  n_0cad2b1cd5b96533 -->|"通信できない（6 §12）"| n_209c49d9ee9d6c30
  n_60e08acfe2d53af5 -->|"通報する（report_create） の誤り 回数の上限（3）（rate_limited）"| n_8aa32c974f67545b
```
