(*********************************************************)
(*                                                       *)
(*       PC-9801 CRT Compatibility Unit (CRT98)          *)
(*       for Delphi 1 (DOS/DPMI)                         *)
(*                                                       *)
(*       Based on Borland Pascal 7.0 CRT.INT             *)
(*                                                       *)
(*********************************************************)
unit Crt98;

{$I-,S-}

interface

const
{ CRT modes (PC/AT Crt compatible) }
  BW40          = 0;
  CO40          = 1;
  BW80          = 2;
  CO80          = 3;
  Mono          = 7;
  Font8x8       = 256;

  C40           = CO40;
  C80           = CO80;

{ Foreground and background color constants (PC/AT Crt compatible) }
  Black         = 0;
  Blue          = 1;
  Green         = 2;
  Cyan          = 3;
  Red           = 4;
  Magenta       = 5;
  Brown         = 6;
  LightGray     = 7;

  DarkGray      = 8;
  LightBlue     = 9;
  LightGreen    = 10;
  LightCyan     = 11;
  LightRed      = 12;
  LightMagenta  = 13;
  Yellow        = 14;
  White         = 15;

  Blink         = 128;

var
  CheckBreak: Boolean;
  CheckEOF: Boolean;
  DirectVideo: Boolean;
  CheckSnow: Boolean;
  LastMode: Word;
  TextAttr: Byte;
  WindMin: Word;
  WindMax: Word;

procedure AssignCrt(var F: Text);
function KeyPressed: Boolean;
function ReadKey: Char;
procedure TextMode(Mode: Integer);
procedure Window(X1, Y1, X2, Y2: Byte);
procedure GotoXY(X, Y: Byte);
function WhereX: Byte;
function WhereY: Byte;
procedure ClrScr;
procedure ClrEol;
procedure InsLine;
procedure DelLine;
procedure TextColor(Color: Byte);
procedure TextBackground(Color: Byte);
procedure LowVideo;
procedure HighVideo;
procedure NormVideo;
procedure Delay(MS: Word);
procedure Sound(Hz: Word);
procedure NoSound;

implementation

uses
  Dos;

const
  CRT_WIDTH   = 80;
  CRT_HEIGHT  = 25;
  VRAM_CHARS  = $A000;
  VRAM_ATTRS  = $A200;

  { PC/AT 16色インデックス(0..15) -> PC-98 BGR アトリビュート(bit5..7) }
  { PC-98: bit0=ST, bit1=BL, bit2=RV, bit3=UL, bit4=VL, bit5=B, bit6=R, bit7=G }
  AT_TO_98_COLOR: array[0..7] of Byte = (
    $01, { 0: Black   -> 非表示/黒相当 (ST=1でSTビットのみ立てるか$01) }
    $21, { 1: Blue    -> B }
    $81, { 2: Green   -> G }
    $A1, { 3: Cyan    -> G+B }
    $41, { 4: Red     -> R }
    $61, { 5: Magenta -> R+B }
    $C1, { 6: Brown   -> G+R (Yellow) }
    $E1  { 7: Gray    -> G+R+B (White) }
  );

var
  CurX, CurY: Byte;       { 現在のカーソル絶対座標 (0..79, 0..24) }
  NormAttr: Byte;
  ScanCode: Byte;
  SegVramC: Word;
  SegVramA: Word;
  DelayCnt: LongInt;

{--- PC-98 セグメント / セレクタ初期化 ---}

procedure InitVramSegments;
{$IFDEF DPMI}
var
  Regs: Registers;
{$ENDIF}
begin
{$IFDEF DPMI}
  { DPMI では SegA000 が定義されていれば利用し、無ければ実モードセグメントから生成 }
  SegVramC := $A000;
  SegVramA := $A200;
  { Borland Pascal / Delphi 1 DPMI の場合、SegA000 変数があるが }
  { A200 は AllocSelector + SetSelectorBase で確保するのが確実 }
  asm
    MOV  AX, 0002h         { DPMI: Segment to Descriptor }
    MOV  BX, VRAM_CHARS
    INT  31h
    JC   @@skip1
    MOV  SegVramC, AX
  @@skip1:
    MOV  AX, 0002h
    MOV  BX, VRAM_ATTRS
    INT  31h
    JC   @@skip2
    MOV  SegVramA, AX
  @@skip2:
  end;
{$ELSE}
  SegVramC := VRAM_CHARS;
  SegVramA := VRAM_ATTRS;
{$ENDIF}
end;

{--- PC-98 カーソル位置更新 (INT 18h AH=13h) ---}

