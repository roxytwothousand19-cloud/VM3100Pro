unit uVmPageMixer;

{$mode objfpc}{$H+}

{ De pagina "mixer": de 20 kanalen naast elkaar met rechts de uitgangen (master, monitor, AUX, BUS OUT,
  digitaal A en B), als de mixerstrips van de VSR-recorder. Alles wat je tijdens het mixen nodig hebt
  staat in beeld, ook de routing van het kanaal:

    kanaalnummer (kiest het kanaal voor de EQ- en routingpagina), ingang, FX1/FX2-send (knop en stand
    Off/Pre/Pst), de vier buspaartjes 12 34 56 78 (aan = het kanaal gaat die bus in), EQ aan, pan,
    niveau (getal en fader), mute en link.

  De busknop volgt het bustype: bij BUS schakelt hij de assign, bij SEND S/M zet hij de send aan (Pst) of
  uit. Goud betekent een send, blauw een bus. Wat je nodig hebt om de bussen te kiezen staat op de
  routingpagina. }

interface

uses
  Classes, SysUtils, Controls, Graphics, ExtCtrls, StdCtrls, uVsrTheme, uVsrKnob, uVsrFader, uVsrButton,
  uVsrChoice, uVmParams, uVmModel, uVmRouting, uVmText, uVmLinks, uVmPage;

type
  TVmPageMixer = class(TVmPage)
  private
    type
      TValueLabel = record
        Lbl: TLabel;
        Scope: TVmScope;
        Part, Off: Integer;
      end;
    var
    FTitles: array[1..VM_CHANNELS] of TVsrButton;
    FStrips: array[1..VM_CHANNELS] of TPanel;
    FBankBtn: array[0..1] of TVsrButton;
    FBus: array[1..VM_CHANNELS, 0..VM_BUS_PAIRS - 1] of TVsrButton;
    FValues: array of TValueLabel;
    procedure BuildStrip(ACh, ALeft: Integer);
    procedure ShowBank(ABank: Integer);
    procedure BankChange(Sender: TObject);
    procedure BuildOutput(ALeft: Integer; const ATitle: string; ALevel, ABalance, ASource: Integer);
    procedure AddValue(AParent: TWinControl; ALeft, ATop, AWidth: Integer; AScope: TVmScope;
      APart, AOff: Integer);
    procedure ModelChanged(Sender: TObject; AScope: TVmScope; APart, AOff, AValue: Integer;
      AFromUser: Boolean);
    procedure TitleChange(Sender: TObject);
    procedure SelectionChanged(Sender: TObject);
    procedure BusClick(Sender: TObject);
    procedure RefreshBus(ACh, ABus: Integer);
    procedure RefreshAllBus;
  protected
    procedure Build; override;
  end;

implementation

{$R *.lfm}

const
  cStripW = 48;
  cStep = 50;
  cLeft = 8;
  cTop = 34;
  cStripH = 490;
  cBank = 10;
  cOutW = 58;
  cOutStep = 60;
  BusCaption: array[0..VM_BUS_PAIRS - 1] of string = ('12', '34', '56', '78');

procedure TVmPageMixer.Build;
var
  lCh, lX, i: Integer;
begin
  for i := 0 to 1 do
  begin
    FBankBtn[i] := TVsrButton.Create(Self);
    with FBankBtn[i] do
    begin
      Parent := Self;
      SetBounds(cLeft + i * 104, 4, 98, 24);
      Caption := Format('CH %d-%d', [i * cBank + 1, (i + 1) * cBank]);
      Kind := vbTab;
      GroupIndex := 2;
      FontSize := 11;
      Tag := i;
      OnChange := @BankChange;
    end;
  end;
  for lCh := 1 to VM_CHANNELS do
    BuildStrip(lCh, cLeft + ((lCh - 1) mod cBank) * cStep);
  lX := cLeft + cBank * cStep + 12;
  BuildOutput(lX + 0 * cOutStep, 'MASTER', cmMasterLv, cmMasterBal, cmMasterSrc);
  BuildOutput(lX + 1 * cOutStep, 'MON', cmMonLv, cmMonBal, cmMonSrc);
  BuildOutput(lX + 2 * cOutStep, 'AUX 1/2', cmAux12Lv, cmAux12Bal, cmBus12Type);
  BuildOutput(lX + 3 * cOutStep, 'BUS OUT', cmBusOutLv, cmBusOutBal, cmBus34Type);
  BuildOutput(lX + 4 * cOutStep, 'DIG A', cmDigALv, cmDigABal, cmDigASrc);
  BuildOutput(lX + 5 * cOutStep, 'DIG B', cmDigBLv, cmDigBBal, cmDigBSrc);
  Ctx.Model.AddListener(@ModelChanged);
  Ctx.OnSelect := @SelectionChanged;
  RefreshAllBus;
  SelectionChanged(nil);
