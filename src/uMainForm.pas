unit uMainForm;

{$mode objfpc}{$H+}

{ Het hoofdvenster van de VM-3100Pro-editor: de balk bovenin met de pagina's, de MIDI-poorten en de knoppen
  voor opslaan en laden, de pagina's als frames (elk in een eigen unit) en onderin de statusregel die zegt
  wat je aanwijst, met een logvenster voor de MIDI-berichten.

  Het venster regelt de MIDI-verbinding (uRolandChannel): poorten kiezen, verbinden, vragen wat de mixer
  nu heeft, wat er verandert versturen en wat de mixer terugmeldt in het model zetten. De pagina's kennen
  alleen het model. }

interface

uses
  Classes, SysUtils, Forms, Controls, StdCtrls, ExtCtrls, Dialogs, Graphics, IniFiles, LCLType,
  uVsrTheme, uVsrButton, uVsrChoice, uRolandSysEx, uRolandChannel, uRolandMidiSetup,
  uVmParams, uVmModel, uVmLinks, uVmPage, uVmPageMixer, uVmPageRouting, uVmPageEq, uVmPageDynFx,
  uVmPageFx, uVmPageSystem;

type
  TMainForm = class(TForm)
  private
    FModel: TVmModel;
    FCtx: TVmContext;
    FChannel: TRolandChannel;
    FTimer: TTimer;
    FTopBar, FBottom, FContent, FLogPanel: TPanel;
    FTabs: array[0..5] of TVsrButton;
    FPages: array[0..5] of TVmPage;
    FInBox, FOutBox: TVsrChoice;
    FConnect, FRead, FSave, FLoad, FSetup, FLogButton: TVsrButton;
    FHint, FStatus: TLabel;
    FLog: TMemo;
    FFilesDir: string;
    FSnapPrefix: string;
    FFilled: Boolean;
    procedure BuildTopBar;
    procedure BuildBottom;
    procedure BuildPages;
    procedure ShowPage(AIndex: Integer);
    procedure TabChange(Sender: TObject);
    procedure FillPorts;
    procedure SaveIni;
    procedure SelectSaved(ABox: TVsrChoice; const AName: string);
    procedure ConnectClick(Sender: TObject);
    procedure SetupClick(Sender: TObject);
    procedure SetupProbe;
    procedure AsyncSetup(AData: PtrInt);
    procedure ReadClick(Sender: TObject);
    procedure SaveClick(Sender: TObject);
    procedure LoadClick(Sender: TObject);
    procedure LogClick(Sender: TObject);
    procedure DoConnect;
    procedure RequestAll;
    procedure UpdateStatus;
    procedure TimerTick(Sender: TObject);
    procedure ModelSend(Sender: TObject; AScope: TVmScope; APart, AOff, AValue: Integer; AFromUser: Boolean);
    procedure ChannelDt1(Sender: TObject; AAddress: Integer; const AData: TBytes);
    procedure ChannelMidi(Sender: TObject; AOutgoing: Boolean; const ABytes: TBytes);
    procedure HintChange(Sender: TObject; const AText: string);
    procedure FillDemo;
    procedure Snapshot;
    procedure SnapTimer(Sender: TObject);
    function IniName: string;
  public
    constructor Create(TheOwner: TComponent); override;
    destructor Destroy; override;
  end;

var
  MainForm: TMainForm;

implementation

{$R *.lfm}

const
  cMaxLogLines = 400;
  cPageNames: array[0..5] of string = ('MIXER', 'ROUTING', 'EQ', 'DYN', 'FX', 'SYSTEM');
  cFilter = 'VM-3100Pro settings (*.vm3100)|*.vm3100|All files (*.*)|*.*';

{ "Steinberg UR22-1 0" -> "Steinberg UR22-1": Windows zet een volgnummer achter de poortnaam. }
function StripPortIndex(const AName: string): string;
var
  lPos: Integer;
