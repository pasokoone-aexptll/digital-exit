# 22-op_home

凡例：→ 項目から呼ぶ・決める。← 項目へ出す・読む。四角は項目・条件、角丸は操作・型、二重枠は部品、六角形は画面。画面だけの項目には線を引かない。

自動生成：`python3 -B scripts/design/interface_map.py`。仕様は変更しない。

## op_home　運営の画面（§3-12）

```mermaid
flowchart LR
  subgraph screen_op_home["op_home　運営の画面（§3-12）"]
  n_029e14fed6e11853["op_home.act.members<br>op_home.act.members（参加者・招待枠・利用停止）・.act.reports（通報対応）・.act.invites・.act.stickers（ステッカー管理）・.act.policy・.act.filter（それぞれの画面へ。文言のないものは §4-10 のとおりキーの名前を出す）"]
  n_d1c8b6e6cac181ba["op_home.act.reports<br>op_home.act.members（参加者・招待枠・利用停止）・.act.reports（通報対応）・.act.invites・.act.stickers（ステッカー管理）・.act.policy・.act.filter（それぞれの画面へ。文言のないものは §4-10 のとおりキーの名前を出す）"]
  n_b8e5f7dd1b01af56["op_home.act.invites<br>op_home.act.members（参加者・招待枠・利用停止）・.act.reports（通報対応）・.act.invites・.act.stickers（ステッカー管理）・.act.policy・.act.filter（それぞれの画面へ。文言のないものは §4-10 のとおりキーの名前を出す）"]
  n_12052d71ccead9e9["op_home.act.stickers<br>op_home.act.members（参加者・招待枠・利用停止）・.act.reports（通報対応）・.act.invites・.act.stickers（ステッカー管理）・.act.policy・.act.filter（それぞれの画面へ。文言のないものは §4-10 のとおりキーの名前を出す）"]
  n_c2aba68928c3228e["op_home.act.policy<br>op_home.act.members（参加者・招待枠・利用停止）・.act.reports（通報対応）・.act.invites・.act.stickers（ステッカー管理）・.act.policy・.act.filter（それぞれの画面へ。文言のないものは §4-10 のとおりキーの名前を出す）"]
  n_6a86ce2f8439e016["op_home.act.filter<br>op_home.act.members（参加者・招待枠・利用停止）・.act.reports（通報対応）・.act.invites・.act.stickers（ステッカー管理）・.act.policy・.act.filter（それぞれの画面へ。文言のないものは §4-10 のとおりキーの名前を出す）"]
  end
  n_3e874be884f5587f{{"op_members<br>運営の画面（§3-12）"}}
  n_029e14fed6e11853 -->|"画面 会員の一覧（op_members）"| n_3e874be884f5587f
  n_a6ee4daa2b949529{{"op_reports<br>運営の画面（§3-12）"}}
  n_d1c8b6e6cac181ba -->|"画面 通報の一覧（op_reports）"| n_a6ee4daa2b949529
  n_69702d0c9593279a{{"op_invites<br>運営の画面（§3-12）"}}
  n_b8e5f7dd1b01af56 -->|"画面 すべての招待（op_invites）"| n_69702d0c9593279a
  n_f5994329d4c419ba{{"op_stickers<br>運営の画面（§3-12）"}}
  n_12052d71ccead9e9 -->|"画面 ステッカーの一覧（op_stickers）"| n_f5994329d4c419ba
  n_f57ada420110e0a0{{"op_policy<br>運営の画面（§3-12）"}}
  n_c2aba68928c3228e -->|"画面 op_policy"| n_f57ada420110e0a0
  n_b7ab4695825b1ca5{{"op_filter<br>運営の画面（§3-12）"}}
  n_6a86ce2f8439e016 -->|"画面 op_filter"| n_b7ab4695825b1ca5
```

## op_members　運営の画面（§3-12）

```mermaid
flowchart LR
  subgraph screen_op_members["op_members　運営の画面（§3-12）"]
  n_da7bc6e64a43f6e5["op_members.act.search<br>op_members.act.search、op_members.list.row（cmp.person_chip、状態、制限の終わり、招待の数）"]
  n_d61b91e252464192["op_members.list.row<br>op_members.act.search、op_members.list.row（cmp.person_chip、状態、制限の終わり、招待の数）"]
  end
  n_c492fb642e0944af("op_members<br>会員の一覧")
  n_da7bc6e64a43f6e5 -->|"会員の一覧（op_members）"| n_c492fb642e0944af
  n_c492fb642e0944af -->|"会員の一覧（op_members）"| n_d61b91e252464192
```

## op_member　運営の画面（§3-12）

```mermaid
flowchart LR
  subgraph screen_op_member["op_member　運営の画面（§3-12）"]
  n_471eccffd61b5508["op_member.act.suspend<br>op_member.act.suspend（停止・解除）、.act.restrict（終わりの日時を選ぶ・解除）、.act.invite_policy（数・止める）"]
  n_f957a9d4c331fea0["op_member.act.restrict<br>op_member.act.suspend（停止・解除）、.act.restrict（終わりの日時を選ぶ・解除）、.act.invite_policy（数・止める）"]
  n_a9ad9faa07177a21["op_member.act.invite_policy<br>op_member.act.suspend（停止・解除）、.act.restrict（終わりの日時を選ぶ・解除）、.act.invite_policy（数・止める）"]
  end
  n_654451cd542542d8("op_member_suspend<br>利用停止と解除")
  n_471eccffd61b5508 -->|"利用停止・投稿の制限（op_member_）*、招待の上限・発行を止める・再開する（op_invite_policy）"| n_654451cd542542d8
  n_f4168674abe4276c("op_member_restrict<br>投稿の制限と解除")
  n_471eccffd61b5508 -->|"利用停止・投稿の制限（op_member_）*、招待の上限・発行を止める・再開する（op_invite_policy）"| n_f4168674abe4276c
  n_02eb75e2a3c4f65f("op_invite_policy<br>招待の上限・発行を止める・再開する")
  n_471eccffd61b5508 -->|"利用停止・投稿の制限（op_member_）*、招待の上限・発行を止める・再開する（op_invite_policy）"| n_02eb75e2a3c4f65f
  n_f957a9d4c331fea0 -->|"利用停止・投稿の制限（op_member_）*、招待の上限・発行を止める・再開する（op_invite_policy）"| n_654451cd542542d8
  n_f957a9d4c331fea0 -->|"利用停止・投稿の制限（op_member_）*、招待の上限・発行を止める・再開する（op_invite_policy）"| n_f4168674abe4276c
  n_f957a9d4c331fea0 -->|"利用停止・投稿の制限（op_member_）*、招待の上限・発行を止める・再開する（op_invite_policy）"| n_02eb75e2a3c4f65f
  n_a9ad9faa07177a21 -->|"利用停止・投稿の制限（op_member_）*、招待の上限・発行を止める・再開する（op_invite_policy）"| n_654451cd542542d8
  n_a9ad9faa07177a21 -->|"利用停止・投稿の制限（op_member_）*、招待の上限・発行を止める・再開する（op_invite_policy）"| n_f4168674abe4276c
  n_a9ad9faa07177a21 -->|"利用停止・投稿の制限（op_member_）*、招待の上限・発行を止める・再開する（op_invite_policy）"| n_02eb75e2a3c4f65f
```

