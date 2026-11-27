unit Headline_Typography;

// Copyright (c) 2026 VRAMの魔術師
// SPDX-License-Identifier: GPL-3.0-only
// Windows GDI で Unicode を描画し、文字の実領域から装飾込みのスプライトを作る。

interface

uses Headline_State, Headline_Raster;

// GDI が列挙する現在の言語のファミリー名を返す。未導入の名前は代替する。
function ResolveHeadlineTypeface(const Requested: string): string;

// 呼出側が返された画素を所有する。PixelScale は1080pを1とする文字設定の倍率。
function BuildHeadlineSprite(const Text: string; const Style: THeadlineStyle;
  FrameWidth, FrameHeight: Integer; PixelScale: Double): THeadlineSprite;

implementation

uses System.SysUtils, System.Types, System.Math, Winapi.Windows, AviUtl2FilterTypes;

{$POINTERMATH ON}

const
  MAX_TEXT_CHUNK = 2048;
  // GDI の横書き字形を使い、縦組みで回す字形と字面を移動する句読点を分ける。
  VERTICAL_ROTATE = 'ー―—‐–－〜～…‥「」『』【】〔〕（）［］｛｝〈〉《》〖〗〘〙〚〛()[]{}<>｢｣';
  VERTICAL_PUNCTUATION = '、。，．､｡';

type
  TTextLayout = record
    Width, Height: Integer;
    CellWidth, CellHeight: Double;
  end;

function ChunkLength(const Text: string; Start: Integer): Integer;
begin
  Result := Min(MAX_TEXT_CHUNK, Length(Text)-Start+1);
  if (Start+Result <= Length(Text)) and
    (Ord(Text[Start+Result-1]) >= $D800) and (Ord(Text[Start+Result-1]) <= $DBFF) then
    Dec(Result);
end;

function CodePointAt(const Text: string; Index: Integer; out Units: Integer): Cardinal;
var
  Tail: Cardinal;
begin
  Units := 1;
  Result := Ord(Text[Index]);
  if (Result < $D800) or (Result > $DBFF) or (Index >= Length(Text)) then Exit;
  Tail := Ord(Text[Index+1]);
  if (Tail < $DC00) or (Tail > $DFFF) then Exit;
  Result := $10000 + ((Result-$D800) shl 10) + Tail-$DC00;
  Units := 2;
end;

function NextCluster(const Text: string; Index: Integer): Integer;
var
  Units: Integer;
  Code: Cardinal;
begin
  CodePointAt(Text, Index, Units);
  Result := Index + Units;
  while Result <= Length(Text) do
  begin
    Code := CodePointAt(Text, Result, Units);
    if not ((Code >= $300) and (Code <= $36F) or (Code = $3099) or (Code = $309A) or
      (Code >= $FE00) and (Code <= $FE0F) or (Code >= $E0100) and (Code <= $E01EF)) then Break;
    Inc(Result, Units);
  end;
end;

function RecordFamily(Font: PLogFontW; Metrics: Pointer; FontType: DWORD;
  Data: LPARAM): Integer; stdcall;
begin
  PLogFontW(Data)^ := Font^;
  Result := 0;
end;

function FindTypeface(DC: HDC; const Requested: string): string;
var
  Family: string;
  Query, Match: TLogFontW;
begin
  Query := Default(TLogFontW);
  Query.lfCharSet := DEFAULT_CHARSET;
  for Family in TArray<string>.Create(Requested, DEFAULT_HEADLINE_FONT, 'Meiryo', 'MS Gothic') do
  begin
    if (Family = '') or (Length(Family) >= LF_FACESIZE) then Continue;
    StrPLCopy(Query.lfFaceName, Family, LF_FACESIZE-1);
    Match := Default(TLogFontW);
    EnumFontFamiliesExW(DC, Query, @RecordFamily, LPARAM(@Match), 0);
    if Match.lfFaceName[0] <> #0 then Exit(PWideChar(@Match.lfFaceName[0]));
  end;
  Result := '';
end;

function ResolveHeadlineTypeface(const Requested: string): string;
var
  DC: HDC;
