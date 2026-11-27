unit Headline_PressCloseup;

// Copyright (c) 2026 VRAMの魔術師
// SPDX-License-Identifier: GPL-3.0-only
// ローラーを斜めから撮った接写を描く。回転面と紙の座標だけを別に保持する。

interface

uses AviUtl2FilterTypes, Headline_Raster, Headline_PressMotion;

type
  // 画面と同じ並びで表面を記録する。0 は固定部、上位ビットは紙と金属の識別。
  TCloseupMotionMap = TArray<Word>;

// 静止画と、同じ寸法の回転・紙送り用マップを生成する。出力は呼出側所有。
procedure BuildCloseup(const Target: TRasterTarget; FrameColor: TPIXEL_RGBA;
  out Motion: TCloseupMotionMap);
// BuildCloseup の静止画をコピーした Target に、移動中の表面を合成する。
procedure AnimateCloseup(const Target: TRasterTarget; const Motion: TCloseupMotionMap;
  const Newsprint: THeadlinePixels; const Pattern: TRollerPattern; PaperShift, RollerShift: Integer);

implementation

uses System.Math;

const
  AXIS_X = 0.947;
  AXIS_Y = 0.321;
  PAPER_PIXEL = $8000;
  ROLLER_PIXEL = $4000;
  ROLLER_AXIAL_STEPS = 32;
  PAPER_ROW_BIAS = 64;
  PAPER_ROWS = 128;
  PROFILE_SIZE = 512;

type
  TCylinderMaterial = (cmSteel, cmGuide, cmShaft);
  TProfile = record
    Depth: Double;
    ArcSample: Byte;
    Color: array[TCylinderMaterial] of TPIXEL_RGBA;
  end;
  TCylinderProfile = array[0..PROFILE_SIZE-1] of TProfile;

procedure BuildProfile(out Profile: TCylinderProfile);
var
  V, Depth, Key, Rim, Fill, Light: Double;
begin
  for var I := 0 to High(Profile) do
  begin
    V := I*2/High(Profile)-1;
    Depth := Sqrt(Max(0.0, 1-Sqr(V)));
    Key := Exp(-Sqr((V+0.47)*6.5));
    Fill := Exp(-Sqr((V+0.17)*2.4));
    Rim := Exp(-Sqr((V-0.79)*7.4));
    Light := 14 + 22*Depth + 88*Key + 50*Fill;
    Profile[I].Depth := Depth;
    Profile[I].ArcSample := Round((ArcSin(V)/Pi + 0.5)*255);
    Profile[I].Color[cmSteel] := SolidColor(Round(Light+19*Rim),
      Round(Light+10*Depth+30*Rim), Round(Light+18*Depth+43*Rim));
    Light := 9 + 21*Depth + 36*Key + 20*Fill;
    Profile[I].Color[cmGuide] := SolidColor(Round(Light*0.82), Round(Light+5),
      Round(Light+9*Depth+20*Rim));
    Light := 24 + 54*Depth + 99*Key + 18*Fill;
    Profile[I].Color[cmShaft] := SolidColor(Round(Light+13*Rim),
      Round(Light+9+19*Rim), Round(Light+13+31*Rim));
  end;
end;

function CylinderPixel(const Profile: TCylinderProfile; U, V, StartU, EndU,
  CenterV, Radius, CapWidth: Double; Material: TCylinderMaterial;
  out Pixel: TPIXEL_RGBA; out MotionIndex: Word): Boolean;
var
  Cross, Axis, Depth, Face, Groove, KeyWidth: Double;
  I, Light, BlueBounce, AxialSample: Integer;