## op_reports　運営の画面（§3-12）

```mermaid
flowchart LR
  subgraph screen_op_reports["op_reports　運営の画面（§3-12）"]
  n_0582d9467c546f98["op_reports.act.filter<br>op_reports.act.filter（片付いていない・片付いた）、op_reports.list.row（対象の種類、理由、時刻）"]
  n_d93c49e1d45dd964["op_reports.list.row<br>op_reports.act.filter（片付いていない・片付いた）、op_reports.list.row（対象の種類、理由、時刻）"]
  end
  n_d00612656ad3ba86("op_reports<br>通報の一覧")
  n_0582d9467c546f98 -->|"通報の一覧（op_reports）"| n_d00612656ad3ba86
  n_d00612656ad3ba86 -->|"通報の一覧（op_reports）"| n_d93c49e1d45dd964
```

## op_report　運営の画面（§3-12）

```mermaid
flowchart LR
  subgraph screen_op_report["op_report　運営の画面（§3-12）"]
  n_d3e3c20f8252255c["op_report.evidence<br>op_report.evidence（本文・場所・画像）、.reporter、.target_person、.act.delete_message・.act.delete_pin・.act.hide_image・.act.resolve_handled・.act.resolve_no_action"]
  n_93c36b83857177b8["op_report.reporter<br>op_report.evidence（本文・場所・画像）、.reporter、.target_person、.act.delete_message・.act.delete_pin・.act.hide_image・.act.resolve_handled・.act.resolve_no_action"]
  n_62c0437a5e295ee0["op_report.target_person<br>op_report.evidence（本文・場所・画像）、.reporter、.target_person、.act.delete_message・.act.delete_pin・.act.hide_image・.act.resolve_handled・.act.resolve_no_action"]
  n_49a0cf1df871942d["op_report.act.delete_message<br>op_report.evidence（本文・場所・画像）、.reporter、.target_person、.act.delete_message・.act.delete_pin・.act.hide_image・.act.resolve_handled・.act.resolve_no_action"]
  n_74fa48f298929ceb["op_report.act.delete_pin<br>op_report.evidence（本文・場所・画像）、.reporter、.target_person、.act.delete_message・.act.delete_pin・.act.hide_image・.act.resolve_handled・.act.resolve_no_action"]
  n_a35e1cc667fe8a1f["op_report.act.hide_image<br>op_report.evidence（本文・場所・画像）、.reporter、.target_person、.act.delete_message・.act.delete_pin・.act.hide_image・.act.resolve_handled・.act.resolve_no_action"]
  n_fd243befeb5e6760["op_report.act.resolve_handled<br>op_report.evidence（本文・場所・画像）、.reporter、.target_person、.act.delete_message・.act.delete_pin・.act.hide_image・.act.resolve_handled・.act.resolve_no_action"]
  n_47c7cfd616e9bb79["op_report.act.resolve_no_action<br>op_report.evidence（本文・場所・画像）、.reporter、.target_person、.act.delete_message・.act.delete_pin・.act.hide_image・.act.resolve_handled・.act.resolve_no_action"]
  end
  n_2e93e8077336b9ea("op_report_get<br>通報されたもの")
  n_2e93e8077336b9ea -->|"通報されたもの・対応（op_report_）*、投稿を消す（op_message_delete）、PIN を消す（op_pin_delete）、画像の公開を止める（op_image_hide）"| n_d3e3c20f8252255c
  n_feed6cfd3252f924("op_report_resolve<br>対応済み・対応不要")
  n_feed6cfd3252f924 -->|"通報されたもの・対応（op_report_）*、投稿を消す（op_message_delete）、PIN を消す（op_pin_delete）、画像の公開を止める（op_image_hide）"| n_d3e3c20f8252255c
  n_660198e89ac8cd38("op_message_delete<br>投稿を消す")
  n_660198e89ac8cd38 -->|"通報されたもの・対応（op_report_）*、投稿を消す（op_message_delete）、PIN を消す（op_pin_delete）、画像の公開を止める（op_image_hide）"| n_d3e3c20f8252255c
  n_67e9a0770ef52ec2("op_pin_delete<br>PIN を消す")
  n_67e9a0770ef52ec2 -->|"通報されたもの・対応（op_report_）*、投稿を消す（op_message_delete）、PIN を消す（op_pin_delete）、画像の公開を止める（op_image_hide）"| n_d3e3c20f8252255c
  n_0827f140437e9416("op_image_hide<br>画像の公開を止める")
  n_0827f140437e9416 -->|"通報されたもの・対応（op_report_）*、投稿を消す（op_message_delete）、PIN を消す（op_pin_delete）、画像の公開を止める（op_image_hide）"| n_d3e3c20f8252255c
  n_2e93e8077336b9ea -->|"通報されたもの・対応（op_report_）*、投稿を消す（op_message_delete）、PIN を消す（op_pin_delete）、画像の公開を止める（op_image_hide）"| n_93c36b83857177b8
  n_feed6cfd3252f924 -->|"通報されたもの・対応（op_report_）*、投稿を消す（op_message_delete）、PIN を消す（op_pin_delete）、画像の公開を止める（op_image_hide）"| n_93c36b83857177b8
  n_660198e89ac8cd38 -->|"通報されたもの・対応（op_report_）*、投稿を消す（op_message_delete）、PIN を消す（op_pin_delete）、画像の公開を止める（op_image_hide）"| n_93c36b83857177b8
  n_67e9a0770ef52ec2 -->|"通報されたもの・対応（op_report_）*、投稿を消す（op_message_delete）、PIN を消す（op_pin_delete）、画像の公開を止める（op_image_hide）"| n_93c36b83857177b8
  n_0827f140437e9416 -->|"通報されたもの・対応（op_report_）*、投稿を消す（op_message_delete）、PIN を消す（op_pin_delete）、画像の公開を止める（op_image_hide）"| n_93c36b83857177b8
  n_2e93e8077336b9ea -->|"通報されたもの・対応（op_report_）*、投稿を消す（op_message_delete）、PIN を消す（op_pin_delete）、画像の公開を止める（op_image_hide）"| n_62c0437a5e295ee0
  n_feed6cfd3252f924 -->|"通報されたもの・対応（op_report_）*、投稿を消す（op_message_delete）、PIN を消す（op_pin_delete）、画像の公開を止める（op_image_hide）"| n_62c0437a5e295ee0
  n_660198e89ac8cd38 -->|"通報されたもの・対応（op_report_）*、投稿を消す（op_message_delete）、PIN を消す（op_pin_delete）、画像の公開を止める（op_image_hide）"| n_62c0437a5e295ee0
  n_67e9a0770ef52ec2 -->|"通報されたもの・対応（op_report_）*、投稿を消す（op_message_delete）、PIN を消す（op_pin_delete）、画像の公開を止める（op_image_hide）"| n_62c0437a5e295ee0
  n_0827f140437e9416 -->|"通報されたもの・対応（op_report_）*、投稿を消す（op_message_delete）、PIN を消す（op_pin_delete）、画像の公開を止める（op_image_hide）"| n_62c0437a5e295ee0
  n_49a0cf1df871942d -->|"通報されたもの・対応（op_report_）*、投稿を消す（op_message_delete）、PIN を消す（op_pin_delete）、画像の公開を止める（op_image_hide）"| n_2e93e8077336b9ea
  n_49a0cf1df871942d -->|"通報されたもの・対応（op_report_）*、投稿を消す（op_message_delete）、PIN を消す（op_pin_delete）、画像の公開を止める（op_image_hide）"| n_feed6cfd3252f924
  n_49a0cf1df871942d -->|"通報されたもの・対応（op_report_）*、投稿を消す（op_message_delete）、PIN を消す（op_pin_delete）、画像の公開を止める（op_image_hide）"| n_660198e89ac8cd38
  n_49a0cf1df871942d -->|"通報されたもの・対応（op_report_）*、投稿を消す（op_message_delete）、PIN を消す（op_pin_delete）、画像の公開を止める（op_image_hide）"| n_67e9a0770ef52ec2
  n_49a0cf1df871942d -->|"通報されたもの・対応（op_report_）*、投稿を消す（op_message_delete）、PIN を消す（op_pin_delete）、画像の公開を止める（op_image_hide）"| n_0827f140437e9416
  n_74fa48f298929ceb -->|"通報されたもの・対応（op_report_）*、投稿を消す（op_message_delete）、PIN を消す（op_pin_delete）、画像の公開を止める（op_image_hide）"| n_2e93e8077336b9ea
  n_74fa48f298929ceb -->|"通報されたもの・対応（op_report_）*、投稿を消す（op_message_delete）、PIN を消す（op_pin_delete）、画像の公開を止める（op_image_hide）"| n_feed6cfd3252f924
  n_74fa48f298929ceb -->|"通報されたもの・対応（op_report_）*、投稿を消す（op_message_delete）、PIN を消す（op_pin_delete）、画像の公開を止める（op_image_hide）"| n_660198e89ac8cd38
  n_74fa48f298929ceb -->|"通報されたもの・対応（op_report_）*、投稿を消す（op_message_delete）、PIN を消す（op_pin_delete）、画像の公開を止める（op_image_hide）"| n_67e9a0770ef52ec2
  n_74fa48f298929ceb -->|"通報されたもの・対応（op_report_）*、投稿を消す（op_message_delete）、PIN を消す（op_pin_delete）、画像の公開を止める（op_image_hide）"| n_0827f140437e9416
  n_a35e1cc667fe8a1f -->|"通報されたもの・対応（op_report_）*、投稿を消す（op_message_delete）、PIN を消す（op_pin_delete）、画像の公開を止める（op_image_hide）"| n_2e93e8077336b9ea
  n_a35e1cc667fe8a1f -->|"通報されたもの・対応（op_report_）*、投稿を消す（op_message_delete）、PIN を消す（op_pin_delete）、画像の公開を止める（op_image_hide）"| n_feed6cfd3252f924
  n_a35e1cc667fe8a1f -->|"通報されたもの・対応（op_report_）*、投稿を消す（op_message_delete）、PIN を消す（op_pin_delete）、画像の公開を止める（op_image_hide）"| n_660198e89ac8cd38
  n_a35e1cc667fe8a1f -->|"通報されたもの・対応（op_report_）*、投稿を消す（op_message_delete）、PIN を消す（op_pin_delete）、画像の公開を止める（op_image_hide）"| n_67e9a0770ef52ec2
  n_a35e1cc667fe8a1f -->|"通報されたもの・対応（op_report_）*、投稿を消す（op_message_delete）、PIN を消す（op_pin_delete）、画像の公開を止める（op_image_hide）"| n_0827f140437e9416
  n_fd243befeb5e6760 -->|"通報されたもの・対応（op_report_）*、投稿を消す（op_message_delete）、PIN を消す（op_pin_delete）、画像の公開を止める（op_image_hide）"| n_2e93e8077336b9ea
  n_fd243befeb5e6760 -->|"通報されたもの・対応（op_report_）*、投稿を消す（op_message_delete）、PIN を消す（op_pin_delete）、画像の公開を止める（op_image_hide）"| n_feed6cfd3252f924
  n_fd243befeb5e6760 -->|"通報されたもの・対応（op_report_）*、投稿を消す（op_message_delete）、PIN を消す（op_pin_delete）、画像の公開を止める（op_image_hide）"| n_660198e89ac8cd38
  n_fd243befeb5e6760 -->|"通報されたもの・対応（op_report_）*、投稿を消す（op_message_delete）、PIN を消す（op_pin_delete）、画像の公開を止める（op_image_hide）"| n_67e9a0770ef52ec2
  n_fd243befeb5e6760 -->|"通報されたもの・対応（op_report_）*、投稿を消す（op_message_delete）、PIN を消す（op_pin_delete）、画像の公開を止める（op_image_hide）"| n_0827f140437e9416
  n_47c7cfd616e9bb79 -->|"通報されたもの・対応（op_report_）*、投稿を消す（op_message_delete）、PIN を消す（op_pin_delete）、画像の公開を止める（op_image_hide）"| n_2e93e8077336b9ea
  n_47c7cfd616e9bb79 -->|"通報されたもの・対応（op_report_）*、投稿を消す（op_message_delete）、PIN を消す（op_pin_delete）、画像の公開を止める（op_image_hide）"| n_feed6cfd3252f924
  n_47c7cfd616e9bb79 -->|"通報されたもの・対応（op_report_）*、投稿を消す（op_message_delete）、PIN を消す（op_pin_delete）、画像の公開を止める（op_image_hide）"| n_660198e89ac8cd38
  n_47c7cfd616e9bb79 -->|"通報されたもの・対応（op_report_）*、投稿を消す（op_message_delete）、PIN を消す（op_pin_delete）、画像の公開を止める（op_image_hide）"| n_67e9a0770ef52ec2
  n_47c7cfd616e9bb79 -->|"通報されたもの・対応（op_report_）*、投稿を消す（op_message_delete）、PIN を消す（op_pin_delete）、画像の公開を止める（op_image_hide）"| n_0827f140437e9416
```

