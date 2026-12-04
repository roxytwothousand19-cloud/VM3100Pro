unit uVmPageFx;

{$mode objfpc}{$H+}

{ De effectpagina: het algoritme van FX1 of FX2 kiezen en alle parameters van dat algoritme instellen.
  De parameters per algoritme komen uit uVmFxData (gegenereerd uit de MIDI Implementation); de pagina
  bouwt per algoritme de rijen op (een keuzebox, een aan/uit-knop of een knop) en leest en schrijft de
  ruwe bytes van het effectblok in het model (scope vsFx). Waarden van 2 bytes (frequenties, tijden)
  zijn twee bytes van 7 bit, mét teken: 00 00H = -8192. }

interface

uses
  Classes, SysUtils, Math, Forms, Controls, ExtCtrls, StdCtrls, Graphics,
  uVsrTheme, uVsrControl, uVsrKnob, uVsrButton, uVsrChoice, uVmParams, uVmModel, uVmLinks, uVmPage,
  uVmFxData;

type
  TFxRow = record
    P: Integer;              // index in FxParams
    Knob: TVsrKnob;
    Choice: TVsrChoice;
    Btn: TVsrButton;
    Lbl: TLabel;
  end;

  TVmPageFx = class(TVmPage)
  private
    FTabs: array[1..2] of TVsrButton;
    FAlgBox: TVsrChoice;
    FName: TLabel;
    FScroll: TScrollBox;
    FHost: TPanel;
    FFx: Integer;
    FAlgIndex: Integer;
    FRows: array of TFxRow;
    FBusy: Boolean;
    procedure TabChange(Sender: TObject);
    procedure AlgChange(Sender: TObject);
    procedure ModelChanged(Sender: TObject; AScope: TVmScope; APart, AOff, AValue: Integer; AFromUser: Boolean);
    procedure RowChange(Sender: TObject);
    function Format_(Sender: TObject; AValue: Integer): string;
    function AlgIndexOf(ANumber: Integer): Integer;
    function ReadValue(const P: TFxParam): Integer;
    procedure WriteValue(const P: TFxParam; AValue: Integer);
    procedure Rebuild;
    procedure RefreshAll;
    procedure RefreshName;
    function ValueString(const P: TFxParam; AValue: Integer): string;
  protected
    procedure Build; override;
  public
    procedure Activate; override;
  end;

implementation

{$R *.lfm}

var
  gFmt: TFormatSettings;

procedure TVmPageFx.Build;
var
  i: Integer;
begin
  FFx := 1;
  FAlgIndex := -1;
  for i := 1 to 2 do
  begin
    FTabs[i] := TVsrButton.Create(Self);
    with FTabs[i] do
    begin
      Parent := Self;
      SetBounds(8 + (i - 1) * 84, 8, 78, 28);
      Caption := 'EFFECT ' + IntToStr(i);
      Kind := vbTab;
      GroupIndex := 21;
      FontSize := 11;
      Tag := i;
      OnChange := @TabChange;
    end;
  end;
  FTabs[1].SetDownSilent(True);
  AddLabel(Self, 188, 8, 70, 'ALGORITHM', clVsrTextDim, 11, taRightJustify);
  FAlgBox := TVsrChoice.Create(Self);
  FAlgBox.Parent := Self;
  FAlgBox.SetBounds(264, 8, 280, 28);
  FAlgBox.FontSize := 11;
  FAlgBox.MaxRows := 12;
  for i := 0 to FX_ALG_COUNT - 1 do
    FAlgBox.AddItem(IntToStr(FxAlgNumber[i]) + '  ' + FxAlgName[i], i);
  FAlgBox.OnChange := @AlgChange;
  FName := AddLabel(Self, 560, 8, 300, '', clVsrAccent, 12, taLeftJustify);
  FName.Height := 28;
  FScroll := TScrollBox.Create(Self);
  FScroll.Parent := Self;
  FScroll.SetBounds(8, 46, Width - 16, Height - 54);
  FScroll.Anchors := [akLeft, akTop, akRight, akBottom];
  FScroll.BorderStyle := bsNone;
  FScroll.HorzScrollBar.Visible := False;
  FScroll.Color := clVsrBackground;
  Ctx.Model.AddListener(@ModelChanged);
end;

procedure TVmPageFx.Activate;
begin
  RefreshAll;
end;

function TVmPageFx.AlgIndexOf(ANumber: Integer): Integer;
var
  i: Integer;
begin
  for i := 0 to FX_ALG_COUNT - 1 do
    if FxAlgNumber[i] = ANumber then Exit(i);
  Result := -1;
end;

function TVmPageFx.ReadValue(const P: TFxParam): Integer;
var
  lA, lB: Integer;
begin
  if P.Wide then
  begin
    lA := Ctx.Model.Get(vsFx, FFx, P.Off);
    lB := Ctx.Model.Get(vsFx, FFx, P.Off + 1);
    Result := lA * 128 + lB;
    if P.Min < 0 then Dec(Result, 8192);
  end
  else
  begin
    Result := Ctx.Model.Get(vsFx, FFx, P.Off);
    if P.Signed and (Result >= 64) then Dec(Result, 128);
  end;
  Result := EnsureRange(Result, P.Min, P.Max);
