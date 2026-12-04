unit uVmPageRouting;

{$mode objfpc}{$H+}

{ De pagina "routing", waar het om draait. Links een matrix van de 20 kanalen tegen de bestemmingen: de
  vier buspaartjes, FX1, FX2 en (bij bus 1/2 als SEND M) AUX 1 en AUX 2, met per kanaal de ingang.
  Rechts de uitgangen: Track Out 1-8, Digital Out A en B, de bronnen van master en monitor, de FX-returns
  en daaronder het overzicht in woorden van wat waarheen gaat.

  Bediening van de matrix
    klik op een cel         verbinding aan of uit (bij een send: Off > Pre > Pst; rechtsklik = Off);
    klik op een kolomkop    het bustype wisselen (BUS, SEND S, SEND M); een BUS-kolom werkt met de assign
                            van het kanaal, een SEND-kolom met de send (zie uVmRouting);
    rechtsklik op een kop   de hele kolom aan, of uit als er al iets aan staat;
    klik op een rijkop      kies dit kanaal (voor de EQ-pagina).
  De rij en kolom onder de muis lichten op en onderin staat wat je aanwijst. }

interface

uses
  Classes, SysUtils, Controls, Graphics, ExtCtrls, StdCtrls, uVsrTheme, uVsrKnob, uVsrButton, uVsrChoice,
  uVsrMatrix, uVmParams, uVmModel, uVmRouting, uVmText, uVmLinks, uVmPage;

type
  TVmPageRouting = class(TVmPage)
  private
    FMatrix: TVsrMatrix;
    FFx: TVsrMatrix;
    FReport: TMemo;
    FInputs: array[1..VM_CHANNELS] of TVsrChoice;
    procedure BuildMatrix;
    procedure BuildOutputs;
    procedure ModelChanged(Sender: TObject; AScope: TVmScope; APart, AOff, AValue: Integer;
      AFromUser: Boolean);
    procedure RefreshHeaders;
    procedure RefreshReport;
    function MatrixCell(Sender: TObject; ARow, ACol: Integer): Integer;
    procedure MatrixClick(Sender: TObject; ARow, ACol: Integer; AButton: TMouseButton);
    procedure MatrixColClick(Sender: TObject; AIndex: Integer; AButton: TMouseButton);
    procedure MatrixRowClick(Sender: TObject; AIndex: Integer; AButton: TMouseButton);
    procedure MatrixHover(Sender: TObject; ARow, ACol: Integer);
    function FxCell(Sender: TObject; ARow, ACol: Integer): Integer;
    procedure FxClick(Sender: TObject; ARow, ACol: Integer; AButton: TMouseButton);
    procedure SelectionChanged(Sender: TObject);
    function ColOffset(ACol: Integer): Integer;
    function ColIsBus(ACol: Integer): Boolean;
  protected
    procedure Build; override;
  end;

implementation

{$R *.lfm}

const
  // kolommen van de matrix: 0..3 bussen, 4..5 FX, 6..7 AUX
  cColFx1 = 4;
  cColFx2 = 5;
  cColAux1 = 6;
  cColAux2 = 7;
  cColCount = 8;
  FxColName: array[0..4] of string = ('MIX', 'BUS 1/2', 'BUS 3/4', 'BUS 5/6', 'BUS 7/8');
  Fx1RetOff: array[0..4] of Byte = (cmFx1RetMix, cmFx1Ret12, cmFx1Ret34, cmFx1Ret56, cmFx1Ret78);
  Fx2RetOff: array[0..4] of Byte = (cmFx2RetMix, cmFx2Ret12, cmFx2Ret34, cmFx2Ret56, cmFx2Ret78);

procedure TVmPageRouting.Build;
begin
  BuildMatrix;
  BuildOutputs;
  Ctx.Model.AddListener(@ModelChanged);
  Ctx.OnSelect := @SelectionChanged;
  RefreshHeaders;
  RefreshReport;
  SelectionChanged(nil);
