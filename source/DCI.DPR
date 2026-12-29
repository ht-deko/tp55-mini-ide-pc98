(****************************************************************************)
(* IDE Main Program (Mini IDE for Delphi Command-line compiler)             *)
(****************************************************************************)
program DCI;
{$M 16384, 0, 65536}
{$I MACHINE.INC}

uses
  Dos, IDEMain;

begin
  with IdeRec do
  begin
    TitleStr        := 'Delphi 1.0 CC IDE';
    VersionStr      := 'Version 1.00';
    CopyrightStr    := 'Copyright (C) DEKO 2026';
    DefaultExt      := '.DPR';
    CompilerName    := 'DCC';
    HasTargetSwitch := True;
    TargetMode      := 0;     (* 0: DOS Real, 1: DPMI16, 2: Win16 *)
    UseExEditor     := False; (* External Editor *)
    ExEditorName    := 'RED.EXE';
    ExEditorParam   := '-$(LINE) $(FILE)';
    UseDebugger     := False;
    HideMenu        := False;
  end;
  RunIDE;
end.
