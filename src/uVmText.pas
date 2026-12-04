unit uVmText;

{$mode objfpc}{$H+}

{ De tekst van een waarde zoals je hem op het apparaat zou lezen: balans als L/R, EQ in Hz en dB, namen van
  bronnen, Pre/Pst. Geen UI en geen MIDI, zodat het te testen is. }

interface

uses
  SysUtils, uVmParams, uVmEq, uVmRouting;

function VmBalanceText(AValue: Integer): string;                 // 1..127 -> 'L63' .. 'C' .. 'R63'
{ Het niveau van een fader (0..127) in dB: 100 = 0 dB, 127 = +6, 0 = -inf. De tabel van het apparaat staat niet in de
  MIDI Implementation; dit is een benadering tussen vaste punten. }
function VmLevelDb(AValue: Integer): Double;
function VmLevelText(AValue: Integer): string;
function VmValueText(AScope: TVmScope; AOff, AValue: Integer): string;
{ De naam van een parameter met zijn deel: 'Ch 3  Level'. }
function VmParamTitle(AScope: TVmScope; APart, AOff: Integer): string;
{ De namen van de keuzes van een parameter met een kleine lijst (leeg als het geen keuzeparameter is). }
function VmChoiceCount(AScope: TVmScope; AOff: Integer): Integer;
function VmChoiceName(AScope: TVmScope; AOff, AValue: Integer): string;

implementation

function VmLevelDb(AValue: Integer): Double;
const
  X: array[0..4] of Integer = (1, 15, 50, 75, 100);
  Y: array[0..4] of Double = (-60, -40, -20, -10, 0);
var
  i: Integer;
begin
  if AValue >= 100 then Exit((AValue - 100) * 6 / 27);
  if AValue <= 1 then Exit(-60);
  for i := 1 to 4 do
    if AValue <= X[i] then
      Exit(Y[i - 1] + (Y[i] - Y[i - 1]) * (AValue - X[i - 1]) / (X[i] - X[i - 1]));
  Result := 0;
end;

function VmLevelText(AValue: Integer): string;
begin
  if AValue <= 0 then Exit('-inf');
  Result := FormatFloat('0.0', VmLevelDb(AValue));
  if (AValue > 100) then Result := '+' + Result;
end;

function VmBalanceText(AValue: Integer): string;
begin
  if AValue = 64 then Result := 'C'
  else if AValue < 64 then Result := 'L' + IntToStr(64 - AValue)
  else Result := 'R' + IntToStr(AValue - 64);
end;

const
  cAtt: array[0..4] of Integer = (-18, -12, -6, -3, 0);

type
  TNames = array of string;

function Names(const A: array of string): TNames;
var
  i: Integer;
begin
  SetLength(Result, Length(A));
  for i := 0 to High(A) do Result[i] := A[i];
end;

function ChoiceNames(AScope: TVmScope; AOff: Integer): TNames;
begin
  SetLength(Result, 0);
  case AScope of
    vsSystem:
      case AOff of
        syMasterClock: Result := Names(['INTERNAL', 'DIN-A', 'DIN-B', 'RMDB-2']);
        syMeterSel: Result := Names(['Pre', 'Pst']);
        sySoloMode: Result := Names(['PreEQ', 'PostEQ', 'AFL', 'InPlace']);
        syFootType: Result := Names(['NORMAL', 'REVERSE', 'GPI']);
        syFootFunc: Result := Names(['SCENE+', 'SCENE-', 'ALL MUTE', 'SHIFT', 'JUMP SCR']);
        syJumpScreen: Result := Names(['EQ', 'PAN']);
        syFaderMatch, syEqMatch: Result := Names(['JUMP', 'NULL']);
        syShiftLock: Result := Names(['OFF', 'ONCE', 'ON']);
        sySwHold: Result := Names(['0.5 s', '1.0 s', '1.5 s', '2.0 s']);
        syDigCopy: Result := Names(['THRU', 'OFF', 'ON']);
        syMidiCtlType: Result := Names(['OFF', 'C.C.', 'NRPN', 'SYS-EX']);
        syMidiCcType: Result := Names(['MONO', 'MULTI']);
        syMidiOutThru: Result := Names(['OUT', 'THRU']);
        syMidiTransport: Result := Names(['OFF', 'SEQUENCER', 'RECORDER', 'USER 1', 'USER 2', 'USER 3']);
        syMidiLocate: Result := Names(['MEASURE', 'TIMECODE']);
      end;
    vsCommon:
      case AOff of
        cmMasterSrc: Result := Names(['MIX', 'MON']);
        cmMonSrc: Result := Names(['Master', 'Bus 1', 'Bus 2', 'Bus 3/4', 'Bus 5/6', 'Bus 7/8', 'FX Send 1', 'FX Send 2']);
        cmBus12Type: Result := Names(['BUS', 'SEND S', 'SEND M']);
        cmBus34Type, cmBus56Type, cmBus78Type: Result := Names(['BUS', 'SEND S']);
        cmDigASrc, cmDigBSrc: Result := Names(['Bus 1/2', 'Bus 3/4', 'Bus 5/6', 'Bus 7/8', 'MIX', 'MON']);
      end;
    vsComp:
      if AOff = coRatio then Result := Names(['1.5:1', '2:1', '4:1', '100:1']);
  end;
