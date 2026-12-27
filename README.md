# Turbo Pascal 5.5 mini IDE for NEC PC-98 Series
Embarcadero からアンティークソフトウェアとして無償公開されている **Turbo Pascal 5.5** に含まれるコマンドラインコンパイラを、NEC PC-98 シリーズで使う際に便利になる、MS-DOS 用のミニ IDE です。

 - [Antique Software: Turbo Pascal v5.5 (Embarcadero)](http://altd.embarcadero.com/download/museum/tp55.zip)

## インストール

Turbo Pascal 5.5 のコマンドラインコンパイラ `TPC.EXE` を使い、次のようにしてミニ IDE をビルドしてください。

```
TPC /M /L TPI.PAS
```

## 使い方

`TPI.EXE` を実行してください。ミニ IDE は Turbo Pascal 3.x ライクな操作となっています。

<img width="640" height="400" alt="image" src="https://github.com/user-attachments/assets/243afb4d-c332-42d5-8a03-5081ef212ec3" />

<img width="640" height="400" alt="image" src="https://github.com/user-attachments/assets/39a75655-5bcf-4c37-b7eb-b2fc154616cb" />


### ・Logged drive:
カレントドライブ。
`A:\WORK` のようにパスと同時に指定可能です。

### ・Active directory:
カレントディレクトリ。
`A:\WORK` のようにドライブと同時に指定可能です。

### ・Work file:
編集/コンパイル対象のファイル。
ファイル名だけを指定するとカレントディレクトリのファイルとみなします。拡張子を指定しなかった場合には `*.pas` であるとみなします。

### ・Main file:
コンパイル対象のファイル。メインファイルが指定されている場合、ワークファイルが何であれメインファイルをコンパイルします。
ファイル名だけを指定するとカレントディレクトリのファイルとみなします。拡張子を指定しなかった場合には `*.pas` であるとみなします。

### ・Edit
エディタを起動します。外部エディタはデフォルトで **RED / RED2** (RED.EXE) が指定されています。

<img width="640" height="400" alt="image" src="https://github.com/user-attachments/assets/a027683d-a053-4c54-bfdd-023a3edb0cf2" />

RED.EXE がインストールされていないか、パスに含まれていない場合にはビルトインエディタが起動します。

<img width="640" height="400" alt="image" src="https://github.com/user-attachments/assets/f5131ebe-5b51-443f-90f0-01d82207a9c2" />

操作は Turbo Pascal 3.0 準拠で、終了は〔Ctrl〕+〔K〕〔D〕です。カーソルキーを移動に使いたいのであれば、`KEY.EXE` で設定する必要があります。

<img width="640" height="400" alt="image" src="https://github.com/user-attachments/assets/2df26e6b-b512-4381-8dc2-15c226d9af11" />

### ・Compile
コマンドラインコンパイラ `TPC.EXE` を呼び出します。

<img width="640" height="400" alt="image" src="https://github.com/user-attachments/assets/f016b6c0-6c8d-4e7b-a782-b2f9680774a5" />

正しくコンパイルできるとソースファイルと同じフォルダに `*.EXE` ファイルが吐かれます。

正しくコンパイルできなかった場合、そのまま`〔Enter〕`キーを押すとエラーのあるファイルを読み込んでエラー位置へジャンプします。`〔Esc〕`キーを押すと何もせずメニューに戻ります。

### ・Run
コンパイル済の `*.EXE` を実行します。

<img width="640" height="400" alt="image" src="https://github.com/user-attachments/assets/ed352a85-cdf6-4d08-9cf9-8719ebdb7108" />

`Debug=On` の場合、**Turbo Debugger** が EXE を読み込んだ状態で起動します。

※ デバッグ機能を使うにはスタンドアロンデバッガとして Turbo Debugger PC-98 版 (`TD.EXE`) が必要です。

### ・More
Dir や Type 呼び出し時の `MORE` コマンド使用を切り替えます。 (トグル動作)

`MORE` の操作は次の通りです。

| キー | 説明 |
|:---:|:---|
| 〔Enter〕| 次の行を表示します。 |
| 〔Space〕| 次ページを表示します。 |
| 〔Q〕| 終了します。 |

※ `MORE` コマンドを使うには `MORE.EXE` にパスが通っている必要があります。

### ・Debug
**Turbo Debugger** を使用します。 (トグル動作)

<img width="640" height="400" alt="image" src="https://github.com/user-attachments/assets/8f6ce5ff-31f6-4125-a03a-b4aa5ed9f11e" />

| 機能 | Debug Off | Debug On |
|:---:|:---|:---|
| Compile| コンパイラに `/M /L` を渡します | コンパイラに `/M /L /V` を渡します |
| Run| コンパイルした EXE を実行します | コンパイルした EXE を Turbo Debugger でデバッグ実行します |

※ デバッグ機能を使うにはスタンドアロンデバッガとして Turbo Debugger PC-98 版 (`TD.EXE`) が必要です。

### ・Dir
`COMMAND.COM` の `DIR` をカレントディレクトリ (Active Directory) で実行します。`Dir mask:` に何も入力しないと全ファイルをリストアップします。`Dir mask:` には `*.pas` のようにワイルドカードを指定可能です。

### ・Type
ファイルの内容を表示します。元々は内蔵エディタが実装されていない時に外部エディタが存在しない時のための機能でした。

### ・Quit
ミニ IDE を終了します。

### ・Hide Menu
メニューを非表示にし、プロンプトだけを表示します。 (トグル動作)

## 設定

各種設定についてです。直接ソースコードをいじってお好きにカスタマイズしてください。

### Debug と More

Debug と More の初期状態は `TPI.PAS` で設定します。

```pascal
  UseMoreCmd  := False;
  UseDebugger := False;
```

### 外部エディタ
外部エディタは `IDEMAIN.PAS` で設定します。

```pascal
const
  EDITOR_NAME      = 'RED.EXE';          (* お使いのエディタに合わせて変更 *)
  EDITOR_ERRPARAM  = '-$(LINE) $(FILE)'; (* エラー発生時のパラメータ       *)
                                         (* $(FILE)  : 編集ファイル        *)
                                         (* $(LINE)  : エラー行            *)
                                         (* $(COLUMN): エラー桁            *)
```

コンパイル時にエラーがあった際、エディタが対応していればエラー位置へカーソルをジャンプさせる事ができます。外部エディタとしてデフォルトで指定されている RED.EXE は `-<行番号>` で行だけ指定可能なので、`-$(LINE)` が渡されています。

---

**See also:**

 - [アンティークソフトウェアとして無償公開されている Turbo Pascal 5.5 を PC-98 で使う (Qiita)](https://qiita.com/ht_deko/items/0bcbf558d5665c340598)
