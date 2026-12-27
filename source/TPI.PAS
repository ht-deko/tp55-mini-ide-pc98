(****************************************************************************)
(* IDE Main Program (for Turbo Pascal 5.5 / PC-98)                          *)
(****************************************************************************)
program TPI;
{$M 16384, 0, 65536}

uses
  Dos, IDEMain;

begin
  IdeRec.TitleStr    := 'Turbo Pascal 5.5 CC IDE';
  IdeRec.VersionStr  := 'Version 1.00';
  IdeRec.CopyrightStr:= 'Copyright (C) DEKO 2026';
  IdeRec.DefaultExt  := '.PAS';

  UseMoreCmd  := False;
  UseDebugger := False;
  HideMenu    := False;

  RunIDE;
end.