begin
  Cross := (V-CenterV)/Radius;
  if (Abs(Cross) > 1) or (U < StartU-CapWidth) or (U > EndU+CapWidth) then
    Exit(False);
  I := Round((Cross+1)*0.5*High(Profile));
  Depth := Profile[I].Depth;
  Axis := U+Depth*CapWidth;
  if (Axis < StartU) or (U > EndU+Depth*CapWidth) then Exit(False);

  MotionIndex := 0;
  if Axis > EndU then
  begin
    Face := Sqr((U-EndU)/CapWidth) + Sqr(Cross);
    Light := Round(24 + 20*(1-Face) - 12*Cross);
    if (Face > 0.72) and (Face < 0.88) then Inc(Light, 16);
    if Face < 0.19 then Dec(Light, 11);
    Pixel := SolidColor(Light, Light+6, Light+10);
    Exit(True);
  end;

  Pixel := Profile[I].Color[Material];
  MotionIndex := ROLLER_PIXEL or Profile[I].ArcSample;
  if Material = cmSteel then
  begin
    // 軸に沿って回転面の位相をずらし、表面の細長い反射が斜めに流れるようにする。
    AxialSample := Round((Axis-StartU)*(ROLLER_AXIAL_STEPS-1)/(EndU-StartU));
    MotionIndex := MotionIndex or (AxialSample shl 8);
    // 円筒の断面に沿って継ぎ目が弧を描く。
    Groove := Min(Abs(Axis-282), Min(Abs(Axis-523), Abs(Axis-764)));
    KeyWidth := 1/(1+Sqr((Axis-153)/318));
    Light := 177 + Round(49*KeyWidth + 18*Max(0.0, 1-Abs(Axis-525)/470));
    if (Axis < StartU+19) or (Axis > EndU-18) then Dec(Light, 46);
    if Groove < 3.1 then Light := 102 + Round(Groove*15)
    else if Groove < 5.4 then Inc(Light, 19);
    Pixel := Shade(Pixel, Light, 0);
    BlueBounce := Round(35*KeyWidth*Max(0.0, 1-Abs(Cross+0.38)*1.4));
    Pixel := SolidColor(Pixel.R+BlueBounce div 7, Pixel.G+BlueBounce div 2,
      Pixel.B+BlueBounce);
  end;
  Result := True;
end;

procedure PaperPixel(const Profile: TCylinderProfile; U, V: Double;
  out Pixel: TPIXEL_RGBA; out MotionIndex: Word);
var
  Cross, Curve, PaperU, PaperV, Light: Double;
  I, P, TextureX, TextureY: Integer;
begin
  // 平らな紙から円筒へ移る位置で紙送りの位相をそろえる。
  PaperU := (U-136)/730;
  if V < -48 then
  begin
    Light := 63 + (V+142)*0.25;
    PaperV := (V+48)/202;
  end
  else
  begin
    Cross := EnsureRange((V-34)/82, -1.0, 1.0);
    I := Round((Cross+1)*0.5*High(Profile));
    Curve := Profile[I].ArcSample/255;
    Light := 85 + 115*Profile[I].Depth - 75*Max(0.0, Cross);
    Light := Light + 16*Max(0.0, 1-Abs(Cross+0.42)*4);
    PaperV := 0.5*Curve;
  end;
  Light := Light * (0.70 + 0.30*Max(0.0, 1-Abs(PaperU-0.33)*1.15));
  P := Round(Light);
  Pixel := SolidColor(P, P+8, P+11);
  TextureX := EnsureRange(Round(PaperU*255), 0, 255);
  TextureY := Floor(PaperV*PAPER_ROWS) + PAPER_ROW_BIAS;
  MotionIndex := PAPER_PIXEL or (TextureY shl 8) or TextureX;
end;

function CloseupPixel(const Profile: TCylinderProfile; U, V: Double;
  FrameColor: TPIXEL_RGBA; out MotionIndex: Word): TPIXEL_RGBA;
var
  MetalIndex: Word;
  RailEdge, FeedLeft, FeedRight, Shadow: Double;
  Light: Integer;
begin
  MotionIndex := 0;

  RailEdge := 392 - (U-295)*0.055;
  if V > RailEdge-2 then
  begin
    Light := Max(36, 168-Round(Abs(V-RailEdge)*2.0));
    if V < RailEdge+2 then Exit(Shade(SolidColor(28, 108, 150), 220, 0));
    if V < RailEdge+7 then Exit(Shade(SolidColor(25, 56, 80), 216, 0));
    Exit(Shade(FrameColor, Light, 2));
  end;
  if U > 1006 + V*0.12 then
  begin
    Light := 95;
    if Abs(U-1028-V*0.12) < 7 then Light := 186;
    Exit(Shade(FrameColor, Light, 4));
  end;

  if CylinderPixel(Profile, U, V, -52, 882, 218, 112, 30, cmSteel,
    Result, MotionIndex) then Exit;
  if CylinderPixel(Profile, U, V, 864, 1000, 218, 24, 10, cmShaft,
    Result, MotionIndex) then Exit;

  FeedLeft := 136 + Max(0.0, -V-53)*0.68;
  FeedRight := 866 - Max(0.0, -V-53)*0.15;
  if (V >= -142) and (V < 115) and (U > FeedLeft) and (U < FeedRight) then
  begin
    PaperPixel(Profile, U, V, Result, MotionIndex);
    if U-FeedLeft < 2 then Result := Shade(Result, 186, 15);
    Exit;
  end;
  if CylinderPixel(Profile, U, V, 44, 944, 34, 83, 23, cmGuide,
    Result, MotionIndex) then Exit;
  if CylinderPixel(Profile, U, V, 104, 982, -139, 51, 20, cmGuide,
    Result, MetalIndex) then
  begin
    Result := Shade(Result, 160, 1);
    Exit;
  end;

  Shadow := Max(0.0, 1-Abs(V+58)/170)*Max(0.0, 1-Abs(U-55)/370);
  if U < 147 - V*0.29 then
    Exit(Shade(FrameColor, 104+Round(53*Shadow), 4));
  if (V > 130) and (V < 235) and (U > 862) then
    Exit(Shade(FrameColor, 114, 4));
  Light := 10 + Round(17*Max(0.0, 1-Abs(V+105)/205));
  Result := SolidColor(Light+Round(21*Shadow), Light+Round(13*Shadow), Light+2);
