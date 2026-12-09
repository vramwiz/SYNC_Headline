program Headline_RenderTests;

// Copyright (c) 2026 VRAMの魔術師
// SPDX-License-Identifier: GPL-3.0-only

{$APPTYPE CONSOLE}

uses
  System.SysUtils, System.Types, System.Math, Winapi.Windows, Vcl.Imaging.PngImage,
  AviUtl2FilterTypes in '..\Source\Lib\AviUtl2FilterTypes.pas';

type
  TPixels = TArray<TPIXEL_RGBA>;
  TItems = array[0..63] of Pointer;
  PItems = ^TItems;
  PItemHeader = ^TItemHeader;
  PHideRule = ^TFILTER_ITEM_HIDE_RULE;
  TItemHeader = record
    Kind, Name: PWideChar;
  end;
  TInitialize = function(Version: Cardinal): Byte; cdecl;
  TUninitialize = procedure; cdecl;
  TRequired = function: Cardinal; cdecl;
  TGetTable = function: PFILTER_PLUGIN_TABLE; cdecl;

var
  Table: PFILTER_PLUGIN_TABLE;
  Scene: TSCENE_INFO;
  Obj: TOBJECT_INFO;
  Video: TFILTER_PROC_VIDEO;
  Capture: TPixels;
  OutputWidth, OutputHeight: Integer;
  ImageDirectory: string;
  Press, Headline: PFILTER_ITEM_CHECK;
  Memo: ^TFILTER_ITEM_TEXT;
  LegacyFont: PFILTER_ITEM_STRING;
  Fonts: PFILTER_ITEM_FONT;
  PressView, Direction, Decoration, Entrance, Leaving: PFILTER_ITEM_SELECT;
  StartTime, EnterTime, HoldTime, ExitTime: PFILTER_ITEM_TRACK;

procedure Check(Passed: Boolean; const Detail: string);
begin
  if not Passed then raise Exception.Create(Detail);
end;

function Find(const Name, Kind: string): Pointer;
begin
  for var Entry in PItems(Table^.Items)^ do
  begin
    if Entry = nil then Break;
    if (PItemHeader(Entry)^.Name = Name) and (PItemHeader(Entry)^.Kind = Kind) then Exit(Entry);
  end;
  raise Exception.Create('Missing item: '+Name+' ('+Kind+')');
end;

procedure SetImage(Buffer: PPIXEL_RGBA; Width, Height: Integer); cdecl;
begin
  OutputWidth := Width;
  OutputHeight := Height;
  SetLength(Capture, Width*Height);
  Move(Buffer^, Capture[0], Length(Capture)*SizeOf(TPIXEL_RGBA));
end;

function Render(AtTime: Double): TPixels;
begin
  Obj.Time := AtTime;
  Check(Table^.Func_Proc_Video(@Video) = 1, 'Render failed at '+FloatToStr(AtTime));
  Check((OutputWidth = Scene.Width) and (OutputHeight = Scene.Height), 'Incorrect canvas size');
  Result := Copy(Capture);
end;

function Same(const A, B: TPixels): Boolean;
begin
  Result := (Length(A) = Length(B)) and
    ((Length(A) = 0) or CompareMem(@A[0], @B[0], Length(A)*SizeOf(TPIXEL_RGBA)));
end;

function AlphaSum(const Pixels: TPixels): Int64;
begin
  Result := 0;
  for var P in Pixels do Inc(Result, P.A);
end;

function WhiteBounds(const Pixels: TPixels): TRect;
var
  P: TPIXEL_RGBA;
begin
  Result := Rect(OutputWidth, OutputHeight, 0, 0);
  for var Y := 0 to OutputHeight-1 do
    for var X := 0 to OutputWidth-1 do
    begin
      P := Pixels[Y*OutputWidth+X];
      if (P.A > 128) and (P.R > 225) and (P.G > 225) and (P.B > 225) then
      begin
        Result.Left := Min(Result.Left, X);
        Result.Right := Max(Result.Right, X+1);
        Result.Top := Min(Result.Top, Y);
        Result.Bottom := Max(Result.Bottom, Y+1);
      end;
    end;
