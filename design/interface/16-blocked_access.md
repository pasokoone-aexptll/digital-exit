# 16-blocked_access

凡例：→ 項目から呼ぶ・決める。← 項目へ出す・読む。四角は項目・条件、角丸は操作・型、二重枠は部品、六角形は画面。画面だけの項目には線を引かない。

自動生成：`python3 -B scripts/design/interface_map.py`。仕様は変更しない。

## blocked_access　利用停止・退会済み

```mermaid
flowchart LR
  subgraph screen_blocked_access["blocked_access　利用停止・退会済み"]
  n_3a5073b9a6a2071a["blocked_access.st.suspended<br>banned（「banned」）"]
  n_64f6c8d90300d1fb["blocked_access.st.withdrawn<br>退会済みです。"]
  n_b1dd27258296ddeb["blocked_access.act.logout<br>ログアウト"]
  n_3071b2ae39cf90e6["blocked_access.act.withdraw<br>アカウントを削除（利用停止のときだけ）"]
  end
  n_63373acb9f9582c5("account_access<br>アカウントの状態を取り直す")
  n_63373acb9f9582c5 -->|"アカウントの状態を取り直す（account_access） の アカウントの状態（status）"| n_3a5073b9a6a2071a
  n_63373acb9f9582c5 -->|"アカウントの状態を取り直す（account_access） の アカウントの状態（status）（退会（withdrawn））"| n_64f6c8d90300d1fb
  n_5aca27e6c0ceb7ad[["6 §1<br>サーバーとの通信と、ログインの情報<br>LogoutCoordinator"]]
  n_b1dd27258296ddeb -->|"ログアウト（6 §1）"| n_5aca27e6c0ceb7ad
  n_2ff69d5af427cf89{{"withdraw<br>退会の確かめ"}}
  n_3071b2ae39cf90e6 -->|"画面 退会の確かめ（withdraw）"| n_2ff69d5af427cf89
```
