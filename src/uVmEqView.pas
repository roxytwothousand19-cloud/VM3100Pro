unit uVmEqView;

{$mode objfpc}{$H+}

{ De frequentiekromme van de EQ van een kanaal, getekend in de stijl van de recorder: een donker vlak met
  een raster (20 Hz tot 20 kHz, -12 tot +12 dB), de kromme in het accentblauw en de drie banden als
  gouden stippen. Staat de EQ van het kanaal uit, dan is de kromme gedempt. Het besturingselement leest
  het model; ververs hem met Invalidate als er iets veranderd is. Zie uVmEq voor de rekenkant. }

interface

uses
  Classes, SysUtils, Math, Controls, Graphics, BGRABitmap, BGRABitmapTypes, uVsrTheme, uVsrControl,
  uVmParams, uVmModel, uVmEq;

type
  TVmEqView = class(TVsrControl)
  private
    FModel: TVmModel;
    FChannel: Integer;
    FPlot: TRect;
    function XOfHz(AHz: Double): Single;
    function YOfDb(ADb: Double): Single;
    procedure SetChannel(AValue: Integer);
  protected
    procedure Paint; override;
  public
    constructor Create(AOwner: TComponent); override;
    procedure SetModel(AModel: TVmModel);
    property Channel: Integer read FChannel write SetChannel;
  end;

implementation

function PlusSign(AValue: Integer): string;
begin
  if AValue > 0 then Result := '+' else Result := '';
end;

const
  cMinHz = 20.0;
  cMaxHz = 20000.0;
  cMaxDb = 15.0;                    // ruimte boven de +12 voor banden die elkaar versterken

constructor TVmEqView.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FChannel := 1;
  Width := 640;
  Height := 280;
end;

procedure TVmEqView.SetModel(AModel: TVmModel);
begin
  FModel := AModel;
  Invalidate;
end;

procedure TVmEqView.SetChannel(AValue: Integer);
begin
  if FChannel = AValue then Exit;
  FChannel := AValue;
  Invalidate;
end;

function TVmEqView.XOfHz(AHz: Double): Single;
begin
  Result := FPlot.Left + (FPlot.Right - FPlot.Left) * Log10(AHz / cMinHz) / Log10(cMaxHz / cMinHz);
end;

function TVmEqView.YOfDb(ADb: Double): Single;
begin
  Result := FPlot.Top + (FPlot.Bottom - FPlot.Top) * (cMaxDb - ADb) / (2 * cMaxDb);
end;

procedure TVmEqView.Paint;
var
  lBmp: TBGRABitmap;
  lPts: array of TPointF;
  i, lN: Integer;
  lHz, lDb: Double;
  lOn: Boolean;
  lHiF, lHiG, lMidF, lMidG, lMidQ, lLoF, lLoG: Integer;
  lColor: TBGRAPixel;
  lDecade: Double;

  procedure Dot(AHz: Double; AGain: Integer);
  var
    lX, lY: Single;
  begin
    lX := XOfHz(AHz);
    lY := YOfDb(EqGainOfData(AGain));
    lBmp.FillEllipseAntialias(lX, lY, 5, 5, VsrBGRA(clVsrGold));
    lBmp.EllipseAntialias(lX, lY, 5, 5, VsrBGRA(clVsrInk), 1);
  end;

  function Pick(ACond: Boolean; A, B: TColor): TColor;
  begin
    if ACond then Result := A else Result := B;
  end;

begin
  lBmp := BeginDraw(clVsrInk);
  FPlot := Rect(40, 10, Width - 10, Height - 22);
  // het raster
  for i := -2 to 2 do
    lBmp.DrawLineAntialias(FPlot.Left, YOfDb(i * 6), FPlot.Right, YOfDb(i * 6),
      VsrBGRA(Pick(i = 0, clVsrLaneBorder, clVsrLane)), 1);
  lDecade := cMinHz;
  while lDecade < cMaxHz do
  begin
    for i := 1 to 9 do
      if lDecade * i <= cMaxHz then
        lBmp.DrawLineAntialias(XOfHz(lDecade * i), FPlot.Top, XOfHz(lDecade * i), FPlot.Bottom,
          VsrBGRA(Pick(i = 1, clVsrLaneBorder, clVsrLane)), 1);
    lDecade := lDecade * 10;
  end;
  if (FModel <> nil) and (FChannel >= 1) then
  begin
    lOn := FModel.Get(vsChannel, FChannel, pcEqSw) <> 0;
    lHiF := FModel.Get(vsChannel, FChannel, pcEqHiF);
    lHiG := FModel.Get(vsChannel, FChannel, pcEqHiG);
    lMidF := FModel.Get(vsChannel, FChannel, pcEqMidF);
    lMidG := FModel.Get(vsChannel, FChannel, pcEqMidG);
    lMidQ := FModel.Get(vsChannel, FChannel, pcEqMidQ);
    lLoF := FModel.Get(vsChannel, FChannel, pcEqLoF);
    lLoG := FModel.Get(vsChannel, FChannel, pcEqLoG);
    lN := FPlot.Right - FPlot.Left;
    SetLength(lPts, lN + 1);
    for i := 0 to lN do
    begin
      lHz := cMinHz * Power(cMaxHz / cMinHz, i / lN);
      lDb := EqResponseDb(lHz, lHiF, lHiG, lMidF, lMidG, lMidQ, lLoF, lLoG);
      lDb := EnsureRange(lDb, -cMaxDb, cMaxDb);
      lPts[i] := PointF(FPlot.Left + i, YOfDb(lDb));
    end;
    if lOn then lColor := VsrBGRA(clVsrAccent) else lColor := VsrBGRA(clVsrTextDim);
    lBmp.DrawPolyLineAntialias(lPts, lColor, 2.2);
    if lOn then
    begin
      Dot(EqFreqHz(ebLow, lLoF), lLoG);
      Dot(EqFreqHz(ebMid, lMidF), lMidG);
      Dot(EqFreqHz(ebHigh, lHiF), lHiG);
    end;
  end;
  EndDraw;
  // de teksten bij het raster
  for i := -2 to 2 do
    PaintText(Rect(0, Round(YOfDb(i * 6)) - 8, FPlot.Left - 4, Round(YOfDb(i * 6)) + 8),
      PlusSign(i) + IntToStr(i * 6), clVsrTextDim, 10, taRightJustify);
  PaintText(Rect(Round(XOfHz(100)) - 20, FPlot.Bottom + 2, Round(XOfHz(100)) + 20, Height), '100', clVsrTextDim, 10);
  PaintText(Rect(Round(XOfHz(1000)) - 20, FPlot.Bottom + 2, Round(XOfHz(1000)) + 20, Height), '1k', clVsrTextDim, 10);
  PaintText(Rect(Round(XOfHz(10000)) - 20, FPlot.Bottom + 2, Round(XOfHz(10000)) + 20, Height), '10k', clVsrTextDim, 10);
end;

end.