end;

procedure SavePNG(const Pixels: TPixels; const FileName: string);
var
  PNG: TPngImage;
  Row, Alpha: PByte;
  P: TPIXEL_RGBA;
begin
  if ImageDirectory = '' then Exit;
  PNG := TPngImage.CreateBlank(COLOR_RGBALPHA, 8, OutputWidth, OutputHeight);
  try
    for var Y := 0 to OutputHeight-1 do
    begin
      Row := PNG.Scanline[Y];
      Alpha := PByte(PNG.AlphaScanline[Y]);
      for var X := 0 to OutputWidth-1 do
      begin
        P := Pixels[Y*OutputWidth+X];
        Row^ := P.B; Inc(Row);
        Row^ := P.G; Inc(Row);
        Row^ := P.R; Inc(Row);
        Alpha^ := P.A; Inc(Alpha);
      end;
    end;
    PNG.SaveToFile(IncludeTrailingPathDelimiter(ImageDirectory)+FileName);
  finally
    PNG.Free;
  end;
end;

procedure CheckOptions(Item: PFILTER_ITEM_SELECT; Count: Integer);
type
  TOptions = array[0..6] of TFILTER_ITEM_SELECT_ITEM;
  POptions = ^TOptions;
begin
  for var I := 0 to Count-1 do
    Check((POptions(Item^.List)^[I].Name <> nil) and
      (POptions(Item^.List)^[I].Value = I), 'Invalid select option');
  Check(POptions(Item^.List)^[Count].Name = nil, 'Select options need an end marker');
end;

procedure VerifyParameters;
var
  Open: Boolean;
  GroupCount: Integer;
  Header: PItemHeader;
begin
  Open := False;
  GroupCount := 0;
  for var Entry in PItems(Table^.Items)^ do
  begin
    if Entry = nil then Break;
    Header := Entry;
    if Header.Kind <> 'group' then
    begin
      Check(Open, 'Setting outside a group');
      Continue;
    end;
    if string(Header.Name) = '' then
    begin
      Check(Open, 'Unexpected end of group');
      Open := False;
      Inc(GroupCount);
    end
    else
    begin
      Check(not Open, 'Setting groups were nested');
      Open := True;
    end;
  end;
  Check((GroupCount = 5) and not Open, 'Expected five closed setting groups');
  Check(Table^.Flag = (FILTER_FLAG_VIDEO or FILTER_FLAG_INPUT or FILTER_FLAG_USERDATA),
    'Not registered as a video object');
  Check((Table^.Name = 'ヘッドライン演出') and (Table^.Label_ = 'SYNC'), 'Incorrect registration');
  Press := Find('輪転機を表示', 'check');
  PressView := Find('輪転機の種類', 'select');
  Headline := Find('見出しを表示', 'check');
  Memo := Find('見出し（1行につき1件）', 'text');
  for var Entry in PItems(Table^.Items)^ do
  begin
    if Entry = nil then Break;
    Check(PItemHeader(Entry)^.Kind <> 'button', 'The legacy settings dialog button must not be registered');
  end;
  Fonts := Find('フォント', 'font');
  Check(SizeOf(TFILTER_ITEM_FONT) = 3*SizeOf(Pointer), 'Unexpected font item ABI');
  LegacyFont := Find('フォント名', 'string');
  Check(PHideRule(Find('フォント名', 'hiderule'))^.ConditionName = nil, 'Font storage must be hidden');
  Direction := Find('文字方向', 'select');
  Decoration := Find('装飾', 'select');
  Entrance := Find('登場演出', 'select');
  Leaving := Find('退場演出', 'select');
  StartTime := Find('演出開始まで', 'track');
  EnterTime := Find('登場演出時間', 'track');
  HoldTime := Find('見出し静止時間', 'track');
  ExitTime := Find('退場演出時間', 'track');
  CheckOptions(PressView, 4);
  Check(PressView^.Value = 0, 'Wide press should remain the default');
  CheckOptions(Direction, 2);
  CheckOptions(Decoration, 3);
  CheckOptions(Entrance, 6);
  CheckOptions(Leaving, 6);
  Check((Press^.Value = 1) and (Headline^.Value = 1) and
    (Entrance^.Value = 2) and (Leaving^.Value = 1) and (Decoration^.Value = 2),
    'Wrong initial presentation');
  Check((StartTime^.Step = 0.01) and (EnterTime^.Step = 0.01) and
    (HoldTime^.Step = 0.01) and (ExitTime^.Step = 0.01), 'Time precision');