procedure SetHardwareCursor(X, Y: Byte);
var
  Regs: Registers;
  OffsetAddr: Word;
begin
  OffsetAddr := (Word(Y) * CRT_WIDTH + Word(X)) * 2;
  Regs.AH := $13;
  Regs.DX := OffsetAddr;
  Intr($18, Regs);
end;

procedure SyncCursor;
begin
  SetHardwareCursor(CurX, CurY);
end;

{--- PC/AT 互換 TextAttr を PC-98 属性ワードに変換 ---}

function AttrTo98(A: Byte): Word;
var
  FG, BG: Byte;
  Attr98: Byte;
begin
  FG := A and $07;
  BG := (A shr 4) and $07;

  if (FG = 0) and (BG = 0) then
    Attr98 := $01
  else if BG <> 0 then
  begin
    { 背景色指定時はリバース(反転)で模擬 }
    Attr98 := AT_TO_98_COLOR[BG] or $04; { RV=1 }
  end
  else
    Attr98 := AT_TO_98_COLOR[FG];

  if (A and Blink) <> 0 then
    Attr98 := Attr98 or $02; { BL=1 }

  AttrTo98 := Word(Attr98);
end;

{--- VRAM 1文字書き込み ---}

procedure PutCharAt(X, Y: Byte; Ch: Char; Attr: Byte);
var
  Ofs: Word;
begin
  Ofs := (Word(Y) * CRT_WIDTH + Word(X)) * 2;
  MemW[SegVramC:Ofs] := Word(Ord(Ch));
  MemW[SegVramA:Ofs] := AttrTo98(Attr);
end;

{--- ウィンドウ範囲内スクロール ---}

procedure ScrollUp(X1, Y1, X2, Y2: Byte; Lines: Byte; Attr: Byte);
var
  X, Y: Integer;
  SrcOfs, DstOfs: Word;
  Attr98: Word;
begin
  Attr98 := AttrTo98(Attr);
  if (Lines = 0) or (Lines > (Y2 - Y1 + 1)) then
  begin
    for Y := Y1 to Y2 do
      for X := X1 to X2 do
      begin
        DstOfs := (Word(Y) * CRT_WIDTH + Word(X)) * 2;
        MemW[SegVramC:DstOfs] := Ord(' ');
        MemW[SegVramA:DstOfs] := Attr98;
      end;
    Exit;
  end;

  for Y := Y1 to Y2 - Lines do
    for X := X1 to X2 do
    begin
      SrcOfs := (Word(Y + Lines) * CRT_WIDTH + Word(X)) * 2;
      DstOfs := (Word(Y) * CRT_WIDTH + Word(X)) * 2;
      MemW[SegVramC:DstOfs] := MemW[SegVramC:SrcOfs];
      MemW[SegVramA:DstOfs] := MemW[SegVramA:SrcOfs];
    end;

  for Y := Y2 - Lines + 1 to Y2 do
    for X := X1 to X2 do
    begin
      DstOfs := (Word(Y) * CRT_WIDTH + Word(X)) * 2;
      MemW[SegVramC:DstOfs] := Ord(' ');
      MemW[SegVramA:DstOfs] := Attr98;
    end;
end;

procedure ScrollDown(X1, Y1, X2, Y2: Byte; Lines: Byte; Attr: Byte);
var
  X, Y: Integer;
  SrcOfs, DstOfs: Word;
  Attr98: Word;
begin
  Attr98 := AttrTo98(Attr);
  if (Lines = 0) or (Lines > (Y2 - Y1 + 1)) then
  begin
    for Y := Y1 to Y2 do
      for X := X1 to X2 do
      begin
        DstOfs := (Word(Y) * CRT_WIDTH + Word(X)) * 2;
        MemW[SegVramC:DstOfs] := Ord(' ');
        MemW[SegVramA:DstOfs] := Attr98;
      end;
    Exit;
  end;

  for Y := Y2 downto Y1 + Lines do
    for X := X1 to X2 do
    begin
      SrcOfs := (Word(Y - Lines) * CRT_WIDTH + Word(X)) * 2;
      DstOfs := (Word(Y) * CRT_WIDTH + Word(X)) * 2;
      MemW[SegVramC:DstOfs] := MemW[SegVramC:SrcOfs];
      MemW[SegVramA:DstOfs] := MemW[SegVramA:SrcOfs];
    end;

  for Y := Y1 to Y1 + Lines - 1 do
    for X := X1 to X2 do
    begin
      DstOfs := (Word(Y) * CRT_WIDTH + Word(X)) * 2;
      MemW[SegVramC:DstOfs] := Ord(' ');
      MemW[SegVramA:DstOfs] := Attr98;
    end;