end;

procedure BuildCloseup(const Target: TRasterTarget; FrameColor: TPIXEL_RGBA;
  out Motion: TCloseupMotionMap);
var
  Profile: TCylinderProfile;
  Dest: PPIXEL_RGBA;
  XShading: TArray<Double>;
  OriginX, OriginY, StepU, StepV, U, V, SceneY, VignetteY, ShadeX: Double;
  Code: Word;
  Index, Grain, Light: Integer;
  Pixel: TPIXEL_RGBA;
begin
  BuildProfile(Profile);
  SetLength(Motion, Target.Width*Target.Height);
  SetLength(XShading, Target.Width);
  OriginX := (0.5-Target.Left)/Target.Zoom;
  OriginY := (0.5-Target.Top)/Target.Zoom;
  StepU := AXIS_X/Target.Zoom;
  StepV := -AXIS_Y/Target.Zoom;
  for var X := 0 to Target.Width-1 do
  begin
    ShadeX := (OriginX+X/Target.Zoom-440)/660;
    XShading[X] := Sqr(ShadeX);
  end;

  Index := 0;
  Dest := Target.Pixels;
  for var Y := 0 to Target.Height-1 do
  begin
    SceneY := OriginY + Y/Target.Zoom;
    VignetteY := Sqr((SceneY-267)/380);
    U := OriginX*AXIS_X + SceneY*AXIS_Y;
    V := -OriginX*AXIS_Y + SceneY*AXIS_X;
    for var X := 0 to Target.Width-1 do
    begin
      Pixel := CloseupPixel(Profile, U, V, FrameColor, Code);
      Light := Round(256/(1 + 0.36*(VignetteY+XShading[X])));
      Grain := ((X*13 xor Y*71) + ((X xor (Y*31))*11)) and 7;
      Dest^ := Shade(Pixel, Light, Grain-3);
      Motion[Index] := Code;
      Inc(Index);
      Inc(Dest);
      U := U + StepU;
      V := V + StepV;
    end;
  end;
end;

procedure AnimateCloseup(const Target: TRasterTarget; const Motion: TCloseupMotionMap;
  const Newsprint: THeadlinePixels; const Pattern: TRollerPattern; PaperShift, RollerShift: Integer);
var
  Roller: array[0..ROLLER_AXIAL_STEPS-1, Byte] of Byte;
  Paper: array[0..PAPER_ROWS-1, Byte] of Byte;
  Columns: array[Byte] of Integer;
  Row, Light: Integer;
  Dest: PPIXEL_RGBA;
  Code: Word;
begin
  for var I := 0 to High(Columns) do
    Columns[I] := I*(PAPER_WIDTH-1) div 255;
  for var Axial := 0 to ROLLER_AXIAL_STEPS-1 do
    for var Arc := 0 to 255 do
      Roller[Axial, Arc] := Pattern[(Arc*(ROLLER_SAMPLES div 256)+Axial*6-RollerShift)
        and (ROLLER_SAMPLES-1)];

  // 紙面と回転面の明暗を先に表へ移す。画面の各画素はこの表を一度だけ参照する。
  for var V := 0 to PAPER_ROWS-1 do
  begin
    Row := (((V-PAPER_ROW_BIAS)*PAPER_SHEET_HEIGHT div PAPER_ROWS-PaperShift) and
      (PAPER_HEIGHT-1))*PAPER_WIDTH;
    for var U := 0 to High(Columns) do
      Paper[V, U] := 125 + (Integer(Newsprint[Row+Columns[U]].R)*130 shr 8);
  end;

  Dest := Target.Pixels;
  for Code in Motion do
  begin
    if Code <> 0 then
    begin
      if (Code and PAPER_PIXEL) <> 0 then Light := Paper[(Code shr 8) and (PAPER_ROWS-1), Code and 255]
      else Light := Roller[(Code shr 8) and (ROLLER_AXIAL_STEPS-1), Code and 255];
      Dest.R := Dest.R*Light shr 8;
      Dest.G := Dest.G*Light shr 8;
      Dest.B := Dest.B*Light shr 8;
    end;
    Inc(Dest);
  end;
end;

end.