end;

procedure VerifyRendering;
var
  A, B, C: TPixels;
  Bounds: TRect;
  First, Second, LongText: string;
  DefaultMemo: PWideChar;
  PressTint, Ink, Fill: PFILTER_ITEM_COLOR;
  Spacing: PFILTER_ITEM_TRACK;
  SavedRed, SavedGreen, SavedBlue: Byte;
  Session: Pointer;
begin
  A := Render(0.12);
  SavePNG(A, '01-spin.png');
  B := Render(1.0);
  SavePNG(B, '02-default.png');
  Check(not Same(A, B), 'Entrance never moves');
  A := Render(3.2);
  SavePNG(A, '03-next.png');
  Check(Same(B, Render(1.0)), 'Reverse seek depends on prior frames');
  Check(Length(Memo^.Value) > 0, 'Initial memo is empty');
  Check(AlphaSum(B) = Int64(OutputWidth)*OutputHeight*255, 'Default press should be opaque');

  Headline^.Value := 0;
  C := Render(1.0);
  SavePNG(C, '04-press.png');
  Check(not Same(B, C), 'Headline toggle ineffective');
  Check(not Same(C, Render(1.13)), 'Press does not animate');
  PressTint := Find('フレーム色', 'color');
  SavedRed := PressTint^.R;
  SavedGreen := PressTint^.G;
  SavedBlue := PressTint^.B;
  PressTint^.R := 134;
  PressTint^.G := 14;
  PressTint^.B := 28;
  Check(not Same(C, Render(1.0)), 'Press tint ineffective');
  PressTint^.R := SavedRed;
  PressTint^.G := SavedGreen;
  PressTint^.B := SavedBlue;
  Check(Same(C, Render(1.0)), 'Press tint cache did not refresh');

  Press^.Value := 0;
  Check(AlphaSum(Render(1.0)) = 0, 'Both toggles off should be transparent');
  Headline^.Value := 1;
  A := Render(1.0);
  SavePNG(A, '05-headline.png');
  Spacing := Find('文字間隔', 'track');
  Spacing^.Value := 16;
  Bounds := WhiteBounds(Render(1.0));
  Check(Bounds.Width > WhiteBounds(A).Width, 'Character spacing not applied');
  Spacing^.Value := 1;

  Ink := Find('文字色', 'color');
  Fill := Find('装飾色', 'color');
  Ink^.R := 40;
  Check(not Same(A, Render(1.0)), 'Ink color not applied');
  Ink^.R := 255;
  Fill^.G := 200;
  Check(not Same(A, Render(1.0)), 'Decoration color not applied');
  Fill^.G := 0;
  Check(Same(A, Render(1.0)), 'Color changes left stale pixels');

  Check((AlphaSum(A) > 0) and (A[0].A = 0), 'Headline-only must keep transparency');
  Check(AlphaSum(Render(9.2)) = 0, 'Headline remains after the fourth exit');
  Press^.Value := 1;
  Headline^.Value := 0;
  C := Render(9.2);
  Headline^.Value := 1;
  Check(Same(C, Render(9.2)), 'Only the press should stay after the final exit');
  Press^.Value := 0;

  DefaultMemo := Memo^.Value;
  First := '最初のニュース';
  Second := '二番目のニュース';
  Memo^.Value := PWideChar(First);
  A := Render(1.0);
  Memo^.Value := PWideChar(Second);
  B := Render(1.0);
  Check(not Same(A, B), 'A memo change did not invalidate cached pixels');
  LongText := #13#10 + '　 ' + #10 + First + #13 + #9 + #13#10 + Second + #13#10;
  Memo^.Value := PWideChar(LongText);
  Check(Same(A, Render(1.0)), 'Blank lines or first headline mishandled');
  Check(Same(B, Render(3.3)), 'Second headline after mixed line separators');
  LongText := '　 '#13#10#9;
  Memo^.Value := PWideChar(LongText);
  Check(AlphaSum(Render(1.0)) = 0, 'Whitespace-only memo');

  LongText := '';
  for var I := 1 to 30 do LongText := LongText + '第'+IntToStr(I)+'報'#10;
  Memo^.Value := PWideChar(LongText);
  Check(AlphaSum(Render(29*2.3+1)) > 0, 'Headline count or cache was capped');
  Check(AlphaSum(Render(30*2.3)) = 0, 'End of long sequence');
  Memo^.Value := DefaultMemo;

  StartTime^.Value := 0.2;
  Check(AlphaSum(Render(0.1)) = 0, 'Start delay ignored');
  StartTime^.Value := 0;
  Check(AlphaSum(Render(2.15)) < AlphaSum(Render(1.0)), 'Default fade-out not applied');

  for var I := 0 to 5 do
  begin
    Entrance^.Value := I;
    Leaving^.Value := I;
    A := Render(1.0);
    Check(AlphaSum(A) > 0, 'Hold missing for motion '+IntToStr(I));
    if I = 0 then
    begin
      Check(Same(A, Render(0)), 'Immediate entrance waits');
      Check(not Same(A, Render(1.33)), 'Immediate exit waits');
    end
    else
    begin
      Check(not Same(A, Render(0.14)), 'Entrance missing: '+IntToStr(I));
      Check(not Same(A, Render(2.17)), 'Exit missing: '+IntToStr(I));
    end;
  end;
  Entrance^.Value := 2;
  Leaving^.Value := 1;

  EnterTime^.Value := 0;
  HoldTime^.Value := 0;
  ExitTime^.Value := 0;
  Check(AlphaSum(Render(0)) = 0, 'Zero-length phases');
  EnterTime^.Value := 0.62;
  HoldTime^.Value := 1.33;
  ExitTime^.Value := 0.35;

  LongText := '「速報」事件、続報。メール（第一報）';
  Memo^.Value := PWideChar(LongText);
  Direction^.Value := 1;
  A := Render(1.0);
  SavePNG(A, '06-vertical.png');
  SavePNG(Render(0.26), '07-vertical-spin.png');
  Bounds := WhiteBounds(A);
  Check((Bounds.Height > OutputHeight div 2) and (Bounds.Height < OutputHeight)
    and (Bounds.Width > 2) and (Bounds.Width < Bounds.Height div 3), 'Vertical layout or fit');
  Decoration^.Value := 1;
  B := Render(1.0);
  Check(AlphaSum(B) < AlphaSum(A), 'Outline matched the filled rectangle');
  Decoration^.Value := 0;
  Check(AlphaSum(Render(1.0)) < AlphaSum(B), 'Outline did not add a border');
  Direction^.Value := 0;
  Decoration^.Value := 2;

  LongText := StringOfChar('見', 100);
  Memo^.Value := PWideChar(LongText);
  A := Render(1.0);
  Bounds := WhiteBounds(A);
  Check((Bounds.Left > 0) and (Bounds.Right < OutputWidth) and
    (Bounds.Width > OutputWidth div 2), 'Long headline does not fit');
  SavePNG(A, '08-long.png');

  Memo^.Value := PWideChar(First);
  A := Render(1.0);
  Session := Video.UserData;
  Video.UserData := Table^.Func_Create(2);
  Check(Video.UserData <> nil, 'Cannot create second session');
  try
    Fonts^.Value := 'MS Mincho';
    B := Render(1.0);
    Check(not Same(A, B), 'Chosen Japanese typeface did not change the result');
    Fonts^.Value := 'No such SYNC_Headline font';
    Check(Same(A, Render(1.0)), 'Missing font should fall back to default');
    Fonts^.Value := 'MS Mincho';
    Check(Same(B, Render(1.0)), 'Typeface respected after a cache refresh');
    LegacyFont^.Value := 'Yu Gothic';
    Check(Same(B, Render(1.0)), 'Native selection must override the legacy name');
    Fonts^.Value := '';
    LegacyFont^.Value := 'MS Mincho';
    Check(Same(B, Render(1.0)), 'Unselected native font must preserve the legacy name');
  finally
    Table^.Func_Destroy(2, Video.UserData);
    Fonts^.Value := '';
    LegacyFont^.Value := 'Yu Gothic';
    Video.UserData := Session;
  end;
  Check(Same(A, Render(1.0)), 'Second session altered the first one');
  Memo^.Value := DefaultMemo;

  Press^.Value := 1;
  Scene.Width := 720;
  Scene.Height := 1280;
  A := Render(1.0);
  SavePNG(A, '09-portrait.png');
  Bounds := WhiteBounds(A);
  Check((Bounds.Left > 0) and (Bounds.Right < OutputWidth), 'Portrait headline was clipped');
  Scene.Width := 1920;
  Scene.Height := 1080;
  for var I := 0 to 9 do A := Render(I/30);
  SavePNG(Render(1.0), '10-hd.png');
  Scene.Width := 3840;
  Scene.Height := 2160;
  Check(Length(Render(0.23)) = 3840*2160, '4K rotation');
  Scene.Width := 160;
  Scene.Height := 90;
  Check(Length(Render(0.23)) = 160*90, 'Small canvas rotation');
