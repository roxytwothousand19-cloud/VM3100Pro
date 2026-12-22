program VM3100Pro;

{$mode objfpc}{$H+}

uses
  {$IFDEF UNIX}
  cthreads,
  {$ENDIF}
  {$IFDEF HASAMIGA}
  athreads,
  {$ENDIF}
  Interfaces, // this includes the LCL widgetset
  Forms, uMainForm, uRolandWatch,
  uRolandMidiView, uVsrButton, uVsrChoice, uVsrControl, uVsrFader, uVsrKnob, uVsrMatrix, uVsrStrip,
  uVsrTheme, RtMidi, uRolandChannel, uRolandConnection, uRolandPaths, uRolandMidiCheck, uRolandMidiSetup,
  uRolandSysEx, uVmEq, uVmEqView, uVmFxData, uVmLinks, uVmModel, uVmPageDynFx, uVmPageEq,
  uVmPageFx, uVmPageMixer, uVmPage, uVmPageRouting, uVmPageSystem, uVmParams, uVmRouting, uVmText
  { you can add units after this };

{$R *.res}

begin
  RequireDerivedFormResource:=True;
  Application.Scaled:=True;
  {$PUSH}{$WARN 5044 OFF}
  Application.MainFormOnTaskbar:=True;
  {$POP}
  Application.Initialize;
  Application.CreateForm(TMainForm, MainForm);
  Application.Run;
end.
