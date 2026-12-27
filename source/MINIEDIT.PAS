(****************************************************************************)
(* Mini Full-Screen Editor (for Turbo Pascal 5.5 / PC-98)                   *)
(****************************************************************************)
unit MiniEdit;

{$D-,I-,S-}

interface

function RunMiniEdit(FileName: string; StartLine, StartCol: Integer): Boolean;

implementation

uses
  Dos;

const
  MAX_LINES  = 500;
  EDIT_TOP   = 2;
  EDIT_ROWS  = 22;   (* 2..23行目=編集領域, 1行目=ステータス, 24行目=ヘルプ, 25行目=ファンクションキー *)
  MAX_COL    = 80;
  TAB_WIDTH  = 2;

type
  PLine = ^string;
  TFnKeyBuf = array [0..15] of Char;

var
  Lines:         array [1..MAX_LINES] of PLine;
  LineCount:     Integer;
  TopLine:       Integer;
  CurLine:       Integer;
  CurCol:        Integer;   (* 1-based *)
  PrevLine:      Integer;   (* ^Q^P 用 *)
  PrevCol:       Integer;
  InsertMode:    Boolean;
  AutoIndent:    Boolean;
  Modified:      Boolean;
  EditFile:      string;
  UndoLine:      string;    (* ^Q^L 用 *)
  UndoIdx:       Integer;
  SavedFnKeys:   array [1..10] of TFnKeyBuf;
  BlockStart:    Integer;
  BlockStartCol: Integer;
  BlockEnd:      Integer;
  BlockEndCol:   Integer;
  BlockVis:      Boolean;
  FindStr:       string;    (* ^Q^F / ^Q^A / ^L 用 *)
  ReplStr:       string;    (* ^Q^A 用 *)

(*--- コンソール制御（PC-98 エスケープシーケンス + DOS キー入力） ---*)

