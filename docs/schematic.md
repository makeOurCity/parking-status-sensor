# 回路図

1 台分の電気回路。部品表は [bom.md](bom.md)、組み立て手順は [wiring.md](wiring.md)。電源スイッチ基板の中の回路は [hardware/lte-power-switch/](../hardware/lte-power-switch/)。

## 1. 機器記号

| 記号 | 機器 | 版 |
|---|---|---|
| BT1 | 電池 3.7V 10,000mAh（[bom.md](bom.md)） | 共通 |
| J1B | 電池コネクタ JST-PH 2.0（2 ピン）、U0 の BAT パッドにはんだ付け | 共通 |
| U0 | Grove Shield for XIAO（103020312、下半分の 4 ポートは切り離し） | 共通 |
| U1 | Seeed XIAO ESP32S3 | 共通 |
| U2 | Grove I2C Color Sensor V3.0（VEML6040、`0x10`） | 共通 |
| U3 | Grove Wio-E5 | LoRaWAN 版 |
| U4 | M5STACK-U128（SIM7080G） | LTE-M 版 |
| PS1 | LTE-M 電源スイッチ基板 rev B（TPS22918） | LTE-M 版 |

## 2. 電源系統

```
BT1 ─J1B─ U0 BAT ─ SW1 ─ 充電 IC（ETA6003）─ 降圧（ETA3410）─ 3.3V
                                                            ├ U1 XIAO ESP32S3
USB-C（U1 経由）─ 充電 IC                                    ├ U2 カラーセンサー
                                                            ├ U3 Wio-E5（LoRaWAN 版、常時通電）
                                                            └ PS1 → U4 U128（LTE-M 版、送信時だけ通電）
```

詳細と実測は [hardware.md](hardware.md) の給電経路を参照。

## 3. 接続（共通）

| 線 | 起点 | 終点 |
|---|---|---|
| 赤 / 黒 | BT1 + / − | J1B → U0 BAT+ / BAT−（極性を必ず確認） |
| 黄 | U0 I2C SCL（D5 / GPIO6） | U2 SCL |
| 白 | U0 I2C SDA（D4 / GPIO5） | U2 SDA |
| 赤 / 黒 | U0 3V3 / GND | U2 の VCC / GND |

## 4. 接続（LoRaWAN 版）

| 線 | 起点 | 終点 |
|---|---|---|
| 白 | U0 UART TX（D6 / GPIO43） | U3 RX |
| 黄 | U0 UART RX（D7 / GPIO44） | U3 TX |
| 赤 / 黒 | U0 3V3 / GND | U3 VCC / GND |
| 同軸 | U3 IPEX | 外付けアンテナ（SMA） |

## 5. 接続（LTE-M 版）

| 線 | 起点 | 中継 | 終点 |
|---|---|---|---|
| 白 | U0 UART TX（D6 / GPIO43） | PS1 J1 → J2（直結） | U4 RX |
| 黄 | U0 UART RX（D7 / GPIO44） | PS1 J1 → J2（直結） | U4 TX |
| 赤 | U0 3V3 | PS1 J1 → TPS22918 → J2 | U4 VCC |
| 黒 | U0 GND | PS1 | U4 GND |
| 黄 | U0 D0（GPIO1） | PS1 J3 `LTE_EN` | HIGH で U4 に通電 |

線の色は、rev B と普通の Grove ケーブルの場合。rev A は、線順を逆にした専用ケーブルで同じ接続にする。
