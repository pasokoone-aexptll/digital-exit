# 02-app-core

凡例：→ 項目から呼ぶ・決める。← 項目へ出す・読む。四角は項目・条件、角丸は操作・型、二重枠は部品、六角形は画面。画面だけの項目には線を引かない。

自動生成：`python3 -B scripts/design/interface_map.py`。仕様は変更しない。

## Core の直接呼び出し

```mermaid
flowchart LR
  n_240ecccae7788069[["AuthSession<br>ログインの情報・コードを送る・確かめる<br>Core/AuthSession.swift"]]
  n_8c343585f12a8d25[["AccountRouter<br>アカウントの状態を取り直す<br>Core/AccountRouter.swift"]]
  n_6f3f4b88b99c9123[["CommandClient<br>送り途中の操作の受付・結果を確かめる<br>Core/Commands.swift"]]
  n_f61456058125e526[["LogoutCoordinator<br>ログアウト<br>Core/Commands.swift"]]
  n_da6a682942534106[["IntentStore<br>意思の記録<br>Core/IntentStore.swift"]]
  n_5dfa1502654f1859[["ServerClock<br>時計を合わせる<br>Core/ServerClock.swift"]]
  n_23c3cdcaca778b86[["VisitCoordinator<br>入街・ゴースト・退出・再開<br>Core/Visit/VisitCoordinator.swift"]]
  n_1ce9d441d27b6727[["LocationObserver<br>位置の観測<br>Core/Location/LocationObserver.swift"]]
  n_4f77e9b1ef384a9f[["PhoneLocationSource / MapLocator<br>位置の取得・現在地に戻る<br>Core/Location/LocationSource.swift"]]
  n_2fb1a96f80d6e5b9[["StreetProjection / StreetArea / PresencePoint<br>位置を平面の座標に変える・中か外かを決める・気配の点を決める<br>Core/Location/LocationGeometry.swift"]]
  n_7222a785894c4216[["PhoneNFCReader<br>NFC を読む（入街）<br>Core/Visit/NFCReader.swift"]]
  n_1213155c1f48b136[["StickerWriter / PhoneNFCWriter<br>NFC を書く・照合する・ロックする（運営）<br>Core/Visit/NFCWriter.swift"]]
  n_2b0141c6abf4521b[["PhonePushDevice / PushCoordinator<br>Push の許可・登録・通知<br>Core/Push.swift"]]
  n_041fe5cf7cf0aa01[["RealtimeClient / SignalState<br>変わったことの合図<br>Core/Realtime.swift"]]
  n_637ba6ed4789d58c[["HTTPTransport / StreetClient / ConnectionState<br>サーバーとの通信・通信できないとき<br>Core/Transport.swift"]]
  n_6776d5ce7c26dfe2("Auth/token<br>ログイン・メール")
  n_240ecccae7788069 -->|"呼び出し Core/AuthSession.swift:119"| n_6776d5ce7c26dfe2
  n_f2022ce544cb8f58("Auth/otp<br>ログイン・メール")
  n_240ecccae7788069 -->|"呼び出し Core/AuthSession.swift:149"| n_f2022ce544cb8f58
  n_56ef4c677a185931("Auth/verify<br>ログイン・メール")
  n_240ecccae7788069 -->|"呼び出し Core/AuthSession.swift:153"| n_56ef4c677a185931
  n_680b33317aa05f97("Auth/user<br>ログイン・メール")
  n_240ecccae7788069 -->|"呼び出し Core/AuthSession.swift:168"| n_680b33317aa05f97
  n_36e5425cb64630cb("Auth/logout<br>ログイン・メール")
  n_240ecccae7788069 -->|"呼び出し Core/AuthSession.swift:195"| n_36e5425cb64630cb
  n_505688350abaf36d("account_access<br>アカウントの状態を取り直す")
  n_8c343585f12a8d25 -->|"呼び出し Core/AccountRouter.swift:83"| n_505688350abaf36d
  n_79dc01f5716ca4c6("command_prepare<br>操作の受付")
  n_6f3f4b88b99c9123 -->|"呼び出し Core/Commands.swift:27"| n_79dc01f5716ca4c6
  n_10dfd6688d99e394("command_execute<br>操作を送る")
  n_6f3f4b88b99c9123 -->|"呼び出し Core/Commands.swift:35"| n_10dfd6688d99e394
  n_eace8cd0e11025af("command_status<br>結果を確かめる")
  n_6f3f4b88b99c9123 -->|"呼び出し Core/Commands.swift:45"| n_eace8cd0e11025af
  n_a669b25331c34949("command_cancel<br>取り消し")
  n_6f3f4b88b99c9123 -->|"呼び出し Core/Commands.swift:61"| n_a669b25331c34949
  n_d6759460b63235d3("time<br>サーバーの時刻を返す")
  n_5dfa1502654f1859 -->|"呼び出し Core/ServerClock.swift:40"| n_d6759460b63235d3
  n_3ade176e997c055c("checkin_prepare_review<br>NFC を読んだことにする")
  n_23c3cdcaca778b86 -->|"呼び出し Core/Visit/VisitCoordinator.swift:122"| n_3ade176e997c055c
  n_3128ffb2e94be889("checkin_prepare<br>入街の試みを受け付ける")
  n_23c3cdcaca778b86 -->|"呼び出し Core/Visit/VisitCoordinator.swift:122"| n_3128ffb2e94be889
  n_1f85af1579b69132("checkin_commit<br>入街を確かめる")
  n_23c3cdcaca778b86 -->|"呼び出し Core/Visit/VisitCoordinator.swift:140"| n_1f85af1579b69132
  n_ba9415faaf885c7d("checkin_result<br>入街の試みの結果を確かめる")
  n_23c3cdcaca778b86 -->|"呼び出し Core/Visit/VisitCoordinator.swift:149"| n_ba9415faaf885c7d
  n_77e5a958fd825287("visit_get<br>今の滞在を取る")
  n_23c3cdcaca778b86 -->|"呼び出し Core/Visit/VisitCoordinator.swift:175"| n_77e5a958fd825287
  n_1ca562d386044ba7("street_get<br>街の範囲を取る")
  n_23c3cdcaca778b86 -->|"呼び出し Core/Visit/VisitCoordinator.swift:182"| n_1ca562d386044ba7
  n_8bd442f8afa8a83d("checkin_cancel<br>入街の試みを取り消す")
  n_23c3cdcaca778b86 -->|"呼び出し Core/Visit/VisitCoordinator.swift:264"| n_8bd442f8afa8a83d
  n_3a96cc32fc4c65ec("visit_end<br>滞在を終える")
  n_23c3cdcaca778b86 -->|"呼び出し Core/Visit/VisitCoordinator.swift:268"| n_3a96cc32fc4c65ec
  n_88ba585c5fc51810("presence_mode_set<br>ゴーストの切り替え")
  n_23c3cdcaca778b86 -->|"呼び出し Core/Visit/VisitCoordinator.swift:314"| n_88ba585c5fc51810
  n_1ce9d441d27b6727 -->|"呼び出し Core/Location/LocationObserver.swift:85"| n_1ca562d386044ba7
  n_54b75bd0c73da4dd("visit_observe<br>位置の観測")
  n_1ce9d441d27b6727 -->|"呼び出し Core/Location/LocationObserver.swift:304"| n_54b75bd0c73da4dd
  n_752efe447c80dbb4("op_stickers<br>ステッカーの一覧")
  n_1213155c1f48b136 -->|"呼び出し Core/Visit/NFCWriter.swift:163"| n_752efe447c80dbb4
  n_7f73d8a8d209eef1("op_sticker_step<br>照合・設置の確認")
  n_1213155c1f48b136 -->|"呼び出し Core/Visit/NFCWriter.swift:178"| n_7f73d8a8d209eef1
  n_507a41431125c645("push_registration<br>Push の登録")
  n_2b0141c6abf4521b -->|"呼び出し Core/Push.swift:90"| n_507a41431125c645
  n_18ff203d04c541f9("Realtime<br>変わったことの合図")
  n_041fe5cf7cf0aa01 -->|"呼び出し Core/Realtime.swift:106"| n_18ff203d04c541f9
  n_49bcf95f81f076e2("street_api<br>操作の入口")
  n_637ba6ed4789d58c -->|"呼び出し Core/Transport.swift:206"| n_49bcf95f81f076e2
```
