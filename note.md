# SYNC_Headline 作業ノート

- プロジェクト名は `SYNC_Headline`、グループ名は `SYNC`、オブジェクト名は「ヘッドライン演出」。
- SYNC_WeatherFX から Delphi のビルド設定・ビルドイベント、SDK 型とテーブル登録、ライセンスを引き継いだ。本番は `SYNC_Headline.dproj` / `SYNC_Headline.auf2`。
- 登録は `VIDEO | INPUT | USERDATA`。生成した RGBA を標準描画へ渡して座標・拡大率・回転・透明度を適用する。

## ビルド

- Delphi 37.0 / Win64。IDE では `SYNC_Headline.dproj` を直接開く。
- プロジェクトルートで `rsvars.bat` を呼び、MSBuild で Debug / Release の両方を実行する。警告0・エラー0と AUF2 の更新を確認し、最後に Release を配置する。

```powershell
cmd /c 'call "C:\Program Files (x86)\Embarcadero\Studio\37.0\bin\rsvars.bat" && msbuild SYNC_Headline.dproj /t:Build /p:Config=Debug /p:Platform=Win64'
cmd /c 'call "C:\Program Files (x86)\Embarcadero\Studio\37.0\bin\rsvars.bat" && msbuild SYNC_Headline.dproj /t:Build /p:Config=Release /p:Platform=Win64'
```

再ビルドのログを残す場合は次のコマンドを実行する。

```powershell
New-Item -ItemType Directory -Path Win64\BuildLogs -Force | Out-Null
cmd /c 'call "C:\Program Files (x86)\Embarcadero\Studio\37.0\bin\rsvars.bat" && msbuild SYNC_Headline.dproj /t:Rebuild /p:Config=Debug /p:Platform=Win64 /fl /flp:"logfile=Win64\BuildLogs\Debug.log;verbosity=normal;encoding=UTF-8"'
cmd /c 'call "C:\Program Files (x86)\Embarcadero\Studio\37.0\bin\rsvars.bat" && msbuild SYNC_Headline.dproj /t:Rebuild /p:Config=Release /p:Platform=Win64 /fl /flp:"logfile=Win64\BuildLogs\Release.log;verbosity=normal;encoding=UTF-8"'
```

## ビルド後イベントとプロジェクト登録