begin
  Result := Trim(AName);
  lPos := Length(Result);
  while (lPos > 0) and (Result[lPos] in ['0'..'9']) do
    Dec(lPos);
  if (lPos > 0) and (lPos < Length(Result)) and (Result[lPos] = ' ') then
    Result := Trim(Copy(Result, 1, lPos));
end;

function HexString(const ABytes: TBytes): string;
var
  i: Integer;
begin
  Result := '';
  for i := 0 to High(ABytes) do
  begin
    if i > 0 then Result := Result + ' ';
    Result := Result + IntToHex(ABytes[i], 2);
  end;
end;

constructor TMainForm.Create(TheOwner: TComponent);
begin
  inherited Create(TheOwner);
  Color := clVsrBackground;
  Font.Name := VSR_FONT;
  ShowHint := True;
  FModel := TVmModel.Create;
  FCtx := TVmContext.Create(FModel);
  FCtx.OnHint := @HintChange;
  FModel.OnSend := @ModelSend;
  FChannel := TRolandChannel.Create(RolandProfile([$00, $15], 3), VM_DEVICE_ALL, 25, 'VM3100Pro');
  FChannel.OnDt1 := @ChannelDt1;
  FChannel.OnMidi := @ChannelMidi;
  BuildBottom;
  BuildTopBar;
  BuildPages;
  FillPorts;
  FTimer := TTimer.Create(Self);
  FTimer.Interval := 10;
  FTimer.OnTimer := @TimerTick;
  ShowPage(0);
  UpdateStatus;
  if (ParamCount >= 1) and (ParamStr(1) = '-setup') then
    Application.QueueAsyncCall(@AsyncSetup, 0);        // voor het controleren van het venster
  if (ParamCount >= 2) and (ParamStr(1) = '-snap') then
  begin
    FSnapPrefix := ParamStr(2);
    FillDemo;
    FTimer.OnTimer := @SnapTimer;
    FTimer.Interval := 600;
  end;
end;

destructor TMainForm.Destroy;
begin
  FTimer.Enabled := False;
  SaveIni;
  FChannel.Free;
  FCtx.Free;
  FModel.Free;
  inherited Destroy;
end;

{ ---- opbouw ---- }

procedure TMainForm.BuildTopBar;
var
  i: Integer;
  lL: TLabel;

  function MakeButton(ALeft, AWidth: Integer; const ACaption, ATitle: string; AClick: TNotifyEvent): TVsrButton;
  begin
    Result := TVsrButton.Create(Self);
    Result.Parent := FTopBar;
    Result.SetBounds(ALeft, 8, AWidth, 28);
    Result.Caption := ACaption;
    Result.Title := ATitle;
    Result.AutoToggle := False;
    Result.FontSize := 11;
    Result.OnClick := AClick;
    FCtx.Hoverable(Result);
  end;

begin
  FTopBar := TPanel.Create(Self);
  FTopBar.Parent := Self;
  FTopBar.Align := alTop;
  FTopBar.Height := 44;
  FTopBar.BevelOuter := bvNone;
  FTopBar.ParentColor := False;
  FTopBar.Color := clVsrLane;

  lL := TLabel.Create(Self);
  lL.Parent := FTopBar;
  lL.SetBounds(10, 12, 112, 20);
  lL.Caption := 'VM-3100Pro';
  lL.Font.Name := VSR_FONT;
  lL.Font.Height := -15;
  lL.Font.Style := [fsBold];
  lL.Font.Color := clVsrAccent;

  for i := 0 to High(FTabs) do
  begin
    FTabs[i] := TVsrButton.Create(Self);
    with FTabs[i] do
    begin
      Parent := FTopBar;
      SetBounds(128 + i * 80, 8, 76, 28);
      Caption := cPageNames[i];
      Kind := vbTab;
      GroupIndex := 10;
      FontSize := 11;
      Tag := i;
      OnChange := @TabChange;
    end;
  end;

  FConnect := MakeButton(626, 100, 'CONNECT', 'Open the MIDI ports and read the mixer', @ConnectClick);
  FConnect.Kind := vbLed;
  FRead := MakeButton(732, 52, 'READ', 'Read all values from the mixer again', @ReadClick);
  FSave := MakeButton(790, 50, 'SAVE', 'Save the settings the editor knows to a file', @SaveClick);
  FLoad := MakeButton(846, 50, 'LOAD', 'Load settings from a file and send them to the mixer', @LoadClick);
  FSetup := MakeButton(902, 90, 'MIDI SETUP', 'Check the MIDI ports and whether the mixer answers', @SetupClick);