end;

function VmChoiceCount(AScope: TVmScope; AOff: Integer): Integer;
begin
  Result := Length(ChoiceNames(AScope, AOff));
end;

function VmChoiceName(AScope: TVmScope; AOff, AValue: Integer): string;
var
  lN: TNames;
begin
  lN := ChoiceNames(AScope, AOff);
  if (AValue >= 0) and (AValue < Length(lN)) then Result := lN[AValue] else Result := IntToStr(AValue);
end;

function VmValueText(AScope: TVmScope; AOff, AValue: Integer): string;
var
  lP: Integer;
begin
  if VmChoiceCount(AScope, AOff) > 0 then Exit(VmChoiceName(AScope, AOff, AValue));
  case AScope of
    vsChannel:
      case AOff of
        pcInput: Exit(VmInputName(AValue));
        pcAtt: if (AValue >= 0) and (AValue <= 4) then Exit(IntToStr(cAtt[AValue]) + ' dB');
        pcPhase: if AValue = 0 then Exit('NORM') else Exit('INV');
        pcPan, pcLinkPan: Exit(VmBalanceText(AValue));
        pcEqHiF: Exit(EqFreqText(ebHigh, AValue) + ' Hz');
        pcEqMidF: Exit(EqFreqText(ebMid, AValue) + ' Hz');
        pcEqLoF: Exit(EqFreqText(ebLow, AValue) + ' Hz');
        pcEqHiG, pcEqMidG, pcEqLoG: Exit(EqGainText(AValue));
        pcEqMidQ: Exit(EqQText(AValue));
        pcFx1Sw, pcFx2Sw, pcB12Sw, pcAux1Sw, pcAux2Sw, pcB34Sw, pcB56Sw, pcB78Sw: Exit(VmSendName(AValue));
      end;
    vsCommon:
      case AOff of
        cmMasterBal, cmMonBal, cmAux12Bal, cmBusOutBal, cmDigABal, cmDigBBal: Exit(VmBalanceText(AValue));
        cmComp1Loc, cmComp2Loc: Exit(VmLocationName(AValue, 'Off'));
        cmFx1Loc, cmFx2Loc: Exit(VmLocationName(AValue, 'Send/Return'));
      else
        if (AOff >= cmTrack1Src) and (AOff < cmTrack1Src + 2 * VM_TRACKOUTS) and
           ((AOff - cmTrack1Src) mod 2 = 0) then
          Exit(VmTrackSourceName(AValue));
      end;
    vsComp:
      case AOff of
        coThr, coLevel: Exit(IntToStr(AValue) + ' dB');
      end;
  end;
  lP := VmFindParam(AScope, AOff);
  if (lP >= 0) and (VmParams[lP].Max = 1) and (VmParams[lP].Min = 0) then
  begin
    if AValue = 0 then Exit('off') else Exit('on');
  end;
  Result := IntToStr(AValue);
end;

function VmParamTitle(AScope: TVmScope; APart, AOff: Integer): string;
var
  lI: Integer;
  lName: string;
begin
  lI := VmFindParam(AScope, AOff);
  if lI >= 0 then lName := VmParams[lI].Name else lName := Format('%.2x', [AOff]);
  case AScope of
    vsChannel: Result := Format('Ch %d  %s', [APart, lName]);
    vsComp: Result := Format('Comp %d  %s', [APart, lName]);
  else
    Result := lName;
  end;
end;

end.
