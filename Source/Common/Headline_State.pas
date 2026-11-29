unit Headline_State;

// Copyright (c) 2026 VRAMの魔術師
// SPDX-License-Identifier: GPL-3.0-only
// 文字列の行分割、設定値と時刻から見出しの姿勢を求める。描画履歴は使わない。

interface

uses System.Types, Winapi.Windows;

const
  DEFAULT_HEADLINE_FONT = 'Yu Gothic';
  DEFAULT_HEADLINE_TEXT = '謎の事件が発生'#13#10'警察が本格的な捜査を開始'#13#10 +
    '新たな証拠が発見される'#13#10'事件は意外な展開へ';
  DESIGN_HEIGHT = 1080;

type
  // 選択値はプロジェクトに保存されるため、新しい構図は末尾に追加する。
  TPrintingPressView = (pvWide, pvCloseup, pvOverhead, pvDelivery);
  THeadlineDecoration = (hdNone, hdFrame, hdFill);
  THeadlineMotion = (hmInstant, hmFade, hmSpin, hmGrow, hmShrink, hmSlide);
  THeadlineStyle = record
    Typeface: string;
    Size, Spacing: Double;
    Ink, DecorationColor: COLORREF;
    Vertical: Boolean;
    Decoration: THeadlineDecoration;
    function SameAs(const Other: THeadlineStyle): Boolean;
  end;
  THeadlineTiming = record
    Delay, EnterSeconds, HoldSeconds, ExitSeconds: Double;
    EnterMotion, ExitMotion: THeadlineMotion;
  end;
  THeadlineSettings = record
    ShowPress, ShowHeadline: Boolean;
    PressView: TPrintingPressView;
    PressColor: COLORREF;
    Memo: string;
    Style: THeadlineStyle;
    Timing: THeadlineTiming;
  end;
  THeadlinePose = record
    Line: Integer; // -1 は表示範囲外
    Scale, Angle, Alpha: Double;
    Slide: Integer; // 左から入ると -1、右へ出ると 1
    SlideAmount: Double;
  end;

// CRLF、LF、CR を受け付け、空行と空白だけの行を除く。
function SplitHeadlines(const Memo: string): TStringDynArray;
// オブジェクト内時刻（秒）から、描画する1行とその変形を返す。
function EvaluateHeadline(const Timing: THeadlineTiming; Count: Integer;
  Seconds: Double): THeadlinePose;
// SDK の数値を範囲内に収め、NaN と無限大は初期値に戻す。
function SafeValue(Value, DefaultValue, Minimum, Maximum: Double): Double;

implementation

uses System.SysUtils, System.Math;

function THeadlineStyle.SameAs(const Other: THeadlineStyle): Boolean;
begin
  Result := (Typeface = Other.Typeface) and (Size = Other.Size) and
    (Spacing = Other.Spacing) and (Ink = Other.Ink) and
    (DecorationColor = Other.DecorationColor) and
    (Vertical = Other.Vertical) and (Decoration = Other.Decoration);
end;

function SplitHeadlines(const Memo: string): TStringDynArray;
var
  Line: string;
  Count: Integer;
begin
  Result := AdjustLineBreaks(Memo, tlbsLF).Split([#10]);
  Count := 0;
  for var I := 0 to High(Result) do
  begin
    Line := Result[I].Trim([#9, #32, #$3000]);
    if Line = '' then Continue;
    Result[Count] := Line;
    Inc(Count);
  end;
  SetLength(Result, Count);
end;

function SafeValue(Value, DefaultValue, Minimum, Maximum: Double): Double;
begin
  if IsNan(Value) or IsInfinite(Value) then Exit(DefaultValue);
  Result := EnsureRange(Value, Minimum, Maximum);
end;

function EaseOut(P: Double): Double;
begin
  Result := 1 - (1-P)*(1-P)*(1-P);
end;

function EvaluateHeadline(const Timing: THeadlineTiming; Count: Integer;
  Seconds: Double): THeadlinePose;
const
  // 0.01秒単位の値を加算した際の誤差で、切り替えが1フレームずれるのを防ぐ。
  BOUNDARY = 1E-9;
var
  Cycle, Elapsed, EnterTime, ExitTime, Local, P, E: Double;
begin
  Result := Default(THeadlinePose);
  Result.Line := -1;
  if (Count <= 0) or IsNan(Seconds) or IsInfinite(Seconds) then Exit;
  Elapsed := Seconds - Timing.Delay;
  if Elapsed < 0 then Exit;

  EnterTime := Timing.EnterSeconds;
  if Timing.EnterMotion = hmInstant then EnterTime := 0;
  ExitTime := Timing.ExitSeconds;
  if Timing.ExitMotion = hmInstant then ExitTime := 0;
  Cycle := EnterTime + Timing.HoldSeconds + ExitTime;
  if (Cycle <= BOUNDARY) or (Elapsed + BOUNDARY >= Cycle * Count) then Exit;

  Result.Line := Trunc((Elapsed + BOUNDARY) / Cycle);
  Local := Max(0.0, Elapsed - Result.Line * Cycle);
  Result.Scale := 1;
  Result.Alpha := 1;
  if Local < EnterTime then
  begin
    P := Local / EnterTime;
    E := EaseOut(P);
    case Timing.EnterMotion of
      hmFade: Result.Alpha := P;
      hmSpin:
        begin
          Result.Angle := -6 * Pi * Power(1-P, 2.6);
          Result.Scale := 0.24 + 0.76 * E;
          Result.Alpha := Min(1.0, 0.52 + P * 1.8);
        end;
      hmGrow: Result.Scale := 0.12 + 0.88 * E;
      hmShrink:
        begin
          Result.Scale := 1 + 1.15 * (1-E);
          Result.Alpha := Min(1.0, P * 3);
        end;
      hmSlide:
        begin
          Result.Slide := -1;
          Result.SlideAmount := 1-E;
        end;
    end;
  end
  else if (ExitTime > 0) and (Local >= EnterTime + Timing.HoldSeconds) then
  begin
    P := EnsureRange((Local - EnterTime - Timing.HoldSeconds) / ExitTime, 0.0, 1.0);
    case Timing.ExitMotion of
      hmFade: Result.Alpha := 1-P;
      hmSpin:
        begin
          Result.Angle := 5 * Pi * Sqr(P);
          Result.Scale := 1 - 0.7 * Sqr(P);
          Result.Alpha := 1 - Sqr(P);
        end;
      hmGrow:
        begin
          Result.Scale := 1 + 1.15 * Sqr(P);
          Result.Alpha := 1-P;
        end;
      hmShrink:
        begin
          Result.Scale := 1 - 0.92 * Sqr(P);
          Result.Alpha := 1-P;
        end;
      hmSlide:
        begin
          Result.Slide := 1;
          Result.SlideAmount := Sqr(P);
        end;
    end;
  end;
end;

end.
