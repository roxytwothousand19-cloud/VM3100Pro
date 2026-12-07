# VM3100Pro

De werkafspraken in `..\RolandShared\CLAUDE.md` gelden ook voor dit project (stijl, prefixen, gedeelde code, git):

@../RolandShared/CLAUDE.md

## Dit project
- Doel: editor voor de Roland VM-3100Pro over MIDI SysEx.
- Omgeving: Lazarus / Free Pascal (LCL).
- Bouwen: `lazbuild VM3100Pro.lpi` (zie README.md).
- Tests: `tests\TestVm.pas`.

## Afwijkingen van RolandShared
- De `uVsr*`-besturingen en `uRolandMidiSetup` zijn nog alleen voor Lazarus en compileren nog niet onder FMX; dat wordt opgelost met compiler-directives.