end;

{--- 公開手続き・関数 ---}

procedure TextMode(Mode: Integer);
var
  Regs: Registers;
begin
  LastMode := CO80;
  WindMin := 0;
  WindMax := ((CRT_HEIGHT - 1) shl 8) or (CRT_WIDTH - 1);
  TextAttr := NormAttr;
  CurX := 0;
  CurY := 0;
  { PC-98 テキスト表示オン }
  Regs.AH := $0C;
  Intr($18, Regs);
  { カーソル表示オン }
  Regs.AH := $11;
  Intr($18, Regs);
  ClrScr;
end;

procedure Window(X1, Y1, X2, Y2: Byte);
begin
  if (X1 >= 1) and (Y1 >= 1) and (X1 <= X2) and (Y1 <= Y2) and
     (X2 <= CRT_WIDTH) and (Y2 <= CRT_HEIGHT) then
  begin
    Dec(X1); Dec(Y1); Dec(X2); Dec(Y2);
    WindMin := (Word(Y1) shl 8) or X1;
    WindMax := (Word(Y2) shl 8) or X2;
    CurX := X1;
    CurY := Y1;
    SyncCursor;
  end;
end;

procedure GotoXY(X, Y: Byte);
var
  WX1, WY1, WX2, WY2: Byte;
begin
  WX1 := Lo(WindMin); WY1 := Hi(WindMin);
  WX2 := Lo(WindMax); WY2 := Hi(WindMax);
  if (X >= 1) and (Y >= 1) and
     (WX1 + X - 1 <= WX2) and (WY1 + Y - 1 <= WY2) then
  begin
    CurX := WX1 + X - 1;
    CurY := WY1 + Y - 1;
    SyncCursor;
  end;
end;

function WhereX: Byte;
begin
  WhereX := (CurX - Lo(WindMin)) + 1;
end;

function WhereY: Byte;
begin
  WhereY := (CurY - Hi(WindMin)) + 1;
end;

procedure ClrScr;
begin
  ScrollUp(Lo(WindMin), Hi(WindMin), Lo(WindMax), Hi(WindMax), 0, TextAttr);
  CurX := Lo(WindMin);
  CurY := Hi(WindMin);
  SyncCursor;
end;

procedure ClrEol;
var
  X: Integer;
  Ofs: Word;
  Attr98: Word;
begin
  Attr98 := AttrTo98(TextAttr);
  for X := CurX to Lo(WindMax) do
  begin
    Ofs := (Word(CurY) * CRT_WIDTH + Word(X)) * 2;
    MemW[SegVramC:Ofs] := Ord(' ');
    MemW[SegVramA:Ofs] := Attr98;
  end;
end;

procedure InsLine;
begin
  ScrollDown(Lo(WindMin), CurY, Lo(WindMax), Hi(WindMax), 1, TextAttr);
end;

procedure DelLine;
begin
  ScrollUp(Lo(WindMin), CurY, Lo(WindMax), Hi(WindMax), 1, TextAttr);
end;

procedure TextColor(Color: Byte);
begin
  if (Color and $F0) <> 0 then
    Color := (Color and $0F) or Blink;
  TextAttr := (TextAttr and $70) or Color;
end;

procedure TextBackground(Color: Byte);
begin
  TextAttr := (TextAttr and $8F) or ((Color and $07) shl 4);
end;

procedure LowVideo;
begin
  TextAttr := TextAttr and $F7;
end;

procedure HighVideo;
begin
  TextAttr := TextAttr or $08;
end;

procedure NormVideo;
begin
  TextAttr := NormAttr;
end;

procedure Delay(MS: Word);
var
  I: Word;
  J: LongInt;
begin
  for I := 1 to MS do
    for J := 1 to DelayCnt do
      ;
end;

procedure Sound(Hz: Word);
var
  Divisor: Word;
begin
  if Hz = 0 then
  begin
    NoSound;
    Exit;
  end;
  (* PC-98 10MHz系システムクロック基準 (1.9968MHz) *)
  Divisor := Word(1996800 div LongInt(Hz));
  Port[$3FDB] := Lo(Divisor);
  Port[$3FDB] := Hi(Divisor);
  Port[$37] := $06; (* BEEP ON *)
end;

procedure NoSound;
begin
  Port[$37] := $07; (* BEEP OFF *)
end;

function KeyPressed: Boolean;
var
  Regs: Registers;
begin
  if ScanCode <> 0 then
  begin
    KeyPressed := True;
    Exit;
  end;
  Regs.AH := $01;
  Intr($18, Regs);
  KeyPressed := (Regs.BH <> 0);