end;

procedure VerifyCloseup;
var
  Wide, Closeup, TextOnly, Animation: TPixels;
  Tint: PFILTER_ITEM_COLOR;
  SavedRed: Byte;
begin
  Scene.Width := 960;
  Scene.Height := 540;
  Headline^.Value := 0;
  Wide := Render(1.0);
  PressView^.Value := 1;
  Closeup := Render(1.0);
  SavePNG(Closeup, '11-press-closeup.png');
  Check(not Same(Wide, Closeup), 'Press view did not change');
  Check(AlphaSum(Closeup) = Int64(OutputWidth)*OutputHeight*255, 'Closeup should be opaque');
  Animation := Render(1.13);
  SavePNG(Animation, '12-press-closeup-motion.png');
  Check(not Same(Closeup, Animation), 'Closeup should show moving paper and rollers');
  Check(Same(Closeup, Render(1.0)), 'Closeup depends on seek direction');

  Tint := Find('フレーム色', 'color');
  SavedRed := Tint^.R;
  Tint^.R := 170;
  Check(not Same(Closeup, Render(1.0)), 'Closeup frame ignored the color');
  Tint^.R := SavedRed;
  Check(Same(Closeup, Render(1.0)), 'Closeup color cache did not reset');

  PressView^.Value := 0;
  Check(Same(Wide, Render(1.0)), 'Cannot switch back to original view');
  PressView^.Value := 1;
  Check(Same(Closeup, Render(1.0)), 'Cannot restore closeup from the original view');

  Headline^.Value := 1;
  SavePNG(Render(1.0), '13-press-closeup-default.png');
  Direction^.Value := 1;
  SavePNG(Render(1.0), '14-press-closeup-vertical.png');
  Direction^.Value := 0;
  Press^.Value := 0;
  TextOnly := Render(1.0);
  PressView^.Value := 0;
  Check(Same(TextOnly, Render(1.0)), 'Press view changed the headline-only output');

  Press^.Value := 1;
  PressView^.Value := 1;
  Scene.Width := 3840;
  Scene.Height := 2160;
  Check(Length(Render(0.4)) = 3840*2160, '4K closeup');
  Scene.Width := 385;
  Scene.Height := 683;
  Check(Length(Render(0.7)) = 385*683, 'Portrait closeup');
