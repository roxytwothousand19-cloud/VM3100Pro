unit uVmParams;

{$mode objfpc}{$H+}

{ De SysEx-parameters van de Roland VM-3100/VM-3100Pro als gewone gegevens (MIDI Implementation v1.01,
  sectie 2 "Data Transfer Address Map", model-ID 00 15). Geen MIDI-toegang en geen UI.

  Een adres is 3 bytes: 00 <blok> <offset>.
    blok 00        systeemparameters
    blok 10        mixer common (master, monitor, bussen, uitgangen, FX-returns, compressor- en FX-plek)
    blok 11..24    mixerkanaal 1..20
    blok 30, 32    compressor 1, 2
    (34, 36        FX1, FX2: algoritme en parameters, nog niet in deze editor)

  Waarden met een min-teken (compressor, dB) staan in de data als 7-bit tweecomplement: -60 dB is 44H. }

interface

uses
  SysUtils, uRolandSysEx;

const
  VM_CHANNELS = 20;
  VM_COMPS = 2;
  VM_FX = 2;                      // de twee effectblokken (00 34 00 en 00 36 00)
  fxAlgorithm = $0A;              // offset van het algoritmenummer; daarna de parameters vanaf $0B
  VM_TRACKOUTS = 8;
  VM_BUS_PAIRS = 4;
  VM_DEVICE_ALL = $7F;

type
  TVmScope = (vsSystem, vsCommon, vsChannel, vsComp, vsFx);

  TVmParam = record
    Name: string;
    Scope: TVmScope;
    Off: Byte;
    Min, Max, Def: Integer;
    Signed: Boolean;              // in de data als 7-bit tweecomplement
    ReadOnly: Boolean;
  end;

const
  // ---- kanaal (blok 11..24) ----
  pcInput = $00; pcAtt = $01; pcPhase = $02; pcEqSw = $03;
  pcEqHiF = $05; pcEqHiG = $06; pcEqMidF = $07; pcEqMidG = $08; pcEqMidQ = $09;
  pcEqLoF = $0A; pcEqLoG = $0B; pcLevel = $0C; pcPan = $0D; pcLinkPan = $0F;
  pcFx1Sw = $10; pcFx1Lv = $11; pcFx2Sw = $13; pcFx2Lv = $14;
  pcB12Sw = $16; pcB12Lv = $17; pcAux1Sw = $19; pcAux1Lv = $1A; pcAux2Sw = $1B; pcAux2Lv = $1C;
  pcB34Sw = $1D; pcB34Lv = $1E; pcB56Sw = $20; pcB56Lv = $21; pcB78Sw = $23; pcB78Lv = $24;
  pcLink = $26; pcMute = $27;
  pcAs12 = $29; pcAs34 = $2A; pcAs56 = $2B; pcAs78 = $2C;
  PC_LAST = $2C;

  // ---- common (blok 10) ----
  cmComp1Sw = $00; cmComp1Loc = $02; cmComp2Sw = $04; cmComp2Loc = $06;
  cmFx1Sw = $08; cmFx1Loc = $0B; cmFx1In = $0C; cmFx1Out = $0E;
  cmFx1RetMix = $10; cmFx1Ret12 = $11; cmFx1Ret34 = $12; cmFx1Ret56 = $13; cmFx1Ret78 = $14;
  cmFx2Sw = $18; cmFx2Loc = $1B; cmFx2In = $1C; cmFx2Out = $1E;
  cmFx2RetMix = $20; cmFx2Ret12 = $21; cmFx2Ret34 = $22; cmFx2Ret56 = $23; cmFx2Ret78 = $24;
  cmMasterSrc = $28; cmMasterLv = $29; cmMasterBal = $2A;
  cmMonSrc = $2B; cmMonLv = $2C; cmMonBal = $2D;
  cmBus12Type = $2E; cmAux12Lv = $30; cmAux12Bal = $31; cmAux1Lv = $32; cmAux2Lv = $33;
  cmBus34Type = $34; cmBusOutLv = $36; cmBusOutBal = $37;
  cmBus56Type = $38; cmDigASrc = $39; cmDigALv = $3A; cmDigABal = $3B;
  cmBus78Type = $3C; cmDigBSrc = $3D; cmDigBLv = $3E; cmDigBBal = $3F;
  cmTrack1Src = $40;            // + 2 * (n - 1); het niveau staat een byte verder
  cmDigInMon = $50;
  CM_LAST = $50;

  // ---- compressor (blok 30, 32) ----
  coLink = $0B; coThr = $0C; coAtk = $0D; coRel = $0E; coRatio = $0F; coLevel = $10;
  CO_LAST = $10;

  // ---- systeem (blok 00) ----
  syMasterClock = $00; syPhantom = $01; syPeakHold = $02; syMeterSel = $03; sySoloMode = $04;
  syContrast = $05; syFootType = $06; syFootFunc = $07; syJumpScreen = $08; syFaderMatch = $09;
  syShiftLock = $0A; sySwHold = $0B; syScreenJump = $0C; syDigCopy = $0D; syEffKnob = $0E;
  sySceneItems = $0F; sySceneSpeed = $10; syBoost910 = $11; syBoost1112 = $12; syEqMatch = $13;
  syMidiCtlType = $20; syMidiCtlCh = $21; syMidiCcType = $22; syMidiDevId = $23; syMidiLocal = $24;
  syMidiSceneCh = $25; syMidiOutThru = $26; syMidiTimingMon = $27; syMidiTimingBeat = $28;
  syMidiTransport = $29; syMidiLocate = $2A; syMidiShiftKey = $2B;
  SY_LAST = $2B;

  VM_CTL_SYSEX = 3;             // MIDI Control Type: OFF, C.C., NRPN, SYS-EX

