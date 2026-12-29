(*********************************************************)
(*                                                       *)
(*       PC-9801 CRT Compatibility Unit (CRT98)          *)
(*       for Turbo Pascal 5.5 (DOS)                      *)
(*                                                       *)
(*       Based on Turbo Pascal 5.5 PC-98 CRT.DOC         *)
(*                                                       *)
(*********************************************************)
unit Crt98;

{$D-,I-,S-}

interface

const
  (* CRT modes *)
  VL8025 = 0; (* 80桁×25行, 縦罫線が有効 *)
  VL8020 = 1; (* 80桁×20行, 縦罫線が有効 *)
  VL4025 = 2; (* 40桁×25行, 縦罫線が有効 *)
  VL4020 = 3; (* 40桁×20行, 縦罫線が有効 *)
  BG8025 = 4; (* 80桁×25行, 簡易グラフィックが有効 *)
  BG8020 = 5; (* 80桁×20行, 簡易グラフィックが有効 *)
  BG4025 = 6; (* 40桁×25行, 簡易グラフィックが有効 *)
  BG4020 = 7; (* 40桁×20行, 簡易グラフィックが有効 *)

  (* Foreground and background color constants *)
  Black     = $00; (* 黒 *)
  Blue      = $01; (* 青 *)
  Green     = $02; (* 緑 *)
  Cyan      = $03; (* 水色 *)
  Red       = $04; (* 赤 *)
  Magenta   = $05; (* 紫 *)
  Brown     = $06; (* 黄 *)
  LightGray = $07; (* 白 *)

  (* Foreground color constants *)
  DarkGray     = $08; (* 黒 *)
  LightBlue    = $09; (* 青 *)
  LightGreen   = $0A; (* 緑 *)
  LightCyan    = $0B; (* 水色 *)
  LightRed     = $0C; (* 赤 *)
  LightMagenta = $0D; (* 紫 *)
  Yellow       = $0E; (* 黄 *)
  White        = $0F; (* 白 *)

  (* Add-in for blinking / PC-98 attributes *)
  VerticalLine   = $80; (* 縦線の添付 *)
  NoVerticalLine = $00;
  UnderLine      = $40; (* 下線の添付 *)
  NoUnderLine    = $00;
  Reverse        = $20; (* 反転表示 *)
  NoReverse      = $00;
  Blink          = $10; (* 点滅表示 *)
  NoBlink        = $00;
  Secret         = $00;
  NoSecret       = $00; (* 隠し属性の否定 *)
  BasicGraph     = $80; (* 簡易グラフパターンの指示 *)
  NoBasicGraph   = $00;
  DispCursor     = $01; (* カーソル表示 *)
  NoDispCursor   = $00; (* カーソル非表示 *)
  BlinkCursor    = $00; (* カーソル点滅表示 *)
  NoBlinkCursor  = $02; (* カーソル静止表示 *)

var
  (* Interface variables *)
  CheckBreak:  Boolean; (* Enable Ctrl-Break *)
  CheckEOF:    Boolean; (* Enable Ctrl-Z *)
  DirectVideo: Boolean; (* Enable direct video addressing *)
  CheckSnow:   Boolean; (* Enable snow filtering *)
  LastMode:    Word;    (* Current text mode *)
  TextAttr:    Byte;    (* Current text attribute *)
  WindMin:     Word;    (* Window upper left coordinates (0-based: Lo=X, Hi=Y) *)
  WindMax:     Word;    (* Window lower right coordinates (0-based: Lo=X, Hi=Y) *)
  SaveInt06:   Pointer; (* Saved interrupt $06 *)
  Kanji:       Boolean; (* 漢字入出力を有効にする *)
  DelayFactor: Word;    (* Delay 1msec Counter Default is 014Ch *)

