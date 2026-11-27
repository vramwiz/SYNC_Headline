unit Headline_FontForm;

// Copyright (c) 2026 VRAMの魔術師
// SPDX-License-Identifier: GPL-3.0-only
// フォント一覧と試し書きだけを提供する。確定したときだけフォント名を返す。

interface

// Typeface は現在のフォント名を受け取り、確定時のみ選択結果に更新する。
function SelectHeadlineFont(var Typeface: string): Boolean;

implementation

uses Winapi.Windows, System.Classes, System.SysUtils, Vcl.Forms, Vcl.Controls,
  Vcl.StdCtrls, Vcl.ExtCtrls, Vcl.Graphics, Headline_Typography;

type
  THeadlineFontForm = class(TForm)
  private
    FList: TListBox;
    FPreview: TLabel;
    FOK: TButton;
    procedure UpdatePreview(Sender: TObject);
    procedure AcceptSelection(Sender: TObject);
  public
    constructor CreatePicker(const Typeface: string);
  end;

constructor THeadlineFontForm.CreatePicker(const Typeface: string);
var
  L: TLabel;
  CancelButton: TButton;
  PreviewPanel: TPanel;
  Index: Integer;
begin
  inherited CreateNew(nil);
  Caption := 'ヘッドライン演出 — フォント選択';
  BorderStyle := bsDialog;
  Position := poScreenCenter;
  Font.Name := 'Yu Gothic UI';
  Font.Size := 10;
  ClientWidth := 552;
  ClientHeight := 436;

  L := TLabel.Create(Self);
  L.Parent := Self;
  L.Caption := 'フォント(&F)';
  L.SetBounds(16, 14, 520, 20);

  FList := TListBox.Create(Self);
  FList.Parent := Self;
  FList.SetBounds(16, 38, 520, 251);
  FList.Sorted := True;
  L.FocusControl := FList;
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

  L := TLabel.Create(Self);
  L.Parent := Self;
  L.Caption := 'プレビュー';
  L.SetBounds(16, 303, 520, 18);

  PreviewPanel := TPanel.Create(Self);
  PreviewPanel.Parent := Self;
  PreviewPanel.SetBounds(16, 324, 520, 57);
  PreviewPanel.BevelOuter := bvNone;
  PreviewPanel.ParentBackground := False;
  PreviewPanel.Color := clBlack;

  FPreview := TLabel.Create(Self);
  FPreview.Parent := PreviewPanel;
  FPreview.Align := alClient;
  FPreview.Alignment := taCenter;
  FPreview.Layout := tlCenter;
  FPreview.Caption := '謎の事件が発生　Aa 123';
  FPreview.Font.Size := 22;
  FPreview.Font.Style := [fsBold];
  FPreview.Font.Color := clWhite;
  FPreview.Transparent := True;

  FOK := TButton.Create(Self);
  FOK.Parent := Self;
  FOK.SetBounds(322, 393, 101, 30);
  FOK.Caption := 'OK';
  FOK.Default := True;
  FOK.OnClick := AcceptSelection;

  CancelButton := TButton.Create(Self);
  CancelButton.Parent := Self;
  CancelButton.SetBounds(433, 393, 103, 30);
  CancelButton.Caption := 'キャンセル';
  CancelButton.Cancel := True;
  CancelButton.ModalResult := mrCancel;

  ActiveControl := FList;
  UpdatePreview(nil);
end;

procedure THeadlineFontForm.UpdatePreview(Sender: TObject);
begin
  FOK.Enabled := FList.ItemIndex >= 0;
  if FOK.Enabled then FPreview.Font.Name := FList.Items[FList.ItemIndex];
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