end;

{ Onderin: de uitleg bij wat je aanwijst, en daaronder de MIDI-poorten, de status en het log. }
procedure TMainForm.BuildBottom;
var
  lRow: TPanel;
  lL: TLabel;
begin
  FBottom := TPanel.Create(Self);
  FBottom.Parent := Self;
  FBottom.Align := alBottom;
  FBottom.Height := 54;
  FBottom.BevelOuter := bvNone;
  FBottom.ParentColor := False;
  FBottom.Color := clVsrLane;

  FHint := TLabel.Create(Self);
  FHint.Parent := FBottom;
  FHint.Align := alTop;
  FHint.Height := 24;
  FHint.AutoSize := False;
  FHint.Layout := tlCenter;
  FHint.BorderSpacing.Left := 10;
  FHint.Font.Color := clVsrAccent;

  lRow := TPanel.Create(Self);
  lRow.Parent := FBottom;
  lRow.Align := alClient;
  lRow.BevelOuter := bvNone;
  lRow.ParentColor := True;

  lL := TLabel.Create(Self);
  lL.Parent := lRow;
  lL.Align := alLeft;
  lL.Width := 34;
  lL.Alignment := taCenter;
  lL.Layout := tlCenter;
  lL.AutoSize := False;
  lL.Caption := 'IN';
  lL.Left := 0;
  lL.Font.Color := clVsrTextDim;
  FInBox := TVsrChoice.Create(Self);
  FInBox.Parent := lRow;
  FInBox.Align := alLeft;
  FInBox.Left := 40;
  FInBox.Width := 190;
  FInBox.BorderSpacing.Around := 2;
  FInBox.FontSize := 10;
  FInBox.Wrap := True;
  lL := TLabel.Create(Self);
  lL.Parent := lRow;
  lL.Align := alLeft;
  lL.Width := 40;
  lL.Alignment := taCenter;
  lL.Layout := tlCenter;
  lL.AutoSize := False;
  lL.Caption := 'OUT';
  lL.Left := 240;
  lL.Font.Color := clVsrTextDim;
  FOutBox := TVsrChoice.Create(Self);
  FOutBox.Parent := lRow;
  FOutBox.Align := alLeft;
  FOutBox.Left := 290;
  FOutBox.Width := 190;
  FOutBox.BorderSpacing.Around := 2;
  FOutBox.FontSize := 10;

  FLogButton := TVsrButton.Create(Self);
  with FLogButton do
  begin
    Parent := lRow;
    Align := alRight;
    Width := 60;
    BorderSpacing.Around := 2;
    Caption := 'LOG';
    FontSize := 10;
    Title := 'Show or hide the MIDI messages';
    OnChange := @LogClick;
  end;
  FCtx.Hoverable(FLogButton);
  FStatus := TLabel.Create(Self);
  FStatus.Parent := lRow;
  FStatus.Align := alClient;
  FStatus.AutoSize := False;
  FStatus.Alignment := taRightJustify;
  FStatus.Layout := tlCenter;
  FStatus.Font.Color := clVsrTextDim;

  FLogPanel := TPanel.Create(Self);
  FLogPanel.Parent := Self;
  FLogPanel.Align := alBottom;
  FLogPanel.Height := 130;
  FLogPanel.BevelOuter := bvNone;
  FLogPanel.Visible := False;
  FLog := TMemo.Create(Self);
  FLog.Parent := FLogPanel;
  FLog.Align := alClient;
  FLog.ReadOnly := True;
  FLog.ScrollBars := ssAutoVertical;
  FLog.BorderStyle := bsNone;
  FLog.Color := clVsrInk;
  FLog.Font.Name := VSR_FONT;
  FLog.Font.Height := -11;
  FLog.Font.Color := clVsrTextDim;