end;

procedure VerifyNewPressViews;
const
  BackgroundImages: array[2..3] of string = ('15-press-overhead.png', '17-press-delivery.png');
  HeadlineImages: array[2..3] of string = ('16-press-overhead-default.png', '18-press-delivery-default.png');
var
  Wide, Closeup, Previous, Current: TPixels;
  Tint: PFILTER_ITEM_COLOR;
  SavedBlue: Byte;
begin
  Scene.Width := 960;
  Scene.Height := 540;
  Headline^.Value := 0;
  PressView^.Value := 0;
  Wide := Render(1.0);
  PressView^.Value := 1;
  Closeup := Render(1.0);
  Previous := Closeup;

  Tint := Find('フレーム色', 'color');
  SavedBlue := Tint^.B;
  for var View := Low(BackgroundImages) to High(BackgroundImages) do
  begin
    PressView^.Value := View;
    Current := Render(1.0);
    Check(not Same(Wide, Current) and not Same(Previous, Current), 'New press view is a duplicate');
    Check(AlphaSum(Current) = Int64(OutputWidth)*OutputHeight*255, 'New press view should be opaque');
    SavePNG(Current, BackgroundImages[View]);
    Render(1.13);
    Check(Same(Current, Render(1.0)), 'New press view depends on seek direction');

    Tint^.B := 170;
    Check(not Same(Current, Render(1.0)), 'New press frame ignored the color');
    Tint^.B := SavedBlue;
    Check(Same(Current, Render(1.0)), 'New press color cache did not reset');

    Headline^.Value := 1;
    SavePNG(Render(1.0), HeadlineImages[View]);
    Headline^.Value := 0;
    Scene.Width := 385;
    Scene.Height := 683;
    Render(0.7);
    Scene.Width := 3840;
    Scene.Height := 2160;
    Render(0.4);
    Scene.Width := 960;
    Scene.Height := 540;
    Check(Same(Current, Render(1.0)), 'New press size cache did not reset');
    Previous := Current;
  end;

  PressView^.Value := 1;
  Check(Same(Closeup, Render(1.0)), 'Cannot return to closeup from a new view');
  PressView^.Value := 0;
  Check(Same(Wide, Render(1.0)), 'Cannot return to wide from a new view');
  PressView^.Value := MaxInt;
  Check(Same(Wide, Render(1.0)), 'Unknown press view should use the default');
  PressView^.Value := 0;