end;

function TVmPageRouting.ColIsBus(ACol: Integer): Boolean;
begin
  Result := ACol <= 3;
end;

{ De offset van de parameter van kolom ACol voor een kanaal (de assign of de send van die bus). }
function TVmPageRouting.ColOffset(ACol: Integer): Integer;
begin
  case ACol of
    0..3:
      if Ctx.Model.Get(vsCommon, 0, BusTypeOff[ACol]) = 0 then Result := BusAssignOff[ACol]
      else Result := BusSendSwOff[ACol];
    cColFx1: Result := pcFx1Sw;
    cColFx2: Result := pcFx2Sw;
    cColAux1: Result := pcAux1Sw;
    cColAux2: Result := pcAux2Sw;
  else
    Result := -1;
  end;
end;

procedure TVmPageRouting.BuildMatrix;
var
  lCh, lY: Integer;
begin
  AddLabel(Self, 8, 6, 78, 'INPUT', clVsrTextDim, 11);
  FMatrix := TVsrMatrix.Create(Self);
  FMatrix.Parent := Self;
  FMatrix.LabelWidth := 50;
  FMatrix.HeadHeight := 40;
  FMatrix.CellWidth := 56;
  FMatrix.CellHeight := 20;
  for lCh := 1 to VM_CHANNELS do
    FMatrix.AddRow('CH ' + IntToStr(lCh), lCh mod 4 = 0);
  FMatrix.AddCol('BUS 1/2');
  FMatrix.AddCol('BUS 3/4');
  FMatrix.AddCol('BUS 5/6');
  FMatrix.AddCol('BUS 7/8', ckToggle, True);
  FMatrix.AddCol('FX 1', ckSend);
  FMatrix.AddCol('FX 2', ckSend, True);
  FMatrix.AddCol('AUX 1', ckSend);
  FMatrix.AddCol('AUX 2', ckSend);
  FMatrix.SetBounds(96, 6, FMatrix.PreferredWidth, FMatrix.PreferredHeight);
  FMatrix.OnGetCell := @MatrixCell;
  FMatrix.OnCellClick := @MatrixClick;
  FMatrix.OnColClick := @MatrixColClick;
  FMatrix.OnRowClick := @MatrixRowClick;
  FMatrix.OnHoverCell := @MatrixHover;
  // de ingang van elk kanaal, op de hoogte van zijn rij
  for lCh := 1 to VM_CHANNELS do
  begin
    lY := FMatrix.Top + FMatrix.RowTop(lCh - 1);
    FInputs[lCh] := Ctx.Choice(Self, vsChannel, lCh, pcInput, 8, lY, 84, FMatrix.CellHeight);
    FInputs[lCh].FontSize := 10;
    FInputs[lCh].MaxRows := 10;
  end;
end;

procedure TVmPageRouting.BuildOutputs;
var
  lX, lY, i: Integer;
  lP: TPanel;
  lC: TVsrChoice;