end;

procedure TVmPageMixer.AddValue(AParent: TWinControl; ALeft, ATop, AWidth: Integer; AScope: TVmScope;
  APart, AOff: Integer);
var
  lL: TLabel;
begin
  lL := AddLabel(AParent, ALeft, ATop, AWidth, IntToStr(Ctx.Model.Get(AScope, APart, AOff)), clVsrAccent, 10);
  lL.Transparent := False;
  lL.Color := clVsrInk;
  lL.Height := 16;
  SetLength(FValues, Length(FValues) + 1);
  with FValues[High(FValues)] do
  begin
    Lbl := lL; Scope := AScope; Part := APart; Off := AOff;
  end;
end;

procedure TVmPageMixer.BuildStrip(ACh, ALeft: Integer);
var
  lP: TPanel;
  lIn: TVsrChoice;
  i, lB: Integer;
  lF: TVsrFader;
begin
  lP := AddPanel(Self, ALeft, cTop, cStripW, cStripH, '');
  FStrips[ACh] := lP;
  // kanaalnummer: kiest het kanaal
  FTitles[ACh] := TVsrButton.Create(lP);
  with FTitles[ACh] do
  begin
    Parent := lP;
    SetBounds(2, 3, cStripW - 4, 18);
    Caption := IntToStr(ACh);
    Kind := vbTab;
    GroupIndex := 1;
    Tag := ACh;
    Title := Format('Select channel %d (for the EQ and routing pages)', [ACh]);
    OnChange := @TitleChange;
  end;
  Ctx.Hoverable(FTitles[ACh]);
  // ingang (korte tekst in het vak, de lijst toont de hele naam)
  lIn := Ctx.Choice(lP, vsChannel, ACh, pcInput, 2, 24, cStripW - 4, 18);
  lIn.FontSize := 9;
  lIn.MaxRows := 10;
  for i := 0 to lIn.Count - 1 do
    lIn.SetShortText(i, VmInputShort(i));
  // FX-sends
  Ctx.Knob(lP, vsChannel, ACh, pcFx1Lv, 3, 46, 20);
  Ctx.Knob(lP, vsChannel, ACh, pcFx2Lv, 25, 46, 20);
  AddLabel(lP, 0, 66, 24, 'F1', clVsrTextDim, 9);
  AddLabel(lP, 24, 66, 24, 'F2', clVsrTextDim, 9);
  Ctx.Cycle(lP, vsChannel, ACh, pcFx1Sw, 2, 80, 22, 15);
  Ctx.Cycle(lP, vsChannel, ACh, pcFx2Sw, 24, 80, 22, 15);
  // de bussen
  for lB := 0 to VM_BUS_PAIRS - 1 do
  begin
    FBus[ACh, lB] := TVsrButton.Create(lP);
    with FBus[ACh, lB] do
    begin
      Parent := lP;
      SetBounds(2 + (lB mod 2) * 22, 100 + (lB div 2) * 18, 22, 16);
      Caption := BusCaption[lB];
      FontSize := 9;
      AutoToggle := False;
      Tag := ACh * 10 + lB;
      OnClick := @BusClick;
    end;
    Ctx.Hoverable(FBus[ACh, lB]);
  end;
  Ctx.Button(lP, vsChannel, ACh, pcEqSw, 2, 138, cStripW - 4, 18, 'EQ');
  Ctx.Knob(lP, vsChannel, ACh, pcPan, 10, 160, 28, True);
  AddValue(lP, 2, 190, cStripW - 4, vsChannel, ACh, pcLevel);
  lF := Ctx.Fader(lP, vsChannel, ACh, pcLevel, 10, 210, 28, 250);
  lF.SetZeroMark(100);
  Ctx.Button(lP, vsChannel, ACh, pcMute, 2, 464, 22, 20, 'M', vbMute);
  Ctx.Button(lP, vsChannel, ACh, pcLink, 24, 464, 22, 20, 'L');
end;

procedure TVmPageMixer.BuildOutput(ALeft: Integer; const ATitle: string; ALevel, ABalance, ASource: Integer);
var
  lP: TPanel;
  lC: TVsrChoice;
  lF: TVsrFader;
