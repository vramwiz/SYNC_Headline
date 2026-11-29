unit Headline_FontForm;

// Copyright (c) 2026 VRAMの魔術師
// SPDX-License-Identifier: GPL-3.0-only
// フォント一覧と試し書きを現在の DPI に合わせて表示し、確定時だけフォント名を返す。

interface

// Typeface は現在のフォント名を受け取り、確定時のみ選択結果に更新する。
function SelectHeadlineFont(var Typeface: string): Boolean;

implementation

uses Winapi.Windows, Winapi.Messages, Winapi.Dwmapi, Winapi.UxTheme, System.Classes,
  System.Math, System.Types, Vcl.Forms, Vcl.Controls, Vcl.StdCtrls, Vcl.ExtCtrls,
  Vcl.Graphics, Headline_Typography;

const
  FORM_COLOR = TColor($00242220);
  SURFACE_COLOR = TColor($001C1A18);
  BORDER_COLOR = TColor($0049433D);
  TEXT_COLOR = TColor($00F3F0ED);
  MUTED_TEXT_COLOR = TColor($00BDB6AD);
  ACCENT_COLOR = TColor($00965A31);
  ACCENT_BORDER = TColor($00E3A873);
  PREVIEW_TEXT = '謎の事件が発生　Aa 123';

type
  TFontList = class(TListBox)
  protected
    procedure CreateParams(var Params: TCreateParams); override;
    procedure CreateWnd; override;
  end;

  TPickerButton = class(TButton)
  private
    FDefaulted: Boolean;
    procedure CNDrawItem(var Message: TWMDrawItem); message CN_DRAWITEM;
  protected
    procedure CreateParams(var Params: TCreateParams); override;
    procedure SetButtonStyle(ADefault: Boolean); override;
  end;

  THeadlineFontForm = class(TForm)
  private
    FListLabel, FPreviewLabel: TLabel;
    FList: TFontList;
    FPreview: TPaintBox;
    FOK, FCancel: TPickerButton;
    function DpiPixels(Value: Integer): Integer;
    procedure LayoutPicker;
    procedure FitToWorkArea(const WorkArea: TRect; Center: Boolean);
    procedure DrawFontItem(Control: TWinControl; Index: Integer; Rect: TRect;
      State: TOwnerDrawState);
    procedure PaintPreview(Sender: TObject);
    procedure UpdatePreview(Sender: TObject);
    procedure AcceptSelection(Sender: TObject);
  protected
    procedure CreateWnd; override;
    procedure Resize; override;
    procedure DoAfterMonitorDpiChanged(OldDPI, NewDPI: Integer); override;
  public
    constructor CreatePicker(const Typeface: string);
  end;

procedure TFontList.CreateParams(var Params: TCreateParams);
begin
  inherited;
  Params.Style := Params.Style and not WS_HSCROLL;
end;

procedure TFontList.CreateWnd;
begin
  inherited;
  SetWindowTheme(Handle, 'DarkMode_Explorer', nil);
end;

procedure TPickerButton.CreateParams(var Params: TCreateParams);
begin
  inherited;
  Params.Style := (Params.Style and not $F) or BS_OWNERDRAW;
end;

procedure TPickerButton.SetButtonStyle(ADefault: Boolean);
begin
  // VCL の Enter キー処理を使い、ボタンの描画方式だけを維持する。
  FDefaulted := ADefault;
  Invalidate;
end;

procedure TPickerButton.CNDrawItem(var Message: TWMDrawItem);
var
  Surface: TCanvas;
  Item: PDrawItemStruct;
  Bounds: TRect;
