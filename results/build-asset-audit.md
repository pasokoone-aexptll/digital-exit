# .build の重要ファイルの保管一覧

2026-12-10 に、親リポジトリと各 worktree の `.build` を調べた。再生成しにくい原稿・画像・動画・提出用ファイルを、親リポジトリ直下の `owner-assets/` に移した。ここは Git 管理外で、公開リポジトリには入れない。ファイルごとの元の場所・移動先・SHA256 は `owner-assets/files.tsv`、分類ごとの件数は `owner-assets/MANIFEST.md` にある。

| 保存したもの | 保存先（親リポジトリ直下） |
| --- | --- |
| App Store 用スクリーンショット JPEG 10枚 | `owner-assets/app-store/screenshots/` |
| オーナー修正の掲載文原稿 | `owner-assets/app-store/store-text.md` |
| 公開審査向け IPA と dSYM | `owner-assets/app-store/DigitalExit-review.ipa`、`owner-assets/app-store/dSYM/` |
| 旧版 IPA、招待画像、画面カタログ、未採用の AGENTS 案、引き継ぎ文書、本番反映時の控え | `owner-assets/from-build/worktrees/R26/` |
| Figma の作業原稿・画像・照合データ | `owner-assets/from-build/root/figma/` |
| P-28〜P-35、R 系の画面比較と作業原稿 | `owner-assets/from-build/root/` |
| R26A〜R26D など別 worktree の画面比較・動画・原稿 | `owner-assets/from-build/worktrees/` |

合計 2,702 ファイル、約 1,001.6 MiB。移動後に全ファイルの SHA256 が一致し、欠けはなかった。同一内容の画像 569 件はハードリンクにして、画像データを二重に保存していない。

`.build` に残したのは、ビルドキャッシュ、試験ログ、xcresult、古い xcarchive などの生成物。**親の `.build/wt/` には R26 を含む Git worktree 自体がある。親の `.build` を丸ごと削除する前に worktree の移動か作り直しが必要。**

2026-12-12：掲載用スクリーンショットは新しい7枚に差し替えた。以前の9枚は `owner-assets/app-store/previous-screenshots/2026-12-10/` に移した。最初の手書き画像1枚は `owner-assets/app-store/excluded/` にある。