var
  VmParams: array of TVmParam;

function VmFindParam(AScope: TVmScope; AOff: Integer): Integer;       // index in VmParams, of -1
function VmParam(AScope: TVmScope; AOff: Integer): TVmParam;         // fout als hij niet bestaat
function VmAddr(AScope: TVmScope; APart, AOff: Integer): Integer;
{ Omgekeerd: False als het adres in geen bekend blok ligt. APart is 0 voor systeem en common. }
function VmDecodeAddr(AAddress: Integer; out AScope: TVmScope; out APart, AOff: Integer): Boolean;
function VmEncode(const AParam: TVmParam; AValue: Integer): Byte;
function VmDecode(const AParam: TVmParam; AData: Integer): Integer;
function VmPartCount(AScope: TVmScope): Integer;                     // 1 voor systeem/common
function VmScopeName(AScope: TVmScope; APart: Integer): string;
function VmDefaultValue(AScope: TVmScope; AOff: Integer): Integer;

{ De sleutel die de wachtrij gebruikt: een nieuw bericht voor hetzelfde adres vervangt een wachtend. }
const
  VM_BLOCK_SYSTEM = $00;
  VM_BLOCK_COMMON = $10;

implementation

var
  gIndex: array[TVmScope, 0..127] of SmallInt;

procedure Add(AScope: TVmScope; AOff: Integer; const AName: string; AMin, AMax, ADef: Integer;
  ASigned: Boolean = False; AReadOnly: Boolean = False);
var
  lN: Integer;
begin
  lN := Length(VmParams);
  SetLength(VmParams, lN + 1);
  with VmParams[lN] do
  begin
    Name := AName; Scope := AScope; Off := AOff; Min := AMin; Max := AMax; Def := ADef;
    Signed := ASigned; ReadOnly := AReadOnly;
  end;
  gIndex[AScope, AOff] := lN;
end;

