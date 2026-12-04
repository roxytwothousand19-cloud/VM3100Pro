unit uVmRouting;

{$mode objfpc}{$H+}

{ De routing van de VM-3100Pro als logica zonder scherm: de namen van bronnen en bestemmingen, welke
  parameter bij welke bus hoort, en een overzicht van wat waarheen gaat, uit de waarden van het model.

  Hoe een kanaal een bus bereikt hangt van het bustype (Bus Type in Mixer Common) af:
    BUS          het kanaal is toegewezen (Assign) en gaat via fader en pan de bus in;
    SEND S / M   het kanaal stuurt via de send (Off, Pre of Pst) met zijn eigen send-niveau;
                 bus 1/2 kan als SEND M twee losse sends geven, AUX 1 en AUX 2.
  FX1 en FX2 hebben altijd een send (Off, Pre, Pst) en een return naar MIX en naar de bussen.
  Dit volgt uit de adrestabel van de MIDI Implementation; de weergave van de bus als geheel op het
  apparaat zelf is nog niet op een echte VM-3100Pro gecontroleerd. }

interface

uses
  Classes, SysUtils, uVmParams, uVmModel;

type
  TVmSendState = (ssOff, ssPre, ssPost);

const
  BusPairName: array[0..VM_BUS_PAIRS - 1] of string = ('Bus 1/2', 'Bus 3/4', 'Bus 5/6', 'Bus 7/8');
  BusTypeOff: array[0..VM_BUS_PAIRS - 1] of Byte = (cmBus12Type, cmBus34Type, cmBus56Type, cmBus78Type);
  BusAssignOff: array[0..VM_BUS_PAIRS - 1] of Byte = (pcAs12, pcAs34, pcAs56, pcAs78);
  BusSendSwOff: array[0..VM_BUS_PAIRS - 1] of Byte = (pcB12Sw, pcB34Sw, pcB56Sw, pcB78Sw);
  BusSendLvOff: array[0..VM_BUS_PAIRS - 1] of Byte = (pcB12Lv, pcB34Lv, pcB56Lv, pcB78Lv);
  Fx1RetBusOff: array[0..VM_BUS_PAIRS - 1] of Byte = (cmFx1Ret12, cmFx1Ret34, cmFx1Ret56, cmFx1Ret78);
  Fx2RetBusOff: array[0..VM_BUS_PAIRS - 1] of Byte = (cmFx2Ret12, cmFx2Ret34, cmFx2Ret56, cmFx2Ret78);

function VmInputName(AValue: Integer): string;              // 'IN 03', 'DIN L', 'TR 5'
function VmInputShort(AValue: Integer): string;             // 'I3', 'DL', 'T5' (voor een smalle strip)
function VmTrackSourceName(AValue: Integer): string;        // 'Bus 3', 'Mix L', 'Ch 12'
function VmDigitalSourceName(AValue: Integer): string;      // 'Bus 1/2' .. 'MIX', 'MON'
function VmMonitorSourceName(AValue: Integer): string;
function VmMasterSourceName(AValue: Integer): string;       // 'MIX', 'MON'
function VmLocationName(AValue: Integer; const AZero: string): string;   // 'Off'/'Send/Return', 'Ch 7', 'Master'
function VmBusTypeName(ABus, AValue: Integer): string;      // 'BUS', 'SEND S', 'SEND M'
function VmBusTypeCount(ABus: Integer): Integer;
function VmSendName(AValue: Integer): string;               // 'Off', 'Pre', 'Pst'

{ Voedt kanaal ACh (1..20) bus AIndex (0..3) nu? Bij type BUS is dat de assign, anders de send. }
function VmChannelFeedsBus(AModel: TVmModel; ACh, ABus: Integer): Boolean;
{ De send-stand van kanaal ACh naar bus ABus (alleen betekenisvol bij een send-type). }
function VmBusSendState(AModel: TVmModel; ACh, ABus: Integer): TVmSendState;
{ Kanalen als tekst: '1-4, 7, 9-10'; 'none' als er geen zijn. }
function VmChannelList(const AChannels: array of Integer): string;

{ Hoort deze parameter bij de routing (assign, sends, bustypes, bronnen, FX-returns, mute)? Dan verandert het overzicht. }
function VmIsRoutingParam(AScope: TVmScope; AOff: Integer): Boolean;

{ Het overzicht: een regel per bestemming (MIX, bussen, FX, uitgangen) met wat erin gaat. }
procedure VmRoutingReport(AModel: TVmModel; ALines: TStrings);

implementation