end;

function ReadKey: Char;
var
  Regs: Registers;
begin
  if ScanCode <> 0 then
  begin
    ReadKey := Chr(ScanCode);
    ScanCode := 0;
    Exit;
  end;
  Regs.AH := $00;
  Intr($18, Regs);
  if Regs.AL <> 0 then
    ReadKey := Chr(Regs.AL)
  else
  begin
    ScanCode := Regs.AH;
    ReadKey := #0;
  end;
end;

{--- Text ファイルドライバ (AssignCrt) ---}

procedure WriteChar(Ch: Char);
var
  WX1, WY1, WX2, WY2: Byte;
begin
  WX1 := Lo(WindMin); WY1 := Hi(WindMin);
  WX2 := Lo(WindMax); WY2 := Hi(WindMax);
  case Ch of
    #7:  { BEL }
      begin
        Sound(800);
        Delay(10);
        NoSound;
      end;
    #8:  { BS }
      if CurX > WX1 then
        Dec(CurX);
    #13: { CR }
      CurX := WX1;
    #10: { LF }
      begin
        Inc(CurY);
        if CurY > WY2 then
        begin
          CurY := WY2;
          ScrollUp(WX1, WY1, WX2, WY2, 1, TextAttr);
        end;
      end;
  else
    begin
      PutCharAt(CurX, CurY, Ch, TextAttr);
      Inc(CurX);
      if CurX > WX2 then
      begin
        CurX := WX1;
        Inc(CurY);
        if CurY > WY2 then
        begin
          CurY := WY2;
          ScrollUp(WX1, WY1, WX2, WY2, 1, TextAttr);
        end;
      end;
    end;
  end;
end;

function CrtRead(var F: TextRec): Integer; far;
var
  I: Word;
  Ch: Char;
begin
  I := 0;
  while I < F.BufSize - 2 do
  begin
    Ch := ReadKey;
    case Ch of
      #8:
        if I > 0 then
        begin
          Dec(I);
          WriteChar(#8);
          WriteChar(' ');
          WriteChar(#8);
          SyncCursor;
        end;
      #13:
        begin
          F.BufPtr^[I] := #13;
          Inc(I);
          F.BufPtr^[I] := #10;
          Inc(I);
          WriteChar(#13);
          WriteChar(#10);
          SyncCursor;
          Break;
        end;
      #26:
        if CheckEOF then
        begin
          F.BufPtr^[I] := #26;
          Inc(I);
          Break;
        end;
    else
      if Ch >= ' ' then
      begin
        F.BufPtr^[I] := Ch;
        Inc(I);
        WriteChar(Ch);
        SyncCursor;
      end;
    end;
  end;
  F.BufPos := 0;
  F.BufEnd := I;
  CrtRead := 0;
end;

function CrtWrite(var F: TextRec): Integer; far;
var
  I: Word;
begin
  for I := 0 to F.BufPos - 1 do
    WriteChar(F.BufPtr^[I]);
  F.BufPos := 0;
  SyncCursor;
  CrtWrite := 0;
end;

function CrtReturn(var F: TextRec): Integer; far;
begin
  CrtReturn := 0;
end;

function CrtOpen(var F: TextRec): Integer; far;
begin
  if F.Mode = fmInput then
  begin
    F.InOutFunc := @CrtRead;
    F.FlushFunc := @CrtReturn;
  end
  else
  begin
    F.Mode := fmOutput;
    F.InOutFunc := @CrtWrite;
    F.FlushFunc := @CrtWrite;
  end;
  F.CloseFunc := @CrtReturn;
  CrtOpen := 0;
end;

procedure AssignCrt(var F: Text);
begin
  with TextRec(F) do
  begin
    Handle := $FFFF;
    Mode := fmClosed;
    BufSize := SizeOf(Buffer);
    BufPtr := @Buffer;
    OpenFunc := @CrtOpen;
    Name[0] := #0;
  end;
end;

begin
  InitVramSegments;
  NormAttr := LightGray;
  TextAttr := NormAttr;
  LastMode := CO80;
  DirectVideo := True;
  CheckSnow := False;
  CheckBreak := True;
  CheckEOF := False;
  ScanCode := 0;
  WindMin := 0;
  WindMax := ((CRT_HEIGHT - 1) shl 8) or (CRT_WIDTH - 1);
  CurX := 0;
  CurY := 0;
  DelayCnt := 500;
  AssignCrt(Input);  Reset(Input);
  AssignCrt(Output); Rewrite(Output);
end.
