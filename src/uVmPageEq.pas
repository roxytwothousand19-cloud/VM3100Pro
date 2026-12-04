unit uVmPageEq;

{$mode objfpc}{$H+}

{ De pagina "EQ": de drie banden van een kanaal (hoog, midden met Q, laag) met de frequentiekromme erbij.
  De knoppen volgen het gekozen kanaal: de knoppen 1-20 bovenin, het kanaalnummer op de mixer of een
  rijkop op de routingpagina kiezen het ook. Elke knop toont zijn waarde in Hz, dB of Q, zoals op het
  apparaat; de omrekening staat in uVmEq. Naast de EQ de ingang van het kanaal (verzwakker, fase). }

interface

uses
  Classes, SysUtils, Controls, Graphics, ExtCtrls, StdCtrls, uVsrTheme, uVsrKnob, uVsrButton, uVsrChoice,
  uVmParams, uVmModel, uVmText, uVmEq, uVmEqView, uVmLinks, uVmPage;

type
  TVmPageEq = class(TVmPage)
  private
    type
      TKnobLabel = record
        Lbl: TLabel;
        Off: Integer;
      end;
    var
    FChannels: array[1..VM_CHANNELS] of TVsrButton;
    FView: TVmEqView;
    FBands: array[0..3] of TPanel;       // hoog, midden, laag, ingang
    FLabels: array of TKnobLabel;
    procedure BuildBand(AIndex: Integer; const ATitle: string; AFreqOff, AGainOff, AQOff: Integer;
      ALeft: Integer);
    procedure AddValueLabel(AParent: TWinControl; ALeft, ATop, AWidth, AOff: Integer);
    procedure ModelChanged(Sender: TObject; AScope: TVmScope; APart, AOff, AValue: Integer;
      AFromUser: Boolean);
    procedure SelectionChanged(Sender: TObject);
    procedure ChannelButton(Sender: TObject);
    procedure FlatClick(Sender: TObject);
    procedure RefreshLabels;
    function FreqToCtl(AValue: Integer): Integer;
    function FreqToModel(AValue: Integer): Integer;
    function GainToCtl(AValue: Integer): Integer;
    function GainToModel(AValue: Integer): Integer;
    function QToCtl(AValue: Integer): Integer;
    function QToModel(AValue: Integer): Integer;
  protected
    procedure Build; override;
  public
    procedure Activate; override;
  end;

implementation

{$R *.lfm}

function TVmPageEq.FreqToCtl(AValue: Integer): Integer;
begin
  Result := EqStepOfData(AValue);
end;

function TVmPageEq.FreqToModel(AValue: Integer): Integer;
begin
  Result := EqDataOfStep(AValue);
end;

function TVmPageEq.GainToCtl(AValue: Integer): Integer;
begin
  Result := EqGainOfData(AValue);
end;

function TVmPageEq.GainToModel(AValue: Integer): Integer;
begin
  Result := EqDataOfGain(AValue);
end;

function TVmPageEq.QToCtl(AValue: Integer): Integer;
begin
  Result := EqQStepOfData(AValue);
end;

function TVmPageEq.QToModel(AValue: Integer): Integer;
begin
  Result := EqQData[AValue];
end;

procedure TVmPageEq.AddValueLabel(AParent: TWinControl; ALeft, ATop, AWidth, AOff: Integer);
var
  lL: TLabel;
begin
  lL := AddLabel(AParent, ALeft, ATop, AWidth, '', clVsrAccent, 11);
  lL.Transparent := False;
  lL.Color := clVsrInk;
  lL.Height := 18;
  SetLength(FLabels, Length(FLabels) + 1);
  FLabels[High(FLabels)].Lbl := lL;
  FLabels[High(FLabels)].Off := AOff;
end;

procedure TVmPageEq.BuildBand(AIndex: Integer; const ATitle: string; AFreqOff, AGainOff, AQOff: Integer;
  ALeft: Integer);
var
  lP: TPanel;
  lX: Integer;
begin
  lP := AddPanel(Self, ALeft, 332, 228, 150, ATitle);
  FBands[AIndex] := lP;
  AddLabel(lP, 10, 26, 64, 'FREQ', clVsrTextDim, 10);
  Ctx.MappedKnob(lP, vsChannel, 1, AFreqOff, 20, 44, 44, 0, EQ_STEPS - 1, 32, @FreqToCtl, @FreqToModel, False);
  AddValueLabel(lP, 8, 94, 68, AFreqOff);
  AddLabel(lP, 80, 26, 64, 'GAIN', clVsrTextDim, 10);
  Ctx.MappedKnob(lP, vsChannel, 1, AGainOff, 90, 44, 44, EQ_GAIN_MIN, EQ_GAIN_MAX, 0, @GainToCtl, @GainToModel, True);
  AddValueLabel(lP, 78, 94, 68, AGainOff);
  if AQOff >= 0 then
  begin
    lX := 152;
    AddLabel(lP, lX, 26, 64, 'Q', clVsrTextDim, 10);
    Ctx.MappedKnob(lP, vsChannel, 1, AQOff, lX + 10, 44, 44, 0, EQ_Q_STEPS - 1, 2, @QToCtl, @QToModel, False);
    AddValueLabel(lP, lX - 2, 94, 68, AQOff);
  end;
