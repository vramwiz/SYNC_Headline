unit Headline_Raster;

// Copyright (c) 2026 VRAMの魔術師
// SPDX-License-Identifier: GPL-3.0-only
// 輪転機の不透明な面と、見出し用のアルファ付きスプライトを扱う。

{$POINTERMATH ON}

interface

uses System.Types, AviUtl2FilterTypes, Headline_State;

type
  THeadlinePixels = TArray<TPIXEL_RGBA>;
  THeadlineSprite = record
    Width, Height: Integer;
    Pixels: THeadlinePixels; // 回転時に色がにじまないよう RGB はアルファ乗算済み
  end;
  TRasterTarget = record
    Pixels: PPIXEL_RGBA;
    Width, Height: Integer;
    // 背景の 960x540 座標は中央から等倍率で拡大する。
    Zoom, Left, Top: Double;
    function X(Value: Double): Double;
    function Y(Value: Double): Double;
    // 呼出側所有の連続した RGBA バッファを参照する。Row の座標は画面内のピクセル。
    function Row(StartX, RowY: Integer): PPIXEL_RGBA;
    procedure Span(RowY, StartX, EndX: Integer; Color: TPIXEL_RGBA);
    procedure Box(X1, Y1, X2, Y2: Double; Color: TPIXEL_RGBA);
    procedure Quad(const P0, P1, P2, P3: TPointF; Color: TPIXEL_RGBA);
    procedure Disc(CX, CY, Radius: Double; Color: TPIXEL_RGBA);
  end;

// 0～255へ丸めた不透明色を生成する。Shade の Light は 256 が等倍。
function SolidColor(R, G, B: Integer): TPIXEL_RGBA;
function Shade(Color: TPIXEL_RGBA; Light, Offset: Integer): TPIXEL_RGBA;
// 補間係数 Weight は 0 が A、256 が B。
function BlendColor(A, B: TPIXEL_RGBA; Weight: Integer): TPIXEL_RGBA;
// 乗算済みスプライトを変形して出力へ合成する。出力の RGBA は非乗算形式。
procedure DrawHeadline(const Target: TRasterTarget; const Sprite: THeadlineSprite;
  const Pose: THeadlinePose; OpaqueBackground: Boolean);

implementation

uses System.Math;

function SolidColor(R, G, B: Integer): TPIXEL_RGBA;
begin
  Result.R := EnsureRange(R, 0, 255);
  Result.G := EnsureRange(G, 0, 255);
  Result.B := EnsureRange(B, 0, 255);
  Result.A := 255;
end;

function Shade(Color: TPIXEL_RGBA; Light, Offset: Integer): TPIXEL_RGBA;
begin
  Result := SolidColor(Offset + (Color.R * Light shr 8),
    Offset + (Color.G * Light shr 8), Offset + (Color.B * Light shr 8));
end;

function BlendColor(A, B: TPIXEL_RGBA; Weight: Integer): TPIXEL_RGBA;
begin
  Result.R := (A.R * (256-Weight) + B.R * Weight) shr 8;
  Result.G := (A.G * (256-Weight) + B.G * Weight) shr 8;
  Result.B := (A.B * (256-Weight) + B.B * Weight) shr 8;
  Result.A := (A.A * (256-Weight) + B.A * Weight) shr 8;
end;

function TRasterTarget.X(Value: Double): Double;
begin
  Result := Value * Zoom + Left;
end;

function TRasterTarget.Y(Value: Double): Double;
begin
  Result := Value * Zoom + Top;
end;

function TRasterTarget.Row(StartX, RowY: Integer): PPIXEL_RGBA;
begin
  Result := Pixels;
  Inc(Result, RowY * Width + StartX);
end;

procedure TRasterTarget.Span(RowY, StartX, EndX: Integer; Color: TPIXEL_RGBA);
var
  Dest: PCardinal;
  PackedColor: Cardinal;
begin
  StartX := Max(0, StartX);
  EndX := Min(Width, EndX);
  if StartX >= EndX then Exit;
  Dest := PCardinal(Row(StartX, RowY));
  PackedColor := PCardinal(@Color)^;
  for var I := StartX to EndX - 1 do
  begin
    Dest^ := PackedColor;
    Inc(Dest);
  end;
end;

procedure TRasterTarget.Box(X1, Y1, X2, Y2: Double; Color: TPIXEL_RGBA);
var
  StartX, EndX: Integer;
begin
  StartX := Round(X(X1));
  EndX := Round(X(X2));
  for var J := Max(0, Round(Y(Y1))) to Min(Height, Round(Y(Y2))) - 1 do
    Span(J, StartX, EndX, Color);
end;

procedure TRasterTarget.Quad(const P0, P1, P2, P3: TPointF; Color: TPIXEL_RGBA);
var
  Points: array[0..3] of TPointF;
  LX, RX, PY, EdgeX: Double;
  A, B: TPointF;
  MinY, MaxY: Double;
begin
  Points[0] := PointF(X(P0.X), Y(P0.Y));
  Points[1] := PointF(X(P1.X), Y(P1.Y));
  Points[2] := PointF(X(P2.X), Y(P2.Y));
  Points[3] := PointF(X(P3.X), Y(P3.Y));
  MinY := Min(Min(Points[0].Y, Points[1].Y), Min(Points[2].Y, Points[3].Y));
  MaxY := Max(Max(Points[0].Y, Points[1].Y), Max(Points[2].Y, Points[3].Y));

  for var J := Max(0, Floor(MinY)) to Min(Height, Ceil(MaxY)) - 1 do
  begin
    PY := J + 0.5;
    LX := Width;
    RX := 0;
    for var K := 0 to 3 do
    begin
      A := Points[K];
      B := Points[(K+1) and 3];
      if (PY < Min(A.Y, B.Y)) or (PY >= Max(A.Y, B.Y)) then Continue;
      EdgeX := A.X + (PY-A.Y) * (B.X-A.X) / (B.Y-A.Y);
      LX := Min(LX, EdgeX);
      RX := Max(RX, EdgeX);
    end;
    Span(J, Round(LX), Round(RX), Color);
  end;