## op_invites　運営の画面（§3-12）

```mermaid
flowchart LR
  subgraph screen_op_invites["op_invites　運営の画面（§3-12）"]
  n_488e33b3f7ee6591["op_invites.list.row<br>op_invites.list.row（出した人 → 使った人、状態、日付）、.row.act.disable（行を左へスワイプ）"]
  n_ce5e7df1224475fb["op_invites.list.row.act.disable<br>op_invites.list.row（出した人 → 使った人、状態、日付）、.row.act.disable（行を左へスワイプ）"]
  end
  n_336bfcf364aac958("op_invites<br>すべての招待")
  n_336bfcf364aac958 -->|"すべての招待（op_invites）、招待を無効にする（op_invite_disable）"| n_488e33b3f7ee6591
  n_c70d2ec462114f56("op_invite_disable<br>招待を無効にする")
  n_c70d2ec462114f56 -->|"すべての招待（op_invites）、招待を無効にする（op_invite_disable）"| n_488e33b3f7ee6591
  n_ce5e7df1224475fb -->|"すべての招待（op_invites）、招待を無効にする（op_invite_disable）"| n_336bfcf364aac958
  n_ce5e7df1224475fb -->|"すべての招待（op_invites）、招待を無効にする（op_invite_disable）"| n_c70d2ec462114f56
```

