# 13-consent

凡例：→ 項目から呼ぶ・決める。← 項目へ出す・読む。四角は項目・条件、角丸は操作・型、二重枠は部品、六角形は画面。画面だけの項目には線を引かない。

自動生成：`python3 -B scripts/design/interface_map.py`。仕様は変更しない。

## consent　年齢と同意

```mermaid
flowchart LR
  subgraph screen_consent["consent　年齢と同意"]
  n_c5fe5601f531b2df["consent.title<br>年齢の確認"]
  n_e31c78783c545f3a["consent.age.act.under13<br>13 歳未満"]
  n_55a03c7995fcead1["consent.age.act.13_17<br>13 ～ 17 歳"]
  n_9b1cb45bdd03c875["consent.age.act.18_plus<br>18 歳以上"]
  n_f2f8a3c040a85253["consent.age.st.under13<br>13歳未満の方は利用できません。（進めない）"]
  n_ecf8c0e2f429698d["consent.guardian.act.check<br>保護者の同意（13〜17歳のときだけ出す）親権者などの保護者に利用規約とプライバシーポリシーを確認してもらい、利用の同意を得ています。"]
  n_551d18a0ee8753fc["consent.age_private<br>年齢情報は他の利用者には表示しません。"]
  n_f26072f30a09d0b4["consent.meetup_notice<br>成人を含む他の利用者と現地で合流できるサービスです。"]
  n_1a83ed6330831ad0["consent.act.terms<br>利用規約を読む"]
  n_34e08c089a5dab82["consent.act.privacy<br>プライバシーポリシーを読む（外のページ）"]
  n_4af2e79c1bc5200c["consent.act.agree_switch<br>利用規約と、プライバシーポリシー（外国にある事業者への情報の提供を含む）に同意します。チェックマークで選ぶ（スイッチにしない）。consent.guardian.act.check を出すときは、同じ行の並びに入れる"]
  n_d195aa22f8534917["consent.act.next<br>同意して次へ"]
  n_aa043f52cfe6827e["consent.act.decline<br>未登録：同意せずにやめる、同意待ち：同意せず退会"]
  n_c26b6c16de387184["consent.st.saving<br>consent.act.next のボタンの中が 保存しています… と回る印になる。その間、画面全体を暗くし、操作を受け付けない"]
  n_be35f104e5f5ce08["consent.act.logout<br>ログアウト（同意待ちのとき）"]
  end
  n_88397bb3aa3a007b("consent_accept<br>同意する")
  n_55a03c7995fcead1 -->|"同意する（consent_accept） の 年齢の区分（age_band） = 13〜17歳（13_17）"| n_88397bb3aa3a007b
  n_9b1cb45bdd03c875 -->|"同意する（consent_accept） の 年齢の区分（age_band） = 18歳以上（18_plus）"| n_88397bb3aa3a007b
  n_ecf8c0e2f429698d -->|"同意する（consent_accept） の 保護者の同意（guardian_declared）"| n_88397bb3aa3a007b
  n_3681e6638fb04146("policy_get<br>規約の版と URL を取る")
  n_1a83ed6330831ad0 -->|"規約の版と URL を取る（policy_get）"| n_3681e6638fb04146
  n_34e08c089a5dab82 -->|"規約の版と URL を取る（policy_get）"| n_3681e6638fb04146
  n_4af2e79c1bc5200c -->|"同意する（consent_accept） の 規約への同意（terms_accepted）"| n_88397bb3aa3a007b
  n_d195aa22f8534917 -->|"同意する（consent_accept）"| n_88397bb3aa3a007b
  n_aa224fe3d93023cc("consent_decline<br>ログインの情報と保存した同意を消す")
  n_aa043f52cfe6827e -->|"ログインの情報と保存した同意を消す（consent_decline） / 退会の確かめ（withdraw）"| n_aa224fe3d93023cc
  n_2ff69d5af427cf89{{"withdraw<br>退会の確かめ"}}
  n_aa043f52cfe6827e -->|"ログインの情報と保存した同意を消す（consent_decline） / 退会の確かめ（withdraw）"| n_2ff69d5af427cf89
  n_88397bb3aa3a007b -->|"同意する（consent_accept） を送っている間"| n_c26b6c16de387184
  n_5aca27e6c0ceb7ad[["6 §1<br>サーバーとの通信と、ログインの情報<br>LogoutCoordinator"]]
  n_be35f104e5f5ce08 -->|"6 §1"| n_5aca27e6c0ceb7ad
```

## withdraw　退会の確かめ

```mermaid
flowchart LR
  subgraph screen_withdraw["withdraw　退会の確かめ"]
  n_16c91d20df36305d["withdraw.title<br>アカウントを削除しますか？"]
  n_cfee8cdab63ba757["withdraw.detail<br>投稿、PIN、プロフィール、街のアイコンなど、あなたのデータはすべて削除されます。元には戻せません。"]
  n_fba710fd63d5891d["withdraw.act.confirm<br>削除する"]
  n_e3c4ad3799e962f3["withdraw.act.cancel<br>キャンセル"]
  n_4338458bb2084e08["withdraw.st.working<br>削除しています…"]
  end
  n_d436f0d5ee4f9abf("withdraw_prepare<br>退会の確かめ")
  n_fba710fd63d5891d -->|"退会の確かめ（withdraw_prepare）、退会する（withdraw_confirm）"| n_d436f0d5ee4f9abf
  n_77c73d3e9f6e8d0d("withdraw_confirm<br>退会する")
  n_fba710fd63d5891d -->|"退会の確かめ（withdraw_prepare）、退会する（withdraw_confirm）"| n_77c73d3e9f6e8d0d
  n_e3c4ad3799e962f3 -->|"退会の確かめ（withdraw_prepare）、退会する（withdraw_confirm）"| n_d436f0d5ee4f9abf
  n_e3c4ad3799e962f3 -->|"退会の確かめ（withdraw_prepare）、退会する（withdraw_confirm）"| n_77c73d3e9f6e8d0d
  n_d436f0d5ee4f9abf -->|"退会の確かめ（withdraw_prepare）・退会する（withdraw_confirm） を送っている間"| n_4338458bb2084e08
  n_77c73d3e9f6e8d0d -->|"退会の確かめ（withdraw_prepare）・退会する（withdraw_confirm） を送っている間"| n_4338458bb2084e08
```
