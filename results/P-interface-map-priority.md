# つながる先の読み方を1か所直す（§5 を先に使う）

## 作ったもの

- §5 にあるキーは §5 の接続先を使い、ないキーは「元」の列を使うよう変更した。参照箇所と検査説明も合わせた。
- §5 の優先、元の列へのフォールバック、実際の接続先を検査するテストを追加・更新した。
- `design/interface/*.md` の図と `checks.md` を再生成した。
- spec・アプリ・サーバーのコードは変更していない。

## 確かめた方法と結果

- `python3 -B scripts/design/interface_map.py`：正常終了。
- `python3 -B -m unittest discover -s scripts/design -p test_interface_map.py`：17件中17件成功。生成物の再現性、Mermaid の構文・参照整合性を含む。
- `git diff --check`：問題なし。
- 検査件数：A: 0、B: 0、C: 0、D: 1、E: 0、F: 0。

## 未確認

- 外部レンダラーでの図の表示。
- `scripts/check.sh` は依頼どおり実行していない。

## 質問

- D の1件：`auth_code.st.registered_notice` → `account_access` について、検査器は「画面の状態 signed_out は呼べる人『ログイン』に含まれない」と報告した（spec/05 §3-2・§5 / spec/04 §2 / spec/05 §2 / AccountRouter）。仕様の正誤や検査器の判定の妥当性は今回判断せず、残件として記録する。