## op_stickers　運営の画面（§3-12）

```mermaid
flowchart LR
  subgraph screen_op_stickers["op_stickers　運営の画面（§3-12）"]
  n_989e87821957f73d["op_stickers.list.row<br>op_stickers.list.row（名前、状態、場所）、.list.row.act.select（範囲に入れるかの印。公開中・設置済みのものだけ選べる）、.act.create（→ op_sticker_new）、.act.preview_area、.act.publish_area、op_stickers.area_map（今の範囲と、変えたあとの範囲）"]
  n_d2d5b87d58e6358a["op_stickers.list.row.act.select<br>op_stickers.list.row（名前、状態、場所）、.list.row.act.select（範囲に入れるかの印。公開中・設置済みのものだけ選べる）、.act.create（→ op_sticker_new）、.act.preview_area、.act.publish_area、op_stickers.area_map（今の範囲と、変えたあとの範囲）"]
  n_d5aee145dccdfb6a["op_stickers.act.create<br>op_stickers.list.row（名前、状態、場所）、.list.row.act.select（範囲に入れるかの印。公開中・設置済みのものだけ選べる）、.act.create（→ op_sticker_new）、.act.preview_area、.act.publish_area、op_stickers.area_map（今の範囲と、変えたあとの範囲）"]
  n_db7b44d761aa047d["op_stickers.act.preview_area<br>op_stickers.list.row（名前、状態、場所）、.list.row.act.select（範囲に入れるかの印。公開中・設置済みのものだけ選べる）、.act.create（→ op_sticker_new）、.act.preview_area、.act.publish_area、op_stickers.area_map（今の範囲と、変えたあとの範囲）"]
  n_3cd22302c833942c["op_stickers.act.publish_area<br>op_stickers.list.row（名前、状態、場所）、.list.row.act.select（範囲に入れるかの印。公開中・設置済みのものだけ選べる）、.act.create（→ op_sticker_new）、.act.preview_area、.act.publish_area、op_stickers.area_map（今の範囲と、変えたあとの範囲）"]
  n_1a36f6186de6d842["op_stickers.area_map<br>op_stickers.list.row（名前、状態、場所）、.list.row.act.select（範囲に入れるかの印。公開中・設置済みのものだけ選べる）、.act.create（→ op_sticker_new）、.act.preview_area、.act.publish_area、op_stickers.area_map（今の範囲と、変えたあとの範囲）"]
  end
  n_8d87381772c29b61("op_stickers<br>ステッカーの一覧")
  n_8d87381772c29b61 -->|"ステッカーの一覧（op_stickers）、範囲の仮の表示・公開（op_area_）*"| n_989e87821957f73d
  n_6a6858f34885e591("op_area_preview<br>範囲の仮の表示")
  n_6a6858f34885e591 -->|"ステッカーの一覧（op_stickers）、範囲の仮の表示・公開（op_area_）*"| n_989e87821957f73d
  n_909f5c77b5d935ee("op_area_publish<br>範囲の公開")
  n_909f5c77b5d935ee -->|"ステッカーの一覧（op_stickers）、範囲の仮の表示・公開（op_area_）*"| n_989e87821957f73d
  n_d2d5b87d58e6358a -->|"ステッカーの一覧（op_stickers）、範囲の仮の表示・公開（op_area_）*"| n_8d87381772c29b61
  n_d2d5b87d58e6358a -->|"ステッカーの一覧（op_stickers）、範囲の仮の表示・公開（op_area_）*"| n_6a6858f34885e591
  n_d2d5b87d58e6358a -->|"ステッカーの一覧（op_stickers）、範囲の仮の表示・公開（op_area_）*"| n_909f5c77b5d935ee
  n_d5aee145dccdfb6a -->|"ステッカーの一覧（op_stickers）、範囲の仮の表示・公開（op_area_）*"| n_8d87381772c29b61
  n_d5aee145dccdfb6a -->|"ステッカーの一覧（op_stickers）、範囲の仮の表示・公開（op_area_）*"| n_6a6858f34885e591
  n_d5aee145dccdfb6a -->|"ステッカーの一覧（op_stickers）、範囲の仮の表示・公開（op_area_）*"| n_909f5c77b5d935ee
  n_3fdbea88027f824d{{"op_sticker_new<br>運営の画面（§3-12）"}}
  n_d5aee145dccdfb6a -->|"押すと 運営の画面（§3-12）"| n_3fdbea88027f824d
  n_db7b44d761aa047d -->|"ステッカーの一覧（op_stickers）、範囲の仮の表示・公開（op_area_）*"| n_8d87381772c29b61
  n_db7b44d761aa047d -->|"ステッカーの一覧（op_stickers）、範囲の仮の表示・公開（op_area_）*"| n_6a6858f34885e591
  n_db7b44d761aa047d -->|"ステッカーの一覧（op_stickers）、範囲の仮の表示・公開（op_area_）*"| n_909f5c77b5d935ee
  n_3cd22302c833942c -->|"ステッカーの一覧（op_stickers）、範囲の仮の表示・公開（op_area_）*"| n_8d87381772c29b61
  n_3cd22302c833942c -->|"ステッカーの一覧（op_stickers）、範囲の仮の表示・公開（op_area_）*"| n_6a6858f34885e591
  n_3cd22302c833942c -->|"ステッカーの一覧（op_stickers）、範囲の仮の表示・公開（op_area_）*"| n_909f5c77b5d935ee
  n_8d87381772c29b61 -->|"ステッカーの一覧（op_stickers）、範囲の仮の表示・公開（op_area_）*"| n_1a36f6186de6d842
  n_6a6858f34885e591 -->|"ステッカーの一覧（op_stickers）、範囲の仮の表示・公開（op_area_）*"| n_1a36f6186de6d842
  n_909f5c77b5d935ee -->|"ステッカーの一覧（op_stickers）、範囲の仮の表示・公開（op_area_）*"| n_1a36f6186de6d842
```

## op_sticker_new　運営の画面（§3-12）

```mermaid
flowchart LR
  subgraph screen_op_sticker_new["op_sticker_new　運営の画面（§3-12）"]
  n_e7248d591bfe900d["op_sticker_new.act.name<br>op_sticker_new.act.name（名前の欄）、.act.place（→ op_place）、.act.create"]
  n_7ceb0218f5d68959["op_sticker_new.act.place<br>op_sticker_new.act.name（名前の欄）、.act.place（→ op_place）、.act.create"]
  n_c442fa10bcde2474["op_sticker_new.act.create<br>op_sticker_new.act.name（名前の欄）、.act.place（→ op_place）、.act.create"]
  end
  n_ea3230f3d8d6ba3c("sticker_create<br>ステッカーの登録")
  n_e7248d591bfe900d -->|"ステッカーの登録（sticker_create）"| n_ea3230f3d8d6ba3c
  n_7ceb0218f5d68959 -->|"ステッカーの登録（sticker_create）"| n_ea3230f3d8d6ba3c
  n_5828ef7a7d77ac61{{"op_place<br>運営の画面（§3-12）"}}
  n_7ceb0218f5d68959 -->|"押すと 運営の画面（§3-12）"| n_5828ef7a7d77ac61
  n_c442fa10bcde2474 -->|"ステッカーの登録（sticker_create）"| n_ea3230f3d8d6ba3c
```