end;

procedure TRasterTarget.Disc(CX, CY, Radius: Double; Color: TPIXEL_RGBA);
var
  CenterX, CenterY, R, DX: Double;
begin
  CenterX := X(CX);
  CenterY := Y(CY);
  R := Radius * Zoom;
  for var J := Max(0, Ceil(CenterY-R)) to Min(Height-1, Floor(CenterY+R)) do
  begin
    DX := Sqrt(Max(0.0, Sqr(R) - Sqr(J-CenterY)));
    Span(J, Round(CenterX-DX), Round(CenterX+DX), Color);
  end;
end;

procedure DrawHeadline(const Target: TRasterTarget; const Sprite: THeadlineSprite;
  const Pose: THeadlinePose; OpaqueBackground: Boolean);
const
  FIXED = 65536;
var
  C, S, CX, CY, SourceCX, SourceCY, HalfW, HalfH, BorderX, BorderY: Double;
  X0, X1, Y0, Y1, SX, SY, U, V, ShiftU, ShiftV, Opacity, A, FX, FY: Integer;
  Src, Dest: PPIXEL_RGBA;
  P, TopColor, BottomColor: TPIXEL_RGBA;
  Fast: Boolean;
begin
  if (Sprite.Width = 0) or (Pose.Alpha <= 0) then Exit;
  SinCos(Pose.Angle, S, C);
  HalfW := Sprite.Width * 0.5;
  HalfH := Sprite.Height * 0.5;
  CX := Target.Width * 0.5 + Pose.Slide * Pose.SlideAmount *
    (Target.Width * 0.5 + HalfW * Pose.Scale + 2);
  CY := Target.Height * 0.5;
  BorderX := (Abs(C)*HalfW + Abs(S)*HalfH)*Pose.Scale+1;
  BorderY := (Abs(S)*HalfW + Abs(C)*HalfH)*Pose.Scale+1;
  X0 := Max(0, Floor(CX-BorderX));
  X1 := Min(Target.Width, Ceil(CX+BorderX));
  Y0 := Max(0, Floor(CY-BorderY));
  Y1 := Min(Target.Height, Ceil(CY+BorderY));
  C := C / Pose.Scale;
  S := S / Pose.Scale;
  ShiftU := Round(C * FIXED);
  ShiftV := Round(-S * FIXED);
  SourceCX := HalfW - 0.5;
  SourceCY := HalfH - 0.5;
  Opacity := Round(Pose.Alpha * 256);
  if Opacity = 0 then Exit;

  // 静止中は等倍に揃え、補間とそのための余分なサンプルを省く。
  Fast := (Pose.Angle = 0) and (Pose.Scale = 1) and (Pose.Slide = 0);
  if Fast then
  begin
    X0 := Max(0, (Target.Width-Sprite.Width) div 2);
    X1 := Min(Target.Width, (Target.Width-Sprite.Width) div 2 + Sprite.Width);
    Y0 := Max(0, (Target.Height-Sprite.Height) div 2);
    Y1 := Min(Target.Height, (Target.Height-Sprite.Height) div 2 + Sprite.Height);
  end;

  for var Y := Y0 to Y1-1 do
  begin
    Dest := Target.Row(X0, Y);
    if Fast then
    begin
      U := (X0 - (Target.Width-Sprite.Width) div 2) * FIXED;
      V := (Y - (Target.Height-Sprite.Height) div 2) * FIXED;
    end
    else
    begin
      U := Round((SourceCX + C*(X0+0.5-CX) + S*(Y+0.5-CY)) * FIXED);
      V := Round((SourceCY - S*(X0+0.5-CX) + C*(Y+0.5-CY)) * FIXED);
    end;
    for var X := X0 to X1-1 do
    begin
      if (U >= 0) and (V >= 0) then
      begin
        SX := U shr 16;
        SY := V shr 16;
        if (SX < Sprite.Width) and (SY < Sprite.Height) then
        begin
          Src := @Sprite.Pixels[SY*Sprite.Width+SX];
          P := Src^;
          if not Fast and (SX < Sprite.Width-1) and (SY < Sprite.Height-1) then
          begin
            FX := (U shr 8) and 255;
            FY := (V shr 8) and 255;
            TopColor := BlendColor(P, (Src+1)^, FX);
            Inc(Src, Sprite.Width);
            BottomColor := BlendColor(Src^, (Src+1)^, FX);
            P := BlendColor(TopColor, BottomColor, FY);
          end;
          A := (P.A * Opacity + 128) shr 8;
          if A <> 0 then
          begin
            if A = 255 then Dest^ := P
            else if OpaqueBackground then
            begin
              Dest.R := ((P.R * Opacity + 128) shr 8) + (Dest.R * (255-A) + 127) div 255;
              Dest.G := ((P.G * Opacity + 128) shr 8) + (Dest.G * (255-A) + 127) div 255;
              Dest.B := ((P.B * Opacity + 128) shr 8) + (Dest.B * (255-A) + 127) div 255;
            end
            else
            begin
              Dest.R := (P.R * 255 + P.A div 2) div P.A;
              Dest.G := (P.G * 255 + P.A div 2) div P.A;
              Dest.B := (P.B * 255 + P.A div 2) div P.A;
              Dest.A := A;
            end;
          end;
        end;
      end;
      Inc(Dest);
      Inc(U, ShiftU);
      Inc(V, ShiftV);
    end;
  end;
end;

end.
