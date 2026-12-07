program TestVm;

{$mode objfpc}{$H+}

{ Controleert de logica van de VM-3100Pro-editor zonder scherm en zonder MIDI: adressen, codering,
  het model, het instellingenbestand, de EQ-tabellen en het routingoverzicht. Bouwen vanuit deze map:
    fpc -Fu..\src -Fu..\..\RolandShared -FE..\.build -FU..\.build TestVm.pas
  en dan ..\.build\TestVm.exe. De verwachte waarden komen uit de MIDI Implementation (versie 1.01). }

uses
  SysUtils, Classes, uRolandSysEx, uVmParams, uVmModel, uVmEq, uVmRouting, uVmText;

var
  gChecks, gFails: Integer;

procedure Check(ACond: Boolean; const AText: string);
begin
  Inc(gChecks);
  if not ACond then
  begin
    Inc(gFails);
    WriteLn('FAIL: ', AText);
  end;
end;

var
  lModel: TVmModel;
  lScope: TVmScope;
  lPart, lOff, lSkipped, i, lLoaded: Integer;
  lList: TStringList;
  lProfile: TRolandProfile;
  lMsg: TBytes;
  lDev: Byte;
  lAddr: Integer;
  lData: TBytes;
begin
  // ---- adressen ----
  Check(VmAddr(vsSystem, 0, $20) = RolandAddr([0, 0, $20]), 'system address');
  Check(VmAddr(vsCommon, 0, cmMasterLv) = RolandAddr([0, $10, $29]), 'common address');
  Check(VmAddr(vsChannel, 1, pcLevel) = RolandAddr([0, $11, $0C]), 'channel 1 level');
  Check(VmAddr(vsChannel, 20, pcMute) = RolandAddr([0, $24, $27]), 'channel 20 mute');
  Check(VmAddr(vsComp, 2, coThr) = RolandAddr([0, $32, $0C]), 'comp 2 threshold');
  Check(VmDecodeAddr(RolandAddr([0, $13, $0D]), lScope, lPart, lOff) and (lScope = vsChannel) and
    (lPart = 3) and (lOff = pcPan), 'decode channel 3 pan');
  Check(VmDecodeAddr(RolandAddr([0, $10, $40]), lScope, lPart, lOff) and (lScope = vsCommon) and
    (lOff = cmTrack1Src), 'decode common');
  Check(not VmDecodeAddr(RolandAddr([0, $25, 0]), lScope, lPart, lOff), 'block 25 is unknown');
  Check(VmDecodeAddr(RolandAddr([0, $32, $0F]), lScope, lPart, lOff) and (lScope = vsComp) and (lPart = 2),
    'decode comp 2');

  // ---- codering ----
  Check(VmEncode(VmParam(vsComp, coThr), -60) = $44, 'threshold -60 dB = 44H');
  Check(VmEncode(VmParam(vsComp, coThr), 0) = $00, 'threshold 0 dB = 00H');
  Check(VmDecode(VmParam(vsComp, coThr), $44) = -60, 'decode 44H = -60');
  Check(VmEncode(VmParam(vsComp, coLevel), 12) = $0C, 'level +12 dB = 0CH');
  Check(VmDecode(VmParam(vsComp, coLevel), $0C) = 12, 'decode 0CH = +12');
  Check(VmEncode(VmParam(vsChannel, pcLevel), 200) = 127, 'level is clamped');
  Check(VmFindParam(vsChannel, $04) = -1, 'reserved offsets are not parameters');
  Check(VmParam(vsCommon, cmTrack1Src + 14).Name = 'Track Out 8 Source', 'track out 8 source name');

  // ---- model, DT1 en instellingen ----
  lModel := TVmModel.Create;
  lList := TStringList.Create;
  try
    Check(not lModel.IsKnown(vsChannel, 3, pcLevel), 'unknown at start');
    Check(lModel.Get(vsChannel, 3, pcPan) = 64, 'default pan is centre');
    lProfile := RolandProfile([$00, $15], 3);
    lMsg := BuildDT1(lProfile, $10, VmAddr(vsChannel, 3, pcLevel), [90, 70]);
    Check(ParseDT1(lProfile, lMsg, lDev, lAddr, lData), 'DT1 parses');
    Check(lModel.ApplyDt1(lAddr, lData) = 2, 'both bytes known');   // level en pan liggen naast elkaar
    Check(lModel.Get(vsChannel, 3, pcLevel) = 90, 'level from device');
    Check(lModel.Get(vsChannel, 3, pcPan) = 70, 'pan from device');
    Check(lModel.IsKnown(vsChannel, 3, pcLevel), 'known after DT1');
    lMsg := BuildDT1(lProfile, $7F, VmAddr(vsComp, 1, coThr), [$44]);
    ParseDT1(lProfile, lMsg, lDev, lAddr, lData);
    lModel.ApplyDt1(lAddr, lData);
    Check(lModel.Get(vsComp, 1, coThr) = -60, 'signed value from device');
    // een DT1 met reserved-bytes ertussen slaat die over
    lModel.Reset;
    lMsg := BuildDT1(lProfile, $10, VmAddr(vsChannel, 1, pcEqSw), [1, 0, 5]);   // 03 (sw), 04 (reserved), 05
    ParseDT1(lProfile, lMsg, lDev, lAddr, lData);
    Check(lModel.ApplyDt1(lAddr, lData) = 2, 'reserved byte skipped');

    lModel.SetFromUser(vsChannel, 1, pcLevel, 80);
    lModel.SetFromUser(vsChannel, 2, pcMute, 1);
    lModel.SetFromUser(vsComp, 2, coRatio, 3);
    lModel.SetFromUser(vsCommon, 0, cmMasterLv, 110);
    lModel.SetFromUser(vsSystem, 0, syMidiDevId, 5);                  // alleen lezen: genegeerd
    Check(lModel.Get(vsSystem, 0, syMidiDevId) = 16, 'read-only parameter is not set');
    lModel.SaveToStrings(lList);
    Check(lList[0] = VM_SETTINGS_HEADER, 'settings header');
    Check(lList.IndexOf('ch 1|Level=80') >= 0, 'settings line ch 1');
    Check(lList.IndexOf('comp 2|Compressor Ratio=3') >= 0, 'settings line comp 2');
    Check(lList.IndexOf('common|Master Level=110') >= 0, 'settings line common');
    lLoaded := lList.Count - 1;
    lModel.Reset;
    Check(lModel.Get(vsChannel, 1, pcLevel) = 100, 'reset gives the default');
    lList.Add('ch 25|Level=3');           // geen kanaal 25
    lList.Add('ch 1|Nonsense=3');
    lList.Add('ch 1|Level=999');
    lList.Add('# comment');
    Check(lModel.LoadFromStrings(lList, lSkipped) = lLoaded, 'values loaded');
    Check(lSkipped = 3, 'invalid lines skipped');
    Check(lModel.Get(vsChannel, 1, pcLevel) = 80, 'level loaded');
    Check(lModel.Get(vsChannel, 2, pcMute) = 1, 'mute loaded');
    lList.Clear;
    lList.Add('not a settings file');
    Check(lModel.LoadFromStrings(lList, lSkipped) = -1, 'wrong header is refused');

    // ---- routing ----
    lModel.Reset;
    lModel.SetFromUser(vsChannel, 1, pcAs12, 1);
    lModel.SetFromUser(vsChannel, 2, pcAs12, 1);
    lModel.SetFromUser(vsChannel, 3, pcAs12, 1);
    lModel.SetFromUser(vsChannel, 5, pcAs12, 1);
    Check(VmChannelFeedsBus(lModel, 2, 0), 'BUS type uses assign');
    Check(not VmChannelFeedsBus(lModel, 4, 0), 'ch 4 is not assigned');
    lModel.SetFromUser(vsChannel, 4, pcB12Sw, 1);
    Check(not VmChannelFeedsBus(lModel, 4, 0), 'send is ignored while the bus is of type BUS');
    lModel.SetFromUser(vsCommon, 0, cmBus12Type, 1);          // SEND S
    Check(VmChannelFeedsBus(lModel, 4, 0), 'send type uses the send switch');
    Check(not VmChannelFeedsBus(lModel, 2, 0), 'assign is ignored while the bus is a send');
    Check(VmBusSendState(lModel, 4, 0) = ssPre, 'send state Pre');
    lModel.SetFromUser(vsCommon, 0, cmBus12Type, 0);
    lModel.SetFromUser(vsCommon, 0, cmFx1Sw, 1);
    lModel.SetFromUser(vsCommon, 0, cmFx1Ret12, 1);
    lModel.SetFromUser(vsChannel, 20, pcMute, 1);
    VmRoutingReport(lModel, lList);
    Check(lList[0] = 'MIX  <-  ch 1-19 + FX1', 'MIX line: ' + lList[0]);
    Check(lList[1] = 'Bus 1/2 (BUS)  <-  ch 1-3, 5 + FX1', 'bus 1/2 line: ' + lList[1]);
    Check(lList[2] = 'Bus 3/4 (BUS)  <-  ch none', 'bus 3/4 line: ' + lList[2]);
    Check(lList.IndexOf('Track Out 1  <-  Bus 1') >= 0, 'track out 1 default');
    Check(lList.IndexOf('Master  <-  MIX') >= 0, 'master source');
    lModel.SetFromUser(vsCommon, 0, cmBus12Type, 2);
    lModel.SetFromUser(vsChannel, 7, pcAux2Sw, 2);
    VmRoutingReport(lModel, lList);
    Check(lList[1] = 'AUX 1 (Bus 1/2 SEND M)  <-  ch none', 'aux 1 line: ' + lList[1]);
    Check(lList[2] = 'AUX 2 (Bus 1/2 SEND M)  <-  ch 7', 'aux 2 line: ' + lList[2]);
    Check(VmChannelList([1, 2, 3, 7, 9, 10]) = '1-3, 7, 9-10', 'channel list');
    Check(VmChannelList([]) = 'none', 'empty channel list');
    Check(VmInputName(11) = 'DIN R', 'input name DIN R');
    Check(VmInputName(12) = 'TR 1', 'input name TR 1');
    Check(VmTrackSourceName(29) = 'Ch 20', 'track source Ch 20');
    Check(VmTrackSourceName(8) = 'Mix L', 'track source Mix L');
  finally
    lList.Free;
    lModel.Free;
  end;

  // ---- EQ ----
  Check(EqFreqHz(ebHigh, $00) = 400, 'hi freq min');
  Check(EqFreqHz(ebHigh, $7E) = 20000, 'hi freq max');
  Check(EqFreqHz(ebMid, $40) = 1300, 'mid freq at 40H');
  Check(EqFreqHz(ebLow, $52) = 400, 'low freq at 52H');
  Check(EqFreqHz(ebLow, $7F) = 2000, 'odd data falls on the step below');
  Check(EqGainOfData($40) = 0, 'gain 40H = 0 dB');
  Check(EqGainOfData($7F) = 12, 'gain 7FH = +12');
  Check(EqGainOfData($00) = -12, 'gain 00H = -12');
  Check(EqGainOfData($4D) = 2, 'gain 4DH = +2');
  for i := -12 to 12 do
    Check(EqGainOfData(EqDataOfGain(i)) = i, 'gain round trip ' + IntToStr(i));
  Check(EqQOfData($2A) = 2, 'Q 2AH = 2');
  Check(EqQOfData($54) = 8, 'Q 54H = 8');
  Check(EqQOfData($00) = 0.5, 'Q 00H = 0.5');
  Check(EqFreqText(ebHigh, $40) = '2.92k', 'freq text ' + EqFreqText(ebHigh, $40));
  Check(EqFreqText(ebLow, 0) = '20', 'freq text low');
  // vlakke EQ: 0 dB overal
  Check(Abs(EqResponseDb(1000, $60, $40, $40, $40, $15, $20, $40)) < 0.01, 'flat EQ is flat');
  // +12 dB midden bij zijn eigen frequentie: ongeveer +12 dB
  Check(Abs(EqResponseDb(EqFreqHz(ebMid, $40), $7E, $40, $40, $7F, $15, $00, $40) - 12) < 0.5,
    'mid boost reaches its gain at the centre');
  // laag +12: ver onder de hoekfrequentie ongeveer +12
  Check(Abs(EqResponseDb(20, $7E, $40, $40, $40, $15, $7E, $7F) - 12) < 1.5, 'low shelf boosts the bottom');
  Check(Abs(EqResponseDb(20000, $00, $7F, $40, $40, $15, $00, $40) - 12) < 1.5, 'high shelf boosts the top');
  // ---- teksten ----
  Check(VmBalanceText(64) = 'C', 'balance centre');
  Check(VmBalanceText(1) = 'L63', 'balance L63');
  Check(VmBalanceText(127) = 'R63', 'balance R63');
  Check(VmValueText(vsChannel, pcAtt, 2) = '-6 dB', 'attenuator text');
  Check(VmValueText(vsChannel, pcEqHiG, $7F) = '+12 dB', 'eq gain text');
  Check(VmValueText(vsComp, coRatio, 3) = '100:1', 'ratio text');
  Check(VmValueText(vsCommon, cmTrack1Src + 2, 10) = 'Ch 1', 'track source text');
  Check(VmValueText(vsChannel, pcMute, 1) = 'on', 'mute text');
  Check(VmValueText(vsChannel, pcB12Sw, 2) = 'Pst', 'send text');
  Check(VmValueText(vsSystem, syMidiCtlType, 3) = 'SYS-EX', 'control type text');
  Check(VmParamTitle(vsChannel, 3, pcLevel) = 'Ch 3  Level', 'param title');

  WriteLn(gChecks - gFails, ' of ', gChecks, ' checks passed');
  if gFails > 0 then Halt(1);
end.
