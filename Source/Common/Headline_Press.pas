unit Headline_Press;

// Copyright (c) 2026 VRAMの魔術師
// SPDX-License-Identifier: GPL-3.0-only
// 輪転機の構図ごとに背景を生成し、紙走路とローラーの回転を描く。

interface

uses Winapi.Windows, AviUtl2FilterTypes, Headline_Raster, Headline_State,
  Headline_PressCloseup, Headline_PressMotion;

type
  TPrintingPress = class
  private
    // FBase は構図・寸法・色が一致する間有効。FNewsprint は全構図で共有する。
    FBase, FNewsprint: THeadlinePixels;
    FCloseupMotion: TCloseupMotionMap;
    FRoller: TRollerPattern;
    FView: TPrintingPressView;
    FWidth, FHeight: Integer;
    FColor: COLORREF;
    procedure BuildNewsprint;
    procedure DrawPaper(const Target: TRasterTarget; Y0, Y1, Left0, Left1,
      Right0, Right1, Sheets: Double; PaperShift, Light0, Light1: Integer);
    procedure DrawRoller(const Target: TRasterTarget; Left, Right, Y, Radius: Double;
      RollerShift, Light: Integer);
    procedure DrawMounts(const Target: TRasterTarget; Color: TPIXEL_RGBA);
  public
    // 出力先は呼出側所有。時刻は秒。結果は入力サイズの全面不透明な RGBA。
    procedure Render(const Target: TRasterTarget; View: TPrintingPressView;
      Color: COLORREF; Seconds: Double);
  end;

implementation

uses System.Math, System.Types, System.SysUtils;

procedure DrawBackdrop(const Canvas: TRasterTarget);
var
  Dest: PPIXEL_RGBA;
  XS: TArray<Double>;
  X, Y, Light, Grain: Integer;
  PY, Falloff: Double;
begin
  SetLength(XS, Canvas.Width);
  for X := 0 to Canvas.Width - 1 do
    XS[X] := Sqr(((X - Canvas.Left) / Canvas.Zoom - 480) / 550);
  for Y := 0 to Canvas.Height - 1 do
  begin
    PY := (Y - Canvas.Top) / Canvas.Zoom;
    Falloff := Sqr((PY-228) / 360);
    Dest := Canvas.Row(0, Y);
    for X := 0 to Canvas.Width-1 do
    begin
      Grain := ((X*17 + (X xor Y)*39 + Y*67) xor (Y*29)) and 3;
      Light := Max(0, 32 - Round(23*(Falloff + XS[X]))) + Grain;
      Dest^ := SolidColor(6 + Light, 9 + Light, 12 + Light);
      Inc(Dest);
    end;
  end;
end;

procedure DrawWideBase(const Canvas: TRasterTarget; Color: TPIXEL_RGBA);
begin
  // 奥に向かって狭まる壁と、下部の台。
  Canvas.Quad(PointF(0, 0), PointF(63, 0), PointF(260, 158), PointF(0, 158), SolidColor(17, 21, 26));
  Canvas.Quad(PointF(897, 0), PointF(960, 0), PointF(960, 155), PointF(700, 155), SolidColor(19, 24, 29));
  Canvas.Quad(PointF(71, 57), PointF(253, 107), PointF(208, 125), PointF(32, 89), Shade(Color, 177, 3));
  Canvas.Quad(PointF(889, 57), PointF(928, 89), PointF(752, 125), PointF(707, 107), Shade(Color, 161, 3));
  Canvas.Box(225, 63, 735, 97, Shade(Color, 195, 9));
  Canvas.Box(225, 64, 735, 67, Shade(Color, 255, 21));
  Canvas.Box(217, 90, 740, 103, SolidColor(13, 17, 21));
  Canvas.Quad(PointF(98, 159), PointF(184, 149), PointF(137, 428), PointF(46, 484), Shade(Color, 174, 8));
  Canvas.Quad(PointF(779, 149), PointF(864, 159), PointF(913, 484), PointF(822, 428), Shade(Color, 152, 8));
  Canvas.Box(22, 418, 938, 522, Shade(Color, 143, 10));
  Canvas.Box(22, 418, 938, 424, Shade(Color, 235, 23));
  Canvas.Box(22, 505, 938, 534, Shade(Color, 98, 6));
  Canvas.Box(22, 532, 938, 537, Shade(Color, 160, 8));
  for var I := 0 to 7 do
  begin
    Canvas.Box(33, 442 + I*6, 144, 445 + I*6, Shade(Color, 72, 3));
    Canvas.Box(817, 442 + I*6, 927, 445 + I*6, Shade(Color, 80, 3));
  end;
