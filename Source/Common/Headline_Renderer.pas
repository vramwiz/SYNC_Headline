unit Headline_Renderer;

// Copyright (c) 2026 VRAMの魔術師
// SPDX-License-Identifier: GPL-3.0-only
// オブジェクトごとに出力バッファ、輪転機、見出しの描画済み画像を保持する。

interface

uses System.Types, Headline_Raster, Headline_State, Headline_Press;

type
  THeadlineRenderer = class
  private const
    CACHE_COUNT = 8;
    CACHE_PIXELS = 4000000;
  private type
    TCachedHeadline = record
      Line: Integer;
      UsedAt: UInt64;
      Sprite: THeadlineSprite;
    end;
  private
    // エフェクトごとに所有し、同じメモと文字設定の間だけ見出しの画像を再利用する。
    FPress: TPrintingPress;
    FOutput: THeadlinePixels;
    FMemo: string;
    FLines: TStringDynArray;
    FStyle: THeadlineStyle;
    FWidth, FHeight: Integer;
    FCache: array[0..CACHE_COUNT-1] of TCachedHeadline;
    FUsedAt: UInt64;
    FCachePixels: Integer;
    procedure ClearCache;
    procedure DropEntry(Index: Integer);
    function OldestEntry: Integer;
    function GetSprite(Line: Integer): THeadlineSprite;
  public
    destructor Destroy; override;
    // Width/Height は出力寸法も返す。RGBA は次の Render または破棄まで借用できる。
    function Render(var Width, Height: Integer; Seconds: Double;
      const Settings: THeadlineSettings): THeadlinePixels;
  end;

implementation

uses System.Math, System.SysUtils, AviUtl2FilterTypes, Headline_Typography;

destructor THeadlineRenderer.Destroy;
begin
  FPress.Free;
  inherited;
end;

procedure THeadlineRenderer.DropEntry(Index: Integer);
begin
  Dec(FCachePixels, Length(FCache[Index].Sprite.Pixels));
  FCache[Index] := Default(TCachedHeadline);
end;

procedure THeadlineRenderer.ClearCache;
begin
  for var I := Low(FCache) to High(FCache) do DropEntry(I);
end;

function THeadlineRenderer.OldestEntry: Integer;
begin
  Result := Low(FCache);
  for var I := Low(FCache)+1 to High(FCache) do
    if FCache[I].UsedAt < FCache[Result].UsedAt then Result := I;
end;

function THeadlineRenderer.GetSprite(Line: Integer): THeadlineSprite;
var
  Slot, Count: Integer;
begin
  Inc(FUsedAt);
  for var I := Low(FCache) to High(FCache) do
    if (FCache[I].UsedAt <> 0) and (FCache[I].Line = Line) then
    begin
      FCache[I].UsedAt := FUsedAt;
      Exit(FCache[I].Sprite);
    end;

  Result := BuildHeadlineSprite(FLines[Line], FStyle, FWidth, FHeight,
    Min(FWidth/1920, FHeight/DESIGN_HEIGHT));
  Count := Length(Result.Pixels);
  if Count > CACHE_PIXELS then Exit;
  while FCachePixels+Count > CACHE_PIXELS do DropEntry(OldestEntry);
  Slot := OldestEntry;
  DropEntry(Slot);
  FCache[Slot].Line := Line;
  FCache[Slot].Sprite := Result;
  FCache[Slot].UsedAt := FUsedAt;
  Inc(FCachePixels, Count);
end;

function THeadlineRenderer.Render(var Width, Height: Integer; Seconds: Double;
  const Settings: THeadlineSettings): THeadlinePixels;
const
  MAX_PIXELS = 4096*2160;
  MAX_DIMENSION = 8192;
var
  Target: TRasterTarget;
  Resize: Double;
  Pose: THeadlinePose;
  Sprite: THeadlineSprite;
begin
  if (Width <= 0) or (Height <= 0) then
  begin
    Width := 1920;
    Height := 1080;
  end;
  Resize := Min(MAX_DIMENSION/Max(Width, Height), Sqrt(MAX_PIXELS/(Double(Width)*Height)));
  if Resize < 1 then
  begin
    Width := Max(1, Floor(Width*Resize));
    Height := Max(1, Floor(Height*Resize));
  end;
  if (Width <> FWidth) or (Height <> FHeight) or
    not FStyle.SameAs(Settings.Style) or (FMemo <> Settings.Memo) then
  begin
    ClearCache;
    FWidth := Width;
    FHeight := Height;
    FStyle := Settings.Style;
    if FMemo <> Settings.Memo then
    begin
      FLines := SplitHeadlines(Settings.Memo);
      FMemo := Settings.Memo;
    end;
  end;

  SetLength(FOutput, Width*Height);
  Target.Pixels := @FOutput[0];
  Target.Width := Width;
  Target.Height := Height;
  Target.Zoom := Max(Width/960, Height/540);
  Target.Left := (Width-960*Target.Zoom)*0.5;
  Target.Top := (Height-540*Target.Zoom)*0.5;
  if Settings.ShowPress then
  begin
    if FPress = nil then FPress := TPrintingPress.Create;
    FPress.Render(Target, Settings.PressView, Settings.PressColor,
      SafeValue(Seconds, 0, 0, 1E9));
  end
  else
  begin
    FreeAndNil(FPress);
    FillChar(FOutput[0], Length(FOutput)*SizeOf(TPIXEL_RGBA), 0);
  end;

  if Settings.ShowHeadline then
  begin
    Pose := EvaluateHeadline(Settings.Timing, Length(FLines), Seconds);
    if (Pose.Line >= 0) and (Pose.Alpha > 0) then
    begin
      Sprite := GetSprite(Pose.Line);
      DrawHeadline(Target, Sprite, Pose, Settings.ShowPress);
    end;
  end;
  Result := FOutput;
end;

end.
