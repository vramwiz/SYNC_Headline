unit Headline_Parameters;

// Copyright (c) 2026 VRAMの魔術師
// SPDX-License-Identifier: GPL-3.0-only
// AviUtl2 の標準項目を登録する。フォント名はオブジェクトの隠し文字列に保存する。

interface

uses Headline_State;

// 呼出時点の項目を複製する。設定ポインターの所有権はホストにある。
function ReadHeadlineSettings: THeadlineSettings;
procedure RegisterHeadlineParameters;

implementation

uses System.SysUtils, System.Math, Winapi.Windows, AviUtl2FilterTypes,
  PluginFilterTable, Headline_FontForm;

const
  FONT_NAME_ITEM = 'フォント名';
  PRESS_VIEW_NAMES: array[TPrintingPressView] of PWideChar = (
    '全景', 'ローラー接写', '真上', '排紙側');
  STYLE_NAMES: array[THeadlineDecoration] of PWideChar = ('なし', '四角枠', '四角形の塗りつぶし');
  ENTER_NAMES: array[THeadlineMotion] of PWideChar = ('即時表示', 'フェードイン',
    '高速回転から急停止', '拡大しながら登場', '縮小しながら登場', 'スライドイン');
  EXIT_NAMES: array[THeadlineMotion] of PWideChar = ('即時消去', 'フェードアウト',
    '高速回転しながら消失', '拡大しながら消失', '縮小しながら消失', 'スライドアウト');

var
  MemoItem: TFILTER_ITEM_TEXT;
  ShowPress, ShowHeadline: TFILTER_ITEM_CHECK;
  PressColor, InkColor, DecorationColor: TFILTER_ITEM_COLOR;
  Heads, Press, TypeStyle, Motion, Timing: TFILTER_ITEM_GROUP;
  GroupEnds: array[0..4] of TFILTER_ITEM_GROUP;
  FontName: TFILTER_ITEM_STRING;
  FontButton: TFILTER_ITEM_BUTTON;
  HideFont: TFILTER_ITEM_HIDE_RULE;
  PressView, Direction, Decoration, Entrance, Leaving: TFILTER_ITEM_SELECT;
  PressViewOptions: array[0..Ord(High(TPrintingPressView))+1] of TFILTER_ITEM_SELECT_ITEM;
  DirectionOptions: array[0..2] of TFILTER_ITEM_SELECT_ITEM;
  StyleOptions: array[0..3] of TFILTER_ITEM_SELECT_ITEM;
  EnterOptions, ExitOptions: array[0..6] of TFILTER_ITEM_SELECT_ITEM;
  FontSize, Spacing, StartTime, EnterTime, HoldTime, ExitTime: TFILTER_ITEM_TRACK;

function ReadColor(const Item: TFILTER_ITEM_COLOR): COLORREF;
begin
  Result := RGB(Item.R, Item.G, Item.B);
end;