function VmIsRoutingParam(AScope: TVmScope; AOff: Integer): Boolean;
begin
  case AScope of
    vsChannel:
      Result := AOff in [pcInput, pcFx1Sw, pcFx2Sw, pcB12Sw, pcAux1Sw, pcAux2Sw, pcB34Sw, pcB56Sw, pcB78Sw,
        pcMute, pcAs12, pcAs34, pcAs56, pcAs78];
    vsCommon:
      Result := (AOff in [cmFx1Sw, cmFx1Loc, cmFx1RetMix, cmFx1Ret12, cmFx1Ret34, cmFx1Ret56, cmFx1Ret78,
        cmFx2Sw, cmFx2Loc, cmFx2RetMix, cmFx2Ret12, cmFx2Ret34, cmFx2Ret56, cmFx2Ret78, cmMasterSrc,
        cmMonSrc, cmBus12Type, cmBus34Type, cmBus56Type, cmBus78Type, cmDigASrc, cmDigBSrc]) or
        ((AOff >= cmTrack1Src) and (AOff < cmTrack1Src + 2 * VM_TRACKOUTS) and ((AOff - cmTrack1Src) mod 2 = 0));
  else
    Result := False;
  end;
end;

function VmInputName(AValue: Integer): string;
begin
  if (AValue >= 0) and (AValue <= 9) then Result := Format('IN %.2d', [AValue + 1])
  else if AValue = 10 then Result := 'DIN L'
  else if AValue = 11 then Result := 'DIN R'
  else if (AValue >= 12) and (AValue <= 19) then Result := 'TR ' + IntToStr(AValue - 11)
  else Result := '?';
end;

function VmInputShort(AValue: Integer): string;
begin
  if (AValue >= 0) and (AValue <= 9) then Result := 'I' + IntToStr(AValue + 1)
  else if AValue = 10 then Result := 'D-L'
  else if AValue = 11 then Result := 'D-R'
  else if (AValue >= 12) and (AValue <= 19) then Result := 'T' + IntToStr(AValue - 11)
  else Result := '?';
end;

function VmTrackSourceName(AValue: Integer): string;
begin
  if (AValue >= 0) and (AValue <= 7) then Result := 'Bus ' + IntToStr(AValue + 1)
  else if AValue = 8 then Result := 'Mix L'
  else if AValue = 9 then Result := 'Mix R'
  else if (AValue >= 10) and (AValue <= 29) then Result := 'Ch ' + IntToStr(AValue - 9)
  else Result := '?';
end;

function VmDigitalSourceName(AValue: Integer): string;
const
  cNames: array[0..5] of string = ('Bus 1/2', 'Bus 3/4', 'Bus 5/6', 'Bus 7/8', 'MIX', 'MON');
begin
  if (AValue >= 0) and (AValue <= 5) then Result := cNames[AValue] else Result := '?';
end;

function VmMonitorSourceName(AValue: Integer): string;
const
  cNames: array[0..7] of string = ('Master', 'Bus 1', 'Bus 2', 'Bus 3/4', 'Bus 5/6', 'Bus 7/8',
    'FX Send 1', 'FX Send 2');
begin
  if (AValue >= 0) and (AValue <= 7) then Result := cNames[AValue] else Result := '?';
end;

function VmMasterSourceName(AValue: Integer): string;
begin
  if AValue = 0 then Result := 'MIX' else Result := 'MON';
end;

function VmLocationName(AValue: Integer; const AZero: string): string;
begin
  if AValue = 0 then Result := AZero
  else if (AValue >= 1) and (AValue <= 20) then Result := 'Ch ' + IntToStr(AValue)
  else if AValue = 21 then Result := 'Master'
  else Result := '?';
end;

function VmBusTypeCount(ABus: Integer): Integer;
begin
  if ABus = 0 then Result := 3 else Result := 2;
end;

function VmBusTypeName(ABus, AValue: Integer): string;
begin
  case AValue of
    0: Result := 'BUS';
    1: Result := 'SEND S';
    2: Result := 'SEND M';
  else
    Result := '?';
  end;
end;

function VmSendName(AValue: Integer): string;
begin
  case AValue of
    0: Result := 'Off';
    1: Result := 'Pre';
    2: Result := 'Pst';
  else
    Result := '?';
  end;
end;

function VmChannelFeedsBus(AModel: TVmModel; ACh, ABus: Integer): Boolean;
begin
  if AModel.Get(vsCommon, 0, BusTypeOff[ABus]) = 0 then
    Result := AModel.Get(vsChannel, ACh, BusAssignOff[ABus]) <> 0
  else
    Result := AModel.Get(vsChannel, ACh, BusSendSwOff[ABus]) <> 0;
end;

function VmBusSendState(AModel: TVmModel; ACh, ABus: Integer): TVmSendState;
begin
  Result := TVmSendState(AModel.Get(vsChannel, ACh, BusSendSwOff[ABus]));
end;

function VmChannelList(const AChannels: array of Integer): string;
var
  i, lStart, lPrev: Integer;

  procedure Flush;
  begin
    if Result <> '' then Result := Result + ', ';
    if lStart = lPrev then
      Result := Result + IntToStr(lStart)
    else
      Result := Result + IntToStr(lStart) + '-' + IntToStr(lPrev);
  end;