begin
  lX := 96 + FMatrix.Width + 16;
  // --- uitgangen ---
  lP := AddPanel(Self, lX, 6, 360, 276, 'OUTPUTS');
  AddLabel(lP, 8, 26, 90, 'TRACK OUT', clVsrTextDim, 10, taLeftJustify);
  AddLabel(lP, 200, 26, 40, 'level', clVsrTextDim, 10);
  for i := 1 to VM_TRACKOUTS do
  begin
    lY := 44 + (i - 1) * 24;
    AddLabel(lP, 8, lY, 60, 'OUT ' + IntToStr(i), clVsrAccent, 11, taLeftJustify);
    lC := Ctx.Choice(lP, vsCommon, 0, cmTrack1Src + 2 * (i - 1), 70, lY, 124, 20);
    lC.MaxRows := 10;
    lC.FontSize := 10;
    Ctx.Knob(lP, vsCommon, 0, cmTrack1Src + 2 * (i - 1) + 1, 206, lY - 1, 22);
  end;
  AddLabel(lP, 244, 26, 110, 'DIGITAL OUT', clVsrTextDim, 10, taLeftJustify);
  AddLabel(lP, 244, 46, 30, 'A', clVsrAccent, 11, taLeftJustify);
  lC := Ctx.Choice(lP, vsCommon, 0, cmDigASrc, 262, 46, 92, 20);
  lC.FontSize := 10;
  lC.MaxRows := 6;
  Ctx.Knob(lP, vsCommon, 0, cmDigALv, 262, 72, 22);
  Ctx.Knob(lP, vsCommon, 0, cmDigABal, 292, 72, 22, True);
  AddLabel(lP, 244, 108, 30, 'B', clVsrAccent, 11, taLeftJustify);
  lC := Ctx.Choice(lP, vsCommon, 0, cmDigBSrc, 262, 108, 92, 20);
  lC.FontSize := 10;
  lC.MaxRows := 6;
  Ctx.Knob(lP, vsCommon, 0, cmDigBLv, 262, 134, 22);
  Ctx.Knob(lP, vsCommon, 0, cmDigBBal, 292, 134, 22, True);
  AddLabel(lP, 244, 170, 110, 'MASTER <-', clVsrTextDim, 10, taLeftJustify);
  lC := Ctx.Choice(lP, vsCommon, 0, cmMasterSrc, 262, 188, 92, 20);
  lC.FontSize := 10;
  AddLabel(lP, 244, 212, 110, 'MONITOR <-', clVsrTextDim, 10, taLeftJustify);
  lC := Ctx.Choice(lP, vsCommon, 0, cmMonSrc, 262, 230, 92, 20);
  lC.FontSize := 10;
  lC.MaxRows := 8;
  Ctx.Button(lP, vsCommon, 0, cmDigInMon, 262, 254, 92, 18, 'DIG IN MON');

  // --- FX-returns ---
  lP := AddPanel(Self, lX, 292, 360, 100, 'FX RETURNS');
  FFx := TVsrMatrix.Create(lP);
  FFx.Parent := lP;
  FFx.LabelWidth := 46;
  FFx.HeadHeight := 22;
  FFx.CellWidth := 56;
  FFx.CellHeight := 22;
  FFx.AddRow('FX 1');
  FFx.AddRow('FX 2');
  for i := 0 to 4 do
    FFx.AddCol(FxColName[i]);
  FFx.SetBounds(6, 24, FFx.PreferredWidth, FFx.PreferredHeight);
  FFx.OnGetCell := @FxCell;
  FFx.OnCellClick := @FxClick;
  FFx.OnHoverCell := @MatrixHover;
  AddLabel(lP, 8, 4, 80, '', clVsrTextDim, 9);

  // --- het overzicht ---
  lP := AddPanel(Self, lX + 372, 6, 330, 386, 'WHAT GOES WHERE');
  FReport := TMemo.Create(lP);
  FReport.Parent := lP;
  FReport.SetBounds(6, 26, 318, 354);
  FReport.ReadOnly := True;
  FReport.ScrollBars := ssAutoVertical;
  FReport.WordWrap := True;
  FReport.BorderStyle := bsNone;
  FReport.Color := clVsrInk;
  FReport.Font.Name := VSR_FONT;
  FReport.Font.Height := -11;
  FReport.Font.Color := clVsrAccent;
end;

{ ---- de matrix ---- }

function TVmPageRouting.MatrixCell(Sender: TObject; ARow, ACol: Integer): Integer;
var
  lCh, lOff: Integer;
begin
  lCh := ARow + 1;
  lOff := ColOffset(ACol);
  if lOff < 0 then Exit(0);
  Result := Ctx.Model.Get(vsChannel, lCh, lOff);
end;

procedure TVmPageRouting.MatrixClick(Sender: TObject; ARow, ACol: Integer; AButton: TMouseButton);
var
  lCh, lOff, lCur: Integer;
  lSend: Boolean;