begin
  lP := AddPanel(Self, ALeft, cTop, cOutW, cStripH, '');
  lP.Color := clVsrLane;
  AddLabel(lP, 0, 4, cOutW, ATitle, clVsrAccent, 11);
  lC := Ctx.Choice(lP, vsCommon, 0, ASource, 2, 24, cOutW - 4, 18);
  lC.FontSize := 8;
  Ctx.Knob(lP, vsCommon, 0, ABalance, 15, 160, 28, True);
  AddValue(lP, 2, 190, cOutW - 4, vsCommon, 0, ALevel);
  lF := Ctx.Fader(lP, vsCommon, 0, ALevel, 15, 210, 28, 250);
  lF.SetZeroMark(100);
end;

procedure TVmPageMixer.ModelChanged(Sender: TObject; AScope: TVmScope; APart, AOff, AValue: Integer;
  AFromUser: Boolean);
var
  i, lB: Integer;
begin
  for i := 0 to High(FValues) do
    if (FValues[i].Scope = AScope) and (FValues[i].Part = APart) and (FValues[i].Off = AOff) then
      FValues[i].Lbl.Caption := IntToStr(AValue);
  if AScope = vsChannel then
  begin
    for lB := 0 to VM_BUS_PAIRS - 1 do
      if (AOff = BusAssignOff[lB]) or (AOff = BusSendSwOff[lB]) then
        RefreshBus(APart, lB);
  end
  else if AScope = vsCommon then
    for lB := 0 to VM_BUS_PAIRS - 1 do
      if AOff = BusTypeOff[lB] then
        for i := 1 to VM_CHANNELS do RefreshBus(i, lB);
end;

procedure TVmPageMixer.RefreshBus(ACh, ABus: Integer);
var
  lSend: Boolean;
begin
  lSend := Ctx.Model.Get(vsCommon, 0, BusTypeOff[ABus]) <> 0;
  with FBus[ACh, ABus] do
  begin
    SetDownSilent(VmChannelFeedsBus(Ctx.Model, ACh, ABus));
    if lSend then Kind := vbSolo else Kind := vbAccent;
    Title := Format('Ch %d to %s (%s)', [ACh, BusPairName[ABus], VmBusTypeName(ABus, Ctx.Model.Get(vsCommon, 0, BusTypeOff[ABus]))]);
    Invalidate;
  end;
end;

procedure TVmPageMixer.RefreshAllBus;
var
  lCh, lB: Integer;
begin
  for lCh := 1 to VM_CHANNELS do
    for lB := 0 to VM_BUS_PAIRS - 1 do
      RefreshBus(lCh, lB);
end;

procedure TVmPageMixer.BusClick(Sender: TObject);
var
  lCh, lB: Integer;
  lOn: Boolean;
begin
  lCh := (Sender as TVsrButton).Tag div 10;
  lB := (Sender as TVsrButton).Tag mod 10;
  lOn := VmChannelFeedsBus(Ctx.Model, lCh, lB);
  if Ctx.Model.Get(vsCommon, 0, BusTypeOff[lB]) = 0 then
    Ctx.Model.SetFromUser(vsChannel, lCh, BusAssignOff[lB], Ord(not lOn))
  else if lOn then
    Ctx.Model.SetFromUser(vsChannel, lCh, BusSendSwOff[lB], 0)
  else
    Ctx.Model.SetFromUser(vsChannel, lCh, BusSendSwOff[lB], 2);
end;

procedure TVmPageMixer.ShowBank(ABank: Integer);
var
  lCh: Integer;
begin
  for lCh := 1 to VM_CHANNELS do
    FStrips[lCh].Visible := ((lCh - 1) div cBank) = ABank;
  FBankBtn[ABank].SetDownSilent(True);
end;

procedure TVmPageMixer.BankChange(Sender: TObject);
begin
  if (Sender as TVsrButton).Down then
    ShowBank((Sender as TVsrButton).Tag);
end;

procedure TVmPageMixer.TitleChange(Sender: TObject);
begin
  if (Sender as TVsrButton).Down then
    Ctx.SelectedChannel := (Sender as TVsrButton).Tag;
end;

procedure TVmPageMixer.SelectionChanged(Sender: TObject);
begin
  ShowBank((Ctx.SelectedChannel - 1) div cBank);
  FTitles[Ctx.SelectedChannel].SetDownSilent(True);
end;

end.
