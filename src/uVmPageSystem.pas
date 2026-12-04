unit uVmPageSystem;

{$mode objfpc}{$H+}

{ De pagina "system": de systeemparameters van de VM-3100Pro (master clock, phantom power, meters, solo,
  voetschakelaar, MIDI-instellingen) als lijst van regels met een naam en een besturing. Een parameter met
  een paar namen krijgt een keuzebox, een aan/uit-parameter een knop, de rest een knop met een waarde.

  Let op MIDI Control Type: alleen bij SYS-EX meldt de mixer wat je aan zijn eigen knoppen doet aan de
  editor. De knop "LIVE SYNC" zet het erop. Alleen lezen (Device ID, Out/Thru) kan de editor niet zetten. }

interface

uses
  Classes, SysUtils, Controls, Graphics, ExtCtrls, StdCtrls, uVsrTheme, uVsrKnob, uVsrButton, uVsrChoice,
  uVmParams, uVmModel, uVmText, uVmLinks, uVmPage;

type
  TVmPageSystem = class(TVmPage)
  private
    FReadOnly: array of record
      Off: Integer;
      Lbl: TLabel;
    end;
    procedure LiveSyncClick(Sender: TObject);
    procedure ModelChanged(Sender: TObject; AScope: TVmScope; APart, AOff, AValue: Integer;
      AFromUser: Boolean);
  protected
    procedure Build; override;
  end;

implementation

{$R *.lfm}

procedure TVmPageSystem.Build;
var
  lI, lRow, lCol, lX, lY: Integer;
  lPanels: array[0..1] of TPanel;
  lP: TVmParam;
  lLbl: TLabel;
  lB: TVsrButton;
begin
  lPanels[0] := AddPanel(Self, 8, 8, 450, 500, 'MIXER');
  lPanels[1] := AddPanel(Self, 468, 8, 450, 500, 'MIDI');
  lRow := 0;
  lCol := 0;
  for lI := 0 to High(VmParams) do
  begin
    lP := VmParams[lI];
    if lP.Scope <> vsSystem then Continue;
    // de MIDI-instellingen (20H en hoger) staan rechts, de rest links
    if lP.Off >= $20 then lCol := 1 else lCol := 0;
    if (lI = 0) or ((lI > 0) and (VmParams[lI - 1].Scope = vsSystem) and ((VmParams[lI - 1].Off >= $20) <> (lP.Off >= $20))) then
      lRow := 0;
    lX := 12;
    lY := 30 + lRow * 23;
    AddLabel(lPanels[lCol], lX, lY, 230, lP.Name, clVsrAccent, 11, taLeftJustify, False);
    if lP.ReadOnly then
    begin
      lLbl := AddLabel(lPanels[lCol], 252, lY, 140, '', clVsrTextDim, 11);
      SetLength(FReadOnly, Length(FReadOnly) + 1);
      FReadOnly[High(FReadOnly)].Off := lP.Off;
      FReadOnly[High(FReadOnly)].Lbl := lLbl;
    end
    else if VmChoiceCount(vsSystem, lP.Off) > 0 then
      Ctx.Choice(lPanels[lCol], vsSystem, 0, lP.Off, 252, lY, 140, 20)
    else if (lP.Min = 0) and (lP.Max = 1) then
      Ctx.Button(lPanels[lCol], vsSystem, 0, lP.Off, 252, lY, 70, 20, 'ON')
    else
      Ctx.Knob(lPanels[lCol], vsSystem, 0, lP.Off, 252, lY - 3, 26);
    Inc(lRow);
  end;
  // live sync
  lB := TVsrButton.Create(lPanels[1]);
  lB.Parent := lPanels[1];
  lB.SetBounds(12, 420, 200, 30);
  lB.Caption := 'LIVE SYNC (SYS-EX)';
  lB.AutoToggle := False;
  lB.Title := 'Set MIDI Control Type to SYS-EX: the mixer then reports its own fader and knob moves to this editor';
  lB.OnClick := @LiveSyncClick;
  Ctx.Hoverable(lB);
  Ctx.Model.AddListener(@ModelChanged);
  ModelChanged(nil, vsSystem, 0, syMidiDevId, Ctx.Model.Get(vsSystem, 0, syMidiDevId), False);
end;

procedure TVmPageSystem.LiveSyncClick(Sender: TObject);
begin
  Ctx.Model.SetFromUser(vsSystem, 0, syMidiCtlType, VM_CTL_SYSEX);
end;

procedure TVmPageSystem.ModelChanged(Sender: TObject; AScope: TVmScope; APart, AOff, AValue: Integer;
  AFromUser: Boolean);
var
  i: Integer;
begin
  if AScope <> vsSystem then Exit;
  for i := 0 to High(FReadOnly) do
    if FReadOnly[i].Off = AOff then
    begin
      if AOff = syMidiDevId then
        FReadOnly[i].Lbl.Caption := IntToStr(AValue + 1)
      else
        FReadOnly[i].Lbl.Caption := VmValueText(AScope, AOff, AValue);
    end;
end;

end.