- 出力先は Debug / Release 共通で `C:\ProgramData\aviutl2\Plugin\SYNC_Headline\`。DLL を `SYNC_Headline.auf2` へコピーし、成功後に DLL を削除する。Release では RSM も削除する。
- イベントはコピー元の一行の `copy ... && del ...` を維持する。後続コマンドが `if` の条件内へ取り込まれる `&&if errorlevel ...` の連結へ戻さない。
- DCU は `Win64\Debug\DCU` / `Win64\Release\DCU`。AUF2 の更新時刻・サイズと、DLL / Release RSM が残っていないことを確認する。
- デバッガーホストは実際のコピー元 `.dproj` に合わせ、両構成とも `D:\aviutl2_v2.1.16\aviutl2.exe`。
- ユニット追加時は `.dpr` の `in` と `.dproj` の `DCCReference` を両方更新する。現在の検索パスは `Source\Common`、`Source\Lib`、`Source\Lib\FilterTable`、`Source\Plugin\Filter`、`Source\UI`。
- 開いている `.dpr` / `.dproj` を外部更新した場合は、IDE で開き直して参照を読み込む。古い内容で保存して追加ユニットの参照を失わないようにする。
- MSBuild 成功と IDE の Code Insight・メッセージ表示は区別する。IDE 内のビルドを未確認なら、確認済みと報告しない。

## コメント・分割・文字コード

- ユニット先頭に目的と責務を書く。
- 公開処理には入力、出力、重要な副作用を記載する。必要に応じて値の単位、状態の有効範囲、所有権、保存対象も明記する。
- ホストの画像・テーブル・項目ポインター、描画バッファ、キャッシュは、誰が保持・解放するかを書く。コードをそのまま言い換えるコメントは避ける。
- 日本語を含む `.pas` / `.dpr` / Windows PowerShell 用 `.ps1` は UTF-8 BOM 付きとし、改行は CRLF にする。
- 1ユニットは約1,500行を目安に責務で分割する。UI・描画・データ処理を分け、フォームの `.pas` と `.dfm` は同じフォルダーへ置く。
- SDK 型の順序・サイズ・配置を変更する場合は公式定義と照合する。ホスト所有ポインターをコールバックの外へ保存せず、DLL 境界へ例外を漏らさない。

## 検査とアプリ操作

- 通常のビルド・検査では AviUtl2 と IDE を起動・操作しない。画面操作はユーザーから明示依頼がある場合に行う。
- 本体を検査する場合は同じ本番 AUF2 を読み込む。検査用の別プラグインは追加しない。
- コピー元プロジェクト、ユーザーの AUP2、他のプラグインは変更しない。

## 描画と保存

- 各フレームはオブジェクト内時刻だけで評価する。初期設定は登場0.62秒、静止1.33秒、退場0.35秒で、4件の表示が9.20秒で終わる。その後は輪転機が動き続ける。
- オブジェクトが所有するキャッシュに輪転機の静的な背景と描画済み見出しを保持する。見出しは最大8件かつ400万画素までキャッシュし、メモ・文字設定・寸法の変更で破棄する。
- 描画はシーン寸法に合わせる。4096×2160相当の画素数または一辺8192pxを超える場合は縦横を等倍率で縮小する。
- フォント名は編集 API に UTF-8 で渡し、AviUtl2 の文字列項目に保存する。GDI でインストール済みのファミリー名を照合し、見つからない場合は游ゴシック・メイリオ・MS ゴシックの順に代替する。
- 効果音は、機械音や風切り音を波形で生成できる案を検討した。映像に合う音質の確認が必要なため、初版のオブジェクトは無音とした。

## 検査

- プロジェクトルートで `.\Tests\run_tests.ps1` を実行する。既定では配置先の AUF2 を読み込み、`-PluginPath` で Debug の控えを指定できる。
- `-ImageDirectory .\Win64\Verification\Images` でサンプルの描画結果を出力する。

## setup

- setup のスクリプトとカタログを SYNC_Headline 用に更新した。配布は専用フォルダー単位で、ZIP に収録した AUF2 の XXH3-128 をカタログに記録する。

## AviUtl2カタログ登録時の共通ルール

1. **概要は35文字以内。** `Setup/*.catalog.json` の `summary` は、JSONのエスケープ表記ではなく実際の表示文字列を数える。機能の詳細や補足は概要に詰め込まず、説明・READMEに記載する。
2. **既存タグを優先する。** [公開カタログの `index.json`](https://github.com/Neosku/aviutl2-catalog-data/blob/main/index.json) で、同じ製品や近い用途に使われているタグの表記を確認し、用途を表すものだけを選ぶ。同義語を重ねたり、製品ごとに新しいタグを量産したりしない。
3. **配布専用フォルダー単位で導入・削除する。** ZIP内を製品専用フォルダーにまとめ、ダウンロード・展開後の配置はフォルダーの `copy` 1件、アンインストールはその専用フォルダーだけを指定する `delete` 1件を基本とする。共有フォルダーや、ユーザー素材・設定を含むフォルダーは一括削除しない。既存パッケージで変更する際は、配布ZIPの配置とセットアップスクリプトの検証条件も確認し、整合しない場合は既存の手順を維持する。

## 2026-11-27 初回検査

- Delphi 37.0 の Win64 Debug / Release を再ビルドし、両構成とも警告0・エラー0を確認した。
- それぞれの AUF2 を検査用 EXE で読み込み、SDK 登録、設定グループ、表示切り替え、全登場・退場方式、逆方向シーク、文字設定とフォント代替、4K 描画を確認した。出力画像10枚は両構成で同一。
- Release をビルド設定の出力先へ配置した。setup の5ファイルはコピー元とハッシュが一致した。AviUtl2 の画面でのフォント選択とプロジェクト保存・再読込は未確認。

## 2026-11-27 ローラー接写

- 「輪転機の種類」に「全景」「ローラー接写」を登録した。初期値は「全景」。接写では円筒の継ぎ目と青い反射、円筒に沿って流れる紙を斜めから映す。
- 接写は静止画と表面座標をキャッシュし、紙と回転面をオブジェクト内時刻から更新する。フレーム色も接写に適用する。速度の調整は保留とした。
- Win64 Debug・Release とも警告0・エラー0。AUF2 を直接読み込む検査で、構図の切り替え、紙送りと回転、逆方向へのシーク、フレーム色、4Kと縦長の描画を確認した。全景の既存画像10枚と、両構成で出力した画像14枚はそれぞれハッシュが一致した。

## 2026-11-27 輪転機の高速化

- 全景・接写の紙送りを毎秒12.8紙面とし、接写の円筒は毎秒17.7回転とした。異なる4紙面を循環させ、24・30・60fpsでも紙とローラーの模様を追えるようにした。
- 紙面の送られる方向に2段の移動平均をかけ、円筒の明暗は角度方向に露光したパターンを事前計算する。キャッシュしたテクスチャを各画素で1回参照し、追加のフレーム描画を省く。
- Win64 Debug・Release は警告0・エラー0。24・30・60fpsで紙とローラーの動き、固定フレームの色の安定、逆シークを本番AUF2で確認した。Release 版は標準出力先に配置した。
- 1080pで、画像を転送しない検査用コールバックに対してウォームアップ後に180フレーム描画した。Release の平均は全景4.46ms、接写4.42ms。AviUtl2 のプレビューでは画像転送とホスト側の処理も加わる。

## 2026-11-27 v1.0.0 配布準備

- 製品コードは既存のユニット構成を維持した。ユニットの目安は約1,500行で、最長は文字描画の400行。バッファの所有権、公開処理の入出力、保存対象と描画境界のコメントを補った。
- Win64 Debug・Release は警告0・エラー0。本番 AUF2 の描画検査に合格し、直前の版および両構成で確認画像14枚が一致した。
- setup で ZIP の初回作成と再実行を確認した。同梱5ファイル、カタログの専用フォルダー指定、ZIPから取り出した AUF2 の XXH3-128 を照合した。

## 2026-11-29 輪転機の構図を追加

- 「輪転機の種類」に、紙が2本のローラーの間を通る「真上」と、右奥から左手前へ紙が流れ出る「排紙側」を追加した。「全景」「ローラー接写」の選択値は0・1で、初期値は「全景」。
- 新しい構図でも既存の紙送り速度と回転位相を共有し、フレーム色を背景へ反映する。Win64 Debug・Release は警告0・エラー0。AUF2 の直接検査で、24・30・60fpsの紙とローラーの動き、逆シーク、フレーム色、4Kと縦長の描画を確認した。既存画像14枚は変更前と一致し、全18枚は両構成で一致した。
- AviUtl2 が通常の配置先の AUF2 を使用中のため、確認済みの Release は `Win64\Verification\Release\SYNC_Headline.auf2` に出力した。プレビュー画像は `Win64\Verification\ReleaseImages`。通常の配置先への更新と AviUtl2 の画面での確認は未実施。

## 2026-11-29 フォント選択と v1.0.1 の配布

- フォント選択をダーク配色にし、DPI と画面の作業領域から部品を配置する。プレビューは選んだ書体で測って枠に収める。200% の実表示と、100・125・150・200% の切り替えを模擬した検査で選択・確定・取消を確認した。
- 輪転機の構図追加とフォント選択の修正を v1.0.1 に収録した。Win64 Debug・Release は警告0・エラー0で描画検査に合格し、ZIP の同梱5ファイルとカタログの XXH3-128 を照合した。Release 版は通常のプラグインフォルダーへ配置した。