## op_place　運営の画面（§3-12）

```mermaid
flowchart LR
  subgraph screen_op_place["op_place　運営の画面（§3-12）"]
  n_89b4a3937281f18a["op_place.act.done<br>ステッカーの場所を選ぶ地図。pin_place と違い、街の範囲の外も選べる。開いたときの中央：範囲があればその頂点の平均、なければ現在地。op_place.act.done・.act.back"]
  n_9d7c5205e835596d["op_place.act.back<br>ステッカーの場所を選ぶ地図。pin_place と違い、街の範囲の外も選べる。開いたときの中央：範囲があればその頂点の平均、なければ現在地。op_place.act.done・.act.back"]
  end
  n_ea3230f3d8d6ba3c("sticker_create<br>ステッカーの登録")
  n_89b4a3937281f18a -->|"ステッカーの登録（sticker_create） の 場所（place）（新規）"| n_ea3230f3d8d6ba3c
  n_1bf0a4612799b4d7("op_sticker_move<br>移設")
  n_89b4a3937281f18a -->|"移設（op_sticker_move） の 場所（place）（移設）"| n_1bf0a4612799b4d7
  n_3fdbea88027f824d{{"op_sticker_new<br>運営の画面（§3-12）"}}
  n_89b4a3937281f18a -->|"画面 op_sticker_new（新規）"| n_3fdbea88027f824d
  n_07ae8a5dd583a957{{"op_sticker<br>運営の画面（§3-12）"}}
  n_89b4a3937281f18a -->|"画面 op_sticker（移設）"| n_07ae8a5dd583a957
  n_9d7c5205e835596d -->|"画面 op_sticker_new（新規）"| n_3fdbea88027f824d
  n_9d7c5205e835596d -->|"画面 op_sticker（移設）"| n_07ae8a5dd583a957
```

## op_sticker　運営の画面（§3-12）