function ReadHeadlineSettings: THeadlineSettings;
begin
  Result := Default(THeadlineSettings);
  Result.ShowPress := ShowPress.Value <> 0;
  Result.ShowHeadline := ShowHeadline.Value <> 0;
  Result.PressView := pvWide;
  if InRange(PressView.Value, Ord(Low(TPrintingPressView)), Ord(High(TPrintingPressView))) then
    Result.PressView := TPrintingPressView(PressView.Value);
  Result.PressColor := ReadColor(PressColor);
  if MemoItem.Value <> nil then Result.Memo := MemoItem.Value;
  Result.Style.Typeface := DEFAULT_HEADLINE_FONT;
  if (FontName.Value <> nil) and (FontName.Value^ <> #0) then
    Result.Style.Typeface := FontName.Value;
  Result.Style.Size := SafeValue(FontSize.Value, 136, 8, 640);
  Result.Style.Spacing := SafeValue(Spacing.Value, 1, 0, 96);
  Result.Style.Vertical := Direction.Value = 1;
  Result.Style.Ink := ReadColor(InkColor);
  Result.Style.DecorationColor := ReadColor(DecorationColor);
  Result.Style.Decoration := THeadlineDecoration(EnsureRange(Decoration.Value, 0,
    Ord(High(THeadlineDecoration))));
  Result.Timing.Delay := SafeValue(StartTime.Value, 0, 0, 300);
  Result.Timing.EnterSeconds := SafeValue(EnterTime.Value, 0.62, 0, 300);
  Result.Timing.HoldSeconds := SafeValue(HoldTime.Value, 1.33, 0, 300);
  Result.Timing.ExitSeconds := SafeValue(ExitTime.Value, 0.35, 0, 300);
  Result.Timing.EnterMotion := THeadlineMotion(EnsureRange(Entrance.Value, 0,
    Ord(High(THeadlineMotion))));
  Result.Timing.ExitMotion := THeadlineMotion(EnsureRange(Leaving.Value, 0,
    Ord(High(THeadlineMotion))));
end;

procedure ChooseFont(Edit: PEDIT_SECTION; Obj: OBJECT_HANDLE; Effect, Item: PWideChar); cdecl;
var
  Typeface, Original, EffectName: string;
  Saved: PAnsiChar;
  Encoded: UTF8String;
begin
  if (Edit = nil) or (Obj = nil) or (Effect = nil) or
    not Assigned(Edit^.GetObjectItemValue) or not Assigned(Edit^.SetObjectItemValue) then Exit;
  try
    // モーダル表示の前にホストから借りた文字列を複製する。確定時だけ対象オブジェクトへ保存する。
    EffectName := Effect;
    Saved := Edit^.GetObjectItemValue(Obj, PWideChar(EffectName), FONT_NAME_ITEM);
    if (Saved = nil) or (Saved^ = #0) then Original := DEFAULT_HEADLINE_FONT
    else Original := UTF8ToString(Saved);
    Typeface := Original;
    if not SelectHeadlineFont(Typeface) or (Typeface = Original) then Exit;
    Encoded := UTF8String(Typeface);
    if not Edit^.SetObjectItemValue(Obj, PWideChar(EffectName), FONT_NAME_ITEM, PAnsiChar(Encoded)) then
      MessageBoxW(GetActiveWindow, '選択したフォントをオブジェクトに保存できませんでした。',
        'ヘッドライン演出', MB_OK or MB_ICONWARNING);
  except
    on E: Exception do OutputDebugStringW(PWideChar('SYNC_Headline font: ' + E.Message));
  end;
end;

procedure RegisterHeadlineParameters;
begin
  AddGroup(Heads, '見出し', 1);
  AddCheck(ShowHeadline, '見出しを表示', 1);
  AddText(MemoItem, '見出し（1行につき1件）', DEFAULT_HEADLINE_TEXT);
  AddGroup(GroupEnds[0], '', 0);

  AddGroup(Press, '輪転機', 1);
  AddCheck(ShowPress, '輪転機を表示', 1);
  for var View := Low(TPrintingPressView) to High(TPrintingPressView) do
  begin
    PressViewOptions[Ord(View)].Name := PRESS_VIEW_NAMES[View];
    PressViewOptions[Ord(View)].Value := Ord(View);
  end;
  AddSelect(PressView, '輪転機の種類', Ord(pvWide), @PressViewOptions[0]);
  AddColor(PressColor, 'フレーム色', 55, 49, 45);
  AddGroup(GroupEnds[1], '', 0);

  AddGroup(TypeStyle, '文字・装飾', 0);
  DirectionOptions[0].Name := '横書き';
  DirectionOptions[1].Name := '縦書き';
  DirectionOptions[1].Value := 1;
  AddSelect(Direction, '文字方向', 0, @DirectionOptions[0]);
  AddButton(FontButton, 'フォント選択', ChooseFont);
  AddString(FontName, FONT_NAME_ITEM, DEFAULT_HEADLINE_FONT);
  AddAlwaysHideRule(HideFont, FONT_NAME_ITEM);
  AddTrack(FontSize, '文字サイズ', 136, 8, 640, 1);
  AddTrack(Spacing, '文字間隔', 1, 0, 96, 0.1);
  AddColor(InkColor, '文字色', 255, 255, 255);
  for var Style := Low(THeadlineDecoration) to High(THeadlineDecoration) do
  begin
    StyleOptions[Ord(Style)].Name := STYLE_NAMES[Style];
    StyleOptions[Ord(Style)].Value := Ord(Style);
  end;
  AddSelect(Decoration, '装飾', Ord(hdFill), @StyleOptions[0]);
  AddColor(DecorationColor, '装飾色', 0, 0, 0);
  AddGroup(GroupEnds[2], '', 0);

  AddGroup(Motion, '登場・退場', 0);
  for var Kind := Low(THeadlineMotion) to High(THeadlineMotion) do
  begin
    EnterOptions[Ord(Kind)].Name := ENTER_NAMES[Kind];
    EnterOptions[Ord(Kind)].Value := Ord(Kind);
    ExitOptions[Ord(Kind)].Name := EXIT_NAMES[Kind];
    ExitOptions[Ord(Kind)].Value := Ord(Kind);
  end;
  AddSelect(Entrance, '登場演出', Ord(hmSpin), @EnterOptions[0]);
  AddSelect(Leaving, '退場演出', Ord(hmFade), @ExitOptions[0]);
  AddGroup(GroupEnds[3], '', 0);

  AddGroup(Timing, '時間（秒）', 0);
  AddTrack(StartTime, '演出開始まで', 0, 0, 300, 0.01);
  AddTrack(EnterTime, '登場演出時間', 0.62, 0, 300, 0.01);
  AddTrack(HoldTime, '見出し静止時間', 1.33, 0, 300, 0.01);
  AddTrack(ExitTime, '退場演出時間', 0.35, 0, 300, 0.01);
  AddGroup(GroupEnds[4], '', 0);
end;

end.