(* Interface procedures *)
procedure AssignCrt(var F: Text);
function  KeyPressed: Boolean;
function  ReadKey: Char;
procedure TextMode(Mode: Integer);
procedure Window(X1, Y1, X2, Y2: Byte);
procedure GotoXY(X, Y: Byte);
function  WhereX: Byte;
function  WhereY: Byte;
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
procedure Beep(Time: Word);                (* ビープ音の発生 *)
procedure TextBank(Bank: Word);            (* 画面ページの切り替え *)
procedure TextBlink(BlinkAttr: Byte);      (* 文字の点滅属性の設定 *)
procedure TextCursor(CursorAttr: Byte);    (* カーソルの属性の設定 *)
procedure TextReverse(ReverseAttr: Byte);  (* 文字の反転属性の設定 *)
procedure TextUnder(UnderAttr: Byte);      (* 文字の下線属性の設定 *)
procedure TextVertical(VerticalAttr: Byte);(* 文字の縦線属性の設定 *)

implementation

uses
  Dos;

const
  TVRAM_TXT  = $A000;
  TVRAM_ATTR = $A200;

var
  ScrCols:    Byte;    (* 40 or 80 *)
  ScrRows:    Byte;    (* 20 or 25 *)
  CurX, CurY: Byte;    (* 0-based absolute screen coordinates *)
  PendingKey: Byte;    (* For extended key (0 + scan code) *)
  HasPending: Boolean;
  OrigAttr:   Byte;

  (* 現在の追加アトリビュート保持用 *)
  AttrBlink:    Byte;  (* 0 or $02 *)
  AttrReverse:  Byte;  (* 0 or $04 *)
  AttrUnder:    Byte;  (* 0 or $08 *)
  AttrVertical: Byte;  (* 0 or $10 *)

(*--- 内部ヘルパー ---*)

(* PC/AT の色コード (0..7: B=1, G=2, R=4) を PC-98 デジタル8色 (B=1, R=2, G=4) に変換 *)
function ColorTo98(C: Byte): Byte;
begin
  C := C and $07;
  ColorTo98 := ((C and 1) shl 5) or         (* Blue  -> bit 5 *)
               (((C and 4) shr 2) shl 6) or (* Red   -> bit 6 *)
               (((C and 2) shr 1) shl 7);   (* Green -> bit 7 *)
end;

(* 現在の TextAttr + 追加属性を PC-98 T-VRAM 属性バイトへ変換 *)
function BuildAttr98: Byte;
var
  A: Byte;
begin
  A := $01; (* シークレット解除 (表示ON) *)
  A := A or ColorTo98(TextAttr and $0F);
  (* 背景色が指定されている場合、または TextReverse 有効時に反転 *)
  if (((TextAttr shr 4) and $07) <> 0) or (AttrReverse <> 0) then
    A := A or $04;
  A := A or AttrBlink;
  A := A or AttrUnder;
  A := A or AttrVertical;
  BuildAttr98 := A;
end;

procedure SyncCursorHW;
var
  Regs: Registers;
begin
  Regs.AH := $13; (* カーソル位置設定 (INT 18h AH=13h) *)
  Regs.DX := (Word(CurY) * 80 + CurX) * 2;
  Intr($18, Regs);
end;

procedure ScrollUp(X1, Y1, X2, Y2: Byte);
var
  Row, Col: Integer;
  DstOfs, SrcOfs: Word;
  A98: Byte;
begin
  A98 := BuildAttr98;
  for Row := Y1 to Y2 - 1 do
    for Col := X1 to X2 do
    begin
      DstOfs := (Word(Row) * 80 + Col) * 2;
      SrcOfs := (Word(Row + 1) * 80 + Col) * 2;
      MemW[TVRAM_TXT  : DstOfs] := MemW[TVRAM_TXT  : SrcOfs];
      MemW[TVRAM_ATTR : DstOfs] := MemW[TVRAM_ATTR : SrcOfs];
    end;
  for Col := X1 to X2 do
  begin
    DstOfs := (Word(Y2) * 80 + Col) * 2;
    MemW[TVRAM_TXT  : DstOfs] := $0020;
    MemW[TVRAM_ATTR : DstOfs] := A98;
  end;
end;

procedure WriteCharRaw(Ch: Char);
var
  Ofs: Word;
  X1, Y1, X2, Y2: Byte;
