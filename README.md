# VM-3100Pro editor

Editor voor de Roland VM-3100Pro, gebouwd met Lazarus / Free Pascal (LCL), uiterlijk van de VSR-recorder.
Build: `lazbuild VM3100Pro.lpi` (uitvoer in `bin\`). Tests: `tests\TestVm.pas` (fpc-console, 110 controles).

Pagina's (elk een TFrame in een eigen unit): Mixer, Routing, EQ, Dyn/FX, System.
Gedeelde controls: `..\RolandShared\controls\uVsr*.pas` (nog niet gecommit/gepusht).

## Let op
- MIDI SETUP (het venster) kiest met een klik op de poortregel de volgende poort met een ingang en een
  uitgang met dezelfde naam (`uRolandWatch`); de keuzelijsten bovenin blijven voor een aparte in- en uitgang.
- De routinglogica (assign vs. send per bus-type) is afgeleid uit de adreskaart en nog niet op de hardware geverifieerd.
- De EQ-kromme is een benadering. FX-algoritmeparameters en bulk-dumps zijn niet geimplementeerd.
- LIVE SYNC (System-pagina) zet MIDI Control Type op SYS-EX zodat de mixer eigen bewegingen terugmeldt.
- Snapshot-modus: `VM3100Pro.exe -snap <prefix>` schrijft elke pagina als PNG.

## Effecten
De FX-pagina kent alle 24 algoritmen en 533 parameters. `src/uVmFxData.pas` wordt gegenereerd:
`perl tools/genfx.pl <MI-tekst> src/uVmFxData.pas`. Waarden van twee bytes zijn 7-bit-paren (met teken: 00 00H = -8192).
Niet gedaan: bulk-dumps van effectpatches en scenes (de MI noemt alleen de adressen, geen formaat) en een nauwkeuriger EQ-kromme.
