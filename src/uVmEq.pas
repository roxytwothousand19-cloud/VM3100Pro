unit uVmEq;

{$mode objfpc}{$H+}

{ De EQ van een VM-3100Pro-kanaal: de tabellen uit de MIDI Implementation (frequentie, versterking en
  Q van de data naar echte waarden) en de frequentiekromme om te tekenen. Geen UI en geen MIDI.

  De frequentietabel geeft elke tweede waarde (00H, 02H, ... 7EH); de editor stelt de frequentie in
  stappen van die tabel in (stap = data div 2) en een oneven waarde van het apparaat valt op de stap
  eronder. De versterking is -12..+12 dB in stappen van 1 dB; de data van een dB-stap staat in de tabel.
  De Q van de middenband: 0.5, 1, 2, 4, 8 bij data 00H, 15H, 2AH, 3FH, 54H (de tabel in het handboek
  noemt voor 1 en 2 allebei 2AH; 15H is wat in de rij past, met gelijke stappen van 21).

  De kromme is een benadering voor het beeld (hoog en laag als shelving, midden als peaking); het
  apparaat zelf kan er een beetje van afwijken. }

interface

const
  EQ_STEPS = 64;                  // het aantal stappen van de frequentietabel (data div 2)
  EQ_GAIN_MIN = -12;
  EQ_GAIN_MAX = 12;
  EQ_Q_STEPS = 5;

  EqHiHz: array[0..EQ_STEPS - 1] of Double = (
    400, 425, 452, 481, 512, 545, 580, 617, 657, 699, 744, 791, 842, 896, 954, 1020, 1080,
    1150, 1220, 1300, 1380, 1470, 1570, 1670, 1780, 1890, 2010, 2140, 2280, 2420, 2580, 2740,
    2920, 3100, 3300, 3520, 3740, 3980, 4230, 4510, 4790, 5100, 5430, 5780, 6150, 6540, 6960,
    7410, 7880, 8380, 8920, 9490, 10100, 10750, 11440, 12170, 12950, 13780, 14660, 15600,
    16600, 17660, 18800, 20000
  );
  EqMidHz: array[0..EQ_STEPS - 1] of Double = (
    200, 212, 224, 238, 252, 268, 284, 301, 319, 338, 359, 380, 403, 428, 453, 481, 510, 541,
    573, 608, 645, 683, 725, 768, 815, 864, 916, 971, 1030, 1090, 1160, 1230, 1300, 1380,
    1460, 1550, 1650, 1750, 1850, 1960, 2080, 2210, 2340, 2480, 2630, 2790, 2960, 3130, 3320,
    3520, 3740, 3960, 4200, 4450, 4720, 5010, 5310, 5630, 5970, 6330, 6710, 7120, 7550, 8000
  );
  EqLoHz: array[0..EQ_STEPS - 1] of Double = (
    20, 21, 23, 24, 26, 28, 31, 33, 35, 38, 41, 44, 48, 51, 55, 59, 64, 69, 74, 80, 86, 92,
    99, 107, 115, 124, 133, 143, 154, 166, 179, 192, 207, 223, 240, 258, 277, 298, 321, 346,
    372, 400, 430, 463, 498, 536, 577, 621, 668, 718, 773, 831, 895, 962, 1040, 1110, 1200,
    1290, 1390, 1490, 1610, 1730, 1860, 2000
  );

  { De data van -12..+12 dB. }
  EqGainData: array[0..24] of Byte = (
    $00, $05, $0A, $0F, $14, $19, $1E, $23, $28, $2D, $32, $37, $40,
    $48, $4D, $52, $57, $5C, $61, $66, $6B, $70, $75, $7A, $7F);
  EqQData: array[0..EQ_Q_STEPS - 1] of Byte = ($00, $15, $2A, $3F, $54);
  EqQValue: array[0..EQ_Q_STEPS - 1] of Double = (0.5, 1, 2, 4, 8);

type
  TEqBand = (ebHigh, ebMid, ebLow);

function EqStepOfData(AData: Integer): Integer;               // 0..63
function EqDataOfStep(AStep: Integer): Integer;               // 0..126
function EqFreqHz(ABand: TEqBand; AData: Integer): Double;
function EqFreqText(ABand: TEqBand; AData: Integer): string;   // '2.92k' of '400'
function EqGainOfData(AData: Integer): Integer;               // -12..+12 dB
function EqDataOfGain(ADb: Integer): Integer;
function EqGainText(AData: Integer): string;                   // '+3 dB'
function EqQStepOfData(AData: Integer): Integer;               // 0..4
function EqQOfData(AData: Integer): Double;
function EqQText(AData: Integer): string;

{ De totale versterking in dB bij AHz van de drie banden (gegevens als de data van het apparaat). }
function EqResponseDb(AHz: Double; AHiF, AHiG, AMidF, AMidG, AMidQ, ALoF, ALoG: Integer): Double;