begin
  lCh := ARow + 1;
  lOff := ColOffset(ACol);
  if lOff < 0 then Exit;
  if (ACol = cColAux1) or (ACol = cColAux2) then
    if Ctx.Model.Get(vsCommon, 0, cmBus12Type) <> 2 then
    begin
      Ctx.ShowHint('AUX 1 and AUX 2 only work when bus 1/2 is SEND M: click the BUS 1/2 header to change its type.');
      Exit;
    end;
  lCur := Ctx.Model.Get(vsChannel, lCh, lOff);
  lSend := not (ColIsBus(ACol) and (Ctx.Model.Get(vsCommon, 0, BusTypeOff[ACol]) = 0));
  if not lSend then
    Ctx.Model.SetFromUser(vsChannel, lCh, lOff, 1 - lCur)
  else if AButton = mbRight then
    Ctx.Model.SetFromUser(vsChannel, lCh, lOff, 0)
  else
    Ctx.Model.SetFromUser(vsChannel, lCh, lOff, (lCur + 1) mod 3);
end;

procedure TVmPageRouting.MatrixColClick(Sender: TObject; AIndex: Integer; AButton: TMouseButton);
var
  lCh, lOff, lAny: Integer;
  lAnyOn: Boolean;
begin
  if (AButton = mbLeft) and ColIsBus(AIndex) then
  begin
    // het bustype wisselen
    Ctx.Model.SetFromUser(vsCommon, 0, BusTypeOff[AIndex],
      (Ctx.Model.Get(vsCommon, 0, BusTypeOff[AIndex]) + 1) mod VmBusTypeCount(AIndex));
    Exit;
  end;
  if AButton <> mbRight then Exit;
  lOff := ColOffset(AIndex);
  if lOff < 0 then Exit;
  lAnyOn := False;
  for lCh := 1 to VM_CHANNELS do
    if Ctx.Model.Get(vsChannel, lCh, lOff) <> 0 then lAnyOn := True;
  if lAnyOn then lAny := 0 else if ColIsBus(AIndex) and (Ctx.Model.Get(vsCommon, 0, BusTypeOff[AIndex]) = 0) then lAny := 1 else lAny := 2;
  for lCh := 1 to VM_CHANNELS do
    Ctx.Model.SetFromUser(vsChannel, lCh, lOff, lAny);
end;

procedure TVmPageRouting.MatrixRowClick(Sender: TObject; AIndex: Integer; AButton: TMouseButton);
begin
  Ctx.SelectedChannel := AIndex + 1;
end;

procedure TVmPageRouting.MatrixHover(Sender: TObject; ARow, ACol: Integer);
var
  lText: string;
  lCh: Integer;
