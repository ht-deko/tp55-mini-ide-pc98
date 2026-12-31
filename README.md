# Turbo Pascal 5.5 mini IDE for NEC PC-98 Series
Embarcadero からアンティークソフトウェアとして無償公開されている **Turbo Pascal 5.5** に含まれるコマンドラインコンパイラを、NEC PC-98 シリーズで使う際に便利になる、MS-DOS 用のミニ IDE です。

 - [Antique Software: Turbo Pascal v5.5 (Embarcadero)](http://altd.embarcadero.com/download/museum/tp55.zip)


## インストール

Turbo Pascal 5.5 のコマンドラインコンパイラ `TPC.EXE` を使い、次のようにしてミニ IDE をビルドしてください。

```
TPC /M /L TPI.PAS
```

Delphi 1 のコマンドラインコンパイラ向けミニ IDE も用意されています。コマンドラインコンパイラ `DCC.EXE` を使い、次のようにしてミニ IDE をビルドしてください。

```
DCC /CD /M /L DCI.DPR
```

## 使い方

`TPI.EXE` (または `DCI.EXE`) を実行してください。ミニ IDE は Turbo Pascal 3.x ライクな操作となっています。

<img width="640" height="400" alt="image" src="https://github.com/user-attachments/assets/0d21d428-6b76-44b6-8606-b4fa15243e8f" />
<p></p>
<img width="640" height="400" alt="image" src="https://github.com/user-attachments/assets/45503b87-0869-42f0-b2a7-93d96de56a5b" />

### ・Logged drive: (L)
カレントドライブ。  
`A:\WORK` のようにパスと同時に指定可能です。

### ・Active directory: (A)
カレントディレクトリ。  
`A:\WORK` のようにドライブと同時に指定可能です。

### ・Work file: (W)
編集/コンパイル対象のファイル。  
ファイル名だけを指定するとカレントディレクトリのファイルとみなします。拡張子を指定しなかった場合には `*.pas` であるとみなします。

### ・Main file: (M)
コンパイル対象のファイル。メインファイルが指定されている場合、ワークファイルが何であれメインファイルをコンパイルします。  
ファイル名だけを指定するとカレントディレクトリのファイルとみなします。拡張子を指定しなかった場合には `*.pas` であるとみなします。

### ・Edit (E)
エディタを起動します。外部エディタはデフォルトで **RED / RED2** (RED.EXE) が指定されています [^2]。

<img width="640" height="400" alt="image" src="https://github.com/user-attachments/assets/a027683d-a053-4c54-bfdd-023a3edb0cf2" />

RED.EXE がインストールされていないか、パスに含まれていない場合にはビルトインエディタが起動します。

<img width="640" height="400" alt="image" src="https://github.com/user-attachments/assets/f5131ebe-5b51-443f-90f0-01d82207a9c2" />

操作は Turbo Pascal 3.0 準拠で、終了は〔Ctrl〕+〔K〕〔D〕です。カーソルキーを移動に使いたいのであれば、`KEY.EXE` で設定する必要があります。

<img width="640" height="400" alt="image" src="https://github.com/user-attachments/assets/2df26e6b-b512-4381-8dc2-15c226d9af11" />

<details>
<summary>[ビルトインエディタのキーボードショートカット]</summary>

#### カーソル移動・スクロール
| キー | 動作 |
|:---|:---|
| `^E` / `↑` | 1行上へ移動 |
| `^X` / `↓` | 1行下へ移動 |
| `^S` / `←` | 1文字左へ移動（Shift-JIS 対応） |
| `^D` / `→` | 1文字右へ移動（Shift-JIS 対応） |
| `^A` | 1ワード左へ移動 |
| `^F` | 1ワード右へ移動 |
| `^W` | 1行上へスクロール |
| `^Z` | 1行下へスクロール |
| `^R` | ページアップ |
| `^C` | ページダウン |
| `^Q^S` | 行頭へ移動 |
| `^Q^D` | 行末へ移動 |
| `^Q^E` | 画面先頭行へ移動 |
| `^Q^X` | 画面末尾行へ移動 |
| `^Q^R` | ファイル先頭へ移動 |
| `^Q^C` | ファイル末尾へ移動 |
| `^Q^P` | 直前のカーソル位置へ戻る |

#### 編集・挿入・削除
| キー | 動作 |
|:---|:---|
| `^V` / `INS` | 挿入 / 上書きモード切替 |
| `^N` | 1行挿入（カーソル位置は維持） |
| `^Y` | 1行削除 |
| `^T` | 右の1ワード削除 |
| `^G` / `DEL` | カーソル位置の1文字削除（Shift-JIS 対応） |
| `BS` | 左の1文字削除（Shift-JIS 対応） |
| `^I` / `TAB` | タブ挿入（幅2） |
| `^Q^Y` | カーソル位置から行末まで削除 |
| `^Q^L` | 現在行の編集を元に戻す（Undo） |
| `^Q^I` | オートインデント切替 |

#### 検索・置換
| キー | 動作 |
|:---|:---|
| `^Q^F` | 文字列検索（大文字小文字を区別しない） |
| `^L` | 次を検索（リピート） |
| `^Q^A` | 文字列置換（確認: `Y`置換 / `N`スキップ / `A`全置換 / `ESC`中断） |

#### ブロック操作（文字単位）
| キー | 動作 |
|:---|:---|
| `^K^B` | ブロック開始位置の設定 |
| `^K^K` | ブロック終了位置の設定 |
| `^K^H` | ブロック表示のオン / オフ切替 |
| `^K^C` | ブロックのコピー |
| `^K^V` | ブロックの移動 |
| `^K^Y` | ブロックの削除 |

#### ファイル操作
| キー | 動作 |
|:---|:---|
| `^K^S` | 上書き保存 |
| `^K^D` | 保存して終了 |
| `^K^Q` | 保存せず終了 |

#### ファンクションキー [^3]
| キー | 入力されるテンプレート |
|:---|:---|
| `F1` | `begin` ↵ `end;` |
| `F2` | `if  then` |
| `F3` | `for  to  do` |
| `F4` | `while  do` |
| `F5` | `repeat` ↵ `until ;` |
| `F6` | `program ;` |
| `F7` | `else` |
| `F8` | `goto ;` |
| `F9` | `case  of` ↵ `end;` |
| `F10` | `with  do` |

</details>


### ・Compile (C)
コマンドラインコンパイラ `TPC.EXE` を呼び出します。

<img width="640" height="400" alt="image" src="https://github.com/user-attachments/assets/f016b6c0-6c8d-4e7b-a782-b2f9680774a5" />

正しくコンパイルできるとソースファイルと同じフォルダに `*.EXE` ファイルが吐かれます。

正しくコンパイルできなかった場合、そのまま`〔Enter〕`キーを押すとエラーのあるファイルを読み込んでエラー位置へジャンプします。`〔Esc〕`キーを押すと何もせずメニューに戻ります。

### ・Run (R)
コンパイル済の `*.EXE` を実行します。

<img width="640" height="400" alt="image" src="https://github.com/user-attachments/assets/ed352a85-cdf6-4d08-9cf9-8719ebdb7108" />

`Debug=On` の場合、**Turbo Debugger** が EXE を読み込んだ状態で起動します。

※ デバッグ機能を使うにはスタンドアロンデバッガとして Turbo Debugger PC-98 版 (`TD.EXE`) が必要です [^1]。

### ・Debug (B)
**Turbo Debugger** を使用します。 (トグル動作)

<img width="640" height="400" alt="image" src="https://github.com/user-attachments/assets/8f6ce5ff-31f6-4125-a03a-b4aa5ed9f11e" />

| 機能 | Debug Off | Debug On |
|:---:|:---|:---|
| Compile| コンパイラに `/M /L` を渡します | コンパイラに `/M /L /V` を渡します |
| Run| コンパイルした EXE を実行します | コンパイルした EXE を Turbo Debugger でデバッグ実行します |

※ デバッグ機能を使うにはスタンドアロンデバッガとして Turbo Debugger PC-98 版 (`TD.EXE`) が必要です [^1]。

### ・Shell (S)
一時的に MS-DOS シェル（コマンドプロンプト）を起動します。

<img width="640" height="400" alt="image" src="https://github.com/user-attachments/assets/05cc0c21-1bc1-49f7-a5e0-cc69378289dc" />

- `DIR`、`COPY`、`REN`、`GREP` などの外部コマンドを自由に実行できます。
- 作業が終わったら **EXIT** を入力して IDE に戻ることができます（起動前のディレクトリに復帰します）。

### ・Quit (Q)
ミニ IDE を終了します。

### ・compiler Options サブメニュー (O)

Turbo Pascal 3.0 風のコンパイラオプション（compiler Options）サブメニューが開きます。

<img width="640" height="400" alt="image" src="https://github.com/user-attachments/assets/8f0cbea6-c103-475b-9f00-d0be88ed11fd" />

| キー | 項目 | 説明 |
| :--- | :--- | :--- |
| **`P`** | **command line Parameters** | プログラム実行時（`R`）に渡すコマンドライン引数を設定します。<br>`Debug` が `On` の場合は `TD /P <EXE> <引数>`、`Off` の場合は `<EXE> <引数>` として実行されます。 |
| **`T`** | **Target** | ビルドターゲットを選択します (Delphi のみ)。<br>ターゲットとして `DOS Real`、`DPMI16`、`Win16` を選択可能です。
| **`F`** | **Find run-time error** | 実行時エラー発生時に表示されるアドレス（`SEG:OFS` 形式）を入力して、エラー発生箇所を特定します。<br>内部で `TPC /M /L /F<SEG:OFS>` を実行し、ソースが見つかった場合は `Enter` で外部エディタ（または内蔵エディタ）の該当行・桁へジャンプします。 |
| **`Q`** / **`ESC`** | **Quit** | サブメニューを閉じてメインメニューに戻ります。 |

#### Find run-time error の使い方

1. `R` でプログラムを実行し、実行時エラーが出たら表示されたアドレス（例: `Runtime error 200 at 0000:01A3.` の **`0000:01A3`**）を控えます。
2. メインメニューで `O` → `F` を押し、`Error address (SEG:OFS):` に控えたアドレスを入力します。
3. 該当箇所が見つかるとソース行が表示され、`Press <Enter> to Edit, <ESC> to Sub menu` と表示されます。
     - **`Enter`**: エディタを開いて該当の行・桁へジャンプします。
     - **`ESC`**: compiler Options サブメニューに戻ります。

> **補足:**
> - 正確な位置を特定するため、エラーが出たときと同じソース・同じコンパイル条件（`Debug` の `On` / `Off` など）のまま `F` を実行してください。

### ・Hide Menu
メニューを非表示にし、プロンプトだけを表示します。 (トグル動作)

### コマンドラインオプション

`TPI.EXE` の起動時に以下のオプションを指定できます。

```
TPI [/L<ドライブ>] [/A<ディレクトリ>] [/M<メインファイル>] [/W<ワークファイル>] [<ファイル名>]
```
| オプション | 説明 |
|:---|:---|
| `/L<ドライブ>` | Logged drive（カレントドライブ）を指定します。`A:\WORK` のようにパスと同時に指定することも可能です。 |
| `/A<ディレクトリ>` | Active directory（カレントディレクトリ）を指定します。ドライブと同時に指定することも可能です。 |
| `/M<ファイル名>` | Main file（コンパイル対象）を指定します。拡張子省略時は `.PAS`、ディレクトリ省略時は現在の Active directory にあるものとみなします。 |
| `/W<ファイル名>` | Work file（編集対象）を指定します。拡張子・ディレクトリの補完ルールは `/M` と同じです。 |
| `<ファイル名>`（スイッチなし） | Main file と Work file の両方に同じファイルを設定します。 |

#### 使用例

```
TPI FOO
```

カレントディレクトリの `FOO.PAS` を Main file / Work file の両方に設定して起動します。

```
TPI /LB:\WORK /MMAIN.PAS
```

ドライブとディレクトリを `B:\WORK` に変更し、`B:\WORK\MAIN.PAS` を Main file に設定して起動します。

```
TPI /AB:\SRC /WTEST
```

ディレクトリを `B:\SRC` に変更し、`B:\SRC\TEST.PAS` を Work file に設定して起動します。

## 設定

各種設定についてです。直接ソースコードをいじってお好きにカスタマイズしてください。

### 機種の設定

機種は `MACHINE.INC` で設定します。

```pascal
{$DEFINE PC98}
```

デフォルトで PC-98 用となっています。定義を外せば PC/AT 向けにコンパイルできます。

```pascal
{.$DEFINE PC98}
```

### IDE の設定

IDE の設定はプログラムファイル `TPI.PAS` で設定します (Delphi は `DCI.DPR`)。

```pascal
    UseExEditor     := False; (* External Editor *)
    ExEditorName    := 'RED.EXE';
    ExEditorParam   := '-$(LINE) $(FILE)';
    UseDebugger     := False; (* Default Value *)
    HideMenu        := False; (* Default Value *)
```

コンパイル時にエラーがあった際、エディタが対応していればエラー位置へカーソルをジャンプさせる事ができます。外部エディタとしてサンプルで指定されている RED.EXE は `-<行番号>` で行だけ指定可能なので、`-$(LINE)` が渡されています。

---

**See also:**

 - [アンティークソフトウェアとして無償公開されている Turbo Pascal 5.5 を PC-98 で使う (Qiita)](https://qiita.com/ht_deko/items/0bcbf558d5665c340598)
 - [Delphi (1) を Borland Pascal 8.0 for DOS として使う (Qiita)](https://qiita.com/ht_deko/items/0129a322cba35e7ecb29)

[^1]: Turbo Debugger はアンティークソフトウエアとして公開されていません。Turbo Debugger は機種依存するため、PC-98 用が必要です。
[^2]: RED / RED2 はライフボート社の製品です。NEC 版 MS-DOS にはテキストエディタ **SEDIT** が最初から付属していますが、行/桁ジャンプの機能がありません。
[^3]: NEC PC-98 のみ対応。