end;

procedure TVmPageFx.WriteValue(const P: TFxParam; AValue: Integer);
var
  lU: Integer;
begin
  AValue := EnsureRange(AValue, P.Min, P.Max);
  if P.Wide then
  begin
    lU := AValue;
    if P.Min < 0 then Inc(lU, 8192);
    Ctx.Model.SetFromUser(vsFx, FFx, P.Off, lU div 128);
    Ctx.Model.SetFromUser(vsFx, FFx, P.Off + 1, lU mod 128);
  end
  else
  begin
    if P.Signed then AValue := (AValue + 128) and $7F;
    Ctx.Model.SetFromUser(vsFx, FFx, P.Off, AValue);
  end;
end;

function TVmPageFx.ValueString(const P: TFxParam; AValue: Integer): string;
var
  lD: Double;
  lSpan: Double;
begin
  if P.HasDisp and (P.Max > P.Min) then
  begin
    lSpan := P.DispMax - P.DispMin;
    lD := P.DispMin + (AValue - P.Min) * lSpan / (P.Max - P.Min);
    if Abs(lSpan) >= 100 then Result := FormatFloat('0', lD, gFmt)
    else Result := FormatFloat('0.0#', lD, gFmt);
  end
  else
    Result := IntToStr(AValue);
  Result := Result + P.UnitText;
end;

function TVmPageFx.Format_(Sender: TObject; AValue: Integer): string;
begin
  Result := ValueString(FxParams[(Sender as TVsrControl).Tag], AValue);
end;

procedure TVmPageFx.Rebuild;
var
  lN, lPerCol, i, lRow, lCol, lX, lY, lP, lCount, lWait: Integer;
  lGroup, lLastGroup, lText: string;
  lRowRec: TFxRow;
  lItems: TStringList;
  lIdx: array of Integer;
  lC: Integer;
begin
  FreeAndNil(FHost);
  SetLength(FRows, 0);
  if FAlgIndex < 0 then Exit;
  FHost := TPanel.Create(Self);
  FHost.Parent := FScroll;
  FHost.BevelOuter := bvNone;
  FHost.ParentColor := False;
  FHost.Color := clVsrBackground;
  FHost.SetBounds(0, 0, 1380, 100);
  // de parameters van dit algoritme
  SetLength(lIdx, 0);
  for i := 0 to FX_PARAM_COUNT - 1 do
    if FxParams[i].Alg = FxAlgNumber[FAlgIndex] then
    begin
      SetLength(lIdx, Length(lIdx) + 1);
      lIdx[High(lIdx)] := i;
    end;
  lN := Length(lIdx);
  // kolommen: vul per groep (de naam voor de dubbele punt) en begin een kolom niet midden in een groep
  lPerCol := Max(10, (lN + 2) div 3 + 2);
  lCol := 0; lRow := 0; lLastGroup := '#'; lY := 0; lWait := 0;
  for lC := 0 to lN - 1 do
  begin
    lP := lIdx[lC];
    lGroup := '';
    if Pos(':', FxParams[lP].Name) > 0 then lGroup := Copy(FxParams[lP].Name, 1, Pos(':', FxParams[lP].Name) - 1);
    if lGroup <> lLastGroup then
    begin
      if (lRow + 3 > lPerCol) and (lRow > 0) and (lCol < 2) then begin Inc(lCol); lRow := 0; end;
      lX := 4 + lCol * 460;
      lY := 6 + lRow * 24;
      AddLabel(FHost, lX, lY, 440, UpperCase(lGroup), clVsrAccent, 11, taLeftJustify);
      Inc(lRow);
      lLastGroup := lGroup;
    end
    else if (lRow >= lPerCol) and (lCol < 2) then
    begin
      Inc(lCol); lRow := 0;
    end;
    lX := 4 + lCol * 460;
    lY := 6 + lRow * 24;
    lText := FxParams[lP].Name;
    if Pos(':', lText) > 0 then lText := Trim(Copy(lText, Pos(':', lText) + 1, 99));
    FillChar(lRowRec, SizeOf(lRowRec), 0);
    lRowRec.P := lP;
    AddLabel(FHost, lX, lY, 200, lText, clVsrHandle, 11, taLeftJustify, False);
    if FxParams[lP].Choices <> '' then
    begin
      lRowRec.Choice := TVsrChoice.Create(Self);
      with lRowRec.Choice do
      begin
        Parent := FHost;
        SetBounds(lX + 206, lY, 170, 22);
        FontSize := 10;
        MaxRows := 12;
        Tag := Length(FRows);
        lItems := TStringList.Create;
        try
          lItems.Delimiter := '|';
          lItems.StrictDelimiter := True;
          lItems.DelimitedText := FxParams[lP].Choices;
          for i := 0 to lItems.Count - 1 do AddItem(lItems[i], FxParams[lP].Min + i);
        finally
          lItems.Free;
        end;
        OnChange := @RowChange;
      end;
    end
    else if (FxParams[lP].Max - FxParams[lP].Min = 1) and not FxParams[lP].Wide then
    begin
      lRowRec.Btn := TVsrButton.Create(Self);
      with lRowRec.Btn do
      begin
        Parent := FHost;
        SetBounds(lX + 206, lY, 60, 22);
        Caption := 'ON';
        FontSize := 10;
        Tag := Length(FRows);
        OnChange := @RowChange;
      end;
    end
    else
    begin
      lRowRec.Knob := TVsrKnob.Create(Self);
      with lRowRec.Knob do
      begin
        Parent := FHost;
        SetBounds(lX + 206, lY - 1, 24, 24);
        Bipolar := FxParams[lP].Min < 0;
        SetRange(FxParams[lP].Min, FxParams[lP].Max, Math.Max(FxParams[lP].Min, Math.Min(0, FxParams[lP].Max)));
        Tag := lP;
        OnFormat := @Format_;
        OnChange := @RowChange;
      end;
      lRowRec.Lbl := AddLabel(FHost, lX + 236, lY, 110, '', clVsrAccent, 11, taLeftJustify);
    end;
    SetLength(FRows, Length(FRows) + 1);
    FRows[High(FRows)] := lRowRec;
    // de Tag van de knop is de parameter, die van keuzebox en knop de rij: zet de rij ook voor de knop
    if lRowRec.Knob <> nil then lRowRec.Knob.Tag := lP;
    Inc(lRow);
    lWait := Max(lWait, lRow);
  end;
  FHost.Height := 6 + (lWait + 1) * 24;
  RefreshAll;
