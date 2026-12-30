# MW Practice 0.6.2

[English](#english) · [変更履歴](CHANGELOG.md) · [Lua スクリプト](MW_Practice_v062.lua)

## 概要

『マリオとワリオ』の練習・計測用 [sni-lua](https://github.com/tewtal/sni-lua) スクリプトです。ワンダとヨッシーの座標、ヨッシーのサブピクセルと X 座標の偶奇、落下前の待ち時間、次のクリックまでの推定時間をゲーム映像に重ねて表示します。ゲーム本体や ROM は含みません。

**練習専用です。** FXPAK の「Infinite time」と「Ignore enemy hits」は、ロード中のゲームデータを一時的に書き換えます。表示を消しても、スクリプトを終了しても自動解除されません。**接続を切る前に両方をオフにし、反映を確認してください。**

## 開発の意図・背景

同じ場所でクリックしても、ヨッシーが足場の端に到達したときの座標の小数部分や、直前の魔法が終わるタイミングは試行ごとに違うことがあります。練習中は画面上で違いを確認し、後から成功例と失敗例を比較できるよう、表示と記録を組み合わせました。

## 使い方・クイックスタート

### 画面に重ねる

1. [MW_Practice_v062.lua](MW_Practice_v062.lua) を保存し、ゲームと SNI を起動します。sni-lua の **Setup** で対象デバイスを選び、**Browse…** でスクリプトを指定して **Load** を押します。
2. **Script** の **Show overlays** をオンにし、ステージ内で座標が変化することを確認します。`RAM WAIT - check SNI / Device` が続く場合は SNI の接続とデバイス選択を確認します。
3. OBS で重ねる場合は sni-lua の **Canvas** を **Script-controlled** にし、1440×1080 の HUD をゲーム映像に合わせます。**HUD alignment** の上下左右は HUD 上の余白で、初期値は各 0 px です。OBS 側のクロップ量とは別に設定します。
4. **Edit layout** でアプリ内のプレビュー上の項目をドラッグし、**Save layout and exit** で保存します。移動は 12 px 刻みで、赤枠は他の項目と重なる位置です。**Cancel edits** で変更を取り消せます。

### 記録する

| 目的 | 操作 | 保存先と注意点 |
| --- | --- | --- |
| 次の10秒間を記録 | 座標の更新中に **Record 10 s to JSON** を押し、10秒間プレイ | 成功すると `LOG STORED` と表示され、`last_run` を更新。品質条件を満たさないときは前の記録を維持 |
| 任意の区間を調査 | **Preset** を選び、**Start capture** → 必要な場面で **Mark event** → **Stop and save** | `SAVED` を確認。通常のローカル保存は `mw_capture_1` と `mw_capture_2` を交互に使い、古い記録を上書き |
| 長時間記録 | 別途受信プログラムを起動し、開始前に **Long run - local receiver** をオン | `http://127.0.0.1:18191/mw/` 以下に分割送信。`FILE SAVED` を確認。受信プログラムは付属しません |

ローカル記録は sni-lua が管理する[スクリプトごとの JSON](https://github.com/tewtal/sni-lua/blob/master/docs/SCRIPTING.md) に入ります。保存先を選ぶダイアログは表示されません。初回は **Preset 1** のまま短い区間で動作を確認してください。

### FXPAK の練習機能を使う

「Infinite time」は残り時間の減少を止め、「Ignore enemy hits」は敵との接触によるミスを抑えます。チェック欄の初期値はオフですが、データの照合後は実際の状態に同期します。切り替えたら `PRACTICE CHECK` が消えるまで待ちます。`CHECK ROM / SNI` や `WRITE NOT VERIFIED` が出た場合は、オフ表示だけで復元できたと判断せず、接続とゲームの状態を再確認してください。

## 内部処理の詳細

- **座標** — SNI の監視データのうち、長さと値が正しく `snes.age()` が 0〜4 ポーリング周期のものを使います。`SCREEN` は `WORLD` から符号付きカメラ座標を引いた値です。256×224 ドットを余白内に拡大します。画面上端を 0 とするため、`CAM` の Y 表示だけに 1 を加えます。サブピクセルは16ビットの値で、10進表示では 65,536 で割ります。
- **待ち時間** — `EDGE` はヨッシーの状態が 9 または 10 で、監視先 `0x1D0F` の先頭ワードが 0 のときに残りカウントを読みます。`CLICK` は魔法オブジェクトの状態とアニメーションの進行から推定します。どちらも毎秒30回の更新を仮定してミリ秒に換算します。`?` は判定不能、`RELEASE` は待ち時間が終わってもボタンが押されている状態です。
- **調査用記録** — `MW1` 形式でサンプル、監視範囲ごとの全データまたは差分、目印を記録します。Preset 1 は移動と入力が中心です。2 は先頭 16 KiB、3 は WRAM 全体の 128 KiB を追加で監視します。3 では先頭 16 KiB に加え、残りを 4 KiB ずつ順番に読みます。全領域を同一フレームで取得する保証はありません。監視範囲を狭めるときは保存後にスクリプトを再読み込みしてください。
- **保存の上限** — 未送信の記録行が 8 MiB に達すると記録を終了します。長時間記録で同じ分割データの送信に3回失敗すると、未送信分のローカル保存を試みます。すでに送った部分はそのローカル記録に含まれません。
- **書き換えの確認** — タイトル `Mario&Wario` と対象2か所の前後のバイト列を照合し、設定を変えたときだけ各機能につき1バイトを書き込みます。約2秒を過ぎても反映を確認できなければ警告します。`on_unload()` は記録の保存を試みますが、ゲームデータを元に戻す処理は行いません。

## 免責事項

- 本プロジェクトの成果物は現状のまま提供されます。ご自身の責任でご利用ください。利用により生じたいかなる損害や不利益についても、法令で認められる範囲で、作者は一切の責任を負わず、補償も行いません。
- 十分なテストを行っていないため、不具合が残っている可能性があります。不具合をご報告いただいても、返信・調査・修正などの対応ができない場合があります。

---

# English

[Changelog](CHANGELOG.md#english) · [Lua script](MW_Practice_v062.lua)

## Overview

MW Practice is an [sni-lua](https://github.com/tewtal/sni-lua) practice and measurement script for Mario & Wario. It overlays Wanda's and Yoshi's coordinates, Yoshi's subpixels and X parity, the delay before falling and an estimated click cooldown. No game or ROM is included.

**For practice only.** The FXPAK options “Infinite time” and “Ignore enemy hits” temporarily modify the loaded game data. Hiding the overlay or unloading the script leaves those changes in place. **Turn both options off and verify the change before disconnecting.**

## Motivation and background

Two attempts can look alike even when Yoshi reaches an edge at a different fractional position or Wanda's previous spell finishes at a different time. The overlay makes those differences visible during practice. Recordings let you compare successful and unsuccessful attempts later.

## Quick start and usage

### Set up the overlay

1. Save [MW_Practice_v062.lua](MW_Practice_v062.lua) and start the game and SNI. In sni-lua's **Setup** tab, select the device, choose the script with **Browse…** and press **Load**.
2. Enable **Show overlays** under **Script** and check that coordinates change during gameplay. If `RAM WAIT - check SNI / Device` persists, check the SNI connection and device selection.
3. For OBS, set **Canvas** in sni-lua to **Script-controlled** and align the 1440×1080 HUD with the game image. All four **HUD alignment** margins default to 0 px in HUD coordinates. Set OBS cropping separately.
4. Choose **Edit layout**, drag items in the app preview and press **Save layout and exit**. Items snap to a 12 px grid. A red box indicates a collision with another item. Use **Cancel edits** to discard changes.

### Record a run

| Purpose | Steps | Storage and limits |
| --- | --- | --- |
| Short sample | While coordinates are updating, press **Record 10 s to JSON** and play for ten seconds | `LOG STORED` indicates an update to `last_run`. If the quality checks fail, the previous log is kept. |
| Custom interval | Choose a **Preset**, press **Start capture**, use **Mark event** as needed, then **Stop and save** | Wait for `SAVED`. Local captures alternate between `mw_capture_1` and `mw_capture_2`, overwriting older recordings. |
| Long run | Start a separate receiver and enable **Long run - local receiver** before recording | Data is sent in parts under `http://127.0.0.1:18191/mw/`. Wait for `FILE SAVED`. The receiver is not included. |

Local recordings go into sni-lua's [per-script JSON store](https://github.com/tewtal/sni-lua/blob/master/docs/SCRIPTING.md). There is no file picker when saving. Start with a short capture using **Preset 1**.

### Use the FXPAK practice options

“Infinite time” stops the countdown. “Ignore enemy hits” suppresses failures from enemy contact. The checkboxes start off and synchronize with the loaded data once verified. After a change, wait for `PRACTICE CHECK` to clear. If you see `CHECK ROM / SNI` or `WRITE NOT VERIFIED`, check the connection and game state again. An unchecked box alone cannot confirm restoration after an error.

## Implementation details

- **Coordinates** — The script checks the length and byte values of watched data and accepts `snes.age()` values of 0–4 polling cycles. It subtracts signed camera coordinates from `WORLD` to get `SCREEN` and maps 256×224 dots into the area inside the margins. Only the displayed `CAM` Y value gets a +1 adjustment to show zero at the upper limit. Decimal subpixels are 16-bit fractions divided by 65,536.
- **Timing** — `EDGE` reads the countdown when Yoshi is in state 9 or 10 and the first word at `0x1D0F` is zero. `CLICK` estimates the cooldown from the spell object's state and animation progress. Both convert ticks to milliseconds at an assumed 30 updates per second. `?` means unavailable. `RELEASE` means the cooldown is over but the button is still held.
- **Research capture** — The `MW1` format records samples, snapshots or changes per watch, and event markers. Preset 1 focuses on movement and input. Presets 2 and 3 add coverage of the first 16 KiB and all 128 KiB of WRAM respectively. Preset 3 reads the first 16 KiB and cycles through the rest in 4 KiB groups. The resulting data can span multiple game frames. Save and reload the script when reducing coverage.
- **Limits** — Capture ends when queued log lines reach 8 MiB. In long-run mode, three failed attempts to send the same part trigger a local save attempt for the remaining data. Previously acknowledged parts are excluded from this local copy.
- **Write verification** — The script checks the title `Mario&Wario` and both surrounding byte sequences. A setting change writes one byte per affected option. The script warns if it cannot verify the change after about two seconds. `on_unload()` tries to save an active capture and leaves the loaded game data untouched.

## Disclaimer

- This project is provided “as is”. Use it at your own risk. To the extent permitted by applicable law, the author accepts no liability and provides no compensation for any damage, loss or other adverse consequences arising from its use.
- Testing has been limited, and bugs may remain. The author may be unable to respond to bug reports, investigate issues or provide fixes.
