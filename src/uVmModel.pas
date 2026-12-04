unit uVmModel;

{$mode objfpc}{$H+}

{ Het model van de editor: van elke parameter van de VM-3100Pro de laatst bekende waarde, en of die echt
  bekend is (van het apparaat gelezen of door de gebruiker gezet) of nog de standaardwaarde. Alle
  schermen lezen hieruit en melden wijzigingen hier, zodat een parameter die op meer plekken staat
  (het niveau staat op de mixer, de routing en de EQ-pagina) overal gelijk blijft.

  Geen UI en geen MIDI: wie het model gebruikt luistert naar OnChange (verversen) en OnSend (naar het
  apparaat sturen). Een waarde die van het apparaat komt gaat met SetFromDevice, zonder OnSend, anders
  stuurt de editor hem terug. }

interface

uses
  Classes, SysUtils, uVmParams;

type
  TVmChangeEvent = procedure(Sender: TObject; AScope: TVmScope; APart, AOff, AValue: Integer;
    AFromUser: Boolean) of object;

  TVmModel = class
  private
    FVal: array[TVmScope, 0..VM_CHANNELS, 0..127] of SmallInt;
    FKnown: array[TVmScope, 0..VM_CHANNELS, 0..127] of Boolean;
    FListeners: array of TVmChangeEvent;
    FOnSend: TVmChangeEvent;
    procedure Notify(AScope: TVmScope; APart, AOff, AValue: Integer; AFromUser: Boolean);
    procedure Store(AScope: TVmScope; APart, AOff, AValue: Integer; AKnown: Boolean);
  public
    constructor Create;
    function Get(AScope: TVmScope; APart, AOff: Integer): Integer;
    function IsKnown(AScope: TVmScope; APart, AOff: Integer): Boolean;
    { De gebruiker (of een geladen bestand) zet een waarde: onthouden, melden en laten versturen. }
    procedure SetFromUser(AScope: TVmScope; APart, AOff, AValue: Integer);
    { Een waarde van het apparaat: onthouden en melden, niet versturen. }
    procedure SetFromDevice(AScope: TVmScope; APart, AOff, AValue: Integer);
    { Een ontvangen DT1: elke byte die bij een bekende parameter hoort. Geeft het aantal gelezen bytes. }
    function ApplyDt1(AAddress: Integer; const AData: TBytes): Integer;
    { Alle bekende waarden als regels van een instellingenbestand, de kop eerst. }
    procedure SaveToStrings(AList: TStrings);
    { Past een instellingenbestand toe (als SetFromUser). Geeft het aantal toegepaste waarden, of -1 als
      de kop niet klopt; ASkipped is het aantal ongeldige regels. }
    function LoadFromStrings(AList: TStrings; out ASkipped: Integer): Integer;
    { Zet alles terug op de standaardwaarden en maakt alles onbekend (zonder te melden). }
    procedure Reset;
    { Wie wil weten dat een waarde veranderd is (door de gebruiker of van het apparaat): verversen. }
    procedure AddListener(AListener: TVmChangeEvent);
    property OnSend: TVmChangeEvent read FOnSend write FOnSend;
  end;

const
  VM_SETTINGS_HEADER = 'VM-3100Pro editor settings 1';

implementation

constructor TVmModel.Create;
begin
  inherited Create;
  Reset;
end;

procedure TVmModel.Reset;
var
  lI, lPart: Integer;
begin
  FillChar(FKnown, SizeOf(FKnown), 0);
  FillChar(FVal, SizeOf(FVal), 0);
  for lI := 0 to High(VmParams) do
    for lPart := 0 to VM_CHANNELS do
      FVal[VmParams[lI].Scope, lPart, VmParams[lI].Off] := VmParams[lI].Def;
end;

function TVmModel.Get(AScope: TVmScope; APart, AOff: Integer): Integer;
begin
  Result := FVal[AScope, APart, AOff];
end;

function TVmModel.IsKnown(AScope: TVmScope; APart, AOff: Integer): Boolean;
begin
  Result := FKnown[AScope, APart, AOff];
end;

procedure TVmModel.AddListener(AListener: TVmChangeEvent);
begin
  SetLength(FListeners, Length(FListeners) + 1);
  FListeners[High(FListeners)] := AListener;
end;

procedure TVmModel.Notify(AScope: TVmScope; APart, AOff, AValue: Integer; AFromUser: Boolean);
var
  i: Integer;
begin
  for i := 0 to High(FListeners) do
    FListeners[i](Self, AScope, APart, AOff, AValue, AFromUser);