procedure AddFx(AOff: Integer; const AFx: string; ABase: Integer);
begin
  Add(vsCommon, ABase + $00, AFx + ' Switch', 0, 1, 0);
  Add(vsCommon, ABase + $03, AFx + ' Location', 0, 21, 0);
  Add(vsCommon, ABase + $04, AFx + ' Input Level', 0, 127, 100);
  Add(vsCommon, ABase + $06, AFx + ' Output Level', 0, 127, 100);
  Add(vsCommon, ABase + $08, AFx + ' Return To MIX', 0, 1, 1);
  Add(vsCommon, ABase + $09, AFx + ' Return To Bus 1/2', 0, 1, 0);
  Add(vsCommon, ABase + $0A, AFx + ' Return To Bus 3/4', 0, 1, 0);
  Add(vsCommon, ABase + $0B, AFx + ' Return To Bus 5/6', 0, 1, 0);
  Add(vsCommon, ABase + $0C, AFx + ' Return To Bus 7/8', 0, 1, 0);
end;

procedure Build;
var
  i: Integer;
begin
  // ---- kanaal ----
  Add(vsChannel, pcInput, 'Input Source', 0, 19, 0);
  Add(vsChannel, pcAtt, 'Input Attenuator', 0, 4, 4);
  Add(vsChannel, pcPhase, 'Input Phase', 0, 1, 0);
  Add(vsChannel, pcEqSw, 'EQ Switch', 0, 1, 0);
  Add(vsChannel, pcEqHiF, 'EQ High Frequency', 0, 127, 96);
  Add(vsChannel, pcEqHiG, 'EQ High Gain', 0, 127, $40);
  Add(vsChannel, pcEqMidF, 'EQ Mid Frequency', 0, 127, 64);
  Add(vsChannel, pcEqMidG, 'EQ Mid Gain', 0, 127, $40);
  Add(vsChannel, pcEqMidQ, 'EQ Mid Q', 0, 127, $15);
  Add(vsChannel, pcEqLoF, 'EQ Low Frequency', 0, 127, 32);
  Add(vsChannel, pcEqLoG, 'EQ Low Gain', 0, 127, $40);
  Add(vsChannel, pcLevel, 'Level', 0, 127, 100);
  Add(vsChannel, pcPan, 'Pan', 1, 127, 64);
  Add(vsChannel, pcLinkPan, 'Link Pan Offset', 1, 127, 64);
  Add(vsChannel, pcFx1Sw, 'FX1 Send', 0, 2, 0);
  Add(vsChannel, pcFx1Lv, 'FX1 Send Level', 0, 127, 0);
  Add(vsChannel, pcFx2Sw, 'FX2 Send', 0, 2, 0);
  Add(vsChannel, pcFx2Lv, 'FX2 Send Level', 0, 127, 0);
  Add(vsChannel, pcB12Sw, 'Bus 1/2 Send', 0, 2, 0);
  Add(vsChannel, pcB12Lv, 'Bus 1/2 Send Level', 0, 127, 0);
  Add(vsChannel, pcAux1Sw, 'AUX 1 Send', 0, 2, 0);
  Add(vsChannel, pcAux1Lv, 'AUX 1 Send Level', 0, 127, 0);
  Add(vsChannel, pcAux2Sw, 'AUX 2 Send', 0, 2, 0);
  Add(vsChannel, pcAux2Lv, 'AUX 2 Send Level', 0, 127, 0);
  Add(vsChannel, pcB34Sw, 'Bus 3/4 Send', 0, 2, 0);
  Add(vsChannel, pcB34Lv, 'Bus 3/4 Send Level', 0, 127, 0);
  Add(vsChannel, pcB56Sw, 'Bus 5/6 Send', 0, 2, 0);
  Add(vsChannel, pcB56Lv, 'Bus 5/6 Send Level', 0, 127, 0);
  Add(vsChannel, pcB78Sw, 'Bus 7/8 Send', 0, 2, 0);
  Add(vsChannel, pcB78Lv, 'Bus 7/8 Send Level', 0, 127, 0);
  Add(vsChannel, pcLink, 'Link', 0, 1, 0);
  Add(vsChannel, pcMute, 'Mute', 0, 1, 0);
  Add(vsChannel, pcAs12, 'Assign Bus 1/2', 0, 1, 0);
  Add(vsChannel, pcAs34, 'Assign Bus 3/4', 0, 1, 0);
  Add(vsChannel, pcAs56, 'Assign Bus 5/6', 0, 1, 0);
  Add(vsChannel, pcAs78, 'Assign Bus 7/8', 0, 1, 0);

  // ---- common ----
  Add(vsCommon, cmComp1Sw, 'Comp 1 Switch', 0, 1, 0);
  Add(vsCommon, cmComp1Loc, 'Comp 1 Location', 0, 21, 0);
  Add(vsCommon, cmComp2Sw, 'Comp 2 Switch', 0, 1, 0);
  Add(vsCommon, cmComp2Loc, 'Comp 2 Location', 0, 21, 0);
  AddFx(0, 'FX1', cmFx1Sw);
  AddFx(0, 'FX2', cmFx2Sw);
  Add(vsCommon, cmMasterSrc, 'Master Source', 0, 1, 0);
  Add(vsCommon, cmMasterLv, 'Master Level', 0, 127, 100);
  Add(vsCommon, cmMasterBal, 'Master Balance', 1, 127, 64);
  Add(vsCommon, cmMonSrc, 'Monitor Source', 0, 7, 0);
  Add(vsCommon, cmMonLv, 'Monitor Level', 0, 127, 100);
  Add(vsCommon, cmMonBal, 'Monitor Balance', 1, 127, 64);
  Add(vsCommon, cmBus12Type, 'Bus 1/2 Type', 0, 2, 0);
  Add(vsCommon, cmAux12Lv, 'AUX 1/2 Send Level', 0, 127, 100);
  Add(vsCommon, cmAux12Bal, 'AUX 1/2 Send Balance', 1, 127, 64);
  Add(vsCommon, cmAux1Lv, 'AUX 1 Send Level', 0, 127, 100);
  Add(vsCommon, cmAux2Lv, 'AUX 2 Send Level', 0, 127, 100);
  Add(vsCommon, cmBus34Type, 'Bus 3/4 Type', 0, 1, 0);
  Add(vsCommon, cmBusOutLv, 'BUS OUT Level', 0, 127, 100);
  Add(vsCommon, cmBusOutBal, 'BUS OUT Balance', 1, 127, 64);
  Add(vsCommon, cmBus56Type, 'Bus 5/6 Type', 0, 1, 0);
  Add(vsCommon, cmDigASrc, 'Digital Out A Source', 0, 5, 4);
  Add(vsCommon, cmDigALv, 'Digital Out A Level', 0, 127, 100);
  Add(vsCommon, cmDigABal, 'Digital Out A Balance', 1, 127, 64);
  Add(vsCommon, cmBus78Type, 'Bus 7/8 Type', 0, 1, 0);
  Add(vsCommon, cmDigBSrc, 'Digital Out B Source', 0, 5, 4);
  Add(vsCommon, cmDigBLv, 'Digital Out B Level', 0, 127, 100);
  Add(vsCommon, cmDigBBal, 'Digital Out B Balance', 1, 127, 64);
  for i := 1 to VM_TRACKOUTS do
  begin
    Add(vsCommon, cmTrack1Src + 2 * (i - 1), Format('Track Out %d Source', [i]), 0, 29, i - 1);
    Add(vsCommon, cmTrack1Src + 2 * (i - 1) + 1, Format('Track Out %d Level', [i]), 0, 127, 100);
  end;
  Add(vsCommon, cmDigInMon, 'Digital In Monitor', 0, 1, 0);

  // ---- compressor ----
  Add(vsComp, coLink, 'Compressor Link', 0, 1, 0);
  Add(vsComp, coThr, 'Compressor Threshold', -60, 0, -20, True);
  Add(vsComp, coAtk, 'Compressor Attack', 0, 100, 20);
  Add(vsComp, coRel, 'Compressor Release', 0, 100, 40);
  Add(vsComp, coRatio, 'Compressor Ratio', 0, 3, 1);
  Add(vsComp, coLevel, 'Compressor Level', -60, 12, 0, True);

  // ---- effectblokken: ruwe bytes, de pagina geeft ze betekenis per algoritme (uVmFxData) ----
  for i := 0 to $3F do
    if i <= 9 then Add(vsFx, i, 'Patch Name ' + IntToStr(i + 1), 32, 127, 32)
    else if i = fxAlgorithm then Add(vsFx, i, 'Algorithm', 0, 51, 0)
    else Add(vsFx, i, 'Parameter ' + IntToHex(i, 2), 0, 127, 0);

  // ---- systeem ----
  Add(vsSystem, syMasterClock, 'Master Clock', 0, 3, 0);
  Add(vsSystem, syPhantom, 'Phantom Power', 0, 1, 0);
  Add(vsSystem, syPeakHold, 'Peak Hold', 0, 1, 0);
  Add(vsSystem, syMeterSel, 'Meter Select', 0, 1, 0);
  Add(vsSystem, sySoloMode, 'Solo Mode', 0, 3, 0);
  Add(vsSystem, syContrast, 'Display Contrast', 0, 15, 8);
  Add(vsSystem, syFootType, 'Foot Switch Type', 0, 2, 0);
  Add(vsSystem, syFootFunc, 'Foot Switch Function', 0, 4, 0);
  Add(vsSystem, syJumpScreen, 'Jump To Screen', 0, 1, 0);
  Add(vsSystem, syFaderMatch, 'Fader Controller Match', 0, 1, 0);
  Add(vsSystem, syShiftLock, 'Shift Lock', 0, 2, 0);
  Add(vsSystem, sySwHold, 'Switch Hold Time', 0, 3, 1);
  Add(vsSystem, syScreenJump, 'Screen Jump', 0, 1, 0);
  Add(vsSystem, syDigCopy, 'Digital Copy Protect', 0, 2, 0);
  Add(vsSystem, syEffKnob, 'Effects Knob', 0, 1, 0);
  Add(vsSystem, sySceneItems, 'Scene Item Select', 0, 127, 127);
  Add(vsSystem, sySceneSpeed, 'Scene Speed', 0, 100, 0);
  Add(vsSystem, syBoost910, 'Digital Boost 9/10 Ch', 0, 1, 0);
  Add(vsSystem, syBoost1112, 'Digital Boost 11/12 Ch', 0, 1, 0);
  Add(vsSystem, syEqMatch, 'EQ Controller Match', 0, 1, 0);
  Add(vsSystem, syMidiCtlType, 'MIDI Control Type', 0, 3, 3);
  Add(vsSystem, syMidiCtlCh, 'MIDI Control Channel', 0, 15, 0);
  Add(vsSystem, syMidiCcType, 'MIDI C.C. Type', 0, 1, 0);
  Add(vsSystem, syMidiDevId, 'MIDI Device ID', 0, 31, 16, False, True);
  Add(vsSystem, syMidiLocal, 'MIDI Local Switch', 0, 1, 1);
  Add(vsSystem, syMidiSceneCh, 'MIDI Scene Rx Channel', 0, 15, 0);
  Add(vsSystem, syMidiOutThru, 'MIDI Out/Thru', 0, 1, 0, False, True);
  Add(vsSystem, syMidiTimingMon, 'MIDI Timing Monitor', 0, 1, 0);
  Add(vsSystem, syMidiTimingBeat, 'MIDI Timing Monitor Beat', 0, 63, 0);
  Add(vsSystem, syMidiTransport, 'MIDI Transport', 0, 5, 0);
  Add(vsSystem, syMidiLocate, 'MIDI Locate Type', 0, 1, 0);
  Add(vsSystem, syMidiShiftKey, 'MIDI Shift Key', 0, 127, 0);