begin
  DC := CreateCompatibleDC(0);
  if DC = 0 then Exit(Requested);
  try
    Result := FindTypeface(DC, Requested);
  finally
    DeleteDC(DC);
  end;
end;

function SelectTypeface(DC: HDC; const Family: string; Size: Integer): HFONT;
var
  Spec: TLogFontW;
  Previous: HGDIOBJ;
begin
  Spec := Default(TLogFontW);
  Spec.lfHeight := -Size;
  Spec.lfWeight := FW_BOLD;
  Spec.lfCharSet := DEFAULT_CHARSET;
  Spec.lfQuality := ANTIALIASED_QUALITY;
  StrPLCopy(Spec.lfFaceName, Family, LF_FACESIZE-1);
  Result := CreateFontIndirectW(Spec);
  if Result = 0 then RaiseLastOSError;
  Previous := SelectObject(DC, Result);
  if (Previous = 0) or (Previous = HGDIOBJ(HGDI_ERROR)) then
  begin
    DeleteObject(Result);
    RaiseLastOSError;
  end;
end;

function MeasureText(DC: HDC; const Text: string; Start, Count: Integer): TSize;
begin
  if not GetTextExtentPoint32W(DC, PWideChar(Text)+Start-1, Count, Result) then
    RaiseLastOSError;
end;

function LayoutText(DC: HDC; const Text: string; Vertical: Boolean;
  Size, Units, Spacing: Integer): TTextLayout;
var
  Metrics: TTextMetricW;
  Extent: TSize;
  Index, Count: Integer;
begin
  if not GetTextMetricsW(DC, Metrics) then RaiseLastOSError;
  Result := Default(TTextLayout);
  if Vertical then
  begin
    Result.CellWidth := Max(Size, Metrics.tmAveCharWidth);
    Result.CellHeight := Max(Size, Metrics.tmHeight*0.86);
    Result.Width := Ceil(Result.CellWidth * 1.6);
    Result.Height := Ceil(Units * (Result.CellHeight+Spacing) - Spacing);
  end
  else
  begin
    Result.Height := Metrics.tmHeight;
    SetTextCharacterExtra(DC, Spacing);
    Index := 1;
    while Index <= Length(Text) do
    begin
      Count := ChunkLength(Text, Index);
      Extent := MeasureText(DC, Text, Index, Count);
      Inc(Result.Width, Extent.cx);
      Inc(Index, Count);
    end;
  end;
end;

procedure SetTransform(DC: HDC; Factor, X, Y: Double; Rotate: Boolean);
var
  Matrix: TXForm;
begin
  Matrix := Default(TXForm);
  if Rotate then
  begin
    Matrix.eM12 := Factor;
    Matrix.eM21 := -Factor;
  end
  else
  begin
    Matrix.eM11 := Factor;
    Matrix.eM22 := Factor;
  end;
  Matrix.eDx := X*Factor;
  Matrix.eDy := Y*Factor;
  if not SetWorldTransform(DC, Matrix) then RaiseLastOSError;
end;

procedure DrawTextMask(DC: HDC; const Text: string; const Layout: TTextLayout;
  Vertical: Boolean; Pad, Spacing: Integer; Factor: Double);
var
  Index, Count, Stop: Integer;
  X, Y, CX, CY: Double;
  Extent: TSize;
  Rotate: Boolean;