begin
  Result := '';
  if Length(AChannels) = 0 then Exit('none');
  lStart := AChannels[0];
  lPrev := lStart;
  for i := 1 to High(AChannels) do
    if AChannels[i] = lPrev + 1 then
      lPrev := AChannels[i]
    else
    begin
      Flush;
      lStart := AChannels[i];
      lPrev := lStart;
    end;
  Flush;
end;

procedure VmRoutingReport(AModel: TVmModel; ALines: TStrings);
var
  lList: array of Integer;
  lBus, lCh, lN, lT, lSw: Integer;
  lText: string;

  procedure Reset;
  begin
    SetLength(lList, 0);
    lN := 0;
  end;

  procedure Push(ACh: Integer);
  begin
    SetLength(lList, lN + 1);
    lList[lN] := ACh;
    Inc(lN);
  end;

begin
  ALines.Clear;

  // MIX: alle kanalen die niet gedempt zijn, plus de FX-returns
  Reset;
  for lCh := 1 to VM_CHANNELS do
    if AModel.Get(vsChannel, lCh, pcMute) = 0 then Push(lCh);
  lText := 'MIX  <-  ch ' + VmChannelList(lList);
  if (AModel.Get(vsCommon, 0, cmFx1Sw) <> 0) and (AModel.Get(vsCommon, 0, cmFx1RetMix) <> 0) then
    lText := lText + ' + FX1';
  if (AModel.Get(vsCommon, 0, cmFx2Sw) <> 0) and (AModel.Get(vsCommon, 0, cmFx2RetMix) <> 0) then
    lText := lText + ' + FX2';
  ALines.Add(lText);

  // de bussen
  for lBus := 0 to VM_BUS_PAIRS - 1 do
  begin
    lT := AModel.Get(vsCommon, 0, BusTypeOff[lBus]);
    if (lBus = 0) and (lT = 2) then
    begin
      Reset;
      for lCh := 1 to VM_CHANNELS do
        if AModel.Get(vsChannel, lCh, pcAux1Sw) <> 0 then Push(lCh);
      ALines.Add('AUX 1 (' + BusPairName[0] + ' SEND M)  <-  ch ' + VmChannelList(lList));
      Reset;
      for lCh := 1 to VM_CHANNELS do
        if AModel.Get(vsChannel, lCh, pcAux2Sw) <> 0 then Push(lCh);
      ALines.Add('AUX 2 (' + BusPairName[0] + ' SEND M)  <-  ch ' + VmChannelList(lList));
      Continue;
    end;
    Reset;
    for lCh := 1 to VM_CHANNELS do
      if VmChannelFeedsBus(AModel, lCh, lBus) then Push(lCh);
    lText := Format('%s (%s)  <-  ch %s', [BusPairName[lBus], VmBusTypeName(lBus, lT), VmChannelList(lList)]);
    if (AModel.Get(vsCommon, 0, cmFx1Sw) <> 0) and (AModel.Get(vsCommon, 0, Fx1RetBusOff[lBus]) <> 0) then
      lText := lText + ' + FX1';
    if (AModel.Get(vsCommon, 0, cmFx2Sw) <> 0) and (AModel.Get(vsCommon, 0, Fx2RetBusOff[lBus]) <> 0) then
      lText := lText + ' + FX2';
    ALines.Add(lText);
  end;

  // FX-sends
  Reset;
  for lCh := 1 to VM_CHANNELS do
    if AModel.Get(vsChannel, lCh, pcFx1Sw) <> 0 then Push(lCh);
  lSw := AModel.Get(vsCommon, 0, cmFx1Loc);
  if lSw = 0 then
    ALines.Add('FX1 (send/return)  <-  ch ' + VmChannelList(lList))
  else
    ALines.Add('FX1 (insert on ' + VmLocationName(lSw, '') + ')');
  Reset;
  for lCh := 1 to VM_CHANNELS do
    if AModel.Get(vsChannel, lCh, pcFx2Sw) <> 0 then Push(lCh);
  lSw := AModel.Get(vsCommon, 0, cmFx2Loc);
  if lSw = 0 then
    ALines.Add('FX2 (send/return)  <-  ch ' + VmChannelList(lList))
  else
    ALines.Add('FX2 (insert on ' + VmLocationName(lSw, '') + ')');

  // de uitgangen
  for lN := 1 to VM_TRACKOUTS do
    ALines.Add(Format('Track Out %d  <-  %s', [lN,
      VmTrackSourceName(AModel.Get(vsCommon, 0, cmTrack1Src + 2 * (lN - 1)))]));
  ALines.Add('Digital Out A  <-  ' + VmDigitalSourceName(AModel.Get(vsCommon, 0, cmDigASrc)));
  ALines.Add('Digital Out B  <-  ' + VmDigitalSourceName(AModel.Get(vsCommon, 0, cmDigBSrc)));
  ALines.Add('Master  <-  ' + VmMasterSourceName(AModel.Get(vsCommon, 0, cmMasterSrc)));
  ALines.Add('Monitor  <-  ' + VmMonitorSourceName(AModel.Get(vsCommon, 0, cmMonSrc)));
end;

end.