end;

procedure TVmPageEq.Build;
var
  lCh: Integer;
  lP: TPanel;
  lC: TVsrChoice;
  lB: TVsrButton;
begin
  for lCh := 1 to VM_CHANNELS do
  begin
    FChannels[lCh] := TVsrButton.Create(Self);
    with FChannels[lCh] do
    begin
      Parent := Self;
      SetBounds(8 + (lCh - 1) * 42, 6, 40, 26);
      Caption := IntToStr(lCh);
      Kind := vbTab;
      GroupIndex := 2;
      Tag := lCh;
      Title := Format('Select channel %d', [lCh]);
      OnChange := @ChannelButton;
    end;
    Ctx.Hoverable(FChannels[lCh]);
  end;
  FView := TVmEqView.Create(Self);
  FView.Parent := Self;
  FView.SetBounds(8, 40, 700, 282);
  FView.SetModel(Ctx.Model);
  BuildBand(0, 'HIGH', pcEqHiF, pcEqHiG, -1, 8);
  BuildBand(1, 'MID', pcEqMidF, pcEqMidG, pcEqMidQ, 244);
  BuildBand(2, 'LOW', pcEqLoF, pcEqLoG, -1, 480);
  // de ingang en de EQ-schakelaar van het kanaal
  lP := AddPanel(Self, 720, 40, 190, 442, 'CHANNEL');
  FBands[3] := lP;
  lB := Ctx.Button(lP, vsChannel, 1, pcEqSw, 20, 34, 150, 30, 'EQ ON');
  lB.FontSize := 14;
  AddLabel(lP, 10, 76, 170, 'INPUT ATTENUATOR', clVsrTextDim, 10);
  lC := Ctx.Choice(lP, vsChannel, 1, pcAtt, 20, 96, 150, 22);
  AddLabel(lP, 10, 130, 170, 'INPUT PHASE', clVsrTextDim, 10);
  Ctx.Button(lP, vsChannel, 1, pcPhase, 20, 150, 150, 22, 'INVERT');
  AddLabel(lP, 10, 184, 170, 'INPUT SOURCE', clVsrTextDim, 10);
  lC := Ctx.Choice(lP, vsChannel, 1, pcInput, 20, 204, 150, 22);
  lC.MaxRows := 10;
  lB := TVsrButton.Create(lP);
  lB.Parent := lP;
  lB.SetBounds(20, 250, 150, 26);
  lB.Caption := 'FLAT (0 dB)';
  lB.AutoToggle := False;
  lB.Title := 'Set all three gains of this channel to 0 dB';
  lB.OnClick := @FlatClick;
  Ctx.Hoverable(lB);
  Ctx.Model.AddListener(@ModelChanged);
  Ctx.OnSelect := @SelectionChanged;
  SelectionChanged(nil);
end;

procedure TVmPageEq.Activate;
begin
  SelectionChanged(nil);
end;

procedure TVmPageEq.RefreshLabels;
var
  i, lCh: Integer;
begin
  lCh := Ctx.SelectedChannel;
  for i := 0 to High(FLabels) do
    FLabels[i].Lbl.Caption := VmValueText(vsChannel, FLabels[i].Off, Ctx.Model.Get(vsChannel, lCh, FLabels[i].Off));
end;

procedure TVmPageEq.SelectionChanged(Sender: TObject);
var
  i, lCh: Integer;
begin
  lCh := Ctx.SelectedChannel;
  FChannels[lCh].SetDownSilent(True);
  for i := 0 to High(FBands) do
    Ctx.Retarget(FBands[i], lCh);
  FView.Channel := lCh;
  FView.Invalidate;
  RefreshLabels;
end;

procedure TVmPageEq.ModelChanged(Sender: TObject; AScope: TVmScope; APart, AOff, AValue: Integer;
  AFromUser: Boolean);
begin
  if (AScope = vsChannel) and (APart = Ctx.SelectedChannel) and (AOff >= pcEqSw) and (AOff <= pcEqLoG) then
  begin
    FView.Invalidate;
    RefreshLabels;
  end;
end;

procedure TVmPageEq.ChannelButton(Sender: TObject);
begin
  if (Sender as TVsrButton).Down then
    Ctx.SelectedChannel := (Sender as TVsrButton).Tag;
end;

procedure TVmPageEq.FlatClick(Sender: TObject);
var
  lCh: Integer;
begin
  lCh := Ctx.SelectedChannel;
  Ctx.Model.SetFromUser(vsChannel, lCh, pcEqHiG, EqDataOfGain(0));
  Ctx.Model.SetFromUser(vsChannel, lCh, pcEqMidG, EqDataOfGain(0));
  Ctx.Model.SetFromUser(vsChannel, lCh, pcEqLoG, EqDataOfGain(0));
end;

end.