end;

function VmFindParam(AScope: TVmScope; AOff: Integer): Integer;
begin
  if (AOff < 0) or (AOff > 127) then Exit(-1);
  Result := gIndex[AScope, AOff];
end;

function VmParam(AScope: TVmScope; AOff: Integer): TVmParam;
var
  lI: Integer;
begin
  lI := VmFindParam(AScope, AOff);
  if lI < 0 then
    raise Exception.CreateFmt('Unknown VM-3100 parameter (scope %d, offset %.2x)', [Ord(AScope), AOff]);
  Result := VmParams[lI];
end;

function VmDefaultValue(AScope: TVmScope; AOff: Integer): Integer;
var
  lI: Integer;
begin
  lI := VmFindParam(AScope, AOff);
  if lI < 0 then Result := 0 else Result := VmParams[lI].Def;
end;

function VmPartCount(AScope: TVmScope): Integer;
begin
  case AScope of
    vsChannel: Result := VM_CHANNELS;
    vsComp: Result := VM_COMPS;
    vsFx: Result := VM_FX;
  else
    Result := 1;
  end;
end;

function VmAddr(AScope: TVmScope; APart, AOff: Integer): Integer;
var
  lBlock: Integer;
begin
  case AScope of
    vsSystem: lBlock := $00;
    vsCommon: lBlock := $10;
    vsChannel: lBlock := $10 + APart;
    vsComp: lBlock := $30 + (APart - 1) * 2;
    vsFx: lBlock := $34 + (APart - 1) * 2;
  else
    lBlock := 0;
  end;
  Result := RolandAddr([$00, lBlock, AOff]);
