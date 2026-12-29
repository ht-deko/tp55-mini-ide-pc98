(****************************************************************************)
(* IDE Main Unit (Mini IDE for Turbo Pascal Command-line compiler)          *)
(****************************************************************************)
unit IDEMain;
{$I MACHINE.INC}
{$D-,I-,S-}

interface

const
  TARGET_STR: array[0..2] of string[12] = ('DOS Real', 'DPMI16', 'Win16');
  
  Black   = 0;
  Red     = 1;
  Green   = 2;
  Yellow  = 3;
  Blue    = 4;
  Magenta = 5;
  Cyan    = 6;
  White   = 7;

type
  TIdeRec = record
    (* --- Constants --- *)
    TitleStr: string[40];
    VersionStr: string[40];
    CopyrightStr: string[40];
    DefaultExt: string[4];
    UseExEditor: Boolean;
    ExEditorName: string[13];
    ExEditorParam: string[32];
    CompilerName: string[13];
    HasTargetSwitch: Boolean;
    TargetMode: Byte; (* 0: DOS Real (-CD), 1: DPMI16 (-CP), 2: Win16 (-CW) *)  
    (* --- Variables --- *)
    LoggedDrive: Char;
    ActiveDirectory: string[79];
    FullPath: string[79];
    WorkFile: string[79];
    MainFile: string[79];
    HasEditor: Boolean;
    UseDebugger: Boolean;
    HideMenu: Boolean;
    RunParams: string[79];
  end;

const
  DEFAULT_FORE = White;
  DEFAULT_BACK = Black;
  SCREEN_WIDTH = 80;
  SCREEN_HEIGHT = 25;

var
  IdeRec: TIdeRec;

(*--- IDE 本体 ---*)
procedure RunIDE;

implementation

uses
  Dos, ConCtrl, MiniEdit;

(*--- 文字列・パス ヘルパー ---*)

function Trim(S: string): string;
begin
  while (Length(S) > 0) and (S[1] <= ' ') do
    Delete(S, 1, 1);
  while (Length(S) > 0) and (S[Length(S)] <= ' ') do
    Delete(S, Length(S), 1);
  Trim := S;
end;

function UpperStr(S: string): string;
var
  I: Byte;
begin
  for I := 1 to Length(S) do
    S[I] := UpCase(S[I]);
  UpperStr := S;
end;

