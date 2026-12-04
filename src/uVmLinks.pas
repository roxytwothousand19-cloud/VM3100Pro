unit uVmLinks;

{$mode objfpc}{$H+}

{ De koppeling tussen het model (uVmModel) en de besturingen. Een pagina maakt haar knoppen, faders,
  schakelaars en keuzeboxen met de bouwfuncties hieronder; elke besturing hoort bij een parameter
  (scope, deel, offset). Draai je eraan, dan gaat de waarde naar het model (dat hem laat versturen);
  verandert het model (van het apparaat, uit een bestand, of via een andere besturing van dezelfde
  parameter) dan komt de nieuwe waarde op alle besturingen die erbij horen. Zo blijft het niveau van een
  kanaal op de mixer, de routing en de EQ-pagina gelijk, zonder dat de pagina's elkaar kennen.

  Ook hier: het gekozen kanaal (de pagina's EQ en routing volgen het), en de tekst van wat de muis
  aanwijst, die de statusregel onderin toont. }

interface

uses
  Classes, SysUtils, Controls, Graphics, uVsrTheme, uVsrControl, uVsrKnob, uVsrFader, uVsrButton,
  uVsrChoice, uVmParams, uVmModel, uVmText, uVmEq, uVmRouting;

type
  TVmHintEvent = procedure(Sender: TObject; const AText: string) of object;

  { Een eigen omrekening tussen wat de besturing toont en wat het model bewaart (de EQ-frequentie in
    stappen, de versterking in dB). }
  TVmMapEvent = function(AValue: Integer): Integer of object;

  TVmLinkKind = (lkKnob, lkFader, lkButton, lkChoice, lkCycle);

  TVmLink = record
    Kind: TVmLinkKind;
    Scope: TVmScope;
    Part: Integer;
    Off: Integer;
    Ctl: TVsrControl;
    ToCtl, ToModel: TVmMapEvent;
  end;

  TVmContext = class
  private
    FModel: TVmModel;
    FLinks: array of TVmLink;
    FSelected: Integer;
    FOnSelect: TNotifyEvent;
    FOnHint: TVmHintEvent;
    FHintFor: TObject;
    procedure ModelChanged(Sender: TObject; AScope: TVmScope; APart, AOff, AValue: Integer;
      AFromUser: Boolean);
    procedure CtlChange(Sender: TObject);
    procedure CtlHover(Sender: TObject; AInside: Boolean);
    procedure SetSelected(AValue: Integer);
    function Add(AKind: TVmLinkKind; AScope: TVmScope; APart, AOff: Integer; ACtl: TVsrControl): Integer;
    function Find(ACtl: TObject): Integer;
    procedure Show(AIndex: Integer);
    procedure ShowSilent(AIndex: Integer);
  public
    constructor Create(AModel: TVmModel);
    { De waarde van een parameter als tekst: 'Ch 3  Level = 100'. }
    function Describe(AScope: TVmScope; APart, AOff: Integer): string;

    function Knob(AParent: TWinControl; AScope: TVmScope; APart, AOff, ALeft, ATop, ASize: Integer;
      ABipolar: Boolean = False): TVsrKnob;
    { Een knop met een eigen omrekening: de knop loopt van AMin tot AMax en AToModel zet die om naar de data
      (en AToCtl terug). }
    function MappedKnob(AParent: TWinControl; AScope: TVmScope; APart, AOff, ALeft, ATop, ASize: Integer;
      AMin, AMax, ADefault: Integer; AToCtl, AToModel: TVmMapEvent; ABipolar: Boolean): TVsrKnob;
    function Fader(AParent: TWinControl; AScope: TVmScope; APart, AOff, ALeft, ATop, AWidth,
      AHeight: Integer): TVsrFader;
    function Button(AParent: TWinControl; AScope: TVmScope; APart, AOff, ALeft, ATop, AWidth,
      AHeight: Integer; const ACaption: string; AKind: TVsrButtonKind = vbAccent): TVsrButton;
    { Een knop die door 0, 1 en 2 loopt (Off, Pre, Pst): het opschrift volgt de stand. }
    function Cycle(AParent: TWinControl; AScope: TVmScope; APart, AOff, ALeft, ATop, AWidth,
      AHeight: Integer): TVsrButton;
    { Een keuzebox met de namen van de parameter (uit uVmText) of een eigen lijst. }
    function Choice(AParent: TWinControl; AScope: TVmScope; APart, AOff, ALeft, ATop, AWidth,
      AHeight: Integer): TVsrChoice;
    { Koppelt een bestaande besturing (bijvoorbeeld uit een TVsrStrip) aan een parameter. }
    procedure AttachKnob(AKnob: TVsrKnob; AScope: TVmScope; APart, AOff: Integer; ABipolar: Boolean = False);
    procedure AttachFader(AFader: TVsrFader; AScope: TVmScope; APart, AOff: Integer);
    procedure AttachButton(AButton: TVsrButton; AScope: TVmScope; APart, AOff: Integer);
    procedure AttachCycle(AButton: TVsrButton; AScope: TVmScope; APart, AOff: Integer);
    procedure AttachChoice(AChoice: TVsrChoice; AScope: TVmScope; APart, AOff: Integer);
    { Laat alle besturingen met deze ouder een ander deel (kanaal) bedienen: de EQ-pagina heeft een set
      knoppen die het gekozen kanaal volgt. }
    procedure Retarget(AParent: TWinControl; APart: Integer);
    { Zet een tekst in de statusregel. }
    procedure ShowHint(const AText: string);
    { Laat de statusregel de Title van een besturing zonder eigen parameter tonen als de muis erboven staat. }
    procedure Hoverable(ACtl: TVsrControl);
    { Zet alle besturingen op wat het model nu heeft. }
    procedure RefreshAll;
    property Model: TVmModel read FModel;
    property SelectedChannel: Integer read FSelected write SetSelected;
    property OnSelect: TNotifyEvent read FOnSelect write FOnSelect;
    property OnHint: TVmHintEvent read FOnHint write FOnHint;
  end;

implementation

constructor TVmContext.Create(AModel: TVmModel);
begin
  inherited Create;
  FModel := AModel;
  FSelected := 1;
  FModel.AddListener(@ModelChanged);
end;

procedure TVmContext.SetSelected(AValue: Integer);
begin
  if AValue < 1 then AValue := 1;
  if AValue > VM_CHANNELS then AValue := VM_CHANNELS;
  if AValue = FSelected then Exit;
  FSelected := AValue;
  if Assigned(FOnSelect) then FOnSelect(Self);
end;

function TVmContext.Describe(AScope: TVmScope; APart, AOff: Integer): string;
begin
  Result := VmParamTitle(AScope, APart, AOff) + ' = ' +
    VmValueText(AScope, AOff, FModel.Get(AScope, APart, AOff));
  if not FModel.IsKnown(AScope, APart, AOff) then
    Result := Result + '  (not read from the mixer yet)';
end;

function TVmContext.Add(AKind: TVmLinkKind; AScope: TVmScope; APart, AOff: Integer; ACtl: TVsrControl): Integer;
begin
  Result := Length(FLinks);
  SetLength(FLinks, Result + 1);
  FLinks[Result].Kind := AKind;
  FLinks[Result].Scope := AScope;
  FLinks[Result].Part := APart;
  FLinks[Result].Off := AOff;
  FLinks[Result].Ctl := ACtl;
  ACtl.Title := VmParamTitle(AScope, APart, AOff);
  ACtl.OnHover := @CtlHover;
end;

function TVmContext.Find(ACtl: TObject): Integer;
var
  i: Integer;
begin
  for i := 0 to High(FLinks) do
    if FLinks[i].Ctl = ACtl then Exit(i);
  Result := -1;
end;

{ De waarde van het model op de besturing, zonder OnChange. }
procedure TVmContext.ShowSilent(AIndex: Integer);
var
  lV: Integer;
begin
  with FLinks[AIndex] do
  begin
    lV := FModel.Get(Scope, Part, Off);
    if Assigned(ToCtl) then lV := ToCtl(lV);
    case Kind of
      lkKnob: TVsrKnob(Ctl).SetValueSilent(lV);
      lkFader: TVsrFader(Ctl).SetValueSilent(lV);
      lkButton: TVsrButton(Ctl).SetDownSilent(lV <> 0);
      lkCycle:
        begin
          TVsrButton(Ctl).SetDownSilent(lV <> 0);
          TVsrButton(Ctl).Caption := VmSendName(lV);
          if lV = 2 then TVsrButton(Ctl).Kind := vbSolo else TVsrButton(Ctl).Kind := vbAccent;
        end;
      lkChoice: TVsrChoice(Ctl).SelectTagSilent(lV);
    end;
    Ctl.Invalidate;
  end;
end;

procedure TVmContext.Show(AIndex: Integer);
begin
  ShowSilent(AIndex);
end;

procedure TVmContext.Retarget(AParent: TWinControl; APart: Integer);
var
  i: Integer;
begin
  for i := 0 to High(FLinks) do
    if FLinks[i].Ctl.Parent = AParent then
    begin
      FLinks[i].Part := APart;
      FLinks[i].Ctl.Title := VmParamTitle(FLinks[i].Scope, APart, FLinks[i].Off);
      ShowSilent(i);
    end;
end;

procedure TVmContext.ShowHint(const AText: string);
begin
  if Assigned(FOnHint) then FOnHint(Self, AText);
end;

procedure TVmContext.Hoverable(ACtl: TVsrControl);
begin
  ACtl.OnHover := @CtlHover;
end;

procedure TVmContext.RefreshAll;
var
  i: Integer;
begin
  for i := 0 to High(FLinks) do ShowSilent(i);
end;

procedure TVmContext.ModelChanged(Sender: TObject; AScope: TVmScope; APart, AOff, AValue: Integer;
  AFromUser: Boolean);
var
  i: Integer;
begin
  for i := 0 to High(FLinks) do
    if (FLinks[i].Scope = AScope) and (FLinks[i].Part = APart) and (FLinks[i].Off = AOff) then
      ShowSilent(i);
  // wie nu boven een besturing staat ziet de nieuwe waarde meteen in de statusregel
  if (FHintFor <> nil) and Assigned(FOnHint) then
  begin
    i := Find(FHintFor);
    if (i >= 0) and (FLinks[i].Scope = AScope) and (FLinks[i].Part = APart) and (FLinks[i].Off = AOff) then
      FOnHint(Self, Describe(AScope, APart, AOff));
  end;
end;

procedure TVmContext.CtlHover(Sender: TObject; AInside: Boolean);
var
  i: Integer;
begin
  if not AInside then
  begin
    if FHintFor = Sender then FHintFor := nil;
    if Assigned(FOnHint) then FOnHint(Self, '');
    Exit;
  end;
  i := Find(Sender);
  if i < 0 then
  begin
    // een besturing zonder eigen parameter (een busknop, het kanaalnummer): zijn titel is de uitleg
    FHintFor := nil;
    if Assigned(FOnHint) and (Sender is TVsrControl) then
      FOnHint(Self, TVsrControl(Sender).Title);
    Exit;
  end;
  FHintFor := Sender;
  if Assigned(FOnHint) then
    FOnHint(Self, Describe(FLinks[i].Scope, FLinks[i].Part, FLinks[i].Off));
end;

procedure TVmContext.CtlChange(Sender: TObject);
var
  i, lV: Integer;
begin
  i := Find(Sender);
  if i < 0 then Exit;
  with FLinks[i] do
  begin
    case Kind of
      lkKnob: lV := TVsrKnob(Ctl).Value;
      lkFader: lV := TVsrFader(Ctl).Value;
      lkButton: lV := Ord(TVsrButton(Ctl).Down);
      lkChoice: lV := TVsrChoice(Ctl).Tags[TVsrChoice(Ctl).ItemIndex];
      lkCycle: lV := (FModel.Get(Scope, Part, Off) + 1) mod 3;
    else
      lV := 0;
    end;
    if Assigned(ToModel) then lV := ToModel(lV);
    FModel.SetFromUser(Scope, Part, Off, lV);
    if Kind = lkCycle then ShowSilent(i);
  end;
end;

function TVmContext.Knob(AParent: TWinControl; AScope: TVmScope; APart, AOff, ALeft, ATop, ASize: Integer;
  ABipolar: Boolean): TVsrKnob;
var
  lP: TVmParam;
begin
  Result := TVsrKnob.Create(AParent);
  Result.Parent := AParent;
  Result.SetBounds(ALeft, ATop, ASize, ASize);
  AttachKnob(Result, AScope, APart, AOff, ABipolar);
end;

procedure TVmContext.AttachKnob(AKnob: TVsrKnob; AScope: TVmScope; APart, AOff: Integer; ABipolar: Boolean);
var
  lP: TVmParam;
begin
  lP := VmParam(AScope, AOff);
  AKnob.SetRange(lP.Min, lP.Max, lP.Def);
  AKnob.Bipolar := ABipolar;
  AKnob.OnChange := @CtlChange;
  ShowSilent(Add(lkKnob, AScope, APart, AOff, AKnob));
end;

function TVmContext.MappedKnob(AParent: TWinControl; AScope: TVmScope; APart, AOff, ALeft, ATop, ASize: Integer;
  AMin, AMax, ADefault: Integer; AToCtl, AToModel: TVmMapEvent; ABipolar: Boolean): TVsrKnob;
var
  lI: Integer;
begin
  Result := TVsrKnob.Create(AParent);
  Result.Parent := AParent;
  Result.SetBounds(ALeft, ATop, ASize, ASize);
  Result.SetRange(AMin, AMax, ADefault);
  Result.Bipolar := ABipolar;
  Result.OnChange := @CtlChange;
  lI := Add(lkKnob, AScope, APart, AOff, Result);
  FLinks[lI].ToCtl := AToCtl;
  FLinks[lI].ToModel := AToModel;
  ShowSilent(lI);
end;

function TVmContext.Fader(AParent: TWinControl; AScope: TVmScope; APart, AOff, ALeft, ATop, AWidth,
  AHeight: Integer): TVsrFader;
var
  lP: TVmParam;
begin
  Result := TVsrFader.Create(AParent);
  Result.Parent := AParent;
  Result.SetBounds(ALeft, ATop, AWidth, AHeight);
  AttachFader(Result, AScope, APart, AOff);
end;

procedure TVmContext.AttachFader(AFader: TVsrFader; AScope: TVmScope; APart, AOff: Integer);
var
  lP: TVmParam;
begin
  lP := VmParam(AScope, AOff);
  AFader.SetRange(lP.Min, lP.Max, lP.Def);
  AFader.OnChange := @CtlChange;
  ShowSilent(Add(lkFader, AScope, APart, AOff, AFader));
end;

function TVmContext.Button(AParent: TWinControl; AScope: TVmScope; APart, AOff, ALeft, ATop, AWidth,
  AHeight: Integer; const ACaption: string; AKind: TVsrButtonKind): TVsrButton;
begin
  Result := TVsrButton.Create(AParent);
  Result.Parent := AParent;
  Result.SetBounds(ALeft, ATop, AWidth, AHeight);
  Result.Caption := ACaption;
  Result.Kind := AKind;
  AttachButton(Result, AScope, APart, AOff);
end;

procedure TVmContext.AttachButton(AButton: TVsrButton; AScope: TVmScope; APart, AOff: Integer);
begin
  AButton.OnChange := @CtlChange;
  ShowSilent(Add(lkButton, AScope, APart, AOff, AButton));
end;

function TVmContext.Cycle(AParent: TWinControl; AScope: TVmScope; APart, AOff, ALeft, ATop, AWidth,
  AHeight: Integer): TVsrButton;
begin
  Result := TVsrButton.Create(AParent);
  Result.Parent := AParent;
  Result.SetBounds(ALeft, ATop, AWidth, AHeight);
  AttachCycle(Result, AScope, APart, AOff);
end;

procedure TVmContext.AttachCycle(AButton: TVsrButton; AScope: TVmScope; APart, AOff: Integer);
begin
  AButton.FontSize := 9;
  AButton.AutoToggle := False;
  AButton.OnClick := @CtlChange;
  ShowSilent(Add(lkCycle, AScope, APart, AOff, AButton));
end;

function TVmContext.Choice(AParent: TWinControl; AScope: TVmScope; APart, AOff, ALeft, ATop, AWidth,
  AHeight: Integer): TVsrChoice;
var
  lP: TVmParam;
  v: Integer;
begin
  Result := TVsrChoice.Create(AParent);
  Result.Parent := AParent;
  Result.SetBounds(ALeft, ATop, AWidth, AHeight);
  AttachChoice(Result, AScope, APart, AOff);
end;

procedure TVmContext.AttachChoice(AChoice: TVsrChoice; AScope: TVmScope; APart, AOff: Integer);
var
  lP: TVmParam;
  v: Integer;
begin
  lP := VmParam(AScope, AOff);
  for v := lP.Min to lP.Max do
    AChoice.AddItem(VmValueText(AScope, AOff, v), v);
  AChoice.OnChange := @CtlChange;
  ShowSilent(Add(lkChoice, AScope, APart, AOff, AChoice));
end;

end.