begin
  if Sender = FFx then
  begin
    if (ARow < 0) or (ACol < 0) then begin Ctx.ShowHint(''); Exit; end;
    if ARow = 0 then lText := 'FX1' else lText := 'FX2';
    if (ARow = 0) and (Ctx.Model.Get(vsCommon, 0, Fx1RetOff[ACol]) <> 0) or
       (ARow = 1) and (Ctx.Model.Get(vsCommon, 0, Fx2RetOff[ACol]) <> 0) then
      Ctx.ShowHint(lText + ' return goes to ' + FxColName[ACol])
    else
      Ctx.ShowHint(lText + ' return does not go to ' + FxColName[ACol]);
    Exit;
  end;
  if (ARow < 0) and (ACol < 0) then begin Ctx.ShowHint(''); Exit; end;
  if (ARow < 0) or (ACol < 0) then
  begin
    if ACol >= 0 then
      Ctx.ShowHint('Column header: left click changes the bus type, right click sets the whole column')
    else
      Ctx.ShowHint('Click to select this channel');
    Exit;
  end;
  lCh := ARow + 1;
  case ACol of
    0..3:
      if Ctx.Model.Get(vsCommon, 0, BusTypeOff[ACol]) = 0 then
        lText := Format('Ch %d  >  %s   %s   (type BUS: assign)', [lCh, BusPairName[ACol],
          VmValueText(vsChannel, BusAssignOff[ACol], Ctx.Model.Get(vsChannel, lCh, BusAssignOff[ACol]))])
      else
        lText := Format('Ch %d  >  %s   %s   (type %s: send)', [lCh, BusPairName[ACol],
          VmSendName(Ctx.Model.Get(vsChannel, lCh, BusSendSwOff[ACol])),
          VmBusTypeName(ACol, Ctx.Model.Get(vsCommon, 0, BusTypeOff[ACol]))]);
    cColFx1: lText := Format('Ch %d  >  FX1 send   %s', [lCh, VmSendName(Ctx.Model.Get(vsChannel, lCh, pcFx1Sw))]);
    cColFx2: lText := Format('Ch %d  >  FX2 send   %s', [lCh, VmSendName(Ctx.Model.Get(vsChannel, lCh, pcFx2Sw))]);
    cColAux1: lText := Format('Ch %d  >  AUX 1 send   %s', [lCh, VmSendName(Ctx.Model.Get(vsChannel, lCh, pcAux1Sw))]);
    cColAux2: lText := Format('Ch %d  >  AUX 2 send   %s', [lCh, VmSendName(Ctx.Model.Get(vsChannel, lCh, pcAux2Sw))]);
  end;
  Ctx.ShowHint(lText);
end;

function TVmPageRouting.FxCell(Sender: TObject; ARow, ACol: Integer): Integer;
begin
  if ARow = 0 then Result := Ctx.Model.Get(vsCommon, 0, Fx1RetOff[ACol])
  else Result := Ctx.Model.Get(vsCommon, 0, Fx2RetOff[ACol]);
end;

procedure TVmPageRouting.FxClick(Sender: TObject; ARow, ACol: Integer; AButton: TMouseButton);
var
  lOff: Integer;
begin
  if ARow = 0 then lOff := Fx1RetOff[ACol] else lOff := Fx2RetOff[ACol];
  Ctx.Model.SetFromUser(vsCommon, 0, lOff, 1 - Ctx.Model.Get(vsCommon, 0, lOff));
end;

{ ---- verversen ---- }

procedure TVmPageRouting.RefreshHeaders;
var
  lB: Integer;
begin
  for lB := 0 to VM_BUS_PAIRS - 1 do
  begin
    FMatrix.SetColSub(lB, VmBusTypeName(lB, Ctx.Model.Get(vsCommon, 0, BusTypeOff[lB])));
    if Ctx.Model.Get(vsCommon, 0, BusTypeOff[lB]) = 0 then FMatrix.SetColKind(lB, ckToggle)
    else FMatrix.SetColKind(lB, ckSend);
  end;
  if Ctx.Model.Get(vsCommon, 0, cmBus12Type) = 2 then
  begin
    FMatrix.SetColSub(cColAux1, '');
    FMatrix.SetColSub(cColAux2, '');
  end
  else
  begin
    FMatrix.SetColSub(cColAux1, 'n/a');
    FMatrix.SetColSub(cColAux2, 'n/a');
  end;
end;

procedure TVmPageRouting.RefreshReport;
var
  lList: TStringList;
begin
  lList := TStringList.Create;
  try
    VmRoutingReport(Ctx.Model, lList);
    FReport.Lines.Assign(lList);
  finally
    lList.Free;
  end;
end;

procedure TVmPageRouting.ModelChanged(Sender: TObject; AScope: TVmScope; APart, AOff, AValue: Integer;
  AFromUser: Boolean);
begin
  if not VmIsRoutingParam(AScope, AOff) then Exit;
  RefreshHeaders;
  RefreshReport;
  FMatrix.Invalidate;
  FFx.Invalidate;
end;

procedure TVmPageRouting.SelectionChanged(Sender: TObject);
begin
  FMatrix.SelectedRow := Ctx.SelectedChannel - 1;
end;

end.