begin
  X1 := Lo(WindMin); Y1 := Hi(WindMin);
  X2 := Lo(WindMax); Y2 := Hi(WindMax);

  case Ch of
    #7:  Beep(50);
    #8:  if CurX > X1 then Dec(CurX);
    #10: begin
           if CurY < Y2 then
             Inc(CurY)
           else
             ScrollUp(X1, Y1, X2, Y2);
         end;
    #13: CurX := X1;
  else
    Ofs := (Word(CurY) * 80 + CurX) * 2;
    MemW[TVRAM_TXT  : Ofs] := Ord(Ch);
    MemW[TVRAM_ATTR : Ofs] := BuildAttr98;
    if CurX < X2 then
      Inc(CurX)
    else
    begin
      CurX := X1;
      if CurY < Y2 then
        Inc(CurY)
      else
        ScrollUp(X1, Y1, X2, Y2);
    end;
  end;
  SyncCursorHW;
end;

(*--- TextFile デバイスドライバ (AssignCrt 用) ---*)
{$F+}
function CrtClose(var F: TextRec): Integer;
begin
  CrtClose := 0;
end;

function CrtOutput(var F: TextRec): Integer;
var
  I: Word;
begin
  if F.BufPos > 0 then
  begin
    for I := 0 to F.BufPos - 1 do
      WriteCharRaw(F.BufPtr^[I]);
    F.BufPos := 0;
  end;
  CrtOutput := 0;
end;

function CrtInput(var F: TextRec): Integer;
var
  Ch: Char;
  Count: Word;
