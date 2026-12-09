# 15-setup_name

凡例：→ 項目から呼ぶ・決める。← 項目へ出す・読む。四角は項目・条件、角丸は操作・型、二重枠は部品、六角形は画面。画面だけの項目には線を引かない。

自動生成：`python3 -B scripts/design/interface_map.py`。仕様は変更しない。

## setup_name　名前

```mermaid
flowchart LR
  subgraph screen_setup_name["setup_name　名前"]
  n_417cfed662c267a8["setup_name.act.name<br>名前の欄（@ 付き。見本 名前を入力）"]
  n_3abe660ac5920fd7["setup_name.title<br>名前を決める"]
  n_bfa978cebadb2d35["setup_name.act.next<br>次へ"]
  n_a94a1a2a94851676["setup_name.st.taken<br>この名前はすでに使われています。"]
  n_14b16b646cc85082["setup_name.st.invalid<br>名前は（最小）〜（最大）文字で入力してください。"]
  n_30ae3cf815447cc8["setup_name.act.logout<br>別のアカウントでログイン"]
  n_9b2e69fcaf20ae17["setup_name.act.withdraw<br>アカウントを削除 → withdraw"]
  end
  n_edd9d37a856f35ef("profile_save<br>名前を直す")
  n_417cfed662c267a8 -->|"名前を直す（profile_save） の 名前（name）"| n_edd9d37a856f35ef
  n_bfa978cebadb2d35 -->|"名前を直す（profile_save）"| n_edd9d37a856f35ef
  n_edd9d37a856f35ef -->|"名前を直す（profile_save） の誤り 名前がほかの人と同じ（3 の 1-1）（name_taken）"| n_a94a1a2a94851676
  n_edd9d37a856f35ef -->|"名前を直す（profile_save） の誤り 入力の形・値が違う（invalid_input）"| n_14b16b646cc85082
  n_c98146e267b25b54["3 の 1-1<br>数の決まり"]
  n_c98146e267b25b54 -->|"3 の 1-1（名前の文字数）"| n_14b16b646cc85082
  n_5aca27e6c0ceb7ad[["6 §1<br>サーバーとの通信と、ログインの情報<br>LogoutCoordinator"]]
  n_30ae3cf815447cc8 -->|"ログアウト（6 §1）"| n_5aca27e6c0ceb7ad
  n_2ff69d5af427cf89{{"withdraw<br>退会の確かめ"}}
  n_9b2e69fcaf20ae17 -->|"画面 退会の確かめ（withdraw）"| n_2ff69d5af427cf89
```

## setup_avatar　プロフィール写真

```mermaid
flowchart LR
  subgraph screen_setup_avatar["setup_avatar　プロフィール写真"]
  n_f64264a4b0ecd212["setup_avatar.title<br>プロフィール写真"]
  n_bc5bbba6c4b48a99["setup_avatar.preview<br>選んだ写真"]
  n_620feb5cb8453b2b["setup_avatar.note<br>チャットや電信PINで、名前と一緒に表示されます。"]
  n_9df611aadb493e37["setup_avatar.act.pick<br>写真を選ぶ"]
  n_51bacf552ada51f8["setup_avatar.act.crop<br>正方形の枠で、位置と大きさを合わせる（iPhone の標準の切り抜き。profile_edit・setup_icon・street_icon でも同じ）"]
  n_a3dc633fe7cdec3e["setup_avatar.act.next<br>次へ"]
  n_a0bf463321058a29["setup_avatar.st.uploading<br>保存しています…"]
  n_d7af21c31c9184f1["setup_avatar.st.failed<br>画像を送信できませんでした。接続を確認して、もう一度お試しください。"]
  n_35832b703b5ac6ab["setup_avatar.act.logout<br>別のアカウントでログイン"]
  n_4b9e8e654e43dbee["setup_avatar.act.withdraw<br>アカウントを削除 → withdraw"]
  end
  n_d52e900a28937aa3["端末だけ（選んで切り抜いた写真。送る前）<br>端末だけ"]
  n_d52e900a28937aa3 -->|"端末だけ（選んで切り抜いた写真。送る前）"| n_bc5bbba6c4b48a99
  n_f1fa0683c21e3b00["端末だけ（カメラロールから写真を選ぶ。2 の 1-5）<br>端末だけ"]
  n_9df611aadb493e37 -->|"端末だけ（カメラロールから写真を選ぶ。2 の 1-5）"| n_f1fa0683c21e3b00
  n_f90c7a4782d249dd["端末だけ（正方形に切り抜く。2 の 1-5、3 の 1-1）<br>端末だけ"]
  n_51bacf552ada51f8 -->|"端末だけ（正方形に切り抜く。2 の 1-5、3 の 1-1）"| n_f90c7a4782d249dd
  n_c98146e267b25b54["3 の 1-1<br>数の決まり"]
  n_51bacf552ada51f8 -->|"端末だけ（正方形に切り抜く。2 の 1-5、3 の 1-1）"| n_c98146e267b25b54
  n_fb66cf22c8bd2410("profile_avatar_set<br>プロフィール写真を直す")
  n_a3dc633fe7cdec3e -->|"プロフィール写真を直す（profile_avatar_set）"| n_fb66cf22c8bd2410
  n_0dc220d13364d7a5("Storage<br>画像")
  n_0dc220d13364d7a5 -->|"画像（Storage） へ送っている間（4 §11）、プロフィール写真を直す（profile_avatar_set） を送っている間"| n_a0bf463321058a29
  n_fb66cf22c8bd2410 -->|"画像（Storage） へ送っている間（4 §11）、プロフィール写真を直す（profile_avatar_set） を送っている間"| n_a0bf463321058a29
  n_0dc220d13364d7a5 -->|"画像（Storage） へ送れなかった（4 §11）、プロフィール写真を直す（profile_avatar_set） の誤りの語"| n_d7af21c31c9184f1
  n_fb66cf22c8bd2410 -->|"画像（Storage） へ送れなかった（4 §11）、プロフィール写真を直す（profile_avatar_set） の誤りの語"| n_d7af21c31c9184f1
  n_5aca27e6c0ceb7ad[["6 §1<br>サーバーとの通信と、ログインの情報<br>LogoutCoordinator"]]
  n_35832b703b5ac6ab -->|"ログアウト（6 §1）"| n_5aca27e6c0ceb7ad
  n_2ff69d5af427cf89{{"withdraw<br>退会の確かめ"}}
  n_4b9e8e654e43dbee -->|"画面 退会の確かめ（withdraw）"| n_2ff69d5af427cf89
```