function ExcludeTrailingBS(S: string): string;
begin
  if (Length(S) > 3) and (S[Length(S)] = '\') then
    Delete(S, Length(S), 1);
  ExcludeTrailingBS := S;
end;

function FileExists(FileName: string): Boolean;
var
  SR: SearchRec;
begin
  FindFirst(FileName, AnyFile - Directory - VolumeID, SR);
  FileExists := (DosError = 0);
end;

function DirExists(DirName: string): Boolean;
var
  OldDir: string;
begin
  GetDir(0, OldDir);
{$I-}
  ChDir(DirName);
{$I+}
  if IOResult = 0 then
  begin
    DirExists := True;
    ChDir(OldDir);
  end
  else
    DirExists := False;
end;

function HasExtension(S: string): Boolean;
var
  D: DirStr;
  N: NameStr;
  E: ExtStr;
begin
  FSplit(S, D, N, E);
  HasExtension := (E <> '');
end;

function HasDirectory(S: string): Boolean;
var
  D: DirStr;
  N: NameStr;
  E: ExtStr;
begin
  FSplit(S, D, N, E);
  HasDirectory := (D <> '');
end;

function CombinedPath(Dir, Name: string): string;
begin
  if (Length(Dir) > 0) and (Dir[Length(Dir)] <> '\') then
    CombinedPath := Dir + '\' + Name
  else
    CombinedPath := Dir + Name;
end;

(*--- 画面表示ヘルパー ---*)

procedure LineBreak;
begin
  WriteLn;
end;

procedure WriteAndErase(S: string; NewLine: Boolean);
begin
  Write(S);
  ClrEol;
  if NewLine then
    WriteLn;
end;

procedure PromptText(S: string; NewLine: Boolean);
begin
  TextColor(Yellow);
  WriteAndErase(S, NewLine);
  TextColor(DEFAULT_FORE);
end;

procedure WriteTextXY(X, Y: Byte; S: string; EraseEOL: Boolean);
begin
  GotoXY(X, Y);
  Write(S);
  if EraseEOL then
    ClrEol;
end;

procedure LabeledTextXY(X, Y: Byte; LabelStr, ValueStr: string);
begin
  GotoXY(X, Y);
  TextColor(Yellow);
  Write(LabelStr[1]);
  TextColor(DEFAULT_FORE);
  Write(Copy(LabelStr, 2, Length(LabelStr) - 1));
  if ValueStr <> '' then
  begin
    TextColor(Yellow);
    Write(ValueStr);
    TextColor(DEFAULT_FORE);
  end;  
end;

procedure ExecCmd(CmdLine: string; WaitKey: Boolean);
begin
  ClrScr;
  SwapVectors;
  Exec(GetEnv('COMSPEC'), '/C ' + CmdLine);
  SwapVectors;
  FlushKeyBuf;
  if WaitKey then
  begin
    Writeln;
    ClrEol;
    Write('Press any key...');
    if ReadKey = #$00 then ;
  end;
  FlushKeyBuf;
  TextCursor(True);
end;

(*--- 初期化・共通処理 ---*)

procedure SetPath(aPath: string);
begin
  aPath := UpperStr(ExcludeTrailingBS(aPath));
  IdeRec.FullPath := aPath;
  IdeRec.LoggedDrive := UpCase(aPath[1]);
  IdeRec.ActiveDirectory := Copy(aPath, 3, Length(aPath));
  if IdeRec.ActiveDirectory = '' then
    IdeRec.ActiveDirectory := '\';
end;

function ResolveFilePath(S: string): string;
begin
  S := Trim(S);
  if S = '' then
  begin
    ResolveFilePath := '';
    Exit;
  end;
  if not HasExtension(S) then
    S := S + IdeRec.DefaultExt;
  if not HasDirectory(S) then
    S := CombinedPath(IdeRec.FullPath, S);
  ResolveFilePath := UpperStr(S);
end;

procedure ParseCmdLine;
var
  I: Integer;
  S, Val: string;
  Opt: Char;
  Drive: string;
  D: DirStr;
  N: NameStr;
  E: ExtStr;
begin
  for I := 1 to ParamCount do
  begin
    S := Trim(ParamStr(I));
    if S = '' then
      (* empty *)
    else if S[1] = '/' then
    begin
      if Length(S) >= 2 then
      begin
        Opt := UpCase(S[2]);
        Val := Trim(Copy(S, 3, Length(S) - 2));
        if Val <> '' then
        begin
          case Opt of
            'L':
              begin
                Val := ExcludeTrailingBS(Val);
                Drive := UpCase(Val[1]) + ':\';
                if Length(Val) <= 3 then
                begin
                  if DirExists(Drive) then
                    SetPath(Drive);
                end
                else if DirExists(Val) then
                  SetPath(Val);
              end;
            'A':
              begin
                Val := ExcludeTrailingBS(Val);
                if DirExists(Val) then
                  SetPath(Val);
              end;
            'M':
              begin
                Val := ResolveFilePath(Val);
                FSplit(Val, D, N, E);
                if DirExists(ExcludeTrailingBS(D)) then
                  IdeRec.MainFile := Val;
              end;
            'W':
              begin
                Val := ResolveFilePath(Val);
                FSplit(Val, D, N, E);
                if DirExists(ExcludeTrailingBS(D)) then
                  IdeRec.WorkFile := Val;
              end;
          end;
        end;
      end;
    end
    else
    begin
      (* スイッチなしはメイン/ワークファイル扱い *)
      Val := ResolveFilePath(S);
      FSplit(Val, D, N, E);
      if DirExists(ExcludeTrailingBS(D)) then
      begin
        IdeRec.MainFile := Val;
        IdeRec.WorkFile := Val;
      end;  
    end;
  end;
end;

procedure InitPG;
var
  CurDir: string;
begin
  GetDir(0, CurDir);
  SetPath(CurDir);
  IdeRec.WorkFile := '';
  IdeRec.MainFile := '';
  IdeRec.RunParams := '';
  IdeRec.HasEditor := IdeRec.UseExEditor;
  if IdeRec.HasEditor then
    IdeRec.HasEditor := (FSearch(IdeRec.ExEditorName, GetEnv('PATH')) <> '');
  ParseCmdLine;
end;

procedure InvalidPath;
begin
  TextBackground(Red);
  WriteAndErase('Invalid directory', True);
  TextBackground(DEFAULT_BACK);
end;

function Prompt: Char;
begin
  FlushKeyBuf;
  PromptText('>', False);
  Prompt := UpCase(ReadKey);
end;

(*--- メニュー画面 ---*)

procedure Splash;
var
  LinePos: Byte;
  I, LineLen: Integer;
  S: string;
begin
  ClrScr;

  (* 1行目: 白でタイトルとバージョン *)
  TextColor(White);
  WriteTextXY(1, 1, '  ' + IdeRec.TitleStr, False);
  WriteTextXY(33, 1, IdeRec.VersionStr, False);

  (* 2行目: シアンの罫線 + Copyright *)
  TextColor(Cyan);
  GotoXY(1, 2);
  S := IdeRec.CopyrightStr;
  LineLen := 80 - Length(S) - 3;
  if LineLen < 0 then
    LineLen := 0;
  for I := 1 to (LineLen div RULE_WIDTH) do
    Write(RULE_STR);
  if (LineLen mod RULE_WIDTH) <> 0 then
    Write(' ');
  Write(' ', S, ' -');

  (* 色を戻す *)
  TextColor(DEFAULT_FORE);

  LinePos := 4;
  if IdeRec.HasEditor then
    S := IdeRec.ExEditorName
  else
    S := 'Built-in editor';
  WriteTextXY(1, LinePos, ' - ' + S + ' will be used as editor.', True);
  Inc(LinePos);

  Inc(LinePos, 2);
  WriteTextXY(1, LinePos, 'Press any key to start ', True);
  TextColor(DEFAULT_FORE);
  if ReadKey = #$00 then ;
end;

procedure Menu;
const
  DEBUG_STR: array[Boolean] of string[3] = ('Off', 'On');
begin
  TextBackground(DEFAULT_BACK);
  TextColor(DEFAULT_FORE);
  ClrScr;
  if IdeRec.HideMenu then
    GotoXY(1, 1)
  else
  begin
    LabeledTextXY(1, 1, 'Logged drive: ', IdeRec.LoggedDrive);
    LabeledTextXY(1, 2, 'Active directory: ', IdeRec.ActiveDirectory);
    LabeledTextXY(1, 4, 'Work file: ', IdeRec.WorkFile);
    LabeledTextXY(1, 5, 'Main file: ', IdeRec.MainFile);

    LabeledTextXY( 1, 7, 'Edit', '');
    LabeledTextXY(10, 7, 'Compile', '');
    LabeledTextXY(19, 7, 'Run', '');
    WriteTextXY  (25, 7, 'De', False);
    LabeledTextXY(27, 7, 'bug: ', DEBUG_STR[IdeRec.UseDebugger]);
    LabeledTextXY( 1, 9, 'Dos', '');
    LabeledTextXY(10, 9, 'Quit', '');
    WriteTextXY  (16, 9, 'compiler', False);
    LabeledTextXY(25, 9, 'Options', '');
    GotoXY(1, 11);
  end;
end;

(*--- 各コマンド ---*)

function GetTargetFile: string;
begin
  if IdeRec.MainFile <> '' then
    GetTargetFile := IdeRec.MainFile
  else
    GetTargetFile := IdeRec.WorkFile;
end;

function ParseTpcError(TmpFile: string;
  var ErrFile: string;
  var ErrLine, ErrCol: Integer): Boolean;
var
  F: Text;
  S, SrcLine, CaretLine, NumStr: string;
  P1, P2, Code: Integer;
begin
  ParseTpcError := False;
  ErrCol := 1;
  Assign(F, TmpFile);
{$I-}
  Reset(F);
{$I+}
  if IOResult <> 0 then
    Exit;

  while not Eof(F) do
  begin
    ReadLn(F, S);
    P1 := Pos('(', S);
    P2 := Pos('): Error', S);
    if P2 = 0 then
      P2 := Pos('): Target address found.', S);
    if (P1 > 1) and (P2 > P1) then
    begin
      ErrFile := Trim(Copy(S, 1, P1 - 1));
      NumStr := Copy(S, P1 + 1, P2 - P1 - 1);
      Val(NumStr, ErrLine, Code);
      if Code = 0 then
      begin
        if not Eof(F) then
          ReadLn(F, SrcLine);
        if not Eof(F) then
        begin
          ReadLn(F, CaretLine);
          P1 := Pos('^', CaretLine);
          if P1 > 0 then
            ErrCol := P1;
        end;
        Close(F);
        ParseTpcError := True;
        Exit;
      end;
    end;
  end;
  Close(F);
end;

procedure ShowFile(FileName: string);
var
  F: Text;
  S: string;
begin
  Assign(F, FileName);
{$I-}
  Reset(F);
{$I+}
  if IOResult <> 0 then
    Exit;
  while not Eof(F) do
  begin
    ReadLn(F, S);
    WriteLn(S);
  end;
  Close(F);
end;

procedure DeleteTempFile(FileName: string);
var
  F: file;
begin
  Assign(F, FileName);
{$I-}
  Erase(F);
{$I+}
  if IOResult <> 0 then ;
end;

function ReplaceStr(S, OldStr, NewStr: string): string;
var
  P: Byte;
begin
  P := Pos(OldStr, S);
  while P > 0 do
  begin
    Delete(S, P, Length(OldStr));
    Insert(NewStr, S, P);
    P := Pos(OldStr, S);
  end;
  ReplaceStr := S;
end;

function BuildEditorErrParam(ErrFile: string; ErrLine, ErrCol: Integer): string;
var
  S, RepStr: string;
begin
  if IdeRec.ExEditorParam = '' then
  begin
    BuildEditorErrParam := ErrFile;
    Exit;
  end;
  Str(ErrLine, RepStr);
  S := ReplaceStr(IdeRec.ExEditorParam, '$(LINE)', RepStr);
  Str(ErrCol, RepStr);
  S := ReplaceStr(S, '$(COLUMN)', RepStr);
  S := ReplaceStr(S, '$(FILE)', ErrFile);
  BuildEditorErrParam := S;
end;

function BuildCompilerSwitch(ErrAddr: string): string;
var 
  s: string;
begin
  s := '/M /L ';
  if IdeRec.UseDebugger then
    s := s + '/V ';
  if IdeRec.HasTargetSwitch then
    case IdeRec.TargetMode of
      1: (* Protect Mode *)
        s := s + '/CP ';
      2: (* Win16 *)
        s := s + '/CW ';
    else (* RealMode *)
      s := s + '/CD ';
    end;  
  if ErrAddr <> '' then
    s := s + '/F' + ErrAddr + ' ';
  BuildCompilerSwitch := s;  
end;  

procedure Command_L;
var
  Path, Drive: string;
begin
  LineBreak;
  PromptText('New drive: ', False);
  ReadLn(Path);
  LineBreak;
  Path := Trim(Path);
  if Path = '' then
    Exit;
  Path := ExcludeTrailingBS(Path);
  Drive := UpCase(Path[1]) + ':\';
  if Length(Path) <= 3 then
  begin
    if DirExists(Drive) then
      SetPath(Drive)
    else
      InvalidPath;
  end
  else if DirExists(Path) then
    SetPath(Path)
  else
    InvalidPath;
end;

procedure Command_A;
var
  Path: string;
begin
  LineBreak;
  PromptText('New directory: ', False);
  ReadLn(Path);
  LineBreak;
  Path := Trim(Path);
  if Path = '' then
    Exit;
  Path := ExcludeTrailingBS(Path);
  if DirExists(Path) then
    SetPath(Path)
  else
    InvalidPath;
end;

procedure Command_W;
var
  S: string;
  D: DirStr;
  N: NameStr;
  E: ExtStr;
begin
  LineBreak;
  PromptText('Work file name: ', False);
  ReadLn(S);
  S := Trim(S);
  if S = '' then
    Exit;
  if not HasExtension(S) then
    S := S + IdeRec.DefaultExt;
  if not HasDirectory(S) then
    S := CombinedPath(IdeRec.FullPath, S);
  S := UpperStr(S);
  IdeRec.WorkFile := S;
  LineBreak;
  WriteAndErase('Loading ' + IdeRec.WorkFile, True);
  FSplit(IdeRec.WorkFile, D, N, E);
  if DirExists(ExcludeTrailingBS(D)) then
  begin
    if not FileExists(IdeRec.WorkFile) then
      WriteAndErase('New File', True);
  end
  else
  begin
    InvalidPath;
    IdeRec.WorkFile := '';
  end;
end;

procedure Command_M;
var
  S: string;
  D: DirStr;
  N: NameStr;
  E: ExtStr;
begin
  LineBreak;
  PromptText('Main file name: ', False);
  ReadLn(S);
  S := Trim(S);
  if S = '' then
    Exit;
  if not HasExtension(S) then
    S := S + IdeRec.DefaultExt;
  if not HasDirectory(S) then
    S := CombinedPath(IdeRec.FullPath, S);
  S := UpperStr(S);
  IdeRec.MainFile := S;
  LineBreak;
  WriteAndErase('Loading ' + IdeRec.MainFile, True);
  FSplit(IdeRec.MainFile, D, N, E);
  if DirExists(ExcludeTrailingBS(D)) then
  begin
    if not FileExists(IdeRec.MainFile) then
      WriteAndErase('New File', True);
  end
  else
  begin
    InvalidPath;
    IdeRec.MainFile := '';
  end;
end;

procedure Command_E;
var
  PasFile: string;
begin
  PasFile := IdeRec.MainFile;
  if (PasFile = '') and (IdeRec.WorkFile = '') then
  begin
    Command_W;
    if IdeRec.WorkFile = '' then
      Exit;
  end;
  if IdeRec.WorkFile <> '' then
    PasFile := IdeRec.WorkFile;

  if IdeRec.HasEditor then
    ExecCmd(IdeRec.ExEditorName + ' ' + PasFile, False)
  else
    if RunMiniEdit(PasFile, 1, 1) then ;
end;

procedure Command_C;
var
  Target, Opts, TmpFile, ErrFile: string;
  ErrLine, ErrCol: Integer;
  Ch: Char;
begin
  Target := GetTargetFile;
  if Target = '' then
  begin
    WriteLn;
    WriteLn('No work/main file.');
    Exit;
  end;

  Opts := BuildCompilerSwitch('');
  TmpFile := CombinedPath(IdeRec.FullPath, IdeRec.CompilerName + 'ERR.$$$');
  DeleteTempFile(TmpFile);

  ExecCmd(IdeRec.CompilerName + ' ' + Opts + Target + ' > ' + TmpFile, False);
  ShowFile(TmpFile);

  if ParseTpcError(TmpFile, ErrFile, ErrLine, ErrCol) then
  begin
    if not HasDirectory(ErrFile) then
      ErrFile := CombinedPath(IdeRec.FullPath, ErrFile);
    ErrFile := UpperStr(ErrFile);
    DeleteTempFile(TmpFile);

    WriteLn;
    {$IFDEF PC98}
    Write(#27'[7;31m');
    {$ELSE}
    Write(#27'[0;30;41m');
    {$ENDIF}    
    Write(' Press <Enter> to Edit, <ESC> to Menu ', #27'[0m');
    FlushKeyBuf;
    repeat
      Ch := ReadKey;
    until Ch in [#$0D, #$1B];
    FlushKeyBuf;

    if Ch = #$0D then
    begin
      if IdeRec.HasEditor then
        ExecCmd(IdeRec.ExEditorName + ' ' + BuildEditorErrParam(ErrFile, ErrLine, ErrCol), False)
      else
        if RunMiniEdit(ErrFile, ErrLine, ErrCol) then ;
    end;
  end
  else
  begin
    DeleteTempFile(TmpFile);
    WriteLn;
    Write('Press any key...');
    FlushKeyBuf;
    if ReadKey = #$00 then ;
    FlushKeyBuf;
  end;

  TextCursor(True);
end;

procedure Command_R;
var
  Target, ExeFile: string;
  D: DirStr;
  N: NameStr;
  E: ExtStr;
begin
  Target := GetTargetFile;
  if Target = '' then
  begin
    WriteLn;
    WriteLn('No work/main file.');
    Exit;
  end;

  FSplit(Target, D, N, E);
  ExeFile := D + N + '.EXE';

  if IdeRec.UseDebugger then
    ExecCmd('TD /P ' + ExeFile + ' ' + IdeRec.RunParams, False)
  else
    ExecCmd(ExeFile + ' ' + IdeRec.RunParams, True);
end;

procedure Command_FindRuntimeErr;
var
  Target, Opts, AddrStr, TmpFile, ErrFile: string;
  ErrLine, ErrCol: Integer;
  Ch: Char;
begin
  Target := GetTargetFile;
  if Target = '' then
  begin
    WriteLn;
    WriteLn('No work/main file.');
    Exit;
  end;

  LineBreak;
  PromptText('Error address (SEG:OFS): ', False);
  ReadLn(AddrStr);
  AddrStr := Trim(AddrStr);
  if AddrStr = '' then
    Exit;
    
  Opts := BuildCompilerSwitch(AddrStr);
  TmpFile := CombinedPath(IdeRec.FullPath, IdeRec.CompilerName + 'ERR.$$$');
  DeleteTempFile(TmpFile);

  ExecCmd(IdeRec.CompilerName + ' ' + Opts + Target + ' > ' + TmpFile, False);
  ShowFile(TmpFile);

  if ParseTpcError(TmpFile, ErrFile, ErrLine, ErrCol) then
  begin
    if not HasDirectory(ErrFile) then
      ErrFile := CombinedPath(IdeRec.FullPath, ErrFile);
    ErrFile := UpperStr(ErrFile);
    DeleteTempFile(TmpFile);

    WriteLn;
    {$IFDEF PC98}
    Write(#27'[7;37m');
    {$ELSE}
    Write(#27'[0;30;47m');
    {$ENDIF}
    Write(' Press <Enter> to Edit, <ESC> to Sub menu ', #27'[0m');
    FlushKeyBuf;
    repeat
      Ch := ReadKey;
    until Ch in [#$0D, #$1B];
    FlushKeyBuf;

    if Ch = #$0D then
    begin
      if IdeRec.HasEditor then
        ExecCmd(IdeRec.ExEditorName + ' ' + BuildEditorErrParam(ErrFile, ErrLine, ErrCol), False)
      else
        if RunMiniEdit(ErrFile, ErrLine, ErrCol) then ;
    end;
  end
  else
  begin
    DeleteTempFile(TmpFile);
    WriteLn;
    Write('Press any key...');
    FlushKeyBuf;
    if ReadKey = #$00 then ;
    FlushKeyBuf;
  end;

  TextCursor(True);
end;

procedure Command_O;
var
  Ch: Char;
begin
  while True do
  begin
    ClrScr;
    WriteTextXY  ( 1, 1, 'command line', False);
    LabeledTextXY(14, 1, 'Parameters: ', IdeRec.RunParams);
    if IdeRec.HasTargetSwitch then
      LabeledTextXY(1, 3, 'Target: ', TARGET_STR[IdeRec.TargetMode]);
    LabeledTextXY( 1, 4, 'Find run-time error', '');
    LabeledTextXY(22, 4, 'Quit', '');
    GotoXY(1, 6);
    Ch := Prompt;
    case Ch of
      'P':
        begin
          LineBreak;
          PromptText('Parameters: ', False);
          ReadLn(IdeRec.RunParams);
          IdeRec.RunParams := Trim(IdeRec.RunParams);
        end;
      'T':
        if IdeRec.HasTargetSwitch then
          IdeRec.TargetMode := (IdeRec.TargetMode + 1) mod 3;      
      'F':
        Command_FindRuntimeErr;
      'Q', #$1B:
        Exit;
    end;
  end;
end;

procedure Command_B;
begin
  IdeRec.UseDebugger := not IdeRec.UseDebugger;
end;

procedure Command_D;
var
  OldDir: string;
begin
  GetDir(0, OldDir);
  ClrScr;
  WriteLn('Type EXIT to return to IDE.');
  WriteLn;
{$I-}
  ChDir(IdeRec.FullPath);
{$I+}
  SwapVectors;
  Exec(GetEnv('COMSPEC'), '');
  SwapVectors;
{$I-}
  ChDir(OldDir);
{$I+}
  FlushKeyBuf;
  TextCursor(True);
end;

function Command_Q: Boolean;
begin
  Command_Q := True;
end;

procedure Command_H;
begin
  IdeRec.HideMenu := not IdeRec.HideMenu;
end;

(*--- メインループ ---*)

procedure RunIDE;
label
  JP;
var
  Ch: Char;
begin
  InitPG;
  Splash;
  while True do
  begin
    Menu;
    while True do
    begin
      Ch := Prompt;
      case Ch of
        'L': Command_L;
        'A': Command_A;
        'W': Command_W;
        'M': Command_M;
        'E': begin
               Command_E;
               goto JP;
             end;
        'C': begin
               Command_C;
               goto JP;
             end;
        'R': begin
               Command_R;
               goto JP;
             end;
        'B': begin
               Command_B;
               goto JP;
             end;
        'D': begin
               Command_D;
               goto JP;
             end;
        'Q': if Command_Q then
             begin
               ClrScr;
               TextCursor(True);
               Exit;
             end;
        'O': begin
               Command_O;
               goto JP;
             end;        
        'H': begin
               Command_H;
               goto JP;
             end;
      else
        goto JP;
      end;
      WriteAndErase('', True);
      WriteAndErase('', False);
    end;
    JP:
  end;
end;

end.