begin
  Count := 0;
  while Count < F.BufSize do
  begin
    Ch := ReadKey;
    if Ch = #0 then
    begin
      if ReadKey = #0 then ;
    end
    else if Ch = #13 then
    begin
      WriteCharRaw(#13);
      WriteCharRaw(#10);
      F.BufPtr^[Count] := #13;
      Inc(Count);
      if Count < F.BufSize then
      begin
        F.BufPtr^[Count] := #10;
        Inc(Count);
      end;
      Count := F.BufSize; (* ループ終了 *)
    end
    else if Ch = #8 then
    begin
      if Count > 0 then
      begin
        Dec(Count);
        WriteCharRaw(#8);
        WriteCharRaw(' ');
        WriteCharRaw(#8);
      end;
    end
    else if CheckEOF and (Ch = #26) then
    begin
      Count := F.BufSize;
    end
    else
    begin
      WriteCharRaw(Ch);
      F.BufPtr^[Count] := Ch;
      Inc(Count);
    end;
  end;
  F.BufPos := 0;
  F.BufEnd := Count;
  CrtInput := 0;
end;

function CrtFlushNull(var F: TextRec): Integer;
begin
  CrtFlushNull := 0;
end;

function CrtOpen(var F: TextRec): Integer;
begin
  if F.Mode = fmInput then
  begin
    F.InOutFunc := @CrtInput;
    F.FlushFunc := @CrtFlushNull;
  end
  else
  begin
    F.InOutFunc := @CrtOutput;
    F.FlushFunc := @CrtOutput;
  end;
  CrtOpen := 0;
end;
{$F-}

(*--- 公開ルーチン ---*)

procedure AssignCrt(var F: Text);
begin
  with TextRec(F) do
  begin
    Handle    := $FFFF;
    Mode      := fmClosed;
    BufSize   := SizeOf(Buffer);
    BufPtr    := @Buffer;
    OpenFunc  := @CrtOpen;
    InOutFunc := @CrtInput;
    FlushFunc := @CrtOutput;
    CloseFunc := @CrtClose;
    Name[0]   := #0;
  end;
end;

function KeyPressed: Boolean;
var
  Regs: Registers;
begin
  if HasPending then
  begin
    KeyPressed := True;
    Exit;
  end;
  Regs.AH := $01; (* キーバッファセンス (INT 18h AH=01h) *)
  Intr($18, Regs);
  KeyPressed := (Regs.BH <> 0);
end;

function ReadKey: Char;
var
  Regs: Registers;
begin
  if HasPending then
  begin
    HasPending := False;
    ReadKey := Chr(PendingKey);
    Exit;
  end;
  Regs.AH := $00; (* キー入力 (INT 18h AH=00h) *)
  Intr($18, Regs);
  if Regs.AL <> 0 then
    ReadKey := Chr(Regs.AL)
  else
  begin
    case Regs.AH of
      $3A: ReadKey := #11; (* Up    -> ^K *)
      $3D: ReadKey := #10; (* Down  -> ^J *)
      $3B: ReadKey := #8;  (* Left  -> ^H *)
      $3C: ReadKey := #12; (* Right -> ^L *)
      $38: begin           (* INS   -> ESC 'P' *)
             PendingKey := 80; (* 'P' *)
             HasPending := True;
             ReadKey := #27;
           end;
      $39: begin           (* DEL   -> ESC 'D' *)
             PendingKey := 68; (* 'D' *)
             HasPending := True;
             ReadKey := #27;
           end;
    else
      begin
        PendingKey := Regs.AH;
        HasPending := True;
        ReadKey := #0;
      end;
    end;
  end;
end;

procedure TextMode(Mode: Integer);
var
  Regs: Registers;
begin
  LastMode := Word(Mode and $07);
  case LastMode of
    VL8025, BG8025: begin ScrCols := 80; ScrRows := 25; end;
    VL8020, BG8020: begin ScrCols := 80; ScrRows := 20; end;
    VL4025, BG4025: begin ScrCols := 40; ScrRows := 25; end;
    VL4020, BG4020: begin ScrCols := 40; ScrRows := 20; end;
  end;

  (* INT 18h AH=0Ch: テキスト表示開始 *)
  Regs.AH := $0C;
  Intr($18, Regs);

  TextAttr := OrigAttr;
  AttrBlink := 0;
  AttrReverse := 0;
  AttrUnder := 0;
  AttrVertical := 0;
  WindMin := 0;
  WindMax := (Word(ScrRows - 1) shl 8) or (ScrCols - 1);
  ClrScr;
  TextCursor(DispCursor);
end;

procedure Window(X1, Y1, X2, Y2: Byte);
begin
  if (X1 >= 1) and (Y1 >= 1) and (X2 <= ScrCols) and (Y2 <= ScrRows) and
     (X1 <= X2) and (Y1 <= Y2) then
  begin
    WindMin := (Word(Y1 - 1) shl 8) or (X1 - 1);
    WindMax := (Word(Y2 - 1) shl 8) or (X2 - 1);
    CurX := X1 - 1;
    CurY := Y1 - 1;
    SyncCursorHW;
  end;
end;

procedure GotoXY(X, Y: Byte);
var
  X1, Y1, X2, Y2: Byte;
begin
  X1 := Lo(WindMin); Y1 := Hi(WindMin);
  X2 := Lo(WindMax); Y2 := Hi(WindMax);
  if (X >= 1) and (Y >= 1) and (X1 + X - 1 <= X2) and (Y1 + Y - 1 <= Y2) then
  begin
    CurX := X1 + X - 1;
    CurY := Y1 + Y - 1;
    SyncCursorHW;
  end;
end;

function WhereX: Byte;
begin
  WhereX := CurX - Lo(WindMin) + 1;
end;

function WhereY: Byte;
begin
  WhereY := CurY - Hi(WindMin) + 1;
end;

procedure ClrScr;
var
  Row, Col: Integer;
  Ofs: Word;
  X1, Y1, X2, Y2, A98: Byte;
begin
  X1 := Lo(WindMin); Y1 := Hi(WindMin);
  X2 := Lo(WindMax); Y2 := Hi(WindMax);
  A98 := BuildAttr98;
  for Row := Y1 to Y2 do
    for Col := X1 to X2 do
    begin
      Ofs := (Word(Row) * 80 + Col) * 2;
      MemW[TVRAM_TXT  : Ofs] := $0020;
      MemW[TVRAM_ATTR : Ofs] := A98;
    end;
  CurX := X1;
  CurY := Y1;
  SyncCursorHW;
end;

procedure ClrEol;
var
  Col: Integer;
  Ofs: Word;
  X2, A98: Byte;
begin
  X2 := Lo(WindMax);
  A98 := BuildAttr98;
  for Col := CurX to X2 do
  begin
    Ofs := (Word(CurY) * 80 + Col) * 2;
    MemW[TVRAM_TXT  : Ofs] := $0020;
    MemW[TVRAM_ATTR : Ofs] := A98;
  end;
end;

procedure InsLine;
var
  Row, Col: Integer;
  DstOfs, SrcOfs: Word;
  X1, X2, Y2, A98: Byte;
begin
  X1 := Lo(WindMin);
  X2 := Lo(WindMax);
  Y2 := Hi(WindMax);
  A98 := BuildAttr98;
  for Row := Y2 downto CurY + 1 do
    for Col := X1 to X2 do
    begin
      DstOfs := (Word(Row) * 80 + Col) * 2;
      SrcOfs := (Word(Row - 1) * 80 + Col) * 2;
      MemW[TVRAM_TXT  : DstOfs] := MemW[TVRAM_TXT  : SrcOfs];
      MemW[TVRAM_ATTR : DstOfs] := MemW[TVRAM_ATTR : SrcOfs];
    end;
  for Col := X1 to X2 do
  begin
    DstOfs := (Word(CurY) * 80 + Col) * 2;
    MemW[TVRAM_TXT  : DstOfs] := $0020;
    MemW[TVRAM_ATTR : DstOfs] := A98;
  end;
end;

procedure DelLine;
begin
  ScrollUp(Lo(WindMin), CurY, Lo(WindMax), Hi(WindMax));
end;

procedure TextColor(Color: Byte);
begin
  TextAttr := (TextAttr and $70) or (Color and $8F);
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
  TextAttr := OrigAttr;
  AttrBlink := 0;
  AttrReverse := 0;
  AttrUnder := 0;
  AttrVertical := 0;
end;

procedure Delay(MS: Word);
var
  I, J: Word;
begin
  for I := 1 to MS do
    for J := 1 to DelayFactor do
      inline($90); (* NOP *)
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

procedure Beep(Time: Word);
begin
  Sound(2000);
  Delay(Time);
  NoSound;
end;

procedure TextBank(Bank: Word);
var
  Regs: Registers;
begin
  (* INT 18h AH=0Dh / 表示バンク切替は簡易実装 *)
  Regs.AH := $0D;
  Regs.AL := Byte(Bank and 1);
  Intr($18, Regs);
end;

procedure TextBlink(BlinkAttr: Byte);
begin
  if BlinkAttr <> 0 then
    AttrBlink := $02
  else
    AttrBlink := 0;
end;

procedure TextCursor(CursorAttr: Byte);
var
  Regs: Registers;
begin
  if (CursorAttr and DispCursor) <> 0 then
  begin
    SyncCursorHW;
    Regs.AH := $11; (* カーソル表示開始 *)
    Intr($18, Regs);
  end
  else
  begin
    Regs.AH := $12; (* カーソル表示停止 *)
    Intr($18, Regs);
  end;
end;

procedure TextReverse(ReverseAttr: Byte);
begin
  if ReverseAttr <> 0 then
    AttrReverse := $04
  else
    AttrReverse := 0;
end;

procedure TextUnder(UnderAttr: Byte);
begin
  if UnderAttr <> 0 then
    AttrUnder := $08
  else
    AttrUnder := 0;
end;

procedure TextVertical(VerticalAttr: Byte);
begin
  if VerticalAttr <> 0 then
    AttrVertical := $10
  else
    AttrVertical := 0;
end;

begin
  CheckBreak  := True;
  CheckEOF    := False;
  DirectVideo := True;
  CheckSnow   := False;
  LastMode    := VL8025;
  ScrCols     := 80;
  ScrRows     := 25;
  OrigAttr    := LightGray;
  TextAttr    := OrigAttr;
  AttrBlink   := 0;
  AttrReverse := 0;
  AttrUnder   := 0;
  AttrVertical:= 0;
  WindMin     := 0;
  WindMax     := (Word(ScrRows - 1) shl 8) or (ScrCols - 1);
  CurX        := 0;
  CurY        := 0;
  HasPending  := False;
  Kanji       := True;
  DelayFactor := $014C;
  GetIntVec($06, SaveInt06);

  AssignCrt(Input);
  Reset(Input);
  AssignCrt(Output);
  Rewrite(Output);  
  
  TextCursor(DispCursor); 
  SyncCursorHW;
end.
