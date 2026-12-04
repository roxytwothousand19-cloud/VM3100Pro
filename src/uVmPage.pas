unit uVmPage;

{$mode objfpc}{$H+}

{ De basis van een pagina van de editor: een frame in een eigen unit dat zijn besturingen bouwt met de
  gedeelde TVmContext (uVmLinks) en dat het hoofdvenster kan tonen. Een nieuwe pagina maak je zo:
    - een frame dat van TVmPage erft (met een .lfm met alleen "inherited ...: T... end");
    - overschrijf Build en zet daar de besturingen neer met Ctx.Knob, Ctx.Fader, Ctx.Button, ...;
    - voeg hem toe in uMainForm. }

interface

uses
  Classes, SysUtils, Forms, Controls, ExtCtrls, StdCtrls, Graphics, uVsrTheme, uVmLinks;

type
  TVmPage = class(TFrame)
  private
    FCtx: TVmContext;
  protected
    { Zet de besturingen neer. Ctx is klaar. }
    procedure Build; virtual;
    function AddLabel(AParent: TWinControl; ALeft, ATop, AWidth: Integer; const ACaption: string;
      AColor: TColor = clVsrAccent; ASize: Integer = 11; AAlign: TAlignment = taCenter;
      ABold: Boolean = True): TLabel;
    { Een vlak in het paneelblauw van de recorder, met een titel bovenin (leeg: zonder titel). }
    function AddPanel(AParent: TWinControl; ALeft, ATop, AWidth, AHeight: Integer;
      const ATitle: string): TPanel;
  public
    { Koppelt de pagina aan de context en bouwt hem. Roep dit aan nadat Parent gezet is. }
    procedure Setup(ACtx: TVmContext);
    { De pagina wordt getoond. }
    procedure Activate; virtual;
    property Ctx: TVmContext read FCtx;
  end;

implementation

{$R *.lfm}

procedure TVmPage.Setup(ACtx: TVmContext);
begin
  FCtx := ACtx;
  Color := clVsrBackground;
  Build;
end;

procedure TVmPage.Build;
begin
end;

procedure TVmPage.Activate;
begin
end;

function TVmPage.AddLabel(AParent: TWinControl; ALeft, ATop, AWidth: Integer; const ACaption: string;
  AColor: TColor; ASize: Integer; AAlign: TAlignment; ABold: Boolean): TLabel;
begin
  Result := TLabel.Create(Self);
  Result.Parent := AParent;
  Result.AutoSize := False;
  Result.Alignment := AAlign;
  Result.Layout := tlCenter;
  Result.Caption := ACaption;
  Result.Font.Name := VSR_FONT;
  Result.Font.Height := -ASize;
  Result.Font.Color := AColor;
  if ABold then Result.Font.Style := [fsBold];
  Result.SetBounds(ALeft, ATop, AWidth, ASize + 6);
end;

function TVmPage.AddPanel(AParent: TWinControl; ALeft, ATop, AWidth, AHeight: Integer;
  const ATitle: string): TPanel;
begin
  Result := TPanel.Create(Self);
  Result.Parent := AParent;
  Result.BevelOuter := bvNone;
  Result.ParentColor := False;
  Result.Color := clVsrHeaderFill;
  Result.Caption := '';
  Result.SetBounds(ALeft, ATop, AWidth, AHeight);
  if ATitle <> '' then
    AddLabel(Result, 0, 4, AWidth, ATitle, clVsrAccent, 11);
end;

end.