end;

procedure TVmPageFx.RefreshName;
var
  i, c: Integer;
  s: string;
begin
  s := '';
  for i := 0 to 9 do
  begin
    c := Ctx.Model.Get(vsFx, FFx, i);
    if (c < 32) or (c > 126) then c := 32;
    s := s + Chr(c);
  end;
  FName.Caption := 'patch: ' + Trim(s);
end;

procedure TVmPageFx.RefreshAll;
var
  lNumber, lIdx, i, lV: Integer;
begin
  if FBusy or (FAlgBox = nil) then Exit;
  FBusy := True;
  try
    RefreshName;
    lNumber := Ctx.Model.Get(vsFx, FFx, fxAlgorithm);
    lIdx := AlgIndexOf(lNumber);
    if lIdx < 0 then lIdx := 0;
    if lIdx <> FAlgIndex then
    begin
      FAlgIndex := lIdx;
      FAlgBox.SelectTagSilent(lIdx);
      FBusy := False;
      Rebuild;      // roept RefreshAll opnieuw aan
      Exit;
    end;
    FAlgBox.SelectTagSilent(lIdx);
    for i := 0 to High(FRows) do
    begin
      lV := ReadValue(FxParams[FRows[i].P]);
      if FRows[i].Knob <> nil then
      begin
        FRows[i].Knob.SetValueSilent(lV);
        FRows[i].Lbl.Caption := ValueString(FxParams[FRows[i].P], lV);
      end
      else if FRows[i].Choice <> nil then
        FRows[i].Choice.SelectTagSilent(lV)
      else if FRows[i].Btn <> nil then
        FRows[i].Btn.SetDownSilent(lV <> FxParams[FRows[i].P].Min);
    end;
  finally
    FBusy := False;
  end;
end;

procedure TVmPageFx.RowChange(Sender: TObject);
var
  lP, lV: Integer;
begin
  if FBusy then Exit;
  if Sender is TVsrKnob then
  begin
    lP := TVsrKnob(Sender).Tag;
    lV := TVsrKnob(Sender).Value;
  end
  else if Sender is TVsrChoice then
  begin
    lP := FRows[TVsrChoice(Sender).Tag].P;
    lV := TVsrChoice(Sender).Tags[TVsrChoice(Sender).ItemIndex];
  end
  else
  begin
    lP := FRows[TVsrButton(Sender).Tag].P;
    lV := FxParams[lP].Min + Ord(TVsrButton(Sender).Down);
  end;
  WriteValue(FxParams[lP], lV);
end;

procedure TVmPageFx.AlgChange(Sender: TObject);
begin
  if FBusy or (FAlgBox.ItemIndex < 0) then Exit;
  // een ander algoritme: de parameters van het effectblok vervallen, het apparaat zet ze zelf op standaard
  Ctx.Model.SetFromUser(vsFx, FFx, fxAlgorithm, FxAlgNumber[FAlgBox.Tags[FAlgBox.ItemIndex]]);
end;

procedure TVmPageFx.TabChange(Sender: TObject);
begin
  if not TVsrButton(Sender).Down then Exit;
  FFx := TVsrButton(Sender).Tag;
  FAlgIndex := -1;
  RefreshAll;
end;

procedure TVmPageFx.ModelChanged(Sender: TObject; AScope: TVmScope; APart, AOff, AValue: Integer;
  AFromUser: Boolean);
begin
  if (AScope = vsFx) and (APart = FFx) and Visible and not FBusy then
    RefreshAll;
end;

initialization
  gFmt := DefaultFormatSettings;
  gFmt.DecimalSeparator := '.';

end.
