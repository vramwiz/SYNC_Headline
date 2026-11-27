library SYNC_Headline;

// Copyright (c) 2026 VRAMの魔術師
// SPDX-License-Identifier: GPL-3.0-only

// ヘッドライン演出の AviUtl2 DLL 境界。登録と終了の入口を公開する。
// Delphi 例外は C コールバックの外へ漏らさない。

{$ALIGN 8}

uses
  AviUtl2FilterTypes in 'Source\Lib\AviUtl2FilterTypes.pas',
  PluginFilterTable in 'Source\Lib\FilterTable\PluginFilterTable.pas',
  Headline_State in 'Source\Common\Headline_State.pas',
  Headline_Raster in 'Source\Common\Headline_Raster.pas',
  Headline_PressMotion in 'Source\Common\Headline_PressMotion.pas',
  Headline_PressCloseup in 'Source\Common\Headline_PressCloseup.pas',
  Headline_Press in 'Source\Common\Headline_Press.pas',
  Headline_Typography in 'Source\Common\Headline_Typography.pas',
  Headline_Renderer in 'Source\Common\Headline_Renderer.pas',
  Headline_FontForm in 'Source\UI\Headline_FontForm.pas',
  Headline_Parameters in 'Source\Plugin\Filter\Headline_Parameters.pas',
  SYNC_Headline_MediaPlugin in 'Source\Plugin\Filter\SYNC_Headline_MediaPlugin.pas';

{$R *.res}

// ホストのバージョンを確認し、DLL 所有の登録テーブルを初期化する。
// 非対応バージョンと初期化失敗は 0 を返す。
function InitializePlugin(Version: Cardinal): Byte; cdecl;
begin
  Result := 0;
  try
    if Version < HEADLINE_REQUIRED_VERSION then Exit;
    GetHeadlineMediaTable;
    Result := 1;
  except
    // 初期化失敗は戻り値でホストへ伝える。
  end;
end;

// 描画資源はホストのfunc_destroyでエフェクトごとに解放する。
procedure UninitializePlugin; cdecl;
begin
end;

// 公式 SDK 形式の最低対応バージョン番号を返す。
function RequiredVersion: Cardinal; cdecl;
begin
  Result := HEADLINE_REQUIRED_VERSION;
end;

// DLL 所有の登録テーブルを返す。取得失敗時は nil を返す。
function GetFilterPluginTable: PFILTER_PLUGIN_TABLE; cdecl;
begin
  Result := nil;
  try
    Result := GetHeadlineMediaTable;
  except
    // 登録失敗時はテーブルを返さずホスト側へ判断を委ねる。
  end;
end;

exports
  RequiredVersion name 'RequiredVersion',
  InitializePlugin name 'InitializePlugin',
  UninitializePlugin name 'UninitializePlugin',
  GetFilterPluginTable name 'GetFilterPluginTable';

begin
end.
