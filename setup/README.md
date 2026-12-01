# SYNC_Headline の配布ファイル

**make_release_zip.bat** は配布用の **SYNC_Headline.zip** を作り、その ZIP に入れた AUF2 の XXH3-128 を **SYNC_Headline.catalog.json** へ記録します。

用意した Release 版 AUF2 と [xxHash 公式 Windows 版](https://github.com/Cyan4973/xxHash/releases/download/v0.8.4/xxhsum_win64_v0_8_4.zip) を指定します。AUF2 の既定の参照先は `C:\ProgramData\aviutl2\Plugin\SYNC_Headline` です。xxhsum.exe は PATH か `Win64\Dependencies\xxHash-0.8.4` からも取得できます。

~~~bat
setup\make_release_zip.bat -ReleaseDirectory "D:\Release\SYNC_Headline" -XxhsumPath "D:\Tools\xxhsum.exe"
~~~

ZIP 内の **SYNC_Headline** フォルダーに AUF2、ルート README、本体のライセンスと共通基盤の由来を収録します。README の画像は GitHub 上の公開ファイルを参照します。カタログは同じフォルダーをインストールと削除の単位にします。

ZIP とカタログを同じ GitHub リリースに添付します。カタログの公開日には日本時間での公開日を設定します。