end;

procedure TMainForm.BuildPages;
begin
  FContent := TPanel.Create(Self);
  FContent.Parent := Self;
  FContent.Align := alClient;
  FContent.BevelOuter := bvNone;
  FContent.ParentColor := False;
  FContent.Color := clVsrBackground;

  FPages[0] := TVmPageMixer.Create(Self);
  FPages[1] := TVmPageRouting.Create(Self);
  FPages[2] := TVmPageEq.Create(Self);
  FPages[3] := TVmPageDynFx.Create(Self);
  FPages[4] := TVmPageFx.Create(Self);
  FPages[5] := TVmPageSystem.Create(Self);
  FPages[0].Parent := FContent;
  FPages[0].Align := alClient;
  FPages[0].Setup(FCtx);
  FPages[1].Parent := FContent;
  FPages[1].Align := alClient;
  FPages[1].Setup(FCtx);
  FPages[2].Parent := FContent;
  FPages[2].Align := alClient;
  FPages[2].Setup(FCtx);
  FPages[3].Parent := FContent;
  FPages[3].Align := alClient;
  FPages[3].Setup(FCtx);
  FPages[4].Parent := FContent;
  FPages[4].Align := alClient;
  FPages[4].Setup(FCtx);
  FPages[5].Parent := FContent;
  FPages[5].Align := alClient;
  FPages[5].Setup(FCtx);
end;

procedure TMainForm.ShowPage(AIndex: Integer);
var
  i: Integer;
begin
  for i := 0 to High(FPages) do
    FPages[i].Visible := (i = AIndex);
  FTabs[AIndex].SetDownSilent(True);
  FPages[AIndex].Activate;
end;

procedure TMainForm.TabChange(Sender: TObject);
begin
  if (Sender as TVsrButton).Down then
    ShowPage((Sender as TVsrButton).Tag);
end;

{ ---- poorten en ini ---- }

function TMainForm.IniName: string;
begin
  Result := ChangeFileExt(ParamStr(0), '.ini');
end;

procedure TMainForm.SelectSaved(ABox: TVsrChoice; const AName: string);
var
  i: Integer;
begin
  if AName = '' then Exit;
  for i := 0 to ABox.Count - 1 do
    if (ABox.Items[i] = AName) or (StripPortIndex(ABox.Items[i]) = StripPortIndex(AName)) then
    begin
      ABox.ItemIndex := i;
      Exit;
    end;
end;

procedure TMainForm.FillPorts;
var
  lIns, lOuts: TStringList;
  lIni: TIniFile;
  i: Integer;
begin
  lIns := TStringList.Create;
  lOuts := TStringList.Create;
  try
    FChannel.ListPorts(lIns, lOuts);
    for i := 0 to lIns.Count - 1 do FInBox.AddItem(lIns[i], i);
    for i := 0 to lOuts.Count - 1 do FOutBox.AddItem(lOuts[i], i);
  finally
    lOuts.Free;
    lIns.Free;
  end;
  lIni := TIniFile.Create(IniName);
  try
    SelectSaved(FInBox, lIni.ReadString('midi', 'in', ''));
    SelectSaved(FOutBox, lIni.ReadString('midi', 'out', ''));
    FFilesDir := lIni.ReadString('files', 'dir', '');
  finally
    lIni.Free;
  end;
  if (FInBox.ItemIndex < 0) and (FInBox.Count > 0) then FInBox.ItemIndex := 0;
  if (FOutBox.ItemIndex < 0) and (FOutBox.Count > 0) then FOutBox.ItemIndex := 0;
end;

procedure TMainForm.SaveIni;
var
  lIni: TIniFile;
begin
  try
    lIni := TIniFile.Create(IniName);
    try
      if FInBox.ItemIndex >= 0 then lIni.WriteString('midi', 'in', FInBox.ValueText);
      if FOutBox.ItemIndex >= 0 then lIni.WriteString('midi', 'out', FOutBox.ValueText);
      if FFilesDir <> '' then lIni.WriteString('files', 'dir', FFilesDir);
    finally
      lIni.Free;
    end;
  except
    // de ini is niet te schrijven: niet erg
  end;