procedure ClrScr;
begin
  Write(#27'[2J'#27'[H');
end;

procedure ClrEol;
begin
  Write(#27'[K');
end;

procedure GotoXY(X, Y: Byte);
begin
  Write(#27'[', Y, ';', X, 'H');
end;

procedure TextRev(On: Boolean);
begin
  if On then
    Write(#27'[7m')
  else
    Write(#27'[0m');
end;

procedure TextCursor(Show: Boolean);
begin
  if Show then
    Write(#27'[>5l')
  else
    Write(#27'[>5h');
end;

function KeyPressed: Boolean;
var
  Regs: Registers;
begin
  Regs.AH := $0B;
  MsDos(Regs);
  KeyPressed := (Regs.AL = $FF);
end;

function ReadKey: Char;
var
  Regs: Registers;
  Ch: Char;
begin
  Regs.AH := $07;
  MsDos(Regs);
  Ch := Chr(Regs.AL);
  if (Ch = #$1B) and KeyPressed then
  begin
    Regs.AH := $07;
    MsDos(Regs);
    case Chr(Regs.AL) of
      'R': ReadKey := #$16; (* F03 INS  -> ^V (挿入/上書切替) *)
      'S': ReadKey := #$07; (* F04 DEL  -> ^G (1文字削除) *)
      'H': ReadKey := #$05; (* F05 UP   -> ^E (1行上) *)
      'K': ReadKey := #$13; (* F06 <--  -> ^S (1文字左) *)
      'M': ReadKey := #$04; (* F07 -->  -> ^D (1文字右) *)
      'P': ReadKey := #$18; (* F08 DOWN -> ^X (1行下) *)
    else
      ReadKey := #$1B;
    end;
  end
  else
    ReadKey := Ch;
end;

(*--- ファンクションキーヘルパー ---*)

procedure GetFnKey(KeyNo: Byte; var Buf: TFnKeyBuf);
var
  Regs: Registers;
begin
  FillChar(Buf, SizeOf(Buf), 0);
  Regs.AX := KeyNo;
  Regs.CL := $0C;
  Regs.DS := Seg(Buf);
  Regs.DX := Ofs(Buf);
  Intr($DC, Regs);
end;

procedure SetFnKeyBuf(KeyNo: Byte; var Buf: TFnKeyBuf);
var
  Regs: Registers;
begin
  Regs.AX := KeyNo;
  Regs.CL := $0D;
  Regs.DS := Seg(Buf);
  Regs.DX := Ofs(Buf);
  Intr($DC, Regs);
end;

procedure SetFnKey(KeyNo: Byte; S: string);
var
  Buf: TFnKeyBuf;
  Len: Integer;
begin
  FillChar(Buf, SizeOf(Buf), 0);
  Len := Length(S);
  if Len > 15 then Len := 15;
  if Len > 0 then
    Move(S[1], Buf[0], Len);
  SetFnKeyBuf(KeyNo, Buf);
end;

procedure SetupEditorFnKeys;
var
  I: Integer;
begin
  for I := 1 to 10 do
    GetFnKey(I, SavedFnKeys[I]);

  SetFnKey( 1, 'begin'#$0D'end;');
  SetFnKey( 2, 'if  then');
  SetFnKey( 3, 'for  to  do');
  SetFnKey( 4, 'while  do');
  SetFnKey( 5, 'repeat'#$0D'until ;');
  SetFnKey( 6, 'program ;');
  SetFnKey( 7, 'else');
  SetFnKey( 8, 'goto ;');
  SetFnKey( 9, 'case  of'#$0D'end;');
  SetFnKey(10, 'with  do');
end;

procedure RestoreFnKeys;
var
  I: Integer;
begin
  for I := 1 to 10 do
    SetFnKeyBuf(I, SavedFnKeys[I]);
end;

(*--- Shift-JIS 判定ヘルパー ---*)

function IsSJISLead(C: Char): Boolean;
begin
  IsSJISLead := (Ord(C) in [$81..$9F, $E0..$FC]);
end;

(* Pos が全角の 1 バイト目なら 2、2 バイト目なら -1、半角なら 1 を返す *)
function CharTypeAt(S: string; Pos: Integer): Integer;
var
  I: Integer;
begin
  CharTypeAt := 1;
  I := 1;
  while I <= Length(S) do
  begin
    if IsSJISLead(S[I]) and (I < Length(S)) then
    begin
      if I = Pos then
      begin
        CharTypeAt := 2;
        Exit;
      end;
      if I + 1 = Pos then
      begin
        CharTypeAt := -1;
        Exit;
      end;
      Inc(I, 2);
    end
    else
    begin
      if I = Pos then
      begin
        CharTypeAt := 1;
        Exit;
      end;
      Inc(I);
    end;
  end;
end;

function UpperStr(S: string): string;
var
  I: Integer;
begin
  I := 1;
  while I <= Length(S) do
  begin
    if IsSJISLead(S[I]) and (I < Length(S)) then
      Inc(I, 2)
    else
    begin
      S[I] := UpCase(S[I]);
      Inc(I);
    end;
  end;
  UpperStr := S;
end;

(*--- ヒープ上の行管理 ---*)

procedure SetLine(Idx: Integer; S: string);
begin
  if (Idx < 1) or (Idx > MAX_LINES) then Exit;
  if Lines[Idx] <> nil then
  begin
    FreeMem(Lines[Idx], Length(Lines[Idx]^) + 1);
    Lines[Idx] := nil;
  end;
  if MaxAvail < Length(S) + 1 then Exit;
  GetMem(Lines[Idx], Length(S) + 1);
  Lines[Idx]^ := S;
end;

function GetLine(Idx: Integer): string;
begin
  if (Idx >= 1) and (Idx <= LineCount) and (Lines[Idx] <> nil) then
    GetLine := Lines[Idx]^
  else
    GetLine := '';
end;

procedure SaveUndo(Idx: Integer);
begin
  if UndoIdx <> Idx then
  begin
    UndoIdx  := Idx;
    UndoLine := GetLine(Idx);
  end;
end;

procedure SavePrevPos;
begin
  PrevLine := CurLine;
  PrevCol  := CurCol;
end;

procedure ClearBuffer;
var
  I: Integer;
begin
  for I := 1 to LineCount do
  begin
    if Lines[I] <> nil then
    begin
      FreeMem(Lines[I], Length(Lines[I]^) + 1);
      Lines[I] := nil;
    end;
  end;
  LineCount := 0;
end;

function InsertLine(Idx: Integer; S: string): Boolean;
var
  I: Integer;
begin
  if LineCount >= MAX_LINES then
  begin
    InsertLine := False;
    Exit;
  end;
  for I := LineCount downto Idx do
    Lines[I + 1] := Lines[I];
  Lines[Idx] := nil;
  Inc(LineCount);
  SetLine(Idx, S);
  InsertLine := True;
end;

procedure DeleteLine(Idx: Integer);
var
  I: Integer;
begin
  if (LineCount <= 1) or (Idx < 1) or (Idx > LineCount) then
  begin
    SetLine(1, '');
    Exit;
  end;
  if Lines[Idx] <> nil then
  begin
    FreeMem(Lines[Idx], Length(Lines[Idx]^) + 1);
    Lines[Idx] := nil;
  end;
  for I := Idx to LineCount - 1 do
    Lines[I] := Lines[I + 1];
  Lines[LineCount] := nil;
  Dec(LineCount);
end;

(*--- ファイル読み書き ---*)

procedure LoadFile(FileName: string);
var
  F: Text;
  S: string;
begin
  ClearBuffer;
  EditFile := FileName;
  Assign(F, FileName);
  {$I-}
  Reset(F);
  {$I+}
  if IOResult = 0 then
  begin
    while (not Eof(F)) and (LineCount < MAX_LINES) do
    begin
      ReadLn(F, S);
      Inc(LineCount);
      Lines[LineCount] := nil;
      SetLine(LineCount, S);
    end;
    Close(F);
  end;
  if LineCount = 0 then
  begin
    LineCount := 1;
    Lines[1] := nil;
    SetLine(1, '');
  end;
  TopLine       := 1;
  CurLine       := 1;
  CurCol        := 1;
  PrevLine      := 1;
  PrevCol       := 1;
  UndoIdx       := 0;
  UndoLine      := '';
  InsertMode    := True;
  AutoIndent    := True;
  Modified      := False;
  BlockStart    := 0;
  BlockStartCol := 1;
  BlockEnd      := 0;
  BlockEndCol   := 1;
  BlockVis      := False;
  FindStr       := '';
  ReplStr       := '';
end;

function SaveFile: Boolean;
var
  F: Text;
  I: Integer;
begin
  Assign(F, EditFile);
  {$I-}
  Rewrite(F);
  {$I+}
  if IOResult <> 0 then
  begin
    SaveFile := False;
    Exit;
  end;
  for I := 1 to LineCount do
    WriteLn(F, GetLine(I));
  Close(F);
  Modified := False;
  SaveFile := True;
end;

(*--- 画面描画 ---*)

procedure DrawStatus;
begin
  TextCursor(False);
  GotoXY(1, 1);
  TextRev(True);
  Write(#27'[7;36m');
  Write(' Line ', CurLine:4, ' Col ', CurCol:3, ' ');
  if InsertMode then Write('Insert ') else Write('Overwr ');
  if AutoIndent then Write('Indent ') else Write('       ');
  Write(#27'[7;37m');
  if Modified then Write('* ') else Write('  ');
  Write(EditFile);
  ClrEol;
  TextRev(False);
  TextCursor(True);
end;

procedure DrawHelp;
begin
  GotoXY(1, 24);
  TextRev(True);
  Write(' ^E/^X/^S/^D:Move ^A/^F:Word ^R/^C:Pg ^Q:Ext ^L:Next ^Y:DelLn ^K^D:End ^K^S:Sv');
  ClrEol;
  TextRev(False);
end;

function HasBlock: Boolean;
begin
  HasBlock := BlockVis and
              (BlockStart >= 1) and (BlockEnd >= BlockStart) and
              (BlockEnd <= LineCount) and
              ((BlockEnd > BlockStart) or (BlockEndCol > BlockStartCol));
end;

procedure GetBlockRange(LineIdx, Len: Integer; var C1, C2: Integer);
begin
  C1 := 0;
  C2 := 0;
  if not HasBlock then Exit;
  if (LineIdx < BlockStart) or (LineIdx > BlockEnd) then Exit;

  if LineIdx = BlockStart then
    C1 := BlockStartCol
  else
    C1 := 1;

  if LineIdx = BlockEnd then
    C2 := BlockEndCol - 1
  else
    C2 := Len;

  if C1 < 1 then C1 := 1;
  if C2 > Len then C2 := Len;
end;

procedure DrawLine(LineIdx: Integer);
var
  Y, Len, C1, C2: Integer;
  S: string;
begin
  Y := EDIT_TOP + (LineIdx - TopLine);
  if (Y < EDIT_TOP) or (Y >= EDIT_TOP + EDIT_ROWS) then Exit;
  GotoXY(1, Y);

  if (LineIdx >= 1) and (LineIdx <= LineCount) then
  begin
    S := GetLine(LineIdx);
    if Length(S) > MAX_COL then
      S := Copy(S, 1, MAX_COL);
    Len := Length(S);
    GetBlockRange(LineIdx, Len, C1, C2);

    if (C1 > 0) and (C2 >= C1) then
    begin
      if C1 > 1 then
        Write(Copy(S, 1, C1 - 1));
      TextRev(True);
      Write(Copy(S, C1, C2 - C1 + 1));
      TextRev(False);
      if C2 < Len then
        Write(Copy(S, C2 + 1, Len - C2));
    end
    else
      Write(S);
  end;

  ClrEol;
end;

procedure DrawScreen;
var
  I: Integer;
begin
  TextCursor(False);
  for I := 0 to EDIT_ROWS - 1 do
    DrawLine(TopLine + I);
  DrawStatus;
  DrawHelp;
  TextCursor(True);
end;

procedure PlaceCursor;
var
  Y, X: Integer;
begin
  Y := EDIT_TOP + (CurLine - TopLine);
  X := CurCol;
  if X > MAX_COL then X := MAX_COL;
  GotoXY(X, Y);
end;

function EnsureVisible: Boolean;
var
  Scrolled: Boolean;
begin
  Scrolled := False;
  if CurLine < TopLine then
  begin
    TopLine := CurLine;
    Scrolled := True;
  end
  else if CurLine >= TopLine + EDIT_ROWS then
  begin
    TopLine := CurLine - EDIT_ROWS + 1;
    Scrolled := True;
  end;
  EnsureVisible := Scrolled;
end;

procedure ClampCol;
var
  S: string;
  Len: Integer;
begin
  S := GetLine(CurLine);
  Len := Length(S);
  if CurCol > Len + 1 then CurCol := Len + 1;
  if CurCol < 1 then CurCol := 1;
  if (CurCol <= Len) and (CharTypeAt(S, CurCol) = -1) then
    Dec(CurCol);
end;

procedure ShowMsg(Msg: string);
begin
  GotoXY(1, 24);
  TextRev(True);
  Write(' ', Msg, ' (Press any key)');
  ClrEol;
  TextRev(False);
  if ReadKey = #$00 then ;
  DrawHelp;
end;

function InputPrompt(Prompt: string; var Value: string): Boolean;
var
  S: string;
  Ch: Char;
begin
  S := Value;
  while True do
  begin
    GotoXY(1, 24);
    TextRev(True);
    Write(' ', Prompt, S);
    ClrEol;
    TextRev(False);
    GotoXY(Length(Prompt) + Length(S) + 2, 24);
    Ch := ReadKey;
    case Ch of
      #$0D: (* Enter: 確定 *)
        begin
          Value := S;
          InputPrompt := True;
          DrawHelp;
          Exit;
        end;
      #$1B: (* ESC: キャンセル *)
        begin
          InputPrompt := False;
          DrawHelp;
          Exit;
        end;
      #$08: (* BS: 1文字削除（Shift-JIS 対応） *)
        if Length(S) > 0 then
        begin
          if (Length(S) >= 2) and (CharTypeAt(S, Length(S)) = -1) then
            Delete(S, Length(S) - 1, 2)
          else
            Delete(S, Length(S), 1);
        end;
    else
      if (Ch >= ' ') and (Ch <= #$FF) and (Length(S) < 60) then
        S := S + Ch;
    end;
  end;
end;

(*--- ワード判定ヘルパー ---*)

function IsWordChar(C: Char): Boolean;
begin
  IsWordChar := (C in ['0'..'9', 'A'..'Z', 'a'..'z', '_']);
end;

procedure WordLeft;
var
  S: string;
begin
  S := GetLine(CurLine);
  if CurCol > 1 then
  begin
    Dec(CurCol);
    while (CurCol > 1) and (not IsWordChar(S[CurCol])) do
      Dec(CurCol);
    while (CurCol > 1) and IsWordChar(S[CurCol - 1]) do
      Dec(CurCol);
    ClampCol;
  end
  else if CurLine > 1 then
  begin
    Dec(CurLine);
    CurCol := Length(GetLine(CurLine)) + 1;
  end;
end;

procedure WordRight;
var
  S: string;
  Len: Integer;
begin
  S := GetLine(CurLine);
  Len := Length(S);
  if CurCol <= Len then
  begin
    while (CurCol <= Len) and IsWordChar(S[CurCol]) do
      Inc(CurCol);
    while (CurCol <= Len) and (not IsWordChar(S[CurCol])) do
      Inc(CurCol);
    ClampCol;
  end
  else if CurLine < LineCount then
  begin
    Inc(CurLine);
    CurCol := 1;
  end;
end;

(*--- 検索 / 置換 ---*)

procedure DoFind(AskInput: Boolean);
var
  Key, S, Tail: string;
  LineIdx, StartPos, P: Integer;
begin
  if AskInput or (FindStr = '') then
  begin
    if not InputPrompt('Find: ', FindStr) then Exit;
    if FindStr = '' then Exit;
  end;

  Key := UpperStr(FindStr);
  StartPos := CurCol + 1;

  for LineIdx := CurLine to LineCount do
  begin
    S := UpperStr(GetLine(LineIdx));
    if StartPos <= Length(S) then
    begin
      Tail := Copy(S, StartPos, Length(S) - StartPos + 1);
      P := Pos(Key, Tail);
      if P > 0 then
      begin
        SavePrevPos;
        CurLine := LineIdx;
        CurCol  := StartPos + P - 1;
        ClampCol;
        if EnsureVisible then ;
        Exit;
      end;
    end;
    StartPos := 1;
  end;

  ShowMsg('Not found.');
end;

procedure DoReplace;
var
  Key, S, Tail: string;
  LineIdx, StartPos, P, ReplCount: Integer;
  ReplaceAll, DoIt, Found: Boolean;
  Ch: Char;
begin
  if not InputPrompt('Find: ', FindStr) then Exit;
  if FindStr = '' then Exit;
  if not InputPrompt('Replace with: ', ReplStr) then Exit;

  Key := UpperStr(FindStr);
  LineIdx := CurLine;
  StartPos := CurCol;
  ReplaceAll := False;
  ReplCount := 0;

  while LineIdx <= LineCount do
  begin
    Found := False;
    S := GetLine(LineIdx);
    if StartPos <= Length(S) then
    begin
      Tail := Copy(UpperStr(S), StartPos, Length(S) - StartPos + 1);
      P := Pos(Key, Tail);
      if P > 0 then
      begin
        Found := True;
        SavePrevPos;
        CurLine := LineIdx;
        CurCol  := StartPos + P - 1;
        ClampCol;
        if EnsureVisible then ;

        if ReplaceAll then
          DoIt := True
        else
        begin
          DrawScreen;
          GotoXY(1, 24);
          TextRev(True);
          Write(' Replace (Y/N/A/ESC)? ');
          ClrEol;
          TextRev(False);
          PlaceCursor;
          Ch := UpCase(ReadKey);
          case Ch of
            'Y': DoIt := True;
            'A': begin ReplaceAll := True; DoIt := True; end;
            #$1B:
              begin
                DrawHelp;
                Exit;
              end;
          else
            DoIt := False;
          end;
        end;

        if DoIt then
        begin
          if Length(S) - Length(FindStr) + Length(ReplStr) > 255 then
          begin
            ShowMsg('Line too long!');
            Exit;
          end;
          SaveUndo(LineIdx);
          Delete(S, CurCol, Length(FindStr));
          Insert(ReplStr, S, CurCol);
          SetLine(LineIdx, S);
          Modified := True;
          Inc(ReplCount);
          StartPos := CurCol + Length(ReplStr);
          if Length(ReplStr) = 0 then
            StartPos := CurCol;
        end
        else
          StartPos := CurCol + 1;
      end;
    end;

    if not Found then
    begin
      Inc(LineIdx);
      StartPos := 1;
    end;
  end;

  DrawHelp;
  if ReplCount = 0 then
    ShowMsg('Not found.');
end;

(*--- ブロック処理（文字単位） ---*)

procedure CopyBlock;
var
  DstLine, DstCol, SrcLine, I, MidCount: Integer;
  Head, Tail, Clip, S, SLeft, SRight: string;
begin
  if not HasBlock then Exit;

  DstLine := CurLine;
  DstCol  := CurCol;

  (* ブロック内へのコピーは無視 *)
  if (DstLine > BlockStart) and (DstLine < BlockEnd) then Exit;
  if (BlockStart = BlockEnd) and (DstLine = BlockStart) and
     (DstCol > BlockStartCol) and (DstCol < BlockEndCol) then Exit;

  S := GetLine(DstLine);
  SLeft  := Copy(S, 1, DstCol - 1);
  SRight := Copy(S, DstCol, Length(S) - DstCol + 1);

  if BlockStart = BlockEnd then
  begin
    (* 1行内のコピー *)
    Clip := Copy(GetLine(BlockStart), BlockStartCol, BlockEndCol - BlockStartCol);
    if Length(SLeft) + Length(Clip) + Length(SRight) > 255 then
    begin
      ShowMsg('Line too long!');
      Exit;
    end;
    SetLine(DstLine, SLeft + Clip + SRight);
    BlockStart    := DstLine;
    BlockStartCol := DstCol;
    BlockEnd      := DstLine;
    BlockEndCol   := DstCol + Length(Clip);
  end
  else
  begin
    (* 複数行のコピー *)
    MidCount := BlockEnd - BlockStart;
    if LineCount + MidCount > MAX_LINES then
    begin
      ShowMsg('Buffer full!');
      Exit;
    end;
    Head := Copy(GetLine(BlockStart), BlockStartCol, 255);
    Tail := Copy(GetLine(BlockEnd), 1, BlockEndCol - 1);
    if (Length(SLeft) + Length(Head) > 255) or
       (Length(Tail) + Length(SRight) > 255) then
    begin
      ShowMsg('Line too long!');
      Exit;
    end;

    SetLine(DstLine, SLeft + Head);
    for I := 1 to MidCount - 1 do
    begin
      SrcLine := BlockStart + I;
      if DstLine <= BlockStart then
        Inc(SrcLine, I - 1);
      if not InsertLine(DstLine + I, GetLine(SrcLine)) then
      begin
        ShowMsg('Buffer full!');
        Exit;
      end;
    end;
    if not InsertLine(DstLine + MidCount, Tail + SRight) then
    begin
      ShowMsg('Buffer full!');
      Exit;
    end;

    BlockStart    := DstLine;
    BlockStartCol := DstCol;
    BlockEnd      := DstLine + MidCount;
    BlockEndCol   := Length(Tail) + 1;
  end;

  Modified := True;
  UndoIdx  := 0;
end;

procedure DeleteBlock;
var
  S1, S2: string;
  Count, I: Integer;
begin
  if not HasBlock then Exit;

  if BlockStart = BlockEnd then
  begin
    (* 1行内 *)
    S1 := GetLine(BlockStart);
    Delete(S1, BlockStartCol, BlockEndCol - BlockStartCol);
    SetLine(BlockStart, S1);
    CurLine := BlockStart;
    CurCol  := BlockStartCol;
  end
  else
  begin
    (* 複数行 *)
    S1 := Copy(GetLine(BlockStart), 1, BlockStartCol - 1);
    S2 := GetLine(BlockEnd);
    Delete(S2, 1, BlockEndCol - 1);
    if Length(S1) + Length(S2) <= 255 then
    begin
      SetLine(BlockStart, S1 + S2);
      Count := BlockEnd - BlockStart;
      for I := 1 to Count do
        DeleteLine(BlockStart + 1);
    end
    else
    begin
      ShowMsg('Line too long!');
      Exit;
    end;
    CurLine := BlockStart;
    CurCol  := BlockStartCol;
  end;

  ClampCol;
  BlockStart    := 0;
  BlockStartCol := 1;
  BlockEnd      := 0;
  BlockEndCol   := 1;
  BlockVis      := False;
  Modified      := True;
  UndoIdx       := 0;
  if EnsureVisible then ;
end;

procedure MoveBlock;
var
  OldBS, OldBSC, OldBE, OldBEC: Integer;
  NewBS, NewBSC, NewBE, NewBEC: Integer;
  DstLine, DstCol, MidCount, I: Integer;
  S1, S2: string;
begin
  if not HasBlock then Exit;

  DstLine := CurLine;
  DstCol  := CurCol;

  (* ブロック内への移動は無視 *)
  if (DstLine > BlockStart) and (DstLine < BlockEnd) then Exit;
  if (DstLine = BlockStart) and (DstLine = BlockEnd) and
     (DstCol >= BlockStartCol) and (DstCol <= BlockEndCol) then Exit;

  OldBS  := BlockStart;
  OldBSC := BlockStartCol;
  OldBE  := BlockEnd;
  OldBEC := BlockEndCol;

  (* まず移動先へコピー（BlockStart/End はコピー先に更新される） *)
  CopyBlock;
  if not Modified then Exit;

  NewBS  := BlockStart;
  NewBSC := BlockStartCol;
  NewBE  := BlockEnd;
  NewBEC := BlockEndCol;

  (* 移動元がコピー挿入でずれた分を補正 *)
  MidCount := OldBE - OldBS;
  if (DstLine < OldBS) or ((DstLine = OldBS) and (DstCol <= OldBSC)) then
  begin
    Inc(OldBS, MidCount);
    Inc(OldBE, MidCount);
    if (DstLine = OldBS - MidCount) and (OldBS = OldBE) then
    begin
      Inc(OldBSC, NewBEC - NewBSC);
      Inc(OldBEC, NewBEC - NewBSC);
    end;
  end;

  (* 移動元を削除 *)
  if OldBS = OldBE then
  begin
    S1 := GetLine(OldBS);
    Delete(S1, OldBSC, OldBEC - OldBSC);
    SetLine(OldBS, S1);
  end
  else
  begin
    S1 := Copy(GetLine(OldBS), 1, OldBSC - 1);
    S2 := GetLine(OldBE);
    Delete(S2, 1, OldBEC - 1);
    if Length(S1) + Length(S2) <= 255 then
    begin
      SetLine(OldBS, S1 + S2);
      for I := 1 to MidCount do
        DeleteLine(OldBS + 1);
    end;
  end;

  (* 新しいブロック座標が移動元の削除でずれた分を補正 *)
  if (NewBS > OldBE) then
  begin
    Dec(NewBS, MidCount);
    Dec(NewBE, MidCount);
  end
  else if (NewBS = OldBE) and (OldBS < OldBE) then
  begin
    Dec(NewBS, MidCount);
    Dec(NewBE, MidCount);
    NewBSC := NewBSC - (OldBEC - 1) + (OldBSC - 1);
    if NewBS = NewBE then
      NewBEC := NewBEC - (OldBEC - 1) + (OldBSC - 1);
  end;

  BlockStart    := NewBS;
  BlockStartCol := NewBSC;
  BlockEnd      := NewBE;
  BlockEndCol   := NewBEC;
  CurLine       := BlockStart;
  CurCol        := BlockStartCol;
  ClampCol;
  if EnsureVisible then ;
end;

(*--- メインループ ---*)

function RunMiniEdit(FileName: string; StartLine, StartCol: Integer): Boolean;
var
  Ch, Ch2: Char;
  S, S2, IndentStr: string;
  I, Spc: Integer;
  NeedFull, Done, Saved: Boolean;
begin
  SetupEditorFnKeys;
  LoadFile(FileName);

  if StartLine >= 1 then
  begin
    if StartLine > LineCount then
      CurLine := LineCount
    else
      CurLine := StartLine;
    CurCol := StartCol;
    if CurCol < 1 then CurCol := 1;
    ClampCol;
    if EnsureVisible then ;
  end;

  ClrScr;
  DrawScreen;
  PlaceCursor;

  Done  := False;
  Saved := False;

  while not Done do
  begin
    NeedFull := False;
    Ch := ReadKey;

    case Ch of
      (*--- 基本カーソル移動 ---*)
      #$13: (* ^S / ← 左 *)
        if CurCol > 1 then
        begin
          S := GetLine(CurLine);
          Dec(CurCol);
          if CharTypeAt(S, CurCol) = -1 then
            Dec(CurCol);
        end
        else if CurLine > 1 then
        begin
          Dec(CurLine);
          CurCol := Length(GetLine(CurLine)) + 1;
          NeedFull := EnsureVisible;
        end;

      #$04: (* ^D / → 右 *)
        begin
          S := GetLine(CurLine);
          if CurCol <= Length(S) then
          begin
            if CharTypeAt(S, CurCol) = 2 then
              Inc(CurCol, 2)
            else
              Inc(CurCol);
          end
          else if CurLine < LineCount then
          begin
            Inc(CurLine);
            CurCol := 1;
            NeedFull := EnsureVisible;
          end;
        end;

      #$01: (* ^A 1ワード左 *)
        begin
          WordLeft;
          NeedFull := EnsureVisible;
        end;

      #$06: (* ^F 1ワード右 *)
        begin
          WordRight;
          NeedFull := EnsureVisible;
        end;

      #$05: (* ^E / ↑ 上 *)
        if CurLine > 1 then
        begin
          Dec(CurLine);
          ClampCol;
          NeedFull := EnsureVisible;
        end;

      #$18: (* ^X / ↓ 下 *)
        if CurLine < LineCount then
        begin
          Inc(CurLine);
          ClampCol;
          NeedFull := EnsureVisible;
        end;

      #$17: (* ^W 1行上へスクロール *)
        if TopLine > 1 then
        begin
          Dec(TopLine);
          if CurLine >= TopLine + EDIT_ROWS then
          begin
            Dec(CurLine);
            ClampCol;
          end;
          NeedFull := True;
        end;

      #$1A: (* ^Z 1行下へスクロール *)
        if TopLine < LineCount then
        begin
          Inc(TopLine);
          if CurLine < TopLine then
          begin
            Inc(CurLine);
            ClampCol;
          end;
          NeedFull := True;
        end;

      #$12: (* ^R ページアップ *)
        begin
          Dec(CurLine, EDIT_ROWS - 1);
          if CurLine < 1 then CurLine := 1;
          Dec(TopLine, EDIT_ROWS - 1);
          if TopLine < 1 then TopLine := 1;
          ClampCol;
          NeedFull := True;
        end;

      #$03: (* ^C ページダウン *)
        begin
          Inc(CurLine, EDIT_ROWS - 1);
          if CurLine > LineCount then CurLine := LineCount;
          Inc(TopLine, EDIT_ROWS - 1);
          if TopLine > LineCount then TopLine := LineCount;
          ClampCol;
          NeedFull := True;
        end;

      #$0C: (* ^L 次を検索 *)
        begin
          DoFind(False);
          NeedFull := True;
        end;

      (*--- 挿入 / 削除 ---*)
      #$16: (* ^V / INS 挿入/上書モード切替 *)
        InsertMode := not InsertMode;

      #$0E: (* ^N 1行挿入（カーソル位置はそのまま） *)
        begin
          S := GetLine(CurLine);
          S2 := Copy(S, CurCol, Length(S) - CurCol + 1);
          Delete(S, CurCol, Length(S) - CurCol + 1);
          if InsertLine(CurLine + 1, S2) then
          begin
            SetLine(CurLine, S);
            Modified := True;
            UndoIdx  := 0;
            NeedFull := True;
          end
          else
            ShowMsg('Buffer full!');
        end;

      #$19: (* ^Y 1行削除 *)
        begin
          DeleteLine(CurLine);
          if CurLine > LineCount then CurLine := LineCount;
          CurCol   := 1;
          Modified := True;
          UndoIdx  := 0;
          if EnsureVisible then ;
          NeedFull := True;
        end;

      #$14: (* ^T 右の1ワード削除 *)
        begin
          S := GetLine(CurLine);
          if CurCol <= Length(S) then
          begin
            SaveUndo(CurLine);
            while (CurCol <= Length(S)) and IsWordChar(S[CurCol]) do
              Delete(S, CurCol, 1);
            while (CurCol <= Length(S)) and (not IsWordChar(S[CurCol])) do
              Delete(S, CurCol, 1);
            SetLine(CurLine, S);
            Modified := True;
            DrawLine(CurLine);
          end;
        end;

      #$07: (* ^G / DEL カーソル位置文字削除 *)
        begin
          S := GetLine(CurLine);
          if CurCol <= Length(S) then
          begin
            SaveUndo(CurLine);
            if CharTypeAt(S, CurCol) = 2 then
              Delete(S, CurCol, 2)
            else
              Delete(S, CurCol, 1);
            SetLine(CurLine, S);
            Modified := True;
            DrawLine(CurLine);
          end
          else if CurLine < LineCount then
          begin
            S2 := GetLine(CurLine + 1);
            if Length(S) + Length(S2) <= 255 then
            begin
              SetLine(CurLine, S + S2);
              DeleteLine(CurLine + 1);
              Modified := True;
              UndoIdx  := 0;
              NeedFull := True;
            end;
          end;
        end;

      #$08: (* BS 左1文字削除 *)
        begin
          S := GetLine(CurLine);
          if CurCol > 1 then
          begin
            SaveUndo(CurLine);
            if (CurCol > 2) and (CharTypeAt(S, CurCol - 1) = -1) then
            begin
              Delete(S, CurCol - 2, 2);
              Dec(CurCol, 2);
            end
            else
            begin
              Delete(S, CurCol - 1, 1);
              Dec(CurCol);
            end;
            SetLine(CurLine, S);
            Modified := True;
            DrawLine(CurLine);
          end
          else if CurLine > 1 then
          begin
            S2 := GetLine(CurLine - 1);
            if Length(S2) + Length(S) <= 255 then
            begin
              CurCol := Length(S2) + 1;
              SetLine(CurLine - 1, S2 + S);
              DeleteLine(CurLine);
              Dec(CurLine);
              Modified := True;
              UndoIdx  := 0;
              if EnsureVisible then ;
              NeedFull := True;
            end;
          end;
        end;

      #$09: (* ^I / TAB *)
        begin
          S := GetLine(CurLine);
          Spc := TAB_WIDTH - ((CurCol - 1) mod TAB_WIDTH);
          if Length(S) + Spc <= 255 then
          begin
            SaveUndo(CurLine);
            for I := 1 to Spc do
              Insert(' ', S, CurCol);
            SetLine(CurLine, S);
            Inc(CurCol, Spc);
            Modified := True;
            DrawLine(CurLine);
          end;
        end;

      #$0D: (* Enter 行分割（オートインデント対応） *)
        begin
          S := GetLine(CurLine);
          IndentStr := '';
          if AutoIndent then
          begin
            I := 1;
            while (I <= Length(S)) and (S[I] = ' ') do
            begin
              IndentStr := IndentStr + ' ';
              Inc(I);
            end;
          end;
          S2 := IndentStr + Copy(S, CurCol, Length(S) - CurCol + 1);
          Delete(S, CurCol, Length(S) - CurCol + 1);
          if InsertLine(CurLine + 1, S2) then
          begin
            SetLine(CurLine, S);
            Inc(CurLine);
            CurCol   := Length(IndentStr) + 1;
            Modified := True;
            UndoIdx  := 0;
            if EnsureVisible then ;
            NeedFull := True;
          end
          else
            ShowMsg('Buffer full!');
        end;

      (*--- ^Q 拡張コマンド ---*)
      #$11:
        begin
          Ch2 := UpCase(ReadKey);
          case Ch2 of
            'S', #$13: (* ^Q^S 行頭 *)
              CurCol := 1;
            'D', #$04: (* ^Q^D 行末 *)
              CurCol := Length(GetLine(CurLine)) + 1;
            'E', #$05: (* ^Q^E ページ先頭 *)
              begin
                CurLine := TopLine;
                ClampCol;
              end;
            'X', #$18: (* ^Q^X ページ末尾 *)
              begin
                CurLine := TopLine + EDIT_ROWS - 1;
                if CurLine > LineCount then CurLine := LineCount;
                ClampCol;
              end;
            'R', #$12: (* ^Q^R ファイル先頭 *)
              begin
                SavePrevPos;
                CurLine  := 1;
                CurCol   := 1;
                TopLine  := 1;
                NeedFull := True;
              end;
            'C', #$03: (* ^Q^C ファイル末尾 *)
              begin
                SavePrevPos;
                CurLine  := LineCount;
                CurCol   := Length(GetLine(CurLine)) + 1;
                NeedFull := EnsureVisible;
              end;
            'P', #$10: (* ^Q^P 直前のカーソル位置 *)
              begin
                I := CurLine; CurLine := PrevLine; PrevLine := I;
                I := CurCol;  CurCol  := PrevCol;  PrevCol  := I;
                if CurLine < 1 then CurLine := 1;
                if CurLine > LineCount then CurLine := LineCount;
                ClampCol;
                NeedFull := EnsureVisible;
              end;
            'F', #$06: (* ^Q^F 検索 *)
              begin
                DoFind(True);
                NeedFull := True;
              end;
            'A', #$01: (* ^Q^A 置換 *)
              begin
                DoReplace;
                NeedFull := True;
              end;
            'Y', #$19: (* ^Q^Y 行末まで削除 *)
              begin
                SaveUndo(CurLine);
                S := GetLine(CurLine);
                Delete(S, CurCol, Length(S) - CurCol + 1);
                SetLine(CurLine, S);
                Modified := True;
                DrawLine(CurLine);
              end;
            'I', #$09: (* ^Q^I オートインデント切替 *)
              AutoIndent := not AutoIndent;
            'L', #$0C: (* ^Q^L 行の回復 *)
              if UndoIdx = CurLine then
              begin
                SetLine(CurLine, UndoLine);
                ClampCol;
                DrawLine(CurLine);
              end;
          end;
        end;

      (*--- ^K 終了 / 保存 / ブロックコマンド ---*)
      #$0B:
        begin
          Ch2 := UpCase(ReadKey);
          case Ch2 of
            'D', #$04: (* ^K^D 保存して終了 *)
              if SaveFile then
              begin
                Saved := True;
                Done  := True;
              end
              else
                ShowMsg('Save failed!');
            'S', #$13: (* ^K^S 保存 *)
              if SaveFile then
              begin
                Saved := True;
                ShowMsg('Saved.');
              end
              else
                ShowMsg('Save failed!');
            'Q', #$11: (* ^K^Q 保存せず終了 *)
              Done := True;
            'B', #$02: (* ^K^B ブロック開始 *)
              begin
                BlockStart    := CurLine;
                BlockStartCol := CurCol;
                if (BlockEnd < BlockStart) or
                   ((BlockEnd = BlockStart) and (BlockEndCol < BlockStartCol)) then
                begin
                  BlockEnd    := BlockStart;
                  BlockEndCol := BlockStartCol;
                end;
                BlockVis := True;
                NeedFull := True;
              end;
            'K', #$0B: (* ^K^K ブロック終了 *)
              begin
                BlockEnd    := CurLine;
                BlockEndCol := CurCol;
                if BlockStart = 0 then
                begin
                  BlockStart    := BlockEnd;
                  BlockStartCol := BlockEndCol;
                end;
                if (BlockEnd < BlockStart) or
                   ((BlockEnd = BlockStart) and (BlockEndCol < BlockStartCol)) then
                begin
                  BlockStart    := BlockEnd;
                  BlockStartCol := BlockEndCol;
                end;
                BlockVis := True;
                NeedFull := True;
              end;
            'H', #$08: (* ^K^H ブロック表示切替 *)
              begin
                BlockVis := not BlockVis;
                NeedFull := True;
              end;
            'C', #$03: (* ^K^C ブロックコピー *)
              begin
                CopyBlock;
                NeedFull := True;
              end;
            'V', #$16: (* ^K^V ブロック移動 *)
              begin
                MoveBlock;
                NeedFull := True;
              end;
            'Y', #$19: (* ^K^Y ブロック削除 *)
              begin
                DeleteBlock;
                NeedFull := True;
              end;
          end;
        end;

    else
      if (Ch >= ' ') and (Ch <= #$FF) then
      begin
        SaveUndo(CurLine);
        S := GetLine(CurLine);
        if InsertMode then
        begin
          if Length(S) < 255 then
          begin
            Insert(Ch, S, CurCol);
            SetLine(CurLine, S);
            Inc(CurCol);
            Modified := True;
            DrawLine(CurLine);
          end;
        end
        else
        begin
          if CurCol <= Length(S) then
            S[CurCol] := Ch
          else if Length(S) < 255 then
            S := S + Ch;
          SetLine(CurLine, S);
          Inc(CurCol);
          Modified := True;
          DrawLine(CurLine);
        end;
      end;
    end;

    if NeedFull then
      DrawScreen
    else
      DrawStatus;

    PlaceCursor;
  end;

  RestoreFnKeys;
  ClearBuffer;
  RunMiniEdit := Saved;
end;

begin
  FillChar(Lines, SizeOf(Lines), 0);
  LineCount := 0;
end.