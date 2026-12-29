(****************************************************************************)
(* IDE Main Program (for Turbo Pascal 5.5)                                  *)
(****************************************************************************)
program TPI;
{$M 16384, 0, 65536}
{$I MACHINE.INC}

uses
  Dos, IDEMain;

begin
  IdeRec.TitleStr    := 'Turbo Pascal 5.5 CC IDE';
  IdeRec.VersionStr  := 'Version 2.00';
  IdeRec.CopyrightStr:= 'Copyright (C) DEKO 2026';
  IdeRec.DefaultExt  := '.PAS';

  UseDebugger := False;
  HideMenu    := False;

  RunIDE;
end.