```mermaid
flowchart LR
  subgraph screen_op_sticker["op_sticker　運営の画面（§3-12）"]
  n_d2a33eb22f9c5941["op_sticker.act.write<br>op_sticker.act.write（書き込み・照合・ロック。6 §9-2）、.act.installed、.act.move（→ op_place）、.act.replace、.act.suspend、.act.delete（削除する。cmp.confirm_dialog で このステッカーを削除しますか？元に戻せません。。消したら一覧へ戻る）、.st.&lt;ステッカーの状態&gt;（3 の 2-8）。上に名前・状態・場所の地図、その下に今の状態で次にする操作を一番上に出す（登録→.act.write、照合済み→.act.installed、設置済み・公開中→なし）。移設・交換・停止は、できる状態のときだけ下にまとめて出す。削除はどの状態でも一番下に出す"]
  n_9f7ac7217307dc1d["op_sticker.act.installed<br>op_sticker.act.write（書き込み・照合・ロック。6 §9-2）、.act.installed、.act.move（→ op_place）、.act.replace、.act.suspend、.act.delete（削除する。cmp.confirm_dialog で このステッカーを削除しますか？元に戻せません。。消したら一覧へ戻る）、.st.&lt;ステッカーの状態&gt;（3 の 2-8）。上に名前・状態・場所の地図、その下に今の状態で次にする操作を一番上に出す（登録→.act.write、照合済み→.act.installed、設置済み・公開中→なし）。移設・交換・停止は、できる状態のときだけ下にまとめて出す。削除はどの状態でも一番下に出す"]
  n_68dfe9d17be3ed35["op_sticker.act.move<br>op_sticker.act.write（書き込み・照合・ロック。6 §9-2）、.act.installed、.act.move（→ op_place）、.act.replace、.act.suspend、.act.delete（削除する。cmp.confirm_dialog で このステッカーを削除しますか？元に戻せません。。消したら一覧へ戻る）、.st.&lt;ステッカーの状態&gt;（3 の 2-8）。上に名前・状態・場所の地図、その下に今の状態で次にする操作を一番上に出す（登録→.act.write、照合済み→.act.installed、設置済み・公開中→なし）。移設・交換・停止は、できる状態のときだけ下にまとめて出す。削除はどの状態でも一番下に出す"]
  n_d2f0405da669e1ef["op_sticker.act.replace<br>op_sticker.act.write（書き込み・照合・ロック。6 §9-2）、.act.installed、.act.move（→ op_place）、.act.replace、.act.suspend、.act.delete（削除する。cmp.confirm_dialog で このステッカーを削除しますか？元に戻せません。。消したら一覧へ戻る）、.st.&lt;ステッカーの状態&gt;（3 の 2-8）。上に名前・状態・場所の地図、その下に今の状態で次にする操作を一番上に出す（登録→.act.write、照合済み→.act.installed、設置済み・公開中→なし）。移設・交換・停止は、できる状態のときだけ下にまとめて出す。削除はどの状態でも一番下に出す"]
  n_2d4becacc244e9b8["op_sticker.act.suspend<br>op_sticker.act.write（書き込み・照合・ロック。6 §9-2）、.act.installed、.act.move（→ op_place）、.act.replace、.act.suspend、.act.delete（削除する。cmp.confirm_dialog で このステッカーを削除しますか？元に戻せません。。消したら一覧へ戻る）、.st.&lt;ステッカーの状態&gt;（3 の 2-8）。上に名前・状態・場所の地図、その下に今の状態で次にする操作を一番上に出す（登録→.act.write、照合済み→.act.installed、設置済み・公開中→なし）。移設・交換・停止は、できる状態のときだけ下にまとめて出す。削除はどの状態でも一番下に出す"]
  n_852ab2cbf052cfdb["op_sticker.act.delete<br>op_sticker.act.write（書き込み・照合・ロック。6 §9-2）、.act.installed、.act.move（→ op_place）、.act.replace、.act.suspend、.act.delete（削除する。cmp.confirm_dialog で このステッカーを削除しますか？元に戻せません。。消したら一覧へ戻る）、.st.&lt;ステッカーの状態&gt;（3 の 2-8）。上に名前・状態・場所の地図、その下に今の状態で次にする操作を一番上に出す（登録→.act.write、照合済み→.act.installed、設置済み・公開中→なし）。移設・交換・停止は、できる状態のときだけ下にまとめて出す。削除はどの状態でも一番下に出す"]
  n_87ab03632873c4f7["op_sticker.st.registered<br>op_sticker.act.write（書き込み・照合・ロック。6 §9-2）、.act.installed、.act.move（→ op_place）、.act.replace、.act.suspend、.act.delete（削除する。cmp.confirm_dialog で このステッカーを削除しますか？元に戻せません。。消したら一覧へ戻る）、.st.&lt;ステッカーの状態&gt;（3 の 2-8）。上に名前・状態・場所の地図、その下に今の状態で次にする操作を一番上に出す（登録→.act.write、照合済み→.act.installed、設置済み・公開中→なし）。移設・交換・停止は、できる状態のときだけ下にまとめて出す。削除はどの状態でも一番下に出す"]
  n_7f052529f8c8a4fc["op_sticker.st.verified_locked<br>op_sticker.act.write（書き込み・照合・ロック。6 §9-2）、.act.installed、.act.move（→ op_place）、.act.replace、.act.suspend、.act.delete（削除する。cmp.confirm_dialog で このステッカーを削除しますか？元に戻せません。。消したら一覧へ戻る）、.st.&lt;ステッカーの状態&gt;（3 の 2-8）。上に名前・状態・場所の地図、その下に今の状態で次にする操作を一番上に出す（登録→.act.write、照合済み→.act.installed、設置済み・公開中→なし）。移設・交換・停止は、できる状態のときだけ下にまとめて出す。削除はどの状態でも一番下に出す"]
  n_18510721434635a0["op_sticker.st.installed<br>op_sticker.act.write（書き込み・照合・ロック。6 §9-2）、.act.installed、.act.move（→ op_place）、.act.replace、.act.suspend、.act.delete（削除する。cmp.confirm_dialog で このステッカーを削除しますか？元に戻せません。。消したら一覧へ戻る）、.st.&lt;ステッカーの状態&gt;（3 の 2-8）。上に名前・状態・場所の地図、その下に今の状態で次にする操作を一番上に出す（登録→.act.write、照合済み→.act.installed、設置済み・公開中→なし）。移設・交換・停止は、できる状態のときだけ下にまとめて出す。削除はどの状態でも一番下に出す"]
  n_e64259d453d0cfa2["op_sticker.st.published<br>op_sticker.act.write（書き込み・照合・ロック。6 §9-2）、.act.installed、.act.move（→ op_place）、.act.replace、.act.suspend、.act.delete（削除する。cmp.confirm_dialog で このステッカーを削除しますか？元に戻せません。。消したら一覧へ戻る）、.st.&lt;ステッカーの状態&gt;（3 の 2-8）。上に名前・状態・場所の地図、その下に今の状態で次にする操作を一番上に出す（登録→.act.write、照合済み→.act.installed、設置済み・公開中→なし）。移設・交換・停止は、できる状態のときだけ下にまとめて出す。削除はどの状態でも一番下に出す"]
  n_b782863a56d69494["op_sticker.st.suspended<br>op_sticker.act.write（書き込み・照合・ロック。6 §9-2）、.act.installed、.act.move（→ op_place）、.act.replace、.act.suspend、.act.delete（削除する。cmp.confirm_dialog で このステッカーを削除しますか？元に戻せません。。消したら一覧へ戻る）、.st.&lt;ステッカーの状態&gt;（3 の 2-8）。上に名前・状態・場所の地図、その下に今の状態で次にする操作を一番上に出す（登録→.act.write、照合済み→.act.installed、設置済み・公開中→なし）。移設・交換・停止は、できる状態のときだけ下にまとめて出す。削除はどの状態でも一番下に出す"]
  n_d6839d3d0603a5ac["op_sticker.st.replaced<br>op_sticker.act.write（書き込み・照合・ロック。6 §9-2）、.act.installed、.act.move（→ op_place）、.act.replace、.act.suspend、.act.delete（削除する。cmp.confirm_dialog で このステッカーを削除しますか？元に戻せません。。消したら一覧へ戻る）、.st.&lt;ステッカーの状態&gt;（3 の 2-8）。上に名前・状態・場所の地図、その下に今の状態で次にする操作を一番上に出す（登録→.act.write、照合済み→.act.installed、設置済み・公開中→なし）。移設・交換・停止は、できる状態のときだけ下にまとめて出す。削除はどの状態でも一番下に出す"]
  end
  n_ce8d076ae58f1666("op_sticker_step<br>照合・設置の確認")
  n_d2a33eb22f9c5941 -->|"照合・設置・移設・交換・停止（op_sticker_）*、ステッカーの登録（sticker_create）"| n_ce8d076ae58f1666
  n_1bf0a4612799b4d7("op_sticker_move<br>移設")
  n_d2a33eb22f9c5941 -->|"照合・設置・移設・交換・停止（op_sticker_）*、ステッカーの登録（sticker_create）"| n_1bf0a4612799b4d7
  n_bd540e2e9bbf8147("op_sticker_replace<br>交換")
  n_d2a33eb22f9c5941 -->|"照合・設置・移設・交換・停止（op_sticker_）*、ステッカーの登録（sticker_create）"| n_bd540e2e9bbf8147
  n_931799f2629518ea("op_sticker_suspend<br>停止")
  n_d2a33eb22f9c5941 -->|"照合・設置・移設・交換・停止（op_sticker_）*、ステッカーの登録（sticker_create）"| n_931799f2629518ea
  n_a47b1ff40f92b5f2("op_sticker_delete<br>操作")
  n_d2a33eb22f9c5941 -->|"照合・設置・移設・交換・停止（op_sticker_）*、ステッカーの登録（sticker_create）"| n_a47b1ff40f92b5f2
  n_ea3230f3d8d6ba3c("sticker_create<br>ステッカーの登録")
  n_d2a33eb22f9c5941 -->|"照合・設置・移設・交換・停止（op_sticker_）*、ステッカーの登録（sticker_create）"| n_ea3230f3d8d6ba3c
  n_ef40fa17adee216f[["6 §9-2<br>書く・照合する・ロックする（運営）<br>StickerWriter / PhoneNFCWriter"]]
  n_d2a33eb22f9c5941 -->|"端末の手順（中身の列）"| n_ef40fa17adee216f
  n_9f7ac7217307dc1d -->|"照合・設置・移設・交換・停止（op_sticker_）*、ステッカーの登録（sticker_create）"| n_ce8d076ae58f1666
  n_9f7ac7217307dc1d -->|"照合・設置・移設・交換・停止（op_sticker_）*、ステッカーの登録（sticker_create）"| n_1bf0a4612799b4d7
  n_9f7ac7217307dc1d -->|"照合・設置・移設・交換・停止（op_sticker_）*、ステッカーの登録（sticker_create）"| n_bd540e2e9bbf8147
  n_9f7ac7217307dc1d -->|"照合・設置・移設・交換・停止（op_sticker_）*、ステッカーの登録（sticker_create）"| n_931799f2629518ea
  n_9f7ac7217307dc1d -->|"照合・設置・移設・交換・停止（op_sticker_）*、ステッカーの登録（sticker_create）"| n_a47b1ff40f92b5f2
  n_9f7ac7217307dc1d -->|"照合・設置・移設・交換・停止（op_sticker_）*、ステッカーの登録（sticker_create）"| n_ea3230f3d8d6ba3c
  n_68dfe9d17be3ed35 -->|"照合・設置・移設・交換・停止（op_sticker_）*、ステッカーの登録（sticker_create）"| n_ce8d076ae58f1666
  n_68dfe9d17be3ed35 -->|"照合・設置・移設・交換・停止（op_sticker_）*、ステッカーの登録（sticker_create）"| n_1bf0a4612799b4d7
  n_68dfe9d17be3ed35 -->|"照合・設置・移設・交換・停止（op_sticker_）*、ステッカーの登録（sticker_create）"| n_bd540e2e9bbf8147
  n_68dfe9d17be3ed35 -->|"照合・設置・移設・交換・停止（op_sticker_）*、ステッカーの登録（sticker_create）"| n_931799f2629518ea
  n_68dfe9d17be3ed35 -->|"照合・設置・移設・交換・停止（op_sticker_）*、ステッカーの登録（sticker_create）"| n_a47b1ff40f92b5f2
  n_68dfe9d17be3ed35 -->|"照合・設置・移設・交換・停止（op_sticker_）*、ステッカーの登録（sticker_create）"| n_ea3230f3d8d6ba3c
  n_5828ef7a7d77ac61{{"op_place<br>運営の画面（§3-12）"}}
  n_68dfe9d17be3ed35 -->|"押すと 運営の画面（§3-12）"| n_5828ef7a7d77ac61
  n_d2f0405da669e1ef -->|"照合・設置・移設・交換・停止（op_sticker_）*、ステッカーの登録（sticker_create）"| n_ce8d076ae58f1666
  n_d2f0405da669e1ef -->|"照合・設置・移設・交換・停止（op_sticker_）*、ステッカーの登録（sticker_create）"| n_1bf0a4612799b4d7
  n_d2f0405da669e1ef -->|"照合・設置・移設・交換・停止（op_sticker_）*、ステッカーの登録（sticker_create）"| n_bd540e2e9bbf8147
  n_d2f0405da669e1ef -->|"照合・設置・移設・交換・停止（op_sticker_）*、ステッカーの登録（sticker_create）"| n_931799f2629518ea
  n_d2f0405da669e1ef -->|"照合・設置・移設・交換・停止（op_sticker_）*、ステッカーの登録（sticker_create）"| n_a47b1ff40f92b5f2
  n_d2f0405da669e1ef -->|"照合・設置・移設・交換・停止（op_sticker_）*、ステッカーの登録（sticker_create）"| n_ea3230f3d8d6ba3c
  n_2d4becacc244e9b8 -->|"照合・設置・移設・交換・停止（op_sticker_）*、ステッカーの登録（sticker_create）"| n_ce8d076ae58f1666
  n_2d4becacc244e9b8 -->|"照合・設置・移設・交換・停止（op_sticker_）*、ステッカーの登録（sticker_create）"| n_1bf0a4612799b4d7
  n_2d4becacc244e9b8 -->|"照合・設置・移設・交換・停止（op_sticker_）*、ステッカーの登録（sticker_create）"| n_bd540e2e9bbf8147
  n_2d4becacc244e9b8 -->|"照合・設置・移設・交換・停止（op_sticker_）*、ステッカーの登録（sticker_create）"| n_931799f2629518ea
  n_2d4becacc244e9b8 -->|"照合・設置・移設・交換・停止（op_sticker_）*、ステッカーの登録（sticker_create）"| n_a47b1ff40f92b5f2
  n_2d4becacc244e9b8 -->|"照合・設置・移設・交換・停止（op_sticker_）*、ステッカーの登録（sticker_create）"| n_ea3230f3d8d6ba3c
  n_852ab2cbf052cfdb -->|"照合・設置・移設・交換・停止（op_sticker_）*、ステッカーの登録（sticker_create）"| n_ce8d076ae58f1666
  n_852ab2cbf052cfdb -->|"照合・設置・移設・交換・停止（op_sticker_）*、ステッカーの登録（sticker_create）"| n_1bf0a4612799b4d7
  n_852ab2cbf052cfdb -->|"照合・設置・移設・交換・停止（op_sticker_）*、ステッカーの登録（sticker_create）"| n_bd540e2e9bbf8147
  n_852ab2cbf052cfdb -->|"照合・設置・移設・交換・停止（op_sticker_）*、ステッカーの登録（sticker_create）"| n_931799f2629518ea
  n_852ab2cbf052cfdb -->|"照合・設置・移設・交換・停止（op_sticker_）*、ステッカーの登録（sticker_create）"| n_a47b1ff40f92b5f2
  n_852ab2cbf052cfdb -->|"照合・設置・移設・交換・停止（op_sticker_）*、ステッカーの登録（sticker_create）"| n_ea3230f3d8d6ba3c
  n_ce8d076ae58f1666 -->|"照合・設置・移設・交換・停止（op_sticker_）*、ステッカーの登録（sticker_create）"| n_87ab03632873c4f7
  n_1bf0a4612799b4d7 -->|"照合・設置・移設・交換・停止（op_sticker_）*、ステッカーの登録（sticker_create）"| n_87ab03632873c4f7
  n_bd540e2e9bbf8147 -->|"照合・設置・移設・交換・停止（op_sticker_）*、ステッカーの登録（sticker_create）"| n_87ab03632873c4f7
  n_931799f2629518ea -->|"照合・設置・移設・交換・停止（op_sticker_）*、ステッカーの登録（sticker_create）"| n_87ab03632873c4f7
  n_a47b1ff40f92b5f2 -->|"照合・設置・移設・交換・停止（op_sticker_）*、ステッカーの登録（sticker_create）"| n_87ab03632873c4f7
  n_ea3230f3d8d6ba3c -->|"照合・設置・移設・交換・停止（op_sticker_）*、ステッカーの登録（sticker_create）"| n_87ab03632873c4f7
  n_ce8d076ae58f1666 -->|"照合・設置・移設・交換・停止（op_sticker_）*、ステッカーの登録（sticker_create）"| n_7f052529f8c8a4fc
  n_1bf0a4612799b4d7 -->|"照合・設置・移設・交換・停止（op_sticker_）*、ステッカーの登録（sticker_create）"| n_7f052529f8c8a4fc
  n_bd540e2e9bbf8147 -->|"照合・設置・移設・交換・停止（op_sticker_）*、ステッカーの登録（sticker_create）"| n_7f052529f8c8a4fc
  n_931799f2629518ea -->|"照合・設置・移設・交換・停止（op_sticker_）*、ステッカーの登録（sticker_create）"| n_7f052529f8c8a4fc
  n_a47b1ff40f92b5f2 -->|"照合・設置・移設・交換・停止（op_sticker_）*、ステッカーの登録（sticker_create）"| n_7f052529f8c8a4fc
  n_ea3230f3d8d6ba3c -->|"照合・設置・移設・交換・停止（op_sticker_）*、ステッカーの登録（sticker_create）"| n_7f052529f8c8a4fc
  n_ce8d076ae58f1666 -->|"照合・設置・移設・交換・停止（op_sticker_）*、ステッカーの登録（sticker_create）"| n_18510721434635a0
  n_1bf0a4612799b4d7 -->|"照合・設置・移設・交換・停止（op_sticker_）*、ステッカーの登録（sticker_create）"| n_18510721434635a0
  n_bd540e2e9bbf8147 -->|"照合・設置・移設・交換・停止（op_sticker_）*、ステッカーの登録（sticker_create）"| n_18510721434635a0
  n_931799f2629518ea -->|"照合・設置・移設・交換・停止（op_sticker_）*、ステッカーの登録（sticker_create）"| n_18510721434635a0
  n_a47b1ff40f92b5f2 -->|"照合・設置・移設・交換・停止（op_sticker_）*、ステッカーの登録（sticker_create）"| n_18510721434635a0
  n_ea3230f3d8d6ba3c -->|"照合・設置・移設・交換・停止（op_sticker_）*、ステッカーの登録（sticker_create）"| n_18510721434635a0
  n_ce8d076ae58f1666 -->|"照合・設置・移設・交換・停止（op_sticker_）*、ステッカーの登録（sticker_create）"| n_e64259d453d0cfa2
  n_1bf0a4612799b4d7 -->|"照合・設置・移設・交換・停止（op_sticker_）*、ステッカーの登録（sticker_create）"| n_e64259d453d0cfa2
  n_bd540e2e9bbf8147 -->|"照合・設置・移設・交換・停止（op_sticker_）*、ステッカーの登録（sticker_create）"| n_e64259d453d0cfa2
  n_931799f2629518ea -->|"照合・設置・移設・交換・停止（op_sticker_）*、ステッカーの登録（sticker_create）"| n_e64259d453d0cfa2
  n_a47b1ff40f92b5f2 -->|"照合・設置・移設・交換・停止（op_sticker_）*、ステッカーの登録（sticker_create）"| n_e64259d453d0cfa2
  n_ea3230f3d8d6ba3c -->|"照合・設置・移設・交換・停止（op_sticker_）*、ステッカーの登録（sticker_create）"| n_e64259d453d0cfa2
  n_ce8d076ae58f1666 -->|"照合・設置・移設・交換・停止（op_sticker_）*、ステッカーの登録（sticker_create）"| n_b782863a56d69494
  n_1bf0a4612799b4d7 -->|"照合・設置・移設・交換・停止（op_sticker_）*、ステッカーの登録（sticker_create）"| n_b782863a56d69494
  n_bd540e2e9bbf8147 -->|"照合・設置・移設・交換・停止（op_sticker_）*、ステッカーの登録（sticker_create）"| n_b782863a56d69494
  n_931799f2629518ea -->|"照合・設置・移設・交換・停止（op_sticker_）*、ステッカーの登録（sticker_create）"| n_b782863a56d69494
  n_a47b1ff40f92b5f2 -->|"照合・設置・移設・交換・停止（op_sticker_）*、ステッカーの登録（sticker_create）"| n_b782863a56d69494
  n_ea3230f3d8d6ba3c -->|"照合・設置・移設・交換・停止（op_sticker_）*、ステッカーの登録（sticker_create）"| n_b782863a56d69494
  n_ce8d076ae58f1666 -->|"照合・設置・移設・交換・停止（op_sticker_）*、ステッカーの登録（sticker_create）"| n_d6839d3d0603a5ac
  n_1bf0a4612799b4d7 -->|"照合・設置・移設・交換・停止（op_sticker_）*、ステッカーの登録（sticker_create）"| n_d6839d3d0603a5ac
  n_bd540e2e9bbf8147 -->|"照合・設置・移設・交換・停止（op_sticker_）*、ステッカーの登録（sticker_create）"| n_d6839d3d0603a5ac
  n_931799f2629518ea -->|"照合・設置・移設・交換・停止（op_sticker_）*、ステッカーの登録（sticker_create）"| n_d6839d3d0603a5ac
  n_a47b1ff40f92b5f2 -->|"照合・設置・移設・交換・停止（op_sticker_）*、ステッカーの登録（sticker_create）"| n_d6839d3d0603a5ac
  n_ea3230f3d8d6ba3c -->|"照合・設置・移設・交換・停止（op_sticker_）*、ステッカーの登録（sticker_create）"| n_d6839d3d0603a5ac
```