begin
  Index := 1;
  if not Vertical then
  begin
    SetTransform(DC, Factor, Pad, Pad, False);
    X := 0;
    while Index <= Length(Text) do
    begin
      Count := ChunkLength(Text, Index);
      if not TextOutW(DC, Round(X), 0, PWideChar(Text)+Index-1, Count) then RaiseLastOSError;
      if Index+Count <= Length(Text) then
        X := X + MeasureText(DC, Text, Index, Count).cx;
      Inc(Index, Count);
    end;
    Exit;
  end;
  CX := Pad + Layout.Width*0.5;
  CY := Pad + Layout.CellHeight*0.5;
  while Index <= Length(Text) do
  begin
    Stop := NextCluster(Text, Index);
    Count := Stop-Index;
    Extent := MeasureText(DC, Text, Index, Count);
    X := CX;
    Y := CY;
    Rotate := Pos(Text[Index], VERTICAL_ROTATE) <> 0;
    if Pos(Text[Index], VERTICAL_PUNCTUATION) <> 0 then
    begin
      X := X + Layout.CellWidth*0.49;
      Y := Y - Layout.CellHeight*0.53;
    end;
    SetTransform(DC, Factor, X, Y, Rotate);
    if not TextOutW(DC, Round(-Extent.cx*0.5), Round(-Extent.cy*0.5),
      PWideChar(Text)+Index-1, Count) then RaiseLastOSError;
    CY := CY + Layout.CellHeight + Spacing;
    Index := Stop;
  end;
end;

function ComposeSprite(Bits: PCardinal; Width, Height: Integer;
  const Style: THeadlineStyle; FontPixels: Double): THeadlineSprite;
const
  EDGE_PADDING = 1;
var
  L, T, R, B, X, Y, A, MarginX, MarginY, Stroke, Edge: Integer;
  Src: PCardinal;
  Dest: PPIXEL_RGBA;
  Ink, Decoration: TPIXEL_RGBA;
  AddDecoration: Boolean;
begin
  Result := Default(THeadlineSprite);
  L := Width;
  R := -1;
  T := Height;
  B := -1;
  Src := Bits;
  for Y := 0 to Height-1 do
    for X := 0 to Width-1 do
    begin
      if (Src^ and $FF) <> 0 then
      begin
        L := Min(L, X);
        R := Max(R, X);
        T := Min(T, Y);
        B := Max(B, Y);
      end;
      Inc(Src);
    end;
  if R < L then Exit;
  MarginX := 1;
  MarginY := 1;
  if Style.Decoration <> hdNone then
  begin
    MarginX := EDGE_PADDING + Max(2, Round(FontPixels*0.28));
    MarginY := EDGE_PADDING + Max(2, Round(FontPixels*0.21));
  end;
  Stroke := Max(1, Round(FontPixels*0.040));
  Ink := SolidColor(GetRValue(Style.Ink), GetGValue(Style.Ink), GetBValue(Style.Ink));
  Decoration := SolidColor(GetRValue(Style.DecorationColor), GetGValue(Style.DecorationColor),
    GetBValue(Style.DecorationColor));

  Result.Width := R-L+1 + 2*MarginX;
  Result.Height := B-T+1 + 2*MarginY;
  SetLength(Result.Pixels, Result.Width * Result.Height);
  Dest := @Result.Pixels[0];
  for Y := 0 to Result.Height-1 do
    for X := 0 to Result.Width-1 do
    begin
      Edge := Min(Min(X, Y), Min(Result.Width-1-X, Result.Height-1-Y));
      AddDecoration := (Edge >= EDGE_PADDING) and ((Style.Decoration = hdFill) or
        ((Style.Decoration = hdFrame) and (Edge < EDGE_PADDING+Stroke)));
      A := 0;
      if (Y >= MarginY) and (Y < Result.Height-MarginY) and
        (X >= MarginX) and (X < Result.Width-MarginX) then
        A := (Bits+(T+Y-MarginY)*Width+L+X-MarginX)^ and $FF;
      if AddDecoration then
      begin
        Dest.R := (Ink.R*A + Decoration.R*(255-A) + 127) div 255;
        Dest.G := (Ink.G*A + Decoration.G*(255-A) + 127) div 255;
        Dest.B := (Ink.B*A + Decoration.B*(255-A) + 127) div 255;
        Dest.A := 255;
      end
      else
      begin
        Dest.R := (Ink.R*A + 127) div 255;
        Dest.G := (Ink.G*A + 127) div 255;
        Dest.B := (Ink.B*A + 127) div 255;
        Dest.A := A;
      end;
      Inc(Dest);
    end;
end;

function BuildHeadlineSprite(const Text: string; const Style: THeadlineStyle;
  FrameWidth, FrameHeight: Integer; PixelScale: Double): THeadlineSprite;
