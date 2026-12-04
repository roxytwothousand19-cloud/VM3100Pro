unit uVmPageDynFx;

{$mode objfpc}{$H+}

{ De pagina "dynamics / FX": de twee compressors (plek, drempel, attack, release, ratio en niveau) en de
  twee effecten (aan/uit, plek, in- en uitgangsniveau en waar de return heen gaat). De algoritmen en
  parameters van de effecten (reverb, delay, ...) zitten nog niet in deze editor. }

interface

uses
  Classes, SysUtils, Controls, Graphics, ExtCtrls, StdCtrls, uVsrTheme, uVsrKnob, uVsrButton, uVsrChoice,
  uVmParams, uVmLinks, uVmPage;

type
  TVmPageDynFx = class(TVmPage)
  private
    procedure BuildComp(ANr, ALeft: Integer);
    procedure BuildFx(ANr, ALeft: Integer);
    procedure AddKnob(AParent: TWinControl; AScope: TVmScope; APart, AOff, ALeft: Integer;
      const ACaption: string; ABipolar: Boolean = False);
  protected
    procedure Build; override;
  end;

implementation

{$R *.lfm}

procedure TVmPageDynFx.AddKnob(AParent: TWinControl; AScope: TVmScope; APart, AOff, ALeft: Integer;
  const ACaption: string; ABipolar: Boolean);
begin
  AddLabel(AParent, ALeft - 10, 96, 66, ACaption, clVsrTextDim, 10);
  Ctx.Knob(AParent, AScope, APart, AOff, ALeft, 116, 40, ABipolar);
end;

procedure TVmPageDynFx.BuildComp(ANr, ALeft: Integer);
var
  lP: TPanel;
  lC: TVsrChoice;
  lSw, lLoc: Integer;
begin
  lP := AddPanel(Self, ALeft, 8, 452, 250, 'COMPRESSOR ' + IntToStr(ANr));
  if ANr = 1 then begin lSw := cmComp1Sw; lLoc := cmComp1Loc; end
  else begin lSw := cmComp2Sw; lLoc := cmComp2Loc; end;
  Ctx.Button(lP, vsCommon, 0, lSw, 16, 34, 80, 28, 'ON');
  AddLabel(lP, 110, 26, 150, 'INSERTED ON', clVsrTextDim, 10);
  lC := Ctx.Choice(lP, vsCommon, 0, lLoc, 110, 44, 150, 22);
  lC.MaxRows := 11;
  Ctx.Button(lP, vsComp, ANr, coLink, 290, 38, 80, 24, 'LINK');
  AddKnob(lP, vsComp, ANr, coThr, 20, 'THRESHOLD');
  AddKnob(lP, vsComp, ANr, coAtk, 98, 'ATTACK');
  AddKnob(lP, vsComp, ANr, coRel, 176, 'RELEASE');
  AddKnob(lP, vsComp, ANr, coLevel, 254, 'LEVEL');
  AddLabel(lP, 326, 96, 110, 'RATIO', clVsrTextDim, 10);
  lC := Ctx.Choice(lP, vsComp, ANr, coRatio, 336, 120, 90, 24);
  lC.FontSize := 12;
end;

procedure TVmPageDynFx.BuildFx(ANr, ALeft: Integer);
var
  lP: TPanel;
  lC: TVsrChoice;
  lSw, lLoc, lIn, lOut, lRet, i: Integer;
const
  cRetName: array[0..4] of string = ('MIX', '1/2', '3/4', '5/6', '7/8');
begin
  lP := AddPanel(Self, ALeft, 270, 452, 200, 'EFFECT ' + IntToStr(ANr));
  if ANr = 1 then
  begin
    lSw := cmFx1Sw; lLoc := cmFx1Loc; lIn := cmFx1In; lOut := cmFx1Out; lRet := cmFx1RetMix;
  end
  else
  begin
    lSw := cmFx2Sw; lLoc := cmFx2Loc; lIn := cmFx2In; lOut := cmFx2Out; lRet := cmFx2RetMix;
  end;
  Ctx.Button(lP, vsCommon, 0, lSw, 16, 34, 80, 28, 'ON');
  AddLabel(lP, 110, 26, 150, 'LOCATION', clVsrTextDim, 10);
  lC := Ctx.Choice(lP, vsCommon, 0, lLoc, 110, 44, 150, 22);
  lC.MaxRows := 11;
  AddLabel(lP, 270, 26, 70, 'INPUT', clVsrTextDim, 10);
  Ctx.Knob(lP, vsCommon, 0, lIn, 284, 44, 34);
  AddLabel(lP, 340, 26, 70, 'OUTPUT', clVsrTextDim, 10);
  Ctx.Knob(lP, vsCommon, 0, lOut, 354, 44, 34);
  AddLabel(lP, 16, 100, 300, 'RETURN TO', clVsrTextDim, 10, taLeftJustify);
  for i := 0 to 4 do
    Ctx.Button(lP, vsCommon, 0, lRet + i, 16 + i * 84, 122, 78, 28, cRetName[i]);
  AddLabel(lP, 16, 164, 420, 'Send the channels with the FX knobs on the mixer page.', clVsrTextDim, 10,
    taLeftJustify, False);
end;

procedure TVmPageDynFx.Build;
begin
  BuildComp(1, 8);
  BuildComp(2, 468);
  BuildFx(1, 8);
  BuildFx(2, 468);
end;

end.
