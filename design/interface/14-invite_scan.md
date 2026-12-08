# 14-invite_scan

凡例：→ 項目から呼ぶ・決める。← 項目へ出す・読む。四角は項目・条件、角丸は操作・型、二重枠は部品、六角形は画面。画面だけの項目には線を引かない。

自動生成：`python3 -B scripts/design/interface_map.py`。仕様は変更しない。

## invite_scan　招待QR を読む

```mermaid
flowchart LR
  subgraph screen_invite_scan["invite_scan　招待QR を読む"]
  n_d077fa65b6ba480c["invite_scan.title<br>招待を受け取る"]
  n_f613f80ad9452a7c["invite_scan.act.open_camera<br>QRコードをスキャンする（見出しとこたつの絵の下の青いボタン）→ カメラの画面（見出しも QRコードをスキャンする、下に invite_scan.guide）"]
  n_948e499a23d27734["invite_scan.guide<br>QRコードをスキャンする（見出しとこたつの絵の下の青いボタン）→ カメラの画面（見出しも QRコードをスキャンする、下に invite_scan.guide）"]
  n_39097c314fefb43c["invite_scan.camera<br>カメラの画面と枠"]
  n_ca169552922272b9["invite_scan.st.camera_denied<br>設定からカメラへのアクセスを許可してください。"]
  n_d9128f39d3f3be4e["invite_scan.st.not_invite<br>招待QR の形でない：電信出口の招待QRではありません。"]
  n_d0535dcf7a79ee97["invite_scan.act.logout<br>別のアカウントでログイン"]
  end
  n_1acd06720eeaf482["端末だけ（カメラで招待QR を読む。2 の 4-2）<br>端末だけ"]
  n_1acd06720eeaf482 -->|"端末だけ（カメラで招待招待QR（QR） を読む。2 の 4-2）"| n_39097c314fefb43c
  n_0accd98633882f57("invite_accept<br>招待を確かめる")
  n_39097c314fefb43c -->|"招待を確かめる（invite_accept） の 招待QR の中身（code）"| n_0accd98633882f57
  n_aa0d7b648180d95e["端末だけ（カメラの許可がない）<br>端末だけ"]
  n_aa0d7b648180d95e -->|"端末だけ（カメラの許可がない）"| n_ca169552922272b9
  n_8d1e9679c2d654cd["4 の 0-2<br>数の決まり"]
  n_8d1e9679c2d654cd -->|"4 の 0-2（招待招待QR（QR） の中身の形に合わない）"| n_d9128f39d3f3be4e
  n_5aca27e6c0ceb7ad[["6 §1<br>サーバーとの通信と、ログインの情報<br>LogoutCoordinator"]]
  n_d0535dcf7a79ee97 -->|"ログアウト（6 §1）"| n_5aca27e6c0ceb7ad
```

## invite_checking　招待を確かめている

```mermaid
flowchart LR
  subgraph screen_invite_checking["invite_checking　招待を確かめている"]
  n_c87cb20c6284df4f["invite_checking.message<br>センターに問い合わせています"]
  n_82e8d13d9cdb5903["invite_checking.st.accepted<br>招待を受け付けました。"]
  n_a7cff03ea8d7d452["invite_checking.st.failed<br>この招待は使えません。期限・使用済みを確認してください。 と invite_checking.act.rescan（もう一度読み取る → invite_scan）"]
  n_978b0e468615e96d["invite_checking.act.rescan<br>この招待は使えません。期限・使用済みを確認してください。 と invite_checking.act.rescan（もう一度読み取る → invite_scan）"]
  end
  n_0accd98633882f57("invite_accept<br>招待を確かめる")
  n_0accd98633882f57 -->|"招待を確かめる（invite_accept）"| n_c87cb20c6284df4f
  n_0accd98633882f57 -->|"招待を確かめる（invite_accept） の 受け付けた（accepted）"| n_82e8d13d9cdb5903
  n_0accd98633882f57 -->|"招待を確かめる（invite_accept） の誤り 入力の形・値が違う（invalid_input）"| n_a7cff03ea8d7d452
  n_8c6cd9efe8c52164{{"invite_scan<br>招待QR を読む"}}
  n_a7cff03ea8d7d452 -->|"押すと 招待QR を読む"| n_8c6cd9efe8c52164
  n_978b0e468615e96d -->|"画面 invite_scan"| n_8c6cd9efe8c52164
```