end;

{ ---- verbinding ---- }

procedure TMainForm.AsyncSetup(AData: PtrInt);
begin
  SetupClick(nil);
end;

procedure TMainForm.SetupProbe;
begin
  FChannel.RequestData(VmAddr(vsSystem, 0, 0), SY_LAST + 1);
end;

procedure TMainForm.SetupClick(Sender: TObject);
var
  lSpec: TRolandSetupSpec;
  lIn, lOut: string;
begin
  lSpec := RolandSetupSpec('VM-3100Pro', [rcPortIn, rcPortOut, rcOutOpen, rcInOpen, rcAnswer]);
  RolandSetupHint(lSpec, rcAnswer, 'No answer from the VM-3100Pro. Check the cable and SYSTEM > MIDI: Device ID (the editor uses ALL) and Rx/Tx.');
  RolandSetupHint(lSpec, rcOutOpen, 'Not confirmed yet: the mixer has not answered. Click here to test, or check SYSTEM > MIDI on the VM-3100Pro.');
  lSpec.Probe := @SetupProbe;
  lIn := FInBox.ValueText;
  lOut := FOutBox.ValueText;
  RunRolandMidiSetup(FChannel, lSpec, lIn, lOut);
  SelectSaved(FInBox, lIn);
  SelectSaved(FOutBox, lOut);
  SaveIni;
  UpdateStatus;
end;

procedure TMainForm.ConnectClick(Sender: TObject);
begin
  if FChannel.Connected then
    FChannel.Close
  else
    DoConnect;
  UpdateStatus;
end;

procedure TMainForm.DoConnect;
begin
  if (FInBox.ItemIndex < 0) or (FOutBox.ItemIndex < 0) then
  begin
    FHint.Caption := 'Choose a MIDI in and out port first.';
    Exit;
  end;
  if FChannel.Open(StripPortIndex(FInBox.ValueText), StripPortIndex(FOutBox.ValueText)) then
  begin
    SaveIni;
    FChannel.ResetAnswer;
    FChannel.RequestIdentity;
    RequestAll;
  end;
end;

{ Vraagt alles wat de editor kent: het systeem, mixer common, de 20 kanalen en de twee compressors. Het
  antwoord is een DT1 per blok (gesplitst in pakketten van hooguit 128 bytes). }
procedure TMainForm.RequestAll;
var
  i: Integer;
begin
  if not FChannel.Connected then Exit;
  FChannel.RequestData(VmAddr(vsSystem, 0, 0), SY_LAST + 1);
  FChannel.RequestData(VmAddr(vsCommon, 0, 0), CM_LAST + 1);
  for i := 1 to VM_CHANNELS do
    FChannel.RequestData(VmAddr(vsChannel, i, 0), PC_LAST + 1);
  for i := 1 to VM_COMPS do
    FChannel.RequestData(VmAddr(vsComp, i, 0), CO_LAST + 1);
  for i := 1 to VM_FX do
    FChannel.RequestData(VmAddr(vsFx, i, 0), $40);
end;

procedure TMainForm.ReadClick(Sender: TObject);
begin
  if FChannel.Connected then
    RequestAll
  else
    DoConnect;
  UpdateStatus;
end;

procedure TMainForm.ModelSend(Sender: TObject; AScope: TVmScope; APart, AOff, AValue: Integer;
  AFromUser: Boolean);
begin
  if not FChannel.Connected then Exit;
  FChannel.SendData(VmAddr(AScope, APart, AOff), [VmEncode(VmParam(AScope, AOff), AValue)]);
end;

procedure TMainForm.ChannelDt1(Sender: TObject; AAddress: Integer; const AData: TBytes);
begin
  FModel.ApplyDt1(AAddress, AData);
end;