end;

procedure DrawOverheadBase(const Canvas: TRasterTarget; Color: TPIXEL_RGBA);
var
  Rail, RailEdge, Recess: TPIXEL_RGBA;
  X, Y: Integer;
begin
  Rail := Shade(Color, 182, 15);
  RailEdge := Shade(Color, 229, 31);
  Recess := SolidColor(15, 19, 23);
  // 真上から見える台座、紙の両脇のガイド、ローラーの取付部。
  Canvas.Box(150, -12, 810, 552, SolidColor(9, 13, 17));
  Canvas.Box(169, -12, 791, 552, Shade(Color, 125, 9));
  Canvas.Box(183, -12, 777, 552, Rail);
  Canvas.Box(241, -12, 719, 552, Recess);
  for var Side := 0 to 1 do
  begin
    X := 248 + Side*464;
    Canvas.Box(X-29, -12, X+29, 552, Shade(Color, 113, 10));
    Canvas.Box(X-25, -12, X+25, 552, Rail);
    Canvas.Box(X-21, -12, X-17, 552, RailEdge);
    Canvas.Box(X+19, -12, X+22, 552, Recess);
    for var I := 0 to 8 do
    begin
      Y := 23+I*61;
      Canvas.Disc(X, Y, 6, Recess);
      Canvas.Disc(X-1, Y-1, 4, RailEdge);
      Canvas.Box(X-4, Y-1, X+3, Y+1, Rail);
    end;
    for var I := 0 to 1 do
    begin
      Y := 139+I*232;
      Canvas.Box(X-32, Y-28, X+32, Y+28, Recess);
      Canvas.Box(X-29, Y-25, X+29, Y+25, Rail);
      Canvas.Box(X-27, Y-24, X+27, Y-21, RailEdge);
      Canvas.Box(X-17, Y-11, X+17, Y+11, SolidColor(38, 47, 53));
    end;
  end;
  for var I := 0 to 6 do
  begin
    Y := 208+I*10;
    Canvas.Box(188, Y, 207, Y+4, Recess);
    Canvas.Box(753, Y, 772, Y+4, Recess);
  end;
  Canvas.Box(752, 402, 774, 444, Recess);
  Canvas.Disc(763, 415, 4, SolidColor(106, 153, 112));
  Canvas.Disc(763, 430, 4, SolidColor(136, 98, 53));
end;

procedure DrawDeliveryBase(const Canvas: TRasterTarget; Color: TPIXEL_RGBA);
var
  Housing, Bevel, Recess, Tray: TPIXEL_RGBA;
  X, Y: Integer;
begin
  Housing := Shade(Color, 144, 9);
  Bevel := Shade(Color, 233, 24);
  Recess := SolidColor(14, 18, 21);
  Tray := Shade(Color, 111, 13);
  // 紙が画面の右奥から左手前へ抜ける排紙口と、下から受ける傾斜台。
  Canvas.Quad(PointF(320, 57), PointF(894, 57), PointF(938, 224), PointF(344, 245), Housing);
  Canvas.Box(367, 73, 878, 92, Bevel);
  Canvas.Box(352, 93, 894, 219, Recess);
  Canvas.Box(359, 111, 888, 116, Shade(Color, 184, 12));
  Canvas.Quad(PointF(385, 218), PointF(844, 218), PointF(790, 560), PointF(-126, 560), Recess);
  Canvas.Quad(PointF(400, 225), PointF(829, 225), PointF(759, 552), PointF(-94, 552), Tray);
  Canvas.Quad(PointF(400, 225), PointF(411, 230), PointF(-39, 553), PointF(-75, 553), Bevel);
  Canvas.Quad(PointF(821, 227), PointF(834, 223), PointF(763, 550), PointF(734, 550), Bevel);
  Canvas.Quad(PointF(319, 56), PointF(367, 73), PointF(373, 243), PointF(285, 225), Housing);
  Canvas.Quad(PointF(319, 56), PointF(367, 73), PointF(367, 87), PointF(317, 71), Bevel);
  Canvas.Quad(PointF(877, 73), PointF(894, 57), PointF(938, 224), PointF(878, 243), Housing);
  Canvas.Quad(PointF(877, 73), PointF(894, 57), PointF(897, 69), PointF(877, 89), Bevel);
  for var I := 0 to 4 do
  begin
    Y := 120+I*14;
    Canvas.Box(308, Y, 347, Y+4, Recess);
  end;
  Canvas.Box(306, 197, 346, 215, Recess);
  Canvas.Disc(317, 206, 4, SolidColor(193, 124, 56));
  Canvas.Disc(334, 206, 4, SolidColor(105, 152, 111));
  for var I := 0 to 2 do
  begin
    X := 903+I*5;
    Y := 145+I*28;
    Canvas.Disc(X, Y, 7, Recess);
    Canvas.Disc(X-1, Y-1, 4, Bevel);
  end;