end;

function HasLocalMotion(const A, B: TPixels; const Area: TRect): Boolean;
var
  Changed, Index: Integer;
begin
  Changed := 0;
  for var Y := Area.Top to Area.Bottom-1 do
    for var X := Area.Left to Area.Right-1 do
    begin
      Index := Y*OutputWidth+X;
      if Abs(Integer(A[Index].R)-B[Index].R) >= 3 then Inc(Changed);
    end;
  Result := Changed >= Area.Width*Area.Height div 12;
end;

procedure VerifyPressSpeed;
const
  FrameRates: array[0..2] of Integer = (24, 30, 60);
var
  A, B: TPixels;
  Paper, Roller: TRect;
  MovesPaper, MovesRoller: Boolean;
begin
  Scene.Width := 960;
  Scene.Height := 540;
  Press^.Value := 1;
  Headline^.Value := 0;
  for var View := 0 to 3 do
  begin
    PressView^.Value := View;
    case View of
      0:
        begin
          Paper := Rect(360, 425, 600, 500);
          Roller := Rect(240, 312, 710, 344);
        end;
      1:
        begin
          Paper := Rect(330, 145, 550, 197);
          Roller := Rect(320, 294, 470, 337);
        end;
      2:
        begin
          Paper := Rect(300, 186, 660, 331);
          Roller := Rect(300, 354, 660, 390);
        end;
      3:
        begin
          Paper := Rect(350, 370, 680, 470);
          Roller := Rect(420, 185, 820, 224);
        end;
    end;
    for var Rate in FrameRates do
    begin
      Scene.Rate := Rate;
      A := Render(0);
      MovesPaper := False;
      MovesRoller := False;
      for var Frame := 1 to 5 do
      begin
        B := Render(Frame/Rate);
        MovesPaper := MovesPaper or HasLocalMotion(A, B, Paper);
        MovesRoller := MovesRoller or HasLocalMotion(A, B, Roller);
        Check(CompareMem(@A[0], @B[0], SizeOf(TPIXEL_RGBA)), 'Static housing acquired motion');
        A := B;
      end;
      Check(MovesPaper, Format('Paper motion invisible in view %d at %d fps', [View, Rate]));
      Check(MovesRoller, Format('Roller motion invisible in view %d at %d fps', [View, Rate]));
    end;
  end;