procedure TMainForm.ChannelMidi(Sender: TObject; AOutgoing: Boolean; const ABytes: TBytes);
begin
  if not FLogPanel.Visible then Exit;
  if AOutgoing then FLog.Lines.Add('TX ' + HexString(ABytes)) else FLog.Lines.Add('RX ' + HexString(ABytes));
  while FLog.Lines.Count > cMaxLogLines do FLog.Lines.Delete(0);
  FLog.SelStart := Length(FLog.Text);
  FLog.SelLength := 0;
end;

procedure TMainForm.TimerTick(Sender: TObject);
begin
  FChannel.Poll(GetTickCount64);
  UpdateStatus;
end;

procedure TMainForm.UpdateStatus;
var
  lText: string;
begin
  if FChannel.Connected then
  begin
    lText := 'connected';
    if FChannel.Answered then lText := lText + ', VM-3100Pro answers' else lText := lText + ', no answer yet';
    if FChannel.Pending > 0 then lText := lText + Format(', sending (%d left)', [FChannel.Pending]);
  end
  else if FChannel.LastError <> '' then
    lText := 'not connected: ' + FChannel.LastError
  else
    lText := 'not connected';
  if FStatus.Caption <> lText then FStatus.Caption := lText;
  FConnect.SetDownSilent(FChannel.Connected);
  if FChannel.Connected then FConnect.Caption := 'DISCONNECT' else FConnect.Caption := 'CONNECT';
end;

procedure TMainForm.HintChange(Sender: TObject; const AText: string);
begin
  FHint.Caption := AText;
end;

procedure TMainForm.LogClick(Sender: TObject);
begin
  FLogPanel.Visible := FLogButton.Down;
end;

{ ---- opslaan en laden ---- }

procedure TMainForm.SaveClick(Sender: TObject);
var
  lDialog: TSaveDialog;
  lList: TStringList;
begin
  lDialog := TSaveDialog.Create(nil);
  lList := TStringList.Create;
  try
    lDialog.Title := 'Save VM-3100Pro settings';
    lDialog.Filter := cFilter;
    lDialog.DefaultExt := 'vm3100';
    lDialog.InitialDir := FFilesDir;
    lDialog.Options := lDialog.Options + [ofOverwritePrompt];
    if not lDialog.Execute then Exit;
    FModel.SaveToStrings(lList);
    try
      lList.SaveToFile(lDialog.FileName);
    except
      on E: Exception do
      begin
        MessageDlg('VM-3100Pro editor', 'Could not save the file: ' + E.Message, mtError, [mbOK], 0);
        Exit;
      end;
    end;
    FFilesDir := ExtractFilePath(lDialog.FileName);
    SaveIni;
    MessageDlg('VM-3100Pro editor', Format('Saved %d values to %s.', [lList.Count - 1,
      ExtractFileName(lDialog.FileName)]), mtInformation, [mbOK], 0);
  finally
    lList.Free;
    lDialog.Free;
  end;
end;

procedure TMainForm.LoadClick(Sender: TObject);
var
  lDialog: TOpenDialog;
  lList: TStringList;
  lApplied, lSkipped: Integer;
  lAsk: string;
begin
  lDialog := TOpenDialog.Create(nil);
  lList := TStringList.Create;
  try
    lDialog.Title := 'Load VM-3100Pro settings';
    lDialog.Filter := cFilter;
    lDialog.InitialDir := FFilesDir;
    lDialog.Options := lDialog.Options + [ofFileMustExist];
    if not lDialog.Execute then Exit;
    try
      lList.LoadFromFile(lDialog.FileName);
    except
      on E: Exception do
      begin
        MessageDlg('VM-3100Pro editor', 'Could not read the file: ' + E.Message, mtError, [mbOK], 0);
        Exit;
      end;
    end;
    if FChannel.Connected then
      lAsk := 'Load this file and send it to the mixer? This overwrites its current settings.'
    else
      lAsk := 'Load this file? You are not connected, so it only shows on the screen and is replaced again when you read the mixer.';
    if MessageDlg('VM-3100Pro editor', lAsk, mtConfirmation, [mbYes, mbNo], 0) <> mrYes then Exit;
    lApplied := FModel.LoadFromStrings(lList, lSkipped);
    if lApplied < 0 then
      MessageDlg('VM-3100Pro editor', ExtractFileName(lDialog.FileName) + ' is not a VM-3100Pro settings file.',
        mtError, [mbOK], 0)
    else
    begin
      FFilesDir := ExtractFilePath(lDialog.FileName);
      SaveIni;
      if lSkipped > 0 then
        MessageDlg('VM-3100Pro editor', Format('%d lines of the file were not valid and were skipped.', [lSkipped]),
          mtWarning, [mbOK], 0);
    end;
  finally
    lList.Free;
    lDialog.Free;
  end;
