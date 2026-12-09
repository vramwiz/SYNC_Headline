unit SYNC_Headline_MediaPlugin;

// Copyright (c) 2026 VRAMの魔術師
// SPDX-License-Identifier: GPL-3.0-only
// メディアオブジェクトを登録し、最初の RGBA 画像を AviUtl2 の標準描画へ渡す。

interface

uses AviUtl2FilterTypes;

const
  HEADLINE_REQUIRED_VERSION = 2012100;

// DLL 所有のテーブルを返す。呼出側は解放しない。
function GetHeadlineMediaTable: PFILTER_PLUGIN_TABLE;

implementation

uses System.SysUtils, System.SyncObjs, Winapi.Windows, PluginFilterTable,
  Headline_State, Headline_Parameters, Headline_Raster, Headline_Renderer;

type
  THeadlineSession = class
  private
    FLock: TCriticalSection;
    FRenderer: THeadlineRenderer;
  public
    constructor Create;
    destructor Destroy; override;
    function Render(Video: PFILTER_PROC_VIDEO; const Settings: THeadlineSettings): Byte;
  end;

var
  Registered: Boolean;

constructor THeadlineSession.Create;
begin
  inherited;
  FLock := TCriticalSection.Create;
  FRenderer := THeadlineRenderer.Create;
end;

destructor THeadlineSession.Destroy;
begin
  FRenderer.Free;
  FLock.Free;
  inherited;
end;

function THeadlineSession.Render(Video: PFILTER_PROC_VIDEO;
  const Settings: THeadlineSettings): Byte;
var
  Width, Height: Integer;
  Pixels: THeadlinePixels;
begin
  Width := 0;
  Height := 0;
  if Video^.Scene <> nil then
  begin
    Width := Video^.Scene^.Width;
    Height := Video^.Scene^.Height;
  end;
  // 同じエフェクトの出力バッファがアップロード中に再利用されないようにする。
  FLock.Acquire;
  try
    Pixels := FRenderer.Render(Width, Height, Video^.Object_^.Time, Settings);
    Video^.SetImageData(@Pixels[0], Width, Height);
    Result := 1;
  finally
    FLock.Release;
  end;
end;

function ProcVideo(Video: PFILTER_PROC_VIDEO): Byte; cdecl;
begin
  Result := 0;
  if (Video = nil) or (Video^.Object_ = nil) or (Video^.UserData = nil) or
    not Assigned(Video^.SetImageData) then Exit;
  try
    Result := THeadlineSession(Video^.UserData).Render(Video, ReadHeadlineSettings);
  except
    on E: Exception do OutputDebugStringW(PWideChar('SYNC_Headline render: ' + E.Message));
  end;
end;

// 個々のエフェクトが所有する描画資源を作成し、破棄コールバックで回収する。
function CreateSession(EffectID: Int64): Pointer; cdecl;
begin
  Result := nil;
  try
    Result := THeadlineSession.Create;
  except
    // メモリ確保の失敗は nil で返す。
  end;
end;

procedure DestroySession(EffectID: Int64; UserData: Pointer); cdecl;
begin
  try
    THeadlineSession(UserData).Free;
  except
    // Delphi 例外をホストへ伝播させない。
  end;
end;

function GetHeadlineMediaTable: PFILTER_PLUGIN_TABLE;
begin
  if not Registered then
  begin
    SetupPluginTable(FILTER_FLAG_VIDEO or FILTER_FLAG_INPUT or FILTER_FLAG_USERDATA,
      'ヘッドライン演出', 'SYNC', 'ヘッドライン演出 / SYNC_Headline v1.0.2', ProcVideo, nil);
    RegisterHeadlineParameters;
    GetPluginTable^.Func_Create := CreateSession;
    GetPluginTable^.Func_Destroy := DestroySession;
    Registered := True;
  end;
  Result := GetPluginTable;
end;

end.