end;

procedure DrawNewsSheet(const Canvas: TRasterTarget; Sheet: Integer);
var
  Dest: PPIXEL_RGBA;
  X, Y, V, Top, Left, Column, Line, Gap, Ink, PhotoX, PhotoY, PhotoLines: Integer;
begin
  Top := Sheet*PAPER_SHEET_HEIGHT;
  for var Page := 0 to 1 do
  begin
    Left := Page * (PAPER_WIDTH div 2);
    Canvas.Box(Left, Top, Left+4, Top+PAPER_SHEET_HEIGHT, SolidColor(155, 145, 130));
    Canvas.Box(Left+13, Top+22, Left+370, Top+24, SolidColor(76, 73, 68));
    Canvas.Box(Left+13, Top+47, Left+370, Top+49, SolidColor(69, 66, 60));
    // 写真欄と題字の配置を変え、同じ紙面ばかりがフレームに現れないようにする。
    for X := 0 to 21 - 2*((Sheet+Page) mod 3) do
    begin
      V := Left+14+X*16;
      if (X+Sheet) mod 5 = 4 then Continue;
      Canvas.Box(V, Top+30, V+10+X mod 3, Top+43, SolidColor(65, 63, 60));
      Canvas.Box(V+2, Top+33+X mod 4, V+8, Top+36+X mod 4, SolidColor(193, 180, 159));
    end;

    PhotoX := ((Sheet+Page) mod 2)*2;
    PhotoY := 4+((Sheet*2+Page) mod 5);
    PhotoLines := 9+((Sheet+Page) mod 4);
    for Column := 0 to 4 do
      for Line := 0 to 24 do
      begin
        if (Column >= PhotoX) and (Column < PhotoX+3) and
          (Line >= PhotoY) and (Line < PhotoY+PhotoLines) then Continue;
        Y := Top+62+Line*7;
        for var Word := 0 to 6 do
        begin
          X := Left+13+Column*72+Word*10;
          Gap := (Line*5+Column*3+Word*13+Sheet) mod 6;
          if (Line+Column) mod 6 = 0 then Ink := 59 else Ink := 102+Gap*4;
          Canvas.Box(X, Y, X+9-Gap, Y+2+(Line mod 3 div 2), SolidColor(Ink+5, Ink, Ink-6));
        end;
      end;

    for Y := 0 to PhotoLines*7-4 do
    begin
      Dest := Canvas.Row(Left+13+PhotoX*72, Top+62+PhotoY*7+Y);
      for X := 0 to 212 do
      begin
        V := 81 + Sheet*8 + ((X*23 xor Y*13) and 7)*9;
        if Y > 49-(X*3 mod 29) then V := V-42;
        if (Y > 8+(X*2 mod 21)) and ((X mod 58) < 22) then V := V-36;
        if ((X+Y) and 1) <> 0 then V := V+28;
        Dest^ := SolidColor(V+8, V+4, V);
        Inc(Dest);
      end;
    end;
    Canvas.Box(Left+13, Top+235, Left+370, Top+237, SolidColor(112, 104, 91));
  end;
end;

procedure BlurPaperRows(const Source: THeadlinePixels; Radius: Integer;
  out Blurred: THeadlinePixels);