end;

{ ---- schermafdrukken (om het uiterlijk te controleren zonder mixer) ---- }

procedure TMainForm.FillDemo;
var
  lCh, lB: Integer;
begin
  for lCh := 1 to VM_CHANNELS do
  begin
    FModel.SetFromDevice(vsChannel, lCh, pcInput, (lCh - 1) mod 20);
    FModel.SetFromDevice(vsChannel, lCh, pcLevel, 60 + (lCh * 7) mod 60);
    FModel.SetFromDevice(vsChannel, lCh, pcPan, 1 + (lCh * 13) mod 127);
    FModel.SetFromDevice(vsChannel, lCh, pcFx1Lv, (lCh * 11) mod 128);
    FModel.SetFromDevice(vsChannel, lCh, pcFx1Sw, lCh mod 3);
    FModel.SetFromDevice(vsChannel, lCh, pcFx2Sw, (lCh + 1) mod 3);
    FModel.SetFromDevice(vsChannel, lCh, pcAs12, Ord(lCh <= 8));
    FModel.SetFromDevice(vsChannel, lCh, pcAs34, Ord(lCh > 12));
    FModel.SetFromDevice(vsChannel, lCh, pcB56Sw, lCh mod 3);
    FModel.SetFromDevice(vsChannel, lCh, pcMute, Ord(lCh = 5));
    FModel.SetFromDevice(vsChannel, lCh, pcEqSw, Ord(lCh mod 2 = 1));
    FModel.SetFromDevice(vsChannel, lCh, pcEqHiG, $52);
    FModel.SetFromDevice(vsChannel, lCh, pcEqMidG, $28);
    FModel.SetFromDevice(vsChannel, lCh, pcEqMidF, 60);
    FModel.SetFromDevice(vsChannel, lCh, pcEqLoG, $61);
  end;
  FModel.SetFromDevice(vsFx, 1, fxAlgorithm, 0);
  FModel.SetFromDevice(vsFx, 2, fxAlgorithm, 1);
  FModel.SetFromDevice(vsCommon, 0, cmBus56Type, 1);
  FModel.SetFromDevice(vsCommon, 0, cmFx1Sw, 1);
  FModel.SetFromDevice(vsCommon, 0, cmFx1Ret12, 1);
  FModel.SetFromDevice(vsCommon, 0, cmMasterLv, 110);
  for lB := 1 to VM_TRACKOUTS do
    FModel.SetFromDevice(vsCommon, 0, cmTrack1Src + 2 * (lB - 1), 10 + lB);
  FCtx.SelectedChannel := 3;
end;

procedure TMainForm.SnapTimer(Sender: TObject);
begin
  FTimer.Enabled := False;
  Snapshot;
  Application.Terminate;
end;

procedure TMainForm.Snapshot;
var
  i: Integer;
  lBmp: TBitmap;
  lPng: TPortableNetworkGraphic;
begin
  for i := 0 to High(FPages) do
  begin
    ShowPage(i);
    Application.ProcessMessages;
    lBmp := GetFormImage;
    lPng := TPortableNetworkGraphic.Create;
    try
      lPng.Assign(lBmp);
      lPng.SaveToFile(Format('%s%d.png', [FSnapPrefix, i]));
    finally
      lPng.Free;
      lBmp.Free;
    end;
  end;
end;

end.