end;

procedure TVmModel.Store(AScope: TVmScope; APart, AOff, AValue: Integer; AKnown: Boolean);
begin
  FVal[AScope, APart, AOff] := AValue;
  FKnown[AScope, APart, AOff] := AKnown;
end;

procedure TVmModel.SetFromUser(AScope: TVmScope; APart, AOff, AValue: Integer);
var
  lP: TVmParam;
begin
  lP := VmParam(AScope, AOff);
  if lP.ReadOnly then Exit;
  if AValue < lP.Min then AValue := lP.Min;
  if AValue > lP.Max then AValue := lP.Max;
  Store(AScope, APart, AOff, AValue, True);
  Notify(AScope, APart, AOff, AValue, True);
  if Assigned(FOnSend) then
    FOnSend(Self, AScope, APart, AOff, AValue, True);
end;

procedure TVmModel.SetFromDevice(AScope: TVmScope; APart, AOff, AValue: Integer);
begin
  Store(AScope, APart, AOff, AValue, True);
  Notify(AScope, APart, AOff, AValue, False);
end;

function TVmModel.ApplyDt1(AAddress: Integer; const AData: TBytes): Integer;
var
  i, lPart, lOff, lI: Integer;
  lScope: TVmScope;
begin
  Result := 0;
  for i := 0 to High(AData) do
    if VmDecodeAddr(AAddress + i, lScope, lPart, lOff) then
    begin
      lI := VmFindParam(lScope, lOff);
      if lI >= 0 then
      begin
        SetFromDevice(lScope, lPart, lOff, VmDecode(VmParams[lI], AData[i]));
        Inc(Result);
      end;
    end;
end;

procedure TVmModel.SaveToStrings(AList: TStrings);
var
  lScope: TVmScope;
  lPart, lI: Integer;
begin
  AList.Clear;
  AList.Add(VM_SETTINGS_HEADER);
  for lScope := Low(TVmScope) to High(TVmScope) do
    for lPart := 0 to VM_CHANNELS do
      for lI := 0 to High(VmParams) do
        if (VmParams[lI].Scope = lScope) and FKnown[lScope, lPart, VmParams[lI].Off] and
           not VmParams[lI].ReadOnly then
          AList.Add(Format('%s|%s=%d', [VmScopeName(lScope, lPart), VmParams[lI].Name,
            FVal[lScope, lPart, VmParams[lI].Off]]));
end;

function TVmModel.LoadFromStrings(AList: TStrings; out ASkipped: Integer): Integer;
var
  i, lBar, lEq, lPart, lI, lValue, lCode: Integer;
  lLine, lScopeText, lName: string;
  lScope: TVmScope;
  lFound: Boolean;
begin
  Result := -1;
  ASkipped := 0;
  i := 0;
  while (i < AList.Count) and ((Trim(AList[i]) = '') or (Copy(Trim(AList[i]), 1, 1) = '#')) do
    Inc(i);
  if (i >= AList.Count) or (Trim(AList[i]) <> VM_SETTINGS_HEADER) then Exit;
  Result := 0;
  Inc(i);
  for i := i to AList.Count - 1 do
  begin
    lLine := Trim(AList[i]);
    if (lLine = '') or (lLine[1] = '#') then Continue;
    lBar := Pos('|', lLine);
    lEq := Pos('=', lLine);
    if (lBar < 2) or (lEq < lBar + 2) then begin Inc(ASkipped); Continue; end;
    lScopeText := Copy(lLine, 1, lBar - 1);
    lName := Copy(lLine, lBar + 1, lEq - lBar - 1);
    Val(Copy(lLine, lEq + 1, MaxInt), lValue, lCode);
    if lCode <> 0 then begin Inc(ASkipped); Continue; end;
    lFound := False;
    for lScope := Low(TVmScope) to High(TVmScope) do
      for lPart := 0 to VmPartCount(lScope) do
        if (lPart >= 1) or (VmPartCount(lScope) = 1) then
          if (not lFound) and (VmScopeName(lScope, lPart) = lScopeText) then
            for lI := 0 to High(VmParams) do
              if (VmParams[lI].Scope = lScope) and (VmParams[lI].Name = lName) and
                 not VmParams[lI].ReadOnly and (lValue >= VmParams[lI].Min) and
                 (lValue <= VmParams[lI].Max) then
              begin
                SetFromUser(lScope, lPart, VmParams[lI].Off, lValue);
                Inc(Result);
                lFound := True;
                Break;
              end;
    if not lFound then Inc(ASkipped);
  end;
end;

end.