end;

function VmDecodeAddr(AAddress: Integer; out AScope: TVmScope; out APart, AOff: Integer): Boolean;
var
  lBlock: Integer;
begin
  Result := True;
  APart := 0;
  AOff := AAddress and $7F;
  lBlock := (AAddress shr 7) and $7F;
  if (AAddress shr 14) <> 0 then Exit(False);
  if lBlock = $00 then AScope := vsSystem
  else if lBlock = $10 then AScope := vsCommon
  else if (lBlock >= $11) and (lBlock <= $10 + VM_CHANNELS) then
  begin
    AScope := vsChannel;
    APart := lBlock - $10;
  end
  else if (lBlock = $30) or (lBlock = $32) then
  begin
    AScope := vsComp;
    APart := (lBlock - $30) div 2 + 1;
  end
  else if (lBlock = $34) or (lBlock = $36) then
  begin
    AScope := vsFx;
    APart := (lBlock - $34) div 2 + 1;
  end
  else
    Result := False;
end;

function VmEncode(const AParam: TVmParam; AValue: Integer): Byte;
begin
  if AValue < AParam.Min then AValue := AParam.Min;
  if AValue > AParam.Max then AValue := AParam.Max;
  if AParam.Signed then
    Result := (AValue + 128) and $7F
  else
    Result := AValue;
end;

function VmDecode(const AParam: TVmParam; AData: Integer): Integer;
begin
  if AParam.Signed and (AData >= $40) then
    Result := AData - 128
  else
    Result := AData;
end;

function VmScopeName(AScope: TVmScope; APart: Integer): string;
begin
  case AScope of
    vsSystem: Result := 'system';
    vsCommon: Result := 'common';
    vsChannel: Result := 'ch ' + IntToStr(APart);
    vsComp: Result := 'comp ' + IntToStr(APart);
    vsFx: Result := 'fx ' + IntToStr(APart);
  end;
end;

initialization
  FillChar(gIndex, SizeOf(gIndex), $FF);
  Build;

end.