var
  DC: HDC;
  SystemFont: HGDIOBJ;
  Font: HFONT;
  Bitmap: HBITMAP;
  OldBitmap: HGDIOBJ;
  Info: TBitmapInfo;
  Bits: Pointer;
  Layout: TTextLayout;
  CleanText, Family: string;
  Size, Spacing, Units, Index, Pad, Width, Height: Integer;
  LimitW, LimitH, Fit, BaseSize, BaseSpacing: Double;
begin
  Result := Default(THeadlineSprite);
  if Text = '' then Exit;
  CleanText := Text.Replace(#9, ' ');
  Units := 0;
  if Style.Vertical then
  begin
    Index := 1;
    while Index <= Length(CleanText) do
    begin
      Inc(Units);
      Index := NextCluster(CleanText, Index);
    end;
  end;
  BaseSize := Style.Size * PixelScale;
  BaseSpacing := Style.Spacing * PixelScale;
  Size := Max(1, Round(BaseSize));
  Spacing := Max(0, Round(BaseSpacing));
  LimitW := Max(1.0, FrameWidth*0.85);
  LimitH := Max(1.0, FrameHeight*0.86);
  if not Style.Vertical then LimitH := Max(1.0, FrameHeight*0.32);

  DC := CreateCompatibleDC(0);
  if DC = 0 then RaiseLastOSError;
  Font := 0;
  SystemFont := GetCurrentObject(DC, OBJ_FONT);
  try
    SetTextColor(DC, RGB(255, 255, 255));
    SetBkMode(DC, TRANSPARENT);
    SetTextAlign(DC, TA_LEFT or TA_TOP or TA_NOUPDATECP);
    Family := FindTypeface(DC, Style.Typeface);
    for var Attempt := 0 to 2 do
    begin
      if Font <> 0 then
      begin
        SelectObject(DC, SystemFont);
        DeleteObject(Font);
        Font := 0;
      end;
      Font := SelectTypeface(DC, Family, Size);
      Layout := LayoutText(DC, CleanText, Style.Vertical, Size, Units, Spacing);
      Fit := Min(1.0, Min(LimitW/Max(1.0, Layout.Width+0.6*Size),
        LimitH/Max(1.0, Layout.Height+0.6*Size)));
      if (Fit >= 0.999) or (Attempt = 2) or ((Size = 1) and (Spacing = 0)) then Break;
      Size := Max(1, Floor(Size*Fit));
      Spacing := Max(0, Floor(Spacing*Fit));
    end;
    Pad := Size + 3;
    Width := Max(1, Ceil((Layout.Width+2*Pad)*Fit));
    Height := Max(1, Ceil((Layout.Height+2*Pad)*Fit));
    Info := Default(TBitmapInfo);
    Info.bmiHeader.biSize := SizeOf(Info.bmiHeader);
    Info.bmiHeader.biWidth := Width;
    Info.bmiHeader.biHeight := -Height;
    Info.bmiHeader.biPlanes := 1;
    Info.bmiHeader.biBitCount := 32;
    Info.bmiHeader.biCompression := BI_RGB;
    Bitmap := CreateDIBSection(DC, Info, DIB_RGB_COLORS, Bits, 0, 0);
    if Bitmap = 0 then RaiseLastOSError;
    OldBitmap := SelectObject(DC, Bitmap);
    try
      FillChar(Bits^, Width*Height*4, 0);
      if SetGraphicsMode(DC, GM_ADVANCED) = 0 then RaiseLastOSError;
      DrawTextMask(DC, CleanText, Layout, Style.Vertical, Pad, Spacing, Fit);
      GdiFlush;
      Result := ComposeSprite(Bits, Width, Height, Style, Size*Fit);
    finally
      SelectObject(DC, OldBitmap);
      DeleteObject(Bitmap);
    end;
  finally
    SelectObject(DC, SystemFont);
    if Font <> 0 then DeleteObject(Font);
    DeleteDC(DC);
  end;
end;

end.
