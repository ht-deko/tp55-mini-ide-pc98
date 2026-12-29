(****************************************************************************)
(* Console Control Unit (Mini IDE for Turbo Pascal Command-line compiler)   *)
(****************************************************************************)
unit ConCtrl;
{$I MACHINE.INC}

interface

uses
  Dos;

const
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
procedure TextBackground(Color: Byte);
procedure TextRev(Rev: Boolean);
procedure TextCursor(Show: Boolean);
function ReadKey: Char;
function KeyPressed: Boolean;
procedure FlushKeyBuf;

implementation

{$IFDEF PC98}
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

procedure TextColor(Color: Byte);
begin
  Write(#27'[', 30 + (Color and 7), 'm');
end;

procedure TextBackground(Color: Byte);
begin
  if Color = 0 then
    Write(#27'[0m')
  else
    Write(#27'[7m');
end;

procedure TextRev(Rev: Boolean);
begin
  if Rev then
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

procedure FlushKeyBuf;
begin
  while KeyPressed do
    if ReadKey = #$00 then ;
end;

{$ELSE}
(*--- コンソール制御（PC/AT ANSI.SYS + BIOS / DOS キー入力） ---*)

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

procedure TextBackground(Color: Byte);
begin
  if Color = 0 then
    Write(#27'[0m')
  else
    Write(#27'[7m');
end;

procedure TextRev(Rev: Boolean);
begin
  if Rev then
    Write(#27'[7m')
  else
    Write(#27'[0m');
end;

procedure TextCursor(Show: Boolean);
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

procedure FlushKeyBuf;
begin
  while KeyPressed do
    if ReadKey = #$00 then ;
end;
{$ENDIF}

end.
