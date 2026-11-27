unit Headline_PressMotion;

// Copyright (c) 2026 VRAMの魔術師
// SPDX-License-Identifier: GPL-3.0-only
// 全景と接写で共通の紙送り速度、回転位相、露光済みの表面模様を定義する。

interface

const
  PAPER_WIDTH = 768;
  PAPER_SHEET_HEIGHT = 256;
  PAPER_SHEETS = 4;
  PAPER_HEIGHT = PAPER_SHEET_HEIGHT * PAPER_SHEETS;
  ROLLER_SAMPLES = 512;

type
  TRollerPattern = array[0..ROLLER_SAMPLES-1] of Byte;

// 紙テクスチャの行とローラー1周のサンプルに換算した移動量を返す。
procedure PressMotionAt(Seconds: Double; out PaperShift, RollerShift: Integer);
// 露光中の回転でぼけた明暗を、1周分だけ事前計算する。
procedure BuildRollerPattern(out Pattern: TRollerPattern);

implementation

uses System.Math;

const
  SHEETS_PER_SECOND = 12.8;
  TURNS_PER_SECOND = 17.7;
  EXPOSURE_SECONDS = 1/110;

procedure PressMotionAt(Seconds: Double; out PaperShift, RollerShift: Integer);
begin
  PaperShift := Floor(Frac(Seconds*(SHEETS_PER_SECOND/PAPER_SHEETS))*PAPER_HEIGHT);
  RollerShift := Floor(Frac(Seconds*TURNS_PER_SECOND)*ROLLER_SAMPLES);
end;

procedure BuildRollerPattern(out Pattern: TRollerPattern);
const
  Waves: array[0..4] of Integer = (1, 3, 5, 8, 13);
  Strengths: array[0..4] of Double = (23, 33, 24, 17, 9);
  Offsets: array[0..4] of Double = (0.7, 1.9, -0.8, 1.05, -0.52);
var
  Amplitude: array[0..High(Waves)] of Double;
  Spread, Angle, Light: Double;
begin
  // 露光幅に応じて細い模様ほど弱くする。フレームの多重描画は不要。
  for var J := 0 to High(Waves) do
  begin
    Spread := Waves[J]*Pi*TURNS_PER_SECOND*EXPOSURE_SECONDS;
    Amplitude[J] := Strengths[J]*Sqr(Sin(Spread)/Spread);
  end;
  for var I := 0 to High(Pattern) do
  begin
    Angle := I*2*Pi/Length(Pattern);
    Light := 225;
    for var J := 0 to High(Waves) do
      Light := Light + Amplitude[J]*Cos(Angle*Waves[J]+Offsets[J]);
    Pattern[I] := EnsureRange(Round(Light), 0, 255);
  end;
end;

end.
