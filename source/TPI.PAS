(****************************************************************************)
(* IDE Main Program (Mini IDE for Turbo Pascal Command-line compiler)       *)
(****************************************************************************)
program TPI;
{$M 16384, 0, 65536}
{$I MACHINE.INC}

uses
  Dos, IDEMain;

begin
  with IdeRec do
  begin
    TitleStr        := 'Turbo Pascal 5.5 CC IDE';
    VersionStr      := 'Version 2.00';
    CopyrightStr    := 'Copyright (C) DEKO 2026';
    DefaultExt      := '.PAS';
    CompilerName    := 'TPC';
    HasTargetSwitch := False;
    UseExEditor     := False; (* External Editor *)
    ExEditorName    := 'RED.EXE';
    ExEditorParam   := '-$(LINE) $(FILE)';
    UseDebugger     := False; (* Default Value *)
    HideMenu        := False; (* Default Value *)
  end;
  RunIDE;
end.