## op_filter　運営の画面（§3-12）

```mermaid
flowchart LR
  subgraph screen_op_filter["op_filter　運営の画面（§3-12）"]
  n_d2e91276754aeb87["op_filter.words.row<br>op_filter.words.row（語）、.words.row.act.remove（行を左へスワイプ）、.act.add（語の欄）、.act.save"]
  n_188136bf62a0ce4a["op_filter.words.row.act.remove<br>op_filter.words.row（語）、.words.row.act.remove（行を左へスワイプ）、.act.add（語の欄）、.act.save"]
  n_3c327cc09635b6f5["op_filter.act.add<br>op_filter.words.row（語）、.words.row.act.remove（行を左へスワイプ）、.act.add（語の欄）、.act.save"]
  n_671c7de21333e7fd["op_filter.act.save<br>op_filter.words.row（語）、.words.row.act.remove（行を左へスワイプ）、.act.add（語の欄）、.act.save"]
  end
  n_bb4c6d195fd9001f("op_filter_words<br>禁止語の一覧")
  n_bb4c6d195fd9001f -->|"禁止語の一覧（op_filter_words）、禁止語を足す・消す（op_filter_words_set）"| n_d2e91276754aeb87
  n_b8475004d684e034("op_filter_words_set<br>禁止語を足す・消す")
  n_b8475004d684e034 -->|"禁止語の一覧（op_filter_words）、禁止語を足す・消す（op_filter_words_set）"| n_d2e91276754aeb87
  n_188136bf62a0ce4a -->|"禁止語の一覧（op_filter_words）、禁止語を足す・消す（op_filter_words_set）"| n_bb4c6d195fd9001f
  n_188136bf62a0ce4a -->|"禁止語の一覧（op_filter_words）、禁止語を足す・消す（op_filter_words_set）"| n_b8475004d684e034
  n_3c327cc09635b6f5 -->|"禁止語の一覧（op_filter_words）、禁止語を足す・消す（op_filter_words_set）"| n_bb4c6d195fd9001f
  n_3c327cc09635b6f5 -->|"禁止語の一覧（op_filter_words）、禁止語を足す・消す（op_filter_words_set）"| n_b8475004d684e034
  n_671c7de21333e7fd -->|"禁止語の一覧（op_filter_words）、禁止語を足す・消す（op_filter_words_set）"| n_bb4c6d195fd9001f
  n_671c7de21333e7fd -->|"禁止語の一覧（op_filter_words）、禁止語を足す・消す（op_filter_words_set）"| n_b8475004d684e034
```

## op_policy　運営の画面（§3-12）

```mermaid
flowchart LR
  subgraph screen_op_policy["op_policy　運営の画面（§3-12）"]
  n_4a72f33d1b22e055["op_policy.current_version<br>op_policy.current_version、.act.new_version、.act.raise"]
  n_2b016d4f5f1dfe4d["op_policy.act.new_version<br>op_policy.current_version、.act.new_version、.act.raise"]
  n_b45a1a1be56b912c["op_policy.act.raise<br>op_policy.current_version、.act.new_version、.act.raise"]
  end
  n_8eefd46e16ecafee("op_policy_raise<br>規約の版を上げる")
  n_8eefd46e16ecafee -->|"規約の版を上げる（op_policy_raise）"| n_4a72f33d1b22e055
  n_2b016d4f5f1dfe4d -->|"規約の版を上げる（op_policy_raise）"| n_8eefd46e16ecafee
  n_b45a1a1be56b912c -->|"規約の版を上げる（op_policy_raise）"| n_8eefd46e16ecafee
```
