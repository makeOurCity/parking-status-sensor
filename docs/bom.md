# 詳細BOM（1台分）

標準構成の部品表。組み立ては [wiring.md](wiring.md)、部品を選んだ理由は [hardware.md](hardware.md)、回路図は [schematic.md](schematic.md)。

現地で稼働中の 2 台は、一部の部品が標準構成と違う。違いは [hardware.md](hardware.md) の「稼働中の 2 台と標準構成の違い」を参照。

## 1. 共通部品（両方の版）

| # | 部品 | 型番・品番 | 数量 | 入手先（例） | 備考 |
|---|---|---|---|---|---|
| 1 | マイコン | Seeed XIAO ESP32S3（無印） | 1 | [秋月電子](https://akizukidenshi.com/catalog/g/gM-18078/) | 技適 217-230892 |
| 2 | ピンヘッダー | 7 ピン × 2（PH-1x40SG 等から切り出し） | 1 組 | [秋月電子](https://akizukidenshi.com/catalog/g/g100167/) | XIAO にはんだ付けする |
| 3 | Grove Shield | Grove Shield for XIAO（103020312） | 1 | [Seeed JP](https://jp.seeedstudio.com/Grove-Shield-for-Seeeduino-XIAO-p-4621.html) 等 | 下半分の 4 ポートを切り離して使う |
| 4 | 電池コネクタ | JST-PH 2.0mm・2 ピン・基板取り付け用（サイド型） | 1 | — | Shield の BAT パッドにはんだ付けする |
| 5 | 電池 | 3.7V 10,000mAh リチウムポリマー（1160100、60×100×11mm、2 ピンコネクタ付き） | 1 | Amazon 等 | **つなぐ前に、コネクタが #4（JST-PH 2.0mm）に合うかを現物で確認し、極性をテスターで確認する**（§4） |
| 6 | カラーセンサー | Grove - I2C Color Sensor V3.0（101021133） | 1 | [Seeed Studio](https://www.seeedstudio.com/Grove-Color-Sensor-V3-0-p-5993.html) 等 | VEML6040、I2C `0x10` |
| 7 | センサー用ケーブル | Grove 4 芯ケーブル 50cm | 1 | Seeed 等 | 設置場所に合わせて長さを選ぶ |
| 8 | センサーのケース | 3D プリント（[hardware/flame-sensor-case/](../hardware/flame-sensor-case/)） | 1 | 自作 | データに入っている 3 種類のどれを使うかは未確定。作り直しを検討中 |
| 9 | 遮光材 | 黒いスポンジ状のシート | 適量 | — | センサーの受光部のまわり |
| 10 | 防水ケース | タカチ BCPC101507S（外寸 100×150×70mm、内寸 76×126×56.5mm、IP65、ポリカーボネート、ステンレスラッチ） | 1 | [タカチ](https://www.takachi-el.co.jp/products/BCPC) | 開閉式 |
| 11 | 内部の取り付け板 | 3D プリント | 1 | 自作 | 基板をネジで留める板。**形は未確定（最終調整が必要）** |
| 12 | 取り付け板用のネジ | 板に合わせる | 適量 | — | 板の形が決まってから確定する |
| 13 | ケーブルグランド | PG7（推定。現物で確認する） | 1 | — | センサー用ケーブルを通す。**PG7 では Grove コネクタが通らないので、片側のコネクタを外して通し、付け直す**（[wiring.md](wiring.md) §7） |
| 14 | 磁石 | 丸形、ケースの外側に付ける | 2 | — | 表示灯の金属部分に付ける |
| 15 | センサーの固定材 | 黒テープなど | 適量 | — | 設置場所ごとに調整する |

## 2. LoRaWAN 版だけの部品

| # | 部品 | 型番・品番 | 数量 | 入手先（例） | 備考 |
|---|---|---|---|---|---|
| L1 | LoRaWAN モジュール | Seeed Grove - Wio-E5（113020091） | 1 | [Seeed](https://www.seeedstudio.com/Grove-LoRa-E5-STM32WLE5JC-p-4867.html) 等 | 技適 201-230184 |
| L2 | モジュール用ケーブル | Grove 4 芯ケーブル（短いもの） | 1 | Seeed 等 | Shield の UART ポートへ |
| L3 | 外付けアンテナ | Wio-E5 用 LoRa 外部アンテナ（SEEED-113070002、SMA オス、195mm、868〜915MHz） | 1 | [スイッチサイエンス](https://www.switch-science.com/products/9671) | **Wio-E5 用のものだけを使う**（§4） |
| L4 | アンテナ変換ケーブル | IPEX（u.FL）— SMA メス、パネル取り付け | 1 | — | アンテナには付属しない |

## 3. LTE-M 版だけの部品

| # | 部品 | 型番・品番 | 数量 | 入手先（例） | 備考 |
|---|---|---|---|---|---|
| T1 | LTE-M モジュール | M5Stack SIM7080G CAT-M Unit（M5STACK-U128） | 1 | [スイッチサイエンス](https://www.switch-science.com/products/11052) | 外装のケースを外して基板だけを使う。アンテナは付属品 |
| T2 | SIM | SORACOM IoT SIM plan-D | 1 | [SORACOM](https://soracom.jp/store/13380/) | NTTドコモ回線（LTE Cat-M1） |
| T3 | LTE-M 電源スイッチ基板 | 自作小基板 rev B（TPS22918、[hardware/lte-power-switch/](../hardware/lte-power-switch/)） | 1 | JLCPCB | **rev B の動作は未確認**。rev A を使うときは専用ケーブルが要る（§4） |
| T4 | 基板用ケーブル | Grove 4 芯ケーブル（短いもの） | 3 | Seeed 等 | UART→J1、J2→U128、D0→J3 |

## 4. 守らないと壊れる・使えなくなる注意

- **電池コネクタの極性:** 電池によって、コネクタの＋と−が逆のものがある。逆につなぐと Shield の電源回路が焼損する
- **電源スイッチ基板 rev A と普通の Grove ケーブル:** rev A はコネクタのピンの並びが逆で、普通のケーブルを挿すと電源が信号線につながる。線順を逆にした専用ケーブルを使い、そのケーブルをほかのポートに挿さない
- **LoRaWAN のアンテナ:** Wio-E5 用以外のアンテナや、Wio-E5 以外のモジュールとの組み合わせでは、工事設計認証（技適）が有効にならない可能性がある

## 5. 工具

- はんだごて・はんだ（電池コネクタ、ピンヘッダー）
- テスター（電池コネクタの極性の確認）
- データ通信できる USB-C ケーブル（書き込み・充電）
- 防水ケースの穴あけ工具
- 3D プリンター（センサーのケース、内部の取り付け板）

## 6. 組み立て前チェックリスト

- [ ] Shield の下半分を切り離した
- [ ] XIAO にピンヘッダーを付け、Shield に挿した
- [ ] 電池コネクタの極性をテスターで確認し、Shield にはんだ付けした
- [ ] 電池だけで起動した
- [ ] I2C スキャンで `0x10` が見えた
- [ ] 閾値が 3000（既定値）になっていることを確かめ、フラッシュを消去してからファームを書き込んだ（[firmware/README.md](../firmware/README.md)）
- [ ] センサー用ケーブルをグランドに通し、付け直したコネクタの線の並び（黄・白・赤・黒）を確認した
- [ ] LoRaWAN 版: アンテナをつないでから送信した
- [ ] LTE-M 版: 電源スイッチ基板の版（rev A / rev B）とケーブルが合っている
