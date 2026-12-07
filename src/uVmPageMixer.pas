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
  uVsrChoice, uVsrStrip, uVmParams, uVmModel, uVmRouting, uVmText, uVmLinks, uVmPage;

type
  TVmPageMixer = class(TVmPage)
  private
    type
      TValueLabel = record
        Strip: TVsrStrip;
        Scope: TVmScope;
        Part, Off: Integer;
      end;
    var
    FTitles: array[1..VM_CHANNELS] of TVsrButton;
    FStrips: array[1..VM_CHANNELS] of TVsrStrip;
    FBankBtn: array[0..1] of TVsrButton;
    FBus: array[1..VM_CHANNELS, 0..VM_BUS_PAIRS - 1] of TVsrButton;
    FValues: array of TValueLabel;
    procedure BuildStrip(ACh, ALeft: Integer);
    procedure ShowBank(ABank: Integer);
    procedure BankChange(Sender: TObject);
    procedure BuildOutput(ALeft: Integer; const ATitle: string; ALevel, ABalance, ASource: Integer);
    function FaderFormat(Sender: TObject; AValue: Integer): string;
    procedure StyleFader(AFader: TVsrFader);
    procedure AddValue(AStrip: TVsrStrip; AScope: TVmScope; APart, AOff: Integer);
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

function TVmPageMixer.FaderFormat(Sender: TObject; AValue: Integer): string;
begin
  Result := VmLevelText(AValue);
end;

{ De dB-schaal en het waardevakje van de VSR-fader. Geen meterbalk: de VM-3100Pro stuurt volgens zijn
  MIDI Implementation geen niveaus. }
procedure TVmPageMixer.StyleFader(AFader: TVsrFader);
begin
  AFader.OnFormat := @FaderFormat;
  AFader.AddMark(127, '+6');
  AFader.AddMark(100, '0');
  AFader.AddMark(85, '-5');
  AFader.AddMark(75, '-10');
  AFader.AddMark(50, '-20');
  AFader.AddMark(15, '-40');
  AFader.AddMark(0, '-inf');
end;

procedure TVmPageMixer.AddValue(AStrip: TVsrStrip; AScope: TVmScope; APart, AOff: Integer);
begin
  AStrip.LevelText := VmLevelText(Ctx.Model.Get(AScope, APart, AOff));
  SetLength(FValues, Length(FValues) + 1);
  with FValues[High(FValues)] do
  begin
    Strip := AStrip; Scope := AScope; Part := APart; Off := AOff;
  end;
end;

{ Een kanaalstrip: de gedeelde TVsrStrip (uVsrStrip), hier gekoppeld aan de parameters van het kanaal. }
procedure TVmPageMixer.BuildStrip(ACh, ALeft: Integer);
var
  lS: TVsrStrip;
  i, lB: Integer;
begin
  lS := TVsrStrip.Create(Self);
  lS.Parent := Self;
  lS.SetBounds(ALeft, cTop, cStripW, cStripH);
  lS.Parts := [spInput, spSends, spSendSwitch, spBuses, spEq, spPan, spFader, spMute, spLink];
  lS.SetBuses(BusCaption);
  lS.Caption := IntToStr(ACh);
  FStrips[ACh] := lS;
  FTitles[ACh] := lS.TitleButton;
  with lS.TitleButton do
  begin
    Tag := ACh;
    Title := Format('Select channel %d (for the EQ and routing pages)', [ACh]);
    OnChange := @TitleChange;
  end;
  Ctx.Hoverable(lS.TitleButton);
  // ingang (korte tekst in het vak, de lijst toont de hele naam)
  Ctx.AttachChoice(lS.InputChoice, vsChannel, ACh, pcInput);
  lS.InputChoice.MaxRows := 10;
  for i := 0 to lS.InputChoice.Count - 1 do
    lS.InputChoice.SetShortText(i, VmInputShort(i));
  Ctx.AttachKnob(lS.SendKnob[1], vsChannel, ACh, pcFx1Lv);
  Ctx.AttachKnob(lS.SendKnob[2], vsChannel, ACh, pcFx2Lv);
  Ctx.AttachCycle(lS.SendSwitch[1], vsChannel, ACh, pcFx1Sw);
  Ctx.AttachCycle(lS.SendSwitch[2], vsChannel, ACh, pcFx2Sw);
  for lB := 0 to VM_BUS_PAIRS - 1 do
  begin
    FBus[ACh, lB] := lS.Bus[lB];
    with lS.Bus[lB] do
    begin
      Tag := ACh * 10 + lB;
      OnClick := @BusClick;
    end;
    Ctx.Hoverable(lS.Bus[lB]);
  end;
  Ctx.AttachButton(lS.EqButton, vsChannel, ACh, pcEqSw);
  Ctx.AttachKnob(lS.PanKnob, vsChannel, ACh, pcPan, True);
  AddValue(lS, vsChannel, ACh, pcLevel);
  Ctx.AttachFader(lS.Fader, vsChannel, ACh, pcLevel);
  lS.Fader.SetZeroMark(100);
  StyleFader(lS.Fader);
  Ctx.AttachButton(lS.MuteButton, vsChannel, ACh, pcMute);
  Ctx.AttachButton(lS.LinkButton, vsChannel, ACh, pcLink);
end;

procedure TVmPageMixer.BuildOutput(ALeft: Integer; const ATitle: string; ALevel, ABalance, ASource: Integer);
var
  lS: TVsrStrip;
begin
  lS := TVsrStrip.Create(Self);
  lS.Parent := Self;
  lS.SetBounds(ALeft, cTop, cOutW, cStripH);
  lS.Parts := [spInput, spPan, spFader];
  lS.Caption := ATitle;
  lS.TitleButton.Kind := vbAccent;
  lS.TitleButton.AutoToggle := False;
  Ctx.AttachChoice(lS.InputChoice, vsCommon, 0, ASource);
  lS.InputChoice.FontSize := 8;
  Ctx.AttachKnob(lS.PanKnob, vsCommon, 0, ABalance, True);
  AddValue(lS, vsCommon, 0, ALevel);
  Ctx.AttachFader(lS.Fader, vsCommon, 0, ALevel);
  lS.Fader.SetZeroMark(100);
  StyleFader(lS.Fader);
end;

procedure TVmPageMixer.ModelChanged(Sender: TObject; AScope: TVmScope; APart, AOff, AValue: Integer;
  AFromUser: Boolean);
var
  i, lB: Integer;
begin
  for i := 0 to High(FValues) do
    if (FValues[i].Scope = AScope) and (FValues[i].Part = APart) and (FValues[i].Off = AOff) then
      FValues[i].Strip.LevelText := VmLevelText(AValue);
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
    Kind := vbAccent;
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
