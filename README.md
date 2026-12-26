# MW Practice 0.6.2

『マリオとワリオ』の練習・計測用 sni-lua スクリプトです。ワンダとヨッシーの座標、サブピクセル、落下前の待ち時間、クリック待ち時間の推定値などを表示します。

**練習専用です。** FXPAKの「Infinite time」と「Ignore enemy hits」はロード中のゲームデータを一時的に書き換えます。初期値は両方オフです。終了前に両方をオフにしてください。

## 使い方

1. ゲームと接続した sni-lua で [MW_Practice_v062.lua](MW_Practice_v062.lua) を読み込み、RAM状態と座標の更新を確認します。ゲーム本体やROMは含みません。
2. 「Show overlays」で表示を切り替えます。配置変更は「Edit layout」から行い、「Save layout and exit」で保存します。
3. 記録は「Start capture」で開始し、「Mark event」で目印を付け、「Stop and save」で保存します。通常のローカル保存は2枠を交互に使います。古い記録の上書きに注意してください。
4. 「Long run - local receiver」は別途ローカル受信プログラムが必要です。送信先は `http://127.0.0.1:18191/mw/` です。受信プログラムは同梱していません。

## OBSでの位置合わせ

HUDは1440×1080です。ゲーム映像に重ね、必要に応じて上下左右の余白を調整します。公開版の初期余白はすべて0です。

[変更履歴](CHANGELOG.md)

---

# English

## MW Practice 0.6.2

An sni-lua practice and measurement script for Mario & Wario. It displays Wanda and Yoshi coordinates, subpixels, edge delay and an estimated click cooldown.

**For practice only.** The FXPAK options “Infinite time” and “Ignore enemy hits” temporarily modify the loaded game data. Both default to off. Turn both off before exiting.

### Usage

1. Connect sni-lua to the game, load [MW_Practice_v062.lua](MW_Practice_v062.lua) and verify RAM status and coordinate updates. No game or ROM is included.
2. Toggle visibility with “Show overlays”. Use “Edit layout” to reposition items and “Save layout and exit” to save.
3. Begin with “Start capture”, add markers with “Mark event” and finish with “Stop and save”. Local recording alternates between two slots. Older recordings can be overwritten.
4. “Long run - local receiver” needs a separate local receiver. It sends to `http://127.0.0.1:18191/mw/`. The receiver is not included.

### OBS alignment

Overlay the 1440×1080 HUD on the game image and adjust the four margins as needed. All margins default to zero in this public edition.

[Changelog](CHANGELOG.md)