implementation

uses
  SysUtils, Math;

var
  gFmt: TFormatSettings;

function EqStepOfData(AData: Integer): Integer;
begin
  Result := AData div 2;
  if Result < 0 then Result := 0;
  if Result > EQ_STEPS - 1 then Result := EQ_STEPS - 1;
end;

function EqDataOfStep(AStep: Integer): Integer;
begin
  if AStep < 0 then AStep := 0;
  if AStep > EQ_STEPS - 1 then AStep := EQ_STEPS - 1;
  Result := AStep * 2;
end;

function EqFreqHz(ABand: TEqBand; AData: Integer): Double;
var
  lStep: Integer;
begin
  lStep := EqStepOfData(AData);
  case ABand of
    ebHigh: Result := EqHiHz[lStep];
    ebMid: Result := EqMidHz[lStep];
  else
    Result := EqLoHz[lStep];
  end;
end;

function EqFreqText(ABand: TEqBand; AData: Integer): string;
var
  lHz: Double;
begin
  lHz := EqFreqHz(ABand, AData);
  if lHz >= 1000 then
    Result := FormatFloat('0.##', lHz / 1000, gFmt) + 'k'
  else
    Result := FormatFloat('0', lHz);
end;

function EqGainOfData(AData: Integer): Integer;
var
  i: Integer;
begin
  Result := EQ_GAIN_MIN;
  for i := 0 to 24 do
    if AData >= EqGainData[i] then
      Result := EQ_GAIN_MIN + i;
end;

function EqDataOfGain(ADb: Integer): Integer;
begin
  if ADb < EQ_GAIN_MIN then ADb := EQ_GAIN_MIN;
  if ADb > EQ_GAIN_MAX then ADb := EQ_GAIN_MAX;
  Result := EqGainData[ADb - EQ_GAIN_MIN];
end;

function EqGainText(AData: Integer): string;
var
  lDb: Integer;
begin
  lDb := EqGainOfData(AData);
  if lDb > 0 then Result := '+' + IntToStr(lDb) + ' dB' else Result := IntToStr(lDb) + ' dB';
end;

function EqQStepOfData(AData: Integer): Integer;
var
  i: Integer;
begin
  Result := 0;
  for i := 0 to EQ_Q_STEPS - 1 do
    if AData >= EqQData[i] - 10 then      // de dichtstbijzijnde stap (de stappen liggen 21 uit elkaar)
      Result := i;
end;

function EqQOfData(AData: Integer): Double;
begin
  Result := EqQValue[EqQStepOfData(AData)];
end;

function EqQText(AData: Integer): string;
begin
  Result := 'Q ' + FormatFloat('0.#', EqQOfData(AData), gFmt);
end;

type
  TCx = record Re, Im: Double; end;

function Cx(ARe, AIm: Double): TCx;
begin
  Result.Re := ARe; Result.Im := AIm;
end;

function CxMag2(const A: TCx): Double;
begin
  Result := A.Re * A.Re + A.Im * A.Im;
end;

{ |(a2 s^2 + a1 s + a0) / (b2 s^2 + b1 s + b0)| met s = j x, in dB. }
function BiquadDb(X, A2, A1, A0, B2, B1, B0: Double): Double;
var
  lNum, lDen: TCx;
begin
  lNum := Cx(A0 - A2 * X * X, A1 * X);
  lDen := Cx(B0 - B2 * X * X, B1 * X);
  Result := 10 * Log10(CxMag2(lNum) / CxMag2(lDen));
end;

function EqResponseDb(AHz: Double; AHiF, AHiG, AMidF, AMidG, AMidQ, ALoF, ALoG: Integer): Double;
var
  lA, lS, lX, lQ: Double;
begin
  Result := 0;
  // hoog: shelving
  lA := Power(10, EqGainOfData(AHiG) / 40);
  lS := Sqrt(lA) / 0.7071;
  lX := AHz / EqFreqHz(ebHigh, AHiF);
  Result := Result + BiquadDb(lX, lA * lA, lA * lS, lA * 1, 1, lS, lA) * 1;
  // midden: peaking
  lA := Power(10, EqGainOfData(AMidG) / 40);
  lQ := EqQOfData(AMidQ);
  lX := AHz / EqFreqHz(ebMid, AMidF);
  Result := Result + BiquadDb(lX, 1, lA / lQ, 1, 1, 1 / (lA * lQ), 1);
  // laag: shelving
  lA := Power(10, EqGainOfData(ALoG) / 40);
  lS := Sqrt(lA) / 0.7071;
  lX := AHz / EqFreqHz(ebLow, ALoF);
  Result := Result + BiquadDb(lX, lA, lA * lS, lA * lA, lA, lS, 1);
end;

initialization
  gFmt := DefaultFormatSettings;
  gFmt.DecimalSeparator := '.';

end.