var
  R, G, B, Count, Sample, Incoming, Outgoing, Index: Integer;
begin
  // 循環する行方向の移動平均。各画素では入ってくる1行と出ていく1行だけを読む。
  Count := Radius*2+1;
  SetLength(Blurred, Length(Source));
  for var X := 0 to PAPER_WIDTH-1 do
  begin
    R := Count div 2;
    G := R;
    B := R;
    for var Y := -Radius to Radius do
    begin
      Sample := ((Y and (PAPER_HEIGHT-1))*PAPER_WIDTH)+X;
      Inc(R, Source[Sample].R);
      Inc(G, Source[Sample].G);
      Inc(B, Source[Sample].B);
    end;
    Index := X;
    for var Y := 0 to PAPER_HEIGHT-1 do
    begin
      Blurred[Index].R := R div Count;
      Blurred[Index].G := G div Count;
      Blurred[Index].B := B div Count;
      Blurred[Index].A := 255;
      Incoming := (((Y+Radius+1) and (PAPER_HEIGHT-1))*PAPER_WIDTH)+X;
      Outgoing := (((Y-Radius) and (PAPER_HEIGHT-1))*PAPER_WIDTH)+X;
      Inc(R, Integer(Source[Incoming].R)-Source[Outgoing].R);
      Inc(G, Integer(Source[Incoming].G)-Source[Outgoing].G);
      Inc(B, Integer(Source[Incoming].B)-Source[Outgoing].B);
      Inc(Index, PAPER_WIDTH);
    end;
  end;
end;

procedure TPrintingPress.BuildNewsprint;
var
  Canvas: TRasterTarget;
  Sharp, Soft: THeadlinePixels;
  Dest: PPIXEL_RGBA;
  V: Integer;
begin
  SetLength(Sharp, PAPER_WIDTH * PAPER_HEIGHT);
  Canvas := Default(TRasterTarget);
  Canvas.Pixels := @Sharp[0];
  Canvas.Width := PAPER_WIDTH;
  Canvas.Height := PAPER_HEIGHT;
  Canvas.Zoom := 1;
  for var Y := 0 to PAPER_HEIGHT-1 do
  begin
    Dest := Canvas.Row(0, Y);
    for var X := 0 to PAPER_WIDTH-1 do
    begin
      V := ((X*23 xor Y*47) + ((X+Y) xor (Y*3))) and 15;
      Dest^ := SolidColor(204+V, 193+V, 173+V);
      Inc(Dest);
    end;
  end;
  for var Sheet := 0 to PAPER_SHEETS-1 do DrawNewsSheet(Canvas, Sheet);

  // 短い平均と長い平均を重ね、残像の端をなだらかにする。描画時はこの面を1度読む。
  BlurPaperRows(Sharp, 8, Soft);
  BlurPaperRows(Soft, 23, FNewsprint);
  BuildRollerPattern(FRoller);
end;

procedure TPrintingPress.DrawPaper(const Target: TRasterTarget; Y0, Y1, Left0, Left1,
  Right0, Right1, Sheets: Double; PaperShift, Light0, Light1: Integer);
var
  Top, Bottom, StartX, EndX, U, Step, TX, RowOffset, Light, Edge: Integer;
  V, L, R, LeftEdge, RightEdge, VPerspective, ScaleCurve: Double;
  Dest, Texels, Texel: PPIXEL_RGBA;
  RowColor: array[0..255] of Byte;