end;

procedure Run;
var
  Module: HMODULE;
  Initialize: TInitialize;
  Uninitialize: TUninitialize;
  Required: TRequired;
  GetTable: TGetTable;
begin
  Module := LoadLibraryW(PWideChar(ExpandFileName(ParamStr(1))));
  Check(Module <> 0, 'AUF2 could not be loaded');
  try
    @Initialize := GetProcAddress(Module, 'InitializePlugin');
    @Uninitialize := GetProcAddress(Module, 'UninitializePlugin');
    @Required := GetProcAddress(Module, 'RequiredVersion');
    @GetTable := GetProcAddress(Module, 'GetFilterPluginTable');
    Check(Assigned(Initialize) and Assigned(Uninitialize) and Assigned(Required) and
      Assigned(GetTable), 'Missing AVI API exports');
    Check(Required() = 2012100, 'Unexpected minimum host version');
    Check(Initialize(Required()-1) = 0, 'Unsupported version was accepted');
    Check(Initialize(Required()) = 1, 'Cannot initialize plugin');
    try
      Table := GetTable();
      Check(Table <> nil, 'SDK table is missing');
      VerifyParameters;
      Scene.Width := 960;
      Scene.Height := 540;
      Scene.Rate := 30;
      Scene.Scale := 1;
      Video.Scene := @Scene;
      Video.Object_ := @Obj;
      Video.SetImageData := SetImage;
      Video.UserData := Table^.Func_Create(1);
      Check(Video.UserData <> nil, 'Cannot create session');
      try
        VerifyRendering;
        VerifyCloseup;
        VerifyNewPressViews;
        VerifyPressSpeed;
      finally
        Table^.Func_Destroy(1, Video.UserData);
      end;
    finally
      Uninitialize;
    end;
  finally
    FreeLibrary(Module);
  end;
end;

begin
  try
    Check(ParamCount >= 1, 'Usage: Headline_RenderTests.exe <AUF2> [images directory]');
    if ParamCount >= 2 then
    begin
      ImageDirectory := ExpandFileName(ParamStr(2));
      Check(ForceDirectories(ImageDirectory), 'Cannot create image directory');
    end;
    Run;
    Writeln('SYNC_Headline production AUF2 checks passed.');
  except
    on E: Exception do
    begin
      Writeln(ErrOutput, E.ClassName+': '+E.Message);
      Halt(1);
    end;
  end;
end.
