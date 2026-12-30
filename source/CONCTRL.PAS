(****************************************************************************)
(* Console Control Unit (Mini IDE for Turbo Pascal Command-line compiler)   *)
(****************************************************************************)
unit ConCtrl;
{$I MACHINE.INC}

interface

uses
  Dos;

const
  Black   = 0;
  Red     = 1;
  Green   = 2;
  Yellow  = 3;
  Blue    = 4;
  Magenta = 5;
  Cyan    = 6;
  White   = 7;

{$IFDEF PC98}
  RULE_STR   = #$86#$A2;
  RULE_WIDTH = 2;
{$ELSE}
  RULE_STR   = '-';
  RULE_WIDTH = 1;
{$ENDIF}

(*--- コンソール制御ヘルパー ---*)
procedure ClrScr;
procedure ClrEol;
procedure GotoXY(X, Y: Byte);
procedure TextColor(Color: Byte);
procedure TextRev(Rev: Boolean);
procedure TextCursor(Show: Boolean);
function ReadKey: Char;
function KeyPressed: Boolean;
procedure FlushKeyBuf;
procedure TextAttrEx(Fore, Back: Byte);
procedure ResetAttr;

(*--- 汎用ヘルパー ---*)
function IsSJISLead(C: Char): Boolean;
function UpperStr(S: string): string;

implementation

(*--- コンソール制御（エスケープシーケンス + DOS キー入力） ---*)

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

procedure TextColor(Color: Byte);
begin
  Write(#27'[', 30 + (Color and 7), 'm');
end;

procedure TextRev(Rev: Boolean);
begin
  if Rev then
    Write(#27'[7m')
  else
    Write(#27'[0m');
end;

procedure TextCursor(Show: Boolean);
{$IFDEF PC98}
begin
  if Show then
    Write(#27'[>5l')
  else
    Write(#27'[>5h');
end;
{$ELSE}
var
  Regs: Registers;
begin
  Regs.AH := $01;
  if Show then
    Regs.CX := $0607 (* 標準アンダーラインカーソル *)
  else
    Regs.CX := $2000; (* ビット5=1 で非表示 *)
  Intr($10, Regs);
end;
{$ENDIF}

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
{$IFDEF PC98}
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
{$ELSE}
begin
  Regs.AH := $07;
  MsDos(Regs);
  Ch := Chr(Regs.AL);
  if Ch = #$00 then
  begin
    (* PC/AT 拡張キー（#$00 + スキャンコード） *)
    Regs.AH := $07;
    MsDos(Regs);
    case Regs.AL of
      $48: ReadKey := #$05; (* Up   -> ^E (1行上) *)
      $50: ReadKey := #$18; (* Down -> ^X (1行下) *)
      $4B: ReadKey := #$13; (* Left -> ^S (1文字左) *)
      $4D: ReadKey := #$04; (* Right-> ^D (1文字右) *)
      $52: ReadKey := #$16; (* Ins  -> ^V (挿入/上書切替) *)
      $53: ReadKey := #$07; (* Del  -> ^G (1文字削除) *)
      $49: ReadKey := #$12; (* PgUp -> ^R (ページアップ) *)
      $51: ReadKey := #$03; (* PgDn -> ^C (ページダウン) *)
    else
      ReadKey := #$00;
    end;
  end
  else
    ReadKey := Ch;
end;
{$ENDIF}

procedure FlushKeyBuf;
begin
  while KeyPressed do
    if ReadKey = #$00 then ;
end;

procedure TextAttrEx(Fore, Back: Byte);
begin
{$IFDEF PC98}
  if Back <> 0 then
    Write(#27'[7;', 30 + (Back and 7), 'm')
  else
    Write(#27'[0;', 30 + (Fore and 7), 'm');
{$ELSE}
  Write(#27'[0;', 30 + (Fore and 7), ';', 40 + (Back and 7), 'm');
{$ENDIF}
end;

procedure ResetAttr;
begin
  Write(#27'[0m');
end;

function IsSJISLead(C: Char): Boolean;
begin
  IsSJISLead := (Ord(C) in [$81..$9F, $E0..$FC]);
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
end.