begin
  Item := Message.DrawItemStruct;
  Bounds := Item^.rcItem;
  Surface := TCanvas.Create;
  try
    Surface.Handle := Item^.hDC;
    Surface.Brush.Color := $003A3631;
    Surface.Pen.Color := BORDER_COLOR;
    Surface.Font.Assign(Font);
    Surface.Font.Color := TEXT_COLOR;
    if Default then Surface.Brush.Color := ACCENT_COLOR;
    if (Item^.itemState and ODS_SELECTED) <> 0 then Surface.Brush.Color := SURFACE_COLOR;
    if not Enabled then
    begin
      Surface.Brush.Color := FORM_COLOR;
      Surface.Font.Color := MUTED_TEXT_COLOR;
    end
    else if FDefaulted or ((Item^.itemState and ODS_FOCUS) <> 0) then
      Surface.Pen.Color := ACCENT_BORDER;
    Surface.Rectangle(Bounds);
    Surface.Brush.Style := bsClear;
    DrawText(Surface.Handle, PChar(Caption), -1, Bounds,
      DT_CENTER or DT_VCENTER or DT_SINGLELINE or DT_END_ELLIPSIS);
  finally
    Surface.Handle := 0;
    Surface.Free;
  end;
  Message.Result := 1;
end;

constructor THeadlineFontForm.CreatePicker(const Typeface: string);
var
  OwnerWindow: HWND;
  WorkArea: TRect;
  Index: Integer;
begin
  inherited CreateNew(nil);
  Caption := 'ヘッドライン演出 — フォント選択';
  BorderStyle := bsDialog;
  BorderIcons := [biSystemMenu];
  Position := poDesigned;
  Scaled := True;
  Color := FORM_COLOR;
  DoubleBuffered := True;

  // DLL では VCL のメインフォームがないため、ホストウィンドウのモニターを使う。
  OwnerWindow := GetActiveWindow;
  WorkArea := Screen.MonitorFromWindow(OwnerWindow, mdPrimary).WorkAreaRect;
  SetBounds(WorkArea.Left + WorkArea.Width div 2, WorkArea.Top + WorkArea.Height div 2, 1, 1);
  if OwnerWindow <> 0 then RecreateAsPopup(OwnerWindow);
  HandleNeeded;
  ScaleForPPI(CurrentPPI);
  Font.Name := 'Yu Gothic UI';
  Font.PixelsPerInch := PixelsPerInch;
  Font.Size := 10;
  Font.Color := TEXT_COLOR;
  FitToWorkArea(WorkArea, True);

  FListLabel := TLabel.Create(Self);
  FListLabel.Parent := Self;
  FListLabel.AutoSize := False;
  FListLabel.Caption := 'フォント(&F)';

  FList := TFontList.Create(Self);
  FList.Parent := Self;
  FList.BorderStyle := bsNone;
  FList.Color := SURFACE_COLOR;
  FList.Style := lbOwnerDrawFixed;
  FList.Sorted := True;
  FList.OnDrawItem := DrawFontItem;
  FListLabel.FocusControl := FList;
  FList.Items.BeginUpdate;
  try
    for var I := 0 to Screen.Fonts.Count-1 do
      if (Screen.Fonts[I] <> '') and (Screen.Fonts[I][1] <> '@') and
        (Screen.Fonts[I] <> 'Default') then
        FList.Items.Add(Screen.Fonts[I]);
  finally
    FList.Items.EndUpdate;
  end;
  Index := FList.Items.IndexOf(ResolveHeadlineTypeface(Typeface));
  if (Index < 0) and (FList.Count > 0) then Index := 0;
  FList.ItemIndex := Index;
  FList.OnClick := UpdatePreview;
  FList.OnDblClick := AcceptSelection;

  FPreviewLabel := TLabel.Create(Self);
  FPreviewLabel.Parent := Self;
  FPreviewLabel.AutoSize := False;
  FPreviewLabel.Caption := 'プレビュー';

  FPreview := TPaintBox.Create(Self);
  FPreview.Parent := Self;
  FPreview.OnPaint := PaintPreview;

  FOK := TPickerButton.Create(Self);
  FOK.Parent := Self;
  FOK.Caption := 'OK';
  FOK.Default := True;
  FOK.OnClick := AcceptSelection;

  FCancel := TPickerButton.Create(Self);
  FCancel.Parent := Self;
  FCancel.Caption := 'キャンセル';
  FCancel.Cancel := True;
  FCancel.ModalResult := mrCancel;

  LayoutPicker;
  if Index >= 0 then FList.TopIndex := Max(0, Index-(FList.ClientHeight div FList.ItemHeight) div 2);
  ActiveControl := FList;
  UpdatePreview(nil);
end;

procedure THeadlineFontForm.CreateWnd;
var
  CaptionColor, CaptionText: COLORREF;
begin
  inherited;
  EnableImmersiveDarkMode(True);
  CaptionColor := ColorToRGB(FORM_COLOR);
  CaptionText := ColorToRGB(TEXT_COLOR);
  DwmSetWindowAttribute(Handle, DWMWA_CAPTION_COLOR, @CaptionColor, SizeOf(CaptionColor));
  DwmSetWindowAttribute(Handle, DWMWA_TEXT_COLOR, @CaptionText, SizeOf(CaptionText));
end;

function THeadlineFontForm.DpiPixels(Value: Integer): Integer;
begin
  Result := MulDiv(Value, PixelsPerInch, USER_DEFAULT_SCREEN_DPI);
end;

procedure THeadlineFontForm.FitToWorkArea(const WorkArea: TRect; Center: Boolean);
var
  NewWidth, NewHeight, X, Y: Integer;
begin
  NewWidth := Min(DpiPixels(500), WorkArea.Width - (Width - ClientWidth));
  NewHeight := Min(DpiPixels(412), WorkArea.Height - (Height - ClientHeight));
  ClientWidth := Max(1, NewWidth);
  ClientHeight := Max(1, NewHeight);
  if Center then
  begin
    X := WorkArea.Left + (WorkArea.Width - Width) div 2;
    Y := WorkArea.Top + (WorkArea.Height - Height) div 2;
  end
  else
  begin
    X := EnsureRange(Left, WorkArea.Left, Max(WorkArea.Left, WorkArea.Right-Width));
    Y := EnsureRange(Top, WorkArea.Top, Max(WorkArea.Top, WorkArea.Bottom-Height));
  end;
  SetBounds(X, Y, Width, Height);
end;

procedure THeadlineFontForm.LayoutPicker;
var
  Margin, Gap, LabelHeight, ContentWidth, ButtonWidth, ButtonHeight, ButtonTop,
  PreviewHeight, PreviewTop, PreviewLabelTop, ListTop: Integer;
begin
  Canvas.Font.Assign(Font);
  Margin := DpiPixels(16);
  Gap := DpiPixels(8);
  LabelHeight := Canvas.TextHeight('Aa あ') + DpiPixels(3);
  ContentWidth := Max(1, ClientWidth - 2*Margin);
  ButtonWidth := Min(DpiPixels(112), Max(1, (ContentWidth - Gap) div 2));
  ButtonHeight := Max(DpiPixels(34), LabelHeight + Gap);
  ButtonTop := ClientHeight - Margin - ButtonHeight;
  PreviewHeight := Min(DpiPixels(72), Max(LabelHeight + Gap, ClientHeight div 5));
  PreviewTop := ButtonTop - Gap - PreviewHeight;
  PreviewLabelTop := PreviewTop - DpiPixels(4) - LabelHeight;
  ListTop := Margin + LabelHeight + DpiPixels(4);

  FListLabel.SetBounds(Margin, Margin, ContentWidth, LabelHeight);
  FList.SetBounds(Margin, ListTop, ContentWidth, Max(1, PreviewLabelTop - Gap - ListTop));
  FList.ItemHeight := LabelHeight + DpiPixels(4);
  FPreviewLabel.SetBounds(Margin, PreviewLabelTop, ContentWidth, LabelHeight);
  FPreview.SetBounds(Margin, PreviewTop, ContentWidth, PreviewHeight);
  FCancel.SetBounds(ClientWidth - Margin - ButtonWidth, ButtonTop, ButtonWidth, ButtonHeight);
  FOK.SetBounds(FCancel.Left - Gap - ButtonWidth, ButtonTop, ButtonWidth, ButtonHeight);
  FPreview.Invalidate;
end;

procedure THeadlineFontForm.Resize;
begin
  inherited;
  if Assigned(FCancel) and not (csDestroying in ComponentState) then LayoutPicker;
end;

procedure THeadlineFontForm.DoAfterMonitorDpiChanged(OldDPI, NewDPI: Integer);
begin
  inherited;
  if Assigned(FCancel) then
  begin
    FitToWorkArea(Monitor.WorkAreaRect, False);
    LayoutPicker;
  end;
end;

procedure THeadlineFontForm.DrawFontItem(Control: TWinControl; Index: Integer; Rect: TRect;
  State: TOwnerDrawState);
var
  Surface: TCanvas;
begin
  Surface := FList.Canvas;
  Surface.Brush.Color := SURFACE_COLOR;
  Surface.Font.Color := TEXT_COLOR;
  if odSelected in State then Surface.Brush.Color := ACCENT_COLOR;
  Surface.FillRect(Rect);
  if Index < 0 then Exit;
  InflateRect(Rect, -DpiPixels(8), 0);
  Surface.Brush.Style := bsClear;
  DrawText(Surface.Handle, PChar(FList.Items[Index]), -1, Rect,
    DT_LEFT or DT_VCENTER or DT_SINGLELINE or DT_END_ELLIPSIS or DT_NOPREFIX);
  Surface.Brush.Style := bsSolid;
end;

procedure THeadlineFontForm.PaintPreview(Sender: TObject);
var
  Surface: TCanvas;
  Bounds: TRect;
  TextSize: TSize;
  TextHeight: Integer;
begin
  Surface := FPreview.Canvas;
  Bounds := FPreview.ClientRect;
  Surface.Brush.Style := bsSolid;
  Surface.Brush.Color := SURFACE_COLOR;
  Surface.Pen.Color := BORDER_COLOR;
  Surface.Rectangle(Bounds);
  if FList.ItemIndex < 0 then Exit;

  InflateRect(Bounds, -DpiPixels(10), -DpiPixels(5));
  if (Bounds.Width <= 0) or (Bounds.Height <= 0) then Exit;
  Surface.Font.Assign(Font);
  Surface.Font.Name := FList.Items[FList.ItemIndex];
  Surface.Font.Style := [fsBold];
  Surface.Font.Color := TEXT_COLOR;
  TextHeight := Min(DpiPixels(30), Bounds.Height);
  repeat
    Surface.Font.Height := -TextHeight;
    TextSize := Surface.TextExtent(PREVIEW_TEXT);
    if (TextSize.cx <= Bounds.Width) and (TextSize.cy <= Bounds.Height) then Break;
    Dec(TextHeight);
  until TextHeight = 0;
  if TextHeight = 0 then Exit;
  Surface.Brush.Style := bsClear;
  DrawText(Surface.Handle, PREVIEW_TEXT, -1, Bounds,
    DT_CENTER or DT_VCENTER or DT_SINGLELINE or DT_NOPREFIX);
end;

procedure THeadlineFontForm.UpdatePreview(Sender: TObject);
begin
  FOK.Enabled := FList.ItemIndex >= 0;
  FPreview.Invalidate;
end;

procedure THeadlineFontForm.AcceptSelection(Sender: TObject);
begin
  if FList.ItemIndex >= 0 then ModalResult := mrOk;
end;

function SelectHeadlineFont(var Typeface: string): Boolean;
var
  Form: THeadlineFontForm;
begin
  Form := THeadlineFontForm.CreatePicker(Typeface);
  try
    Result := Form.ShowModal = mrOk;
    if Result then Typeface := Form.FList.Items[Form.FList.ItemIndex];
  finally
    Form.Free;
  end;
end;

end.
