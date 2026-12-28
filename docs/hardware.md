# ハードウェア設計・部品選定

標準構成の部品を選んだ理由と、電源まわりの設計をまとめる。検討の経緯は Git の履歴と各 Issue を参照。

**1台分の部品・配線**: [bom.md](bom.md) / [wiring.md](wiring.md) / [schematic.md](schematic.md)

### 開発ベンチと PoC 実証機

| 用途 | ボード | ドキュメント |
|---|---|---|
| **PoC 試作機（現場設置）** | Seeed XIAO ESP32S3 + Grove Shield | 本ドキュメント・bom / wiring / schematic |
| 開発ベンチ（完了・アーカイブ） | ESP32 DevKit | [firmware/devkit-bench.md](../firmware/devkit-bench.md) |

ファームウェアは PlatformIO で、版ごとの env を使う（[firmware/README.md](../firmware/README.md)）。ロードマップは [Issue #22](https://github.com/makeOurCity/parking-status-sensor/issues/22)。

---

## 標準構成

部品表は [bom.md](bom.md)。

| | LoRaWAN 版 | LTE-M 版 |
|---|---|---|
| 通信 | Grove - Wio-E5 + 外付けアンテナ | M5STACK-U128 + SORACOM SIM |
| 電源の開閉 | なし（常時通電） | 電源スイッチ基板 rev B |
| 電池 | 10,000mAh | 10,000mAh |
| 防水ケース | タカチ BCPC101507S | タカチ BCPC101507S |
| 閾値 | 3000 で固定（つまみなし） | 3000 で固定（つまみなし） |

## 稼働中の 2 台と標準構成の違い

現地で動いている間だけ残す表。機体を置き換えたら、その行を消す。

| | 1号機（LTE-M） | 2号機（LoRaWAN） |
|---|---|---|
| 防水ケース | タカチ WP11-15-4C と推定（ネジ止めの蓋） | タカチの開閉式（型番未確認） |
| 電池 | 未確認（2026-08 の時点では 4,400mAh） | 10,000mAh と推定 |
| 電源スイッチ基板 | rev A。**線順を逆にした専用ケーブルを使う** | なし |
| つまみ（Grove Rotary Angle Sensor、D1） | あり。閾値はつまみの値 | あり。閾値はつまみの値 |
| ファーム | `xiao-s3-aws-lte-switch-pot`（2026-10-13） | `xiao-s3-lorawan-pot`（2026-11-02） |

---

## 部品を選んだ理由

### カラーセンサ：Grove - I2C Color Sensor V3.0 を採用

**採用品：**

| 項目 | 内容 |
|---|---|
| 製品名 | Grove - I2C Color Sensor V3.0 |
| SKU | 101021133 |
| 搭載 IC | Vishay VEML6040（RGBW） |
| I2C アドレス | `0x10`（7-bit） |
| 入手先 | [Seeed Studio](https://www.seeedstudio.com/Grove-Color-Sensor-V3-0-p-5993.html) 等 |

**採用理由：**

- **Grove 統一接続**: XIAO + Grove Shield と Grove Color Sensor V3.0 をケーブル1本で接続
- **組み立て簡素化**: Grove コネクタ内蔵のため、基板への L字コネクタはんだ付けやケーブルピン入替が不要
- **PoC の検証目的に適合**: R/G/B/W の4チャンネル出力で、赤緑の相対強度比較による満空判定が可能
- **エコシステム整合**: XIAO・Grove Shield・LTE-M・LoRaWAN（Grove UART）と同一規格で拡張しやすい

---

### 接続方式：Grove 統一接続

ジャンパ線・デュポン延長ケーブルではなく、**Grove 規格でセンサ〜本体を接続**する。

**構成（XIAO 実証機）**

1. **Grove - I2C Color Sensor V3.0** を 3D プリントのケースに固定
2. **Grove 4芯ケーブル**（50cm、設置場所に合わせて選ぶ）で Grove Shield の I2C ポートへ接続（**ピン入替不要**）

詳細手順は [wiring.md](wiring.md) を参照。

---

### 電池：3.7V 10,000mAh（リチウムポリマー）

- Grove Shield for XIAO に BAT パッドと充電管理があり、コネクタで抜き差しできる
- 消費電流が小さくても、モバイルバッテリーのように自動で電源が切れない
- 充電と給電の切り替えで瞬断しない
- USB-C（XIAO 経由）でそのまま充電できる。充電電流は最大 400〜500mA（Seeed の資料により異なる）で、10,000mAh は空から満充電まで 20 時間以上かかる

**接続先（確定）**

- XIAO ESP32-S3 本体には **JST コネクタは非搭載**（BAT パッドのみ）
- **Grove Shield の BAT パッド**に、基板取り付け用の JST PH 2.0mm・2 ピンコネクタをはんだ付け
- **はんだ付け前にテスターで極性（＋−）を必ず確認**。電池によって極性が逆のものがあり、逆につなぐと Shield の電源回路が焼損する

**LiPo 単体運用時（USB 非接続）の給電経路（2026-09-27 確定、Issue #74）：**
5V 系統は**無効**。XIAO の 5V ピンは充電 IC ETA6003 の入力（IN）につながっているだけなので、電池で動かしているときは電気が来ない。XIAO 自身の 3.3V レギュレーターも使われず、**ESP32-S3 と Grove の各ポート（LTE-M を含む）は、Shield 上の降圧コンバーター ETA3410 の 3.3V 出力を共有している**（[Shield 回路図](datasheets/grove-shield-xiao-v1.0-sch.pdf)、[U128 回路図](https://docs.m5stack.com/en/unit/cat_m)）。

```
LiPo（BAT パッド / J9）→ SW1 → ETA6003（BATT → SYS）＝ VSYS
  → ETA3410（降圧、FB 分圧 100kΩ/22kΩ で ≈3.33V）＝ Shield の「3V3」
      ├ XIAO の 3V3 ピン → ESP32-S3
      ├ Grove の各ポートの VCC（カラーセンサーなど）
      └ Grove UART ポートの VCC → ロードスイッチ基板（#88）→ U128 の「+5V」入力
          → SY8003A（降圧、入力 2.7〜5.5V、FB 分圧 68kΩ/15kΩ で ≈3.32V）→ SIM7080G の VBAT
```

- U128 は 5V が来る前提の設計だが、実際には 3.3V で動いている。SY8003A はほとんど電圧を下げられないので、SIM7080G には「Shield の 3V3 − コンバーターでの落ち込み」がそのまま行く。SIM7080G の VBAT の範囲は 2.7〜4.8V（標準 3.8V、Cat-M1 のピーク電流は 0.5A 程度）なので、動作自体は範囲内
- 電池の電圧が下がり、LTE の送信バーストで VSYS が 3.3〜3.4V 付近まで下がると、ETA3410 は 3.3V を保てなくなる。すると 3V3 のラインは電池の電圧の落ち込みをそのまま受け、同じラインにつながる ESP32-S3 の電源電圧も落ちる。運用中のブラウンアウトリセットの一番有力な原因（#74、結論は [74-brownout-conclusions.md](74-brownout-conclusions.md)）。電池が Deep Sleep 中 約 3.70V・送信時 最低 約 3.27V のときに起き、約 4.08V・最低 3.73V では約 44h 起きなかった
- このため **LTE-M 版では、1 回目のブラウンアウト（`resetReason=brownout`）を「すぐ充電」の合図として扱う**（[74-brownout-conclusions.md](74-brownout-conclusions.md) §3.1）
- Shield の回路図には、SW1 のところに「Imax=500mA」の注記がある。LTE の送信時には 600mA 超が流れることを実測している（#74）
- 昇圧回路（3.7V→5V）は追加していない。U128 の SY8003A は入力 2.7V から動くので、3.3V でも LiPo 直結の電圧でも動作する

**充電回路とDeep Sleepの関係（Issue #57 調査）：**
Grove Shield上の充電IC **ETA6003**（[schematic](datasheets/grove-shield-xiao-v1.0-sch.pdf)）がUSB-Cの5VからLiPoへの充電をハードウェアのみで自律的に行う。`USB_DET` / `STAT` 等のピンはETA6003内で完結しており、XIAO（ESP32S3）のGPIOには配線されていない。そのため、**ESP32S3がDeep Sleep中かどうかに関わらず充電は継続する**。USB接続時に給電元がUSB側に切り替わるpower-path動作も同様にハードウェアのみで完結し、ファームウェアの介在は不要（かつ不可能）。

### 稼働日数の試算

10,000mAh の 9 割（9,000mAh）を使えるとして、実測の消費電流から計算した値。10,000mAh での実測ではなく、自己放電と、電圧が下がって使えなくなる分は含めていない。

| シナリオ | LoRaWAN 版 | LTE-M 版 |
|---|---|---|
| 状態変化なし（約 66 分に 1 回の定期送信だけ） | **約 327 日**（27.5 mAh/日） | **約 278 日**（32.4 mAh/日） |
| 状態変化 1 日 20 回 | — | 約 223 日（40.4 mAh/日） |
| 状態変化 1 日 50 回 | — | 約 172 日（52.3 mAh/日） |
| 毎回送信（最悪の場合） | — | 約 66 日（137 mAh/日） |

計算に使った実測値:

| 項目 | LoRaWAN 版（つまみなし） | LTE-M 版 |
|---|---|---|
| Deep Sleep 中の電流 | 0.487 mA | 0.43 mA |
| 起床 1 回（送信なし） | 0.053 mAh | 0.0475 mAh |
| 起床 1 回（送信あり） | 0.073 mAh | 0.446 mAh |

- LoRaWAN 版の詳細は [91-lorawan-failure-and-power.md](91-lorawan-failure-and-power.md) §3.3、LTE-M 版は [74-brownout-conclusions.md](74-brownout-conclusions.md) §4
- LTE-M 版の値は、旧方式のリレーの機体で測ったもの。電源スイッチ基板（rev A）では、Deep Sleep が 0.40 mA、送信 1 回が 0.42〜1.14 mAh（[88-load-switch-design.md](88-load-switch-design.md) §8）
- **LTE-M 版は、電池の電圧が下がるとブラウンアウトが起き始めるので、実際に使えるのはその手前まで**（[74-brownout-conclusions.md](74-brownout-conclusions.md) §2.4）

---

### 判定閾値：3000 で固定

- 現地の実測では、赤と緑の差（R − G）が、空車で約 −7,900〜−11,200、満車で約 +13,300〜+17,700。3000 はどちらからも大きく離れている
- 消灯とみられるときの差は 41〜54 で、これより小さい閾値では、消灯を「空車」と誤判定する
- つまみ（ポテンショメーター）を付けないので、待機電流が約 0.3mA 下がる

---

### 通信：LoRaWAN（Grove - Wio-E5）

- STM32WLE5JC 搭載、技適付き。Grove Shield の UART ポートにケーブル 1 本でつなぐ
- ゲートウェイを置ける現場では、LoRaWAN を第一とする
- アンテナは Wio-E5 用の外付けアンテナ（[bom.md](bom.md) L3）。設計は [40-lorawan-design.md](40-lorawan-design.md)

### 通信：LTE-M

LoRaWAN で通信できない現場で使う。

**LTE-Mモジュール：M5Stack SIM7080G CAT-M Unit（M5STACK-U128）**

- SIM7080G（SIMCom）搭載。LTE Cat-M1 / NB-IoTデュアルモード
- **Grove 互換コネクタ（UART）付き** … Grove Shield for XIAO の UART ポートにケーブル1本
- SMAアンテナ付属
- 技適取得済み（TELEC / JATE / ドコモ / ソフトバンク / KDDI）
- `TinyGSM` でモデムを操作し、モデム内蔵の TLS で AWS IoT Core に送信する（1号機で稼働中）

**接続**

```
Grove Shield UART ─ Grove ケーブル ─ [ロードスイッチ基板 J1→J2] ─ Grove ケーブル ─ M5STACK-U128
Grove Shield D0   ─ Grove ケーブル ─ [ロードスイッチ基板 J3]（LTE_EN、HIGH で ON）
```

**LTE-M の電源スイッチ：ロードスイッチ基板（#88、rev B）**

- Grove Shield のポート VCC は 3.3V レール直結で GPIO では切れないため、U128 の VCC 線だけを TI TPS22918（ロードスイッチ IC）で開閉する。Deep Sleep・リセット・電源喪失のどれでも、ON ピンのプルダウンで自動的に OFF になる（ステートレス）
- 基板は Grove コネクタ 3 つ（IN / OUT / CTRL）の小基板で、普通の Grove ケーブルを挿すだけで使える（**rev A は、ピンの並びが逆なので専用ケーブルが要る**）。rev B の動作は未確認。設計は [88-load-switch-design.md](88-load-switch-design.md)、設計ファイルは [hardware/lte-power-switch/](../hardware/lte-power-switch/)

**SIM：SORACOM IoT SIM**

- **plan-D**（NTTドコモ回線・LTE Cat-M1）… 動作確認済み
- 料金は [SORACOM の公式ページ](https://soracom.jp/store/13380/) を参照
- APN: `soracom.io` / User: `sora` / Pass: `sora`

---

### 防水ケースと取り付け

- **ケース:** タカチ BCPC101507S。外寸 100×150×70mm、内寸 76×126×56.5mm、IP65、ポリカーボネート。開閉式なので、電源の操作や充電のときに工具が要らない
- **中の固定:** 3D プリントの取り付け板に基板をネジで留める。板の形は未確定（最終調整が必要）
- **外の固定:** ケースの外側の磁石で、表示灯の金属部分に付ける
- **センサー:** 3D プリントのケース（[hardware/flame-sensor-case/](../hardware/flame-sensor-case/)）に収め、黒いスポンジ状の材料で遮光して、表示灯のルーバー（横の羽根）に固定する。留め方は設置場所ごとに調整する。ケースは作り直しを検討中
- **ケーブルの貫通部:** ケーブルグランド PG7（推定）。Grove コネクタを外してケーブルを通し、付け直す

組み込みの手順は [wiring.md](wiring.md) §7。