begin
  Top := Round(Target.Y(Y0));
  Bottom := Round(Target.Y(Y1));
  if Bottom <= Top then Exit;
  LeftEdge := Target.X(Left0);
  RightEdge := Target.X(Right0);
  ScaleCurve := (Right1-Left1)/(Right0-Left0);
  for var Y := Max(0, Top) to Min(Target.Height, Bottom)-1 do
  begin
    V := (Y+0.5-Top)/(Bottom-Top);
    L := LeftEdge+(Left1-Left0)*V*Target.Zoom;
    R := RightEdge+(Right1-Right0)*V*Target.Zoom;
    StartX := Max(0, Round(L));
    EndX := Min(Target.Width, Round(R));
    if StartX >= EndX then Continue;
    Step := Round((PAPER_WIDTH-1)*65536/(R-L));
    U := Round((StartX+0.5-L)*Step);
    VPerspective := V*ScaleCurve / (1 + V*(ScaleCurve-1));
    RowOffset := ((Floor(VPerspective*Sheets*PAPER_SHEET_HEIGHT)-PaperShift) and
      (PAPER_HEIGHT-1))*PAPER_WIDTH;
    Texels := @FNewsprint[RowOffset];
    Dest := Target.Row(StartX, Y);
    Light := Round(Light0+(Light1-Light0)*V+20*Sin(Pi*V));
    for var I := 0 to 255 do
      RowColor[I] := 5 + (I*Light shr 8);
    Edge := Max(1, Round(2*Target.Zoom));
    for var X := StartX to EndX-1 do
    begin
      TX := U shr 16;
      if (X-StartX < Edge) and (StartX > 0) then Dest^ := SolidColor(147, 137, 120)
      else if (EndX-X <= Edge) and (EndX < Target.Width) then Dest^ := SolidColor(137, 126, 110)
      else
      begin
        Texel := Texels;
        Inc(Texel, TX);
        Dest.R := RowColor[Texel.R];
        Dest.G := RowColor[Texel.G];
        Dest.B := RowColor[Texel.B];
        Dest.A := 255;
      end;
      Inc(Dest);
      Inc(U, Step);
    end;
  end;
end;

procedure TPrintingPress.DrawRoller(const Target: TRasterTarget; Left, Right, Y,
  Radius: Double; RollerShift, Light: Integer);
var
  CY, R, V, Arc, Specular: Double;
  L, RR, BaseLight, Sample, Treads, Outer, Inner, EndBand: Integer;
  Steel: TPIXEL_RGBA;
begin
  CY := Target.Y(Y);
  R := Radius * Target.Zoom;
  L := Round(Target.X(Left));
  RR := Round(Target.X(Right));
  EndBand := Max(2, Round(17*Target.Zoom));
  Target.Disc(Left, Y, Radius, SolidColor(25, 30, 34));
  Target.Disc(Right, Y, Radius, SolidColor(19, 23, 27));
  Target.Disc(Left, Y, Radius * 0.69, SolidColor(75, 83, 88));
  Target.Disc(Right, Y, Radius * 0.75, SolidColor(66, 74, 83));
  for var J := Max(0, Ceil(CY-R)) to Min(Target.Height-1, Floor(CY+R)) do
  begin
    V := EnsureRange((J-CY)/R, -1.0, 1.0);
    Arc := ArcSin(V);
    Specular := Exp(-Sqr((V+0.44)*5.4));
    Sample := Round((Arc/(2*Pi)+0.25)*ROLLER_SAMPLES);
    Treads := (Integer(FRoller[(Sample-RollerShift) and (ROLLER_SAMPLES-1)])-225) div 2;
    BaseLight := Round(28 + Light*(0.56*Sqrt(1-Sqr(V))+0.51*Specular) - V*15) + Treads;
    Outer := Round(2.5*Target.Zoom*Sqrt(1-Sqr(V)));
    Inner := Round(7.5*Target.Zoom*Sqrt(1-Sqr(V)));
    Steel := SolidColor(BaseLight, BaseLight+6, BaseLight+10);
    Target.Span(J, L, RR, Steel);
    Target.Span(J, L+Outer, L+EndBand+Outer, Shade(Steel, 155, 7));
    Target.Span(J, RR-EndBand-Inner, RR-Inner, Shade(Steel, 170, 5));
    Target.Span(J, L+EndBand+Outer, L+EndBand+Inner, Shade(Steel, 215, 24));
    Target.Span(J, RR-EndBand-Outer, RR-EndBand, Shade(Steel, 210, 23));
  end;
end;

procedure TPrintingPress.DrawMounts(const Target: TRasterTarget; Color: TPIXEL_RGBA);
var
  Dark, Light, Face: TPIXEL_RGBA;
  X: Integer;