## setup_icon　街のアイコンの画像

```mermaid
flowchart LR
  subgraph screen_setup_icon["setup_icon　街のアイコンの画像"]
  n_d4ff8a59fecdf6eb["setup_icon.title<br>Pool Random写真を追加"]
  n_a74a154bdc239be1["setup_icon.note<br>匿名性を守るため、地図上の気配に表示されるアイコンはPoolの中からランダムに選ばれます"]
  n_38efe8881d35a5eb["setup_icon.preview<br>選んだ画像"]
  n_2ec6a37fa4596d5a["setup_icon.act.pick<br>写真を選ぶ"]
  n_62641a0f0ec66b11["setup_icon.act.next<br>次へ"]
  n_3b188ef073d05d2f["setup_icon.st.uploading<br>保存しています…"]
  n_fa7b5e2cdbcdbd87["setup_icon.st.failed<br>画像を送信できませんでした。接続を確認して、もう一度お試しください。"]
  n_c95b602161a15589["setup_icon.act.logout<br>別のアカウントでログイン"]
  n_62ce90a3ec21a792["setup_icon.act.withdraw<br>アカウントを削除 → withdraw"]
  end
  n_21c0eaacd12bb356("street_icon_prepare<br>画像の送り先")
  n_21c0eaacd12bb356 -->|"画像の送り先（street_icon_prepare）、画像を公開する（street_icon_publish）"| n_38efe8881d35a5eb
  n_7985c5c922841144("street_icon_publish<br>画像を公開する")
  n_7985c5c922841144 -->|"画像の送り先（street_icon_prepare）、画像を公開する（street_icon_publish）"| n_38efe8881d35a5eb
  n_2ec6a37fa4596d5a -->|"画像の送り先（street_icon_prepare）、画像を公開する（street_icon_publish）"| n_21c0eaacd12bb356
  n_2ec6a37fa4596d5a -->|"画像の送り先（street_icon_prepare）、画像を公開する（street_icon_publish）"| n_7985c5c922841144
  n_62641a0f0ec66b11 -->|"画像の送り先（street_icon_prepare）、画像を公開する（street_icon_publish）"| n_21c0eaacd12bb356
  n_62641a0f0ec66b11 -->|"画像の送り先（street_icon_prepare）、画像を公開する（street_icon_publish）"| n_7985c5c922841144
  n_0dc220d13364d7a5("Storage<br>画像")
  n_0dc220d13364d7a5 -->|"画像の送り先（street_icon_prepare）・画像（Storage）（4 §11）・画像を公開する（street_icon_publish） を送っている間"| n_3b188ef073d05d2f
  n_21c0eaacd12bb356 -->|"画像の送り先（street_icon_prepare）・画像（Storage）（4 §11）・画像を公開する（street_icon_publish） を送っている間"| n_3b188ef073d05d2f
  n_7985c5c922841144 -->|"画像の送り先（street_icon_prepare）・画像（Storage）（4 §11）・画像を公開する（street_icon_publish） を送っている間"| n_3b188ef073d05d2f
  n_0dc220d13364d7a5 -->|"画像（Storage） へ送れなかった（4 §11）、画像を公開する（street_icon_publish） の誤りの語"| n_fa7b5e2cdbcdbd87
  n_7985c5c922841144 -->|"画像（Storage） へ送れなかった（4 §11）、画像を公開する（street_icon_publish） の誤りの語"| n_fa7b5e2cdbcdbd87
  n_5aca27e6c0ceb7ad[["6 §1<br>サーバーとの通信と、ログインの情報<br>LogoutCoordinator"]]
  n_c95b602161a15589 -->|"ログアウト（6 §1）"| n_5aca27e6c0ceb7ad
  n_2ff69d5af427cf89{{"withdraw<br>退会の確かめ"}}
  n_62ce90a3ec21a792 -->|"画面 退会の確かめ（withdraw）"| n_2ff69d5af427cf89
```