begin
  Dark := Shade(Color, 117, 6);
  Light := Shade(Color, 245, 32);
  Face := Shade(Color, 193, 10);
  Target.Quad(PointF(66, 172), PointF(122, 177), PointF(124, 419), PointF(56, 459), Dark);
  Target.Quad(PointF(838, 177), PointF(894, 172), PointF(904, 459), PointF(836, 419), Dark);
  Target.Quad(PointF(66, 172), PointF(83, 164), PointF(128, 168), PointF(122, 177), Light);
  Target.Quad(PointF(838, 177), PointF(831, 168), PointF(879, 164), PointF(894, 172), Light);
  Target.Quad(PointF(73, 181), PointF(117, 184), PointF(116, 412), PointF(65, 439), Face);
  Target.Quad(PointF(843, 184), PointF(886, 181), PointF(895, 439), PointF(844, 412), Face);
  for var Side := 0 to 1 do
  begin
    X := 95 + 770*Side;
    Target.Box(X-17, 195, X+17, 241, Shade(Color, 130, 4));
    Target.Box(X-13, 198, X+13, 200, Shade(Color, 239, 20));
    Target.Box(X-12, 204, X+12, 211, SolidColor(19, 24, 26));
    Target.Box(X-10, 206, X+7, 208, SolidColor(154, 104, 54));
    for var I := 0 to 3 do
    begin
      Target.Disc(X, 228+I*54, 7, Dark);
      Target.Disc(X-1, 227+I*54, 4.5, Light);
      Target.Box(X-4, 226+I*54, X+3, 228+I*54, Face);
    end;
    Target.Box(X-19, 382, X+19, 383, Light);
  end;
end;

procedure TPrintingPress.Render(const Target: TRasterTarget; View: TPrintingPressView;
  Color: COLORREF; Seconds: Double);
var
  Canvas: TRasterTarget;
  FrameColor: TPIXEL_RGBA;
  PaperShift, RollerShift: Integer;
begin
  FrameColor := SolidColor(GetRValue(Color), GetGValue(Color), GetBValue(Color));
  if (FWidth <> Target.Width) or (FHeight <> Target.Height) or (FColor <> Color) or
    (FView <> View) then
  begin
    SetLength(FBase, Target.Width*Target.Height);
    Canvas := Target;
    Canvas.Pixels := @FBase[0];
    if View = pvCloseup then
      BuildCloseup(Canvas, FrameColor, FCloseupMotion)
    else
    begin
      FCloseupMotion := nil;
      DrawBackdrop(Canvas);
      case View of
        pvWide: DrawWideBase(Canvas, FrameColor);
        pvOverhead: DrawOverheadBase(Canvas, FrameColor);
        pvDelivery: DrawDeliveryBase(Canvas, FrameColor);
      end;
    end;
    FView := View;
    FWidth := Target.Width;
    FHeight := Target.Height;
    FColor := Color;
  end;
  if FNewsprint = nil then BuildNewsprint;
  Move(FBase[0], Target.Pixels^, Length(FBase) * SizeOf(TPIXEL_RGBA));
  PressMotionAt(Seconds, PaperShift, RollerShift);
  case View of
    pvWide:
      begin
        DrawPaper(Target, 79, 321, 306, 158, 654, 802, 2.3, PaperShift, 100, 176);
        DrawRoller(Target, 230, 730, 114, 19, 57-RollerShift, 107);
        DrawRoller(Target, 92, 868, 261, 27, RollerShift+170, 126);
        DrawPaper(Target, 326, 556, 156, 35, 804, 925, 1.6, PaperShift, 164, 111);
        DrawRoller(Target, 91, 870, 328, 29, RollerShift, 140);
        DrawMounts(Target, FrameColor);
      end;
    pvCloseup:
      AnimateCloseup(Target, FCloseupMotion, FNewsprint, FRoller, PaperShift, RollerShift);
    pvOverhead:
      begin
        DrawPaper(Target, -278, 818, 277, 277, 683, 683, 7.5, PaperShift, 115, 125);
        DrawRoller(Target, 257, 703, 139, 23, RollerShift+170, 145);
        DrawRoller(Target, 257, 703, 371, 23, RollerShift, 150);
      end;
    pvDelivery:
      begin
        DrawRoller(Target, 390, 860, 144, 18, 57-RollerShift, 98);
        DrawPaper(Target, 207, 552, 422, -28, 827, 721, 2.4, PaperShift, 135, 189);
        DrawRoller(Target, 385, 866, 205, 34, RollerShift, 142);
      end;
  end;
end;

end.
