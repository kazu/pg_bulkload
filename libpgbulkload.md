# pg_bulkload の部品をバックエンド内で再利用する

`libpgbulkload.so` は、既存の入力・変換・制約・FILTER・ヒープ書き込み・索引処理を PostgreSQL 18 のバックエンドから呼び出せるライブラリである。SQL 関数 `pgbulkload.pg_bulkload(text[])` は `pg_bulkload.so` を経由して同じライブラリを呼ぶ。制御ファイル、CLI の引数、SQL の戻り値、各モードの処理は維持する。フォークのバージョンは 3.1.24。

## 配置とビルド

ソースは親リポジトリの `vendor/pg_bulkload` に一度だけ置く。親の `libpgbulkload/` はそのディレクトリへのリンクである。このフォークでは `lib/` がバックエンド、`include/` がヘッダー、`bin/` が CLI とサーバ停止中のリカバリ、`tests/library/` がライブラリ利用側の試験である。

PostgreSQL とローダのビルド・実行は親の Docker Compose 内で行う。親リポジトリのルートから実行する（Bash、Nushell 共通。外部コマンドは Docker Compose）。

```bash
docker compose -p ppbl-t3 -f bench/compose.yaml build db
docker compose -p ppbl-t3 -f bench/compose.yaml up -d --wait db
```

コンテナ内の `make USE_PGXS=1 install` は SQL モジュール、`libpgbulkload.so`、CLI、拡張の SQL と control、およびヘッダーをインストールする。ヘッダーの場所は `$(pg_config --includedir-server)/extension/libpgbulkload/`。`pgut/` の相対配置も保持する。SQL モジュールは `$ORIGIN` を使って同じディレクトリのライブラリを解決する。利用側は PostgreSQL の server/include ディレクトリ、libpq の include ディレクトリ、上記のヘッダーディレクトリを指定し、`-L` に `pg_config --pkglibdir`、リンクに `-lpgbulkload` を使う。実例は `tests/library/Dockerfile` と `consumer.c`。

既存の 3.1.23 からは `ALTER EXTENSION pg_bulkload UPDATE TO '3.1.24'` で更新できる。SQL 関数の OID・定義と既存データは変更せず、拡張のバージョン情報を更新する。移行 SQL もインストールする。

PG18 用 RPM も `install-library-headers` を使い、公開ヘッダーと依存する `pgut/` ヘッダーを同梱する。`tests/library/RPM.Dockerfile` は比較用イメージに RPM と cpio を加える。`tests/library/rpm-headers.sh` はソースを `/review` にマウントしたそのコンテナ内で実際の RPM を作成・展開し、配布されたヘッダーとライブラリから外部 C 利用側をコンパイルする。Debian の検証用イメージでは、ヘッダーの配置先だけを PGDG RPM のディレクトリへ合わせる。

## 呼び出しの前提

これは PostgreSQL 18 のバックエンド専用 API であり、単独の外部プロセスやワーカースレッドから直接呼び出す API ではない。呼び出す側はビルドした PostgreSQL と一致するヘッダー、稼働中のトランザクション、適切なロック、メモリコンテキストを用意する。構造体と Datum の ABI は PostgreSQL に依存する。

入口は `include/libpgbulkload.h`。既存の `Reader`、`Parser`、`Checker`、`TupleFormer`、`Filter`、`Writer`、`Spooler` とその既存 API は変更しない。`lib/libpgbulkload_exports.txt` に外部公開する関数を列挙し、それ以外のシンボルはライブラリ内部に留める。`ParserInit`、`ParserRead`、`ParserTerm`、`WriterInsert` などは既存構造体の関数ポインターを呼ぶマクロである。

ライブラリ内部の呼び出しは `-Bsymbolic-functions` でローカル定義へ結び付ける。通常の parser callback は読み出しと変換の private inline 関数を使い、公開 API も同じ実装を呼ぶ。利用側からのリンクと既存の関数ポインターによる差し替えは維持する。内部呼び出しを LD_PRELOAD 等で置き換えることは前提にしない。

通常の SQL 呼び出しは `Datum RunBulkLoad(FunctionCallInfo fcinfo)` へ、元の SQL 関数と同じ text[] 引数、8 OUT 列の戻り値情報を渡す。権限、パラメーター検査、エラー行処理と後始末もこの入口に残す。利用側の C 拡張からの実例が `tests/library/consumer.c` の `consume_bulkload` である。

## 部品の API とメモリの持ち主

| 部品 | 関数・入出力 | 所有権と終了 |
|---|---|---|
| 入力バイト列 | `CreateSource(path, desc, async_read)` → `Source *`。`SourceRead(source, buffer, len)` → 読み取りバイト数 | caller が渡したバッファへ読み、`SourceClose` で終了。既存のファイル・標準入力・キュー処理を使う |
| CSV 初期化 | `CreateCSVParser()` → `Parser *`。`ParserParam`、`ParserInit` に設定・Checker・入力パス・TupleDesc 等を渡す | parser とその永続バッファは初期化側のメモリコンテキストに属する |
| CSV 切り出し | `char **ReadCSVFields(Parser *)` → フィールド配列。EOF は NULL。件数は戻った直後の `parser->parsing_field` | 配列と文字列は借用。SQL NULL は配列要素の NULL で表す。文字列は NUL 終端。既存の引用符展開済み `field_buf` を直接返す。次の読み取り・終了後は使えない |
| CSV 変換 | `HeapTuple ConvertCSVFields(Parser *, Checker *)` | 同じ parser の直前のフィールドを文字コード変換・型変換し、FILTER またはタプル生成を行う。配列内のポインターも変換結果で更新される。追加の行コピーを作らない |
| 固定長初期化 | `CreateBinaryParser()`、`ParserParam`、`ParserInit` | 同じ初期化手順。既存の COL、STRIDE、NULLIF、PRESERVE_BLANKS を使う |
| 固定長切り出し | `char *ReadBinaryRecord(Parser *)` → 生レコード。EOF は NULL。`const Field *GetBinaryFields(Parser *, int *count)` → 列情報と件数 | レコードは借用で、次の読み取り・終了まで有効。列のスライスは `record + fields[i].offset` と `fields[i].len`。全レコードや各列を新しくコピーしない。列情報は parser 終了まで有効 |
| 固定長変換 | `HeapTuple ConvertBinaryRecord(Parser *, Checker *, char *record)` | 同じ parser が直前に返したレコードを渡す。変換中は区切りに NUL を一時的に置き、元へ戻す。既存の文字コード・型変換・NULLIF・FILTER・タプル生成を使う |
| 関数・タプル入力 | `CreateFunctionParser()`／`CreateTupleParser()`、`ParserRead(parser, checker)` → `HeapTuple` または EOF の NULL | 既に Datum／HeapTuple を渡す経路であり、文字列に戻したり固定長へ詰め直したりしない。既存の型適合・coercion の処理を使う |
| 型・文字コード | `CheckerConversion(checker, char *)` → 元の文字列または変換済み文字列。`TupleFormerValue(former, str, col)` → Datum。`TupleFormerTuple` → HeapTuple | 変換結果・タプルは呼び出し時のメモリコンテキストに属する。旧実装の変換用バッファとコピーは維持し、切り出しによるコピーは加えない |
| FILTER・制約 | `FilterInit`／`FilterTuple`／`FilterTerm`、`CheckerInit`／`CheckerConstraints`／`CheckerTerm`、`CheckerTuple` | Filter と Checker は caller が保持。戻る HeapTuple は生成または型適合後のタプル。STRICT・デフォルト引数・副作用とエラーの意味を変更しない |
| 行処理とエラー行 | `ReaderCreate`／`ReaderParam`／`ReaderInit`／`ReaderNext`／`ReaderClose` | Reader が parser と Checker の後始末をまとめる。`ReaderNext` が解析エラー捕捉・BADFILE・件数制限を行う。`ReaderInit` だけでは parser と Checker の初期化は完了しない |
| ヒープ・TOAST | `WriterCreate`／`WriterParam`／`WriterInit`／`WriterInsert`／`WriterClose` | Writer が Relation、TupleDesc、writer 用コンテキストを保持する。DIRECT のページ組み立て・ファイル書き込み・TOAST、BUFFERED・BINARY・既存 MULTI_PROCESS を維持する |
| 索引 | `SpoolerOpen`、`SpoolerInsert(spooler, tuple)`、`SpoolerClose` | Spooler は caller が保持。式・部分索引の評価、エントリ生成、ソート、構築、既存索引マージ、重複処理を既存の同一経路で行う |
| 確定・異常時終了 | `WriterClose(writer, onError)` → `WriterResult`、`ReaderClose(reader, onError)` → 解析エラー数 | Writer 内の既存の flush・索引確定・loadstatus 処理を使う。SQL のトランザクション COMMIT 自体は PostgreSQL が行う |
| サーバ停止中の復旧 | CLI の `pg_bulkload -r`、`bin/recovery.c` の `LoaderRecoveryMain` | 元のフロントエンド処理を保持する。停止中はバックエンドの関数・メモリコンテキストが存在しないため、バックエンド専用 .so に移さない。loadstatus の構造は `pg_loadstatus.h` を共有する |

CSV と固定長の分離 API は、対応する factory で作成して初期化した parser だけに使用する。読み取りを挟まず、そのレコードを一度だけ変換する。自分で型変換する場合は借用したフィールドをその場で使い、`Convert*` を呼ぶ必要はない。`GetBinaryFields` の `offset`・`len` が入力上の列境界であり、`in` は変換時の作業用ポインターである。

`ConvertCSVFields` は配列内のポインターを書き換えるため、生の値は変換前に消費する。変換後のポインターは行処理コンテキストのリセットでも無効になる。型変換で作られた Datum と HeapTuple も、所属する行処理コンテキストをリセットした後は使わない。

下位の API を組み合わせるときの初期化・終了順と PG_TRY の配置は `RunBulkLoad` が実例となる。WriterInit → CheckerInit → ParserInit の順に初期化し、行処理用コンテキストを元のループと同じ位置でリセットする。下位 API を直接呼ぶ場合、ReaderNext に置かれているエラー行捕捉と BADFILE 出力は自動では行われない。

## エラーと並列化の依存

エラーの伝達は既存の `ereport(ERROR)`／`elog(ERROR)` と PG_TRY／PG_CATCH に従い、errno 型の戻り値へ変更しない。EOF とエラーは別である。C の呼び出し元は PostgreSQL のエラー処理とメモリコンテキストに従って後始末する。将来 Rust から呼ぶ場合は、PostgreSQL の longjmp が Rust のスタックを横切らない C 側の捕捉境界が必要である。このタスクでは Rust 用の境界や別のエラー形式は導入しない。

| 部品 | 主な依存 | スレッドセーフか |
|---|---|---|
| Source／CSV／固定長の切り出し | palloc・repalloc、elog、バックエンドの割り込み・COPY・キュー。Source の非同期 I/O は既存の実装のみ | API 全体は不可。非同期 I/O があることを parser のスレッド安全性とは扱わない |
| 型・文字コード | palloc、fmgr、型カタログ、エンコーディング設定 | 不可 |
| 関数・タプル入力、FILTER・制約 | fmgr、Executor、スナップショット、relcache、セッション状態、SQL の副作用 | 不可。関数の属性だけで安全とは判断しない |
| ヒープ・TOAST・各 Writer | Relation／relcache、トランザクション、バッファ、WAL、smgr、palloc・elog、TOAST のバックエンド処理 | 不可。DIRECT の一部が通常のファイル I/O でも API 全体はバックエンド依存 |
| Spooler／索引 | Executor、tuplesort、relcache、smgr_bulk、WAL、スナップショット、重複行の可視性・削除 | 不可 |
| 確定・loadstatus | トランザクション、ファイル・fsync、バックエンドのエラー処理と静的状態 | 不可 |
| CLI リカバリ | フロントエンドの pgut、停止中の PGDATA、loadstatus、ファイル I/O | バックエンドの API とは別。既存のプロセス単位の処理であり、スレッド安全な API とはしていない |

共有ライブラリ化は並列化ではない。後続の T4 はこの依存を使って方式を決める。既知の索引・復旧の問題をここで別のアルゴリズムへ変更しない。実際の回帰・整合性・性能の結果は親の `notes/T3.md` に記録する。

## 元ローダとの比較用イメージ

`tests/library/Dockerfile` は、保存した未変更イメージ `ppbl-t3-baseline:debug` に元モジュールと候補を別ファイルで置く。`pg_bulkload` と `pg_bulkload_t3` はテスト用アダプターで、同じ定義の SQL 関数が参照するモジュールを選択してから、それぞれの CLI を実行する。両者に同じ選択処理を入れる。各操作を順番に実行する検証器専用で、同じ DB で両者を同時に実行しない。復旧・help・version は SQL を実行せず CLI へ渡す。

通常の配布・利用ではこのアダプターを使わない。T1 全条件の前後比較は通常の CLI を使う。CPU 数別の同一 DB 比較では `PARITY_PREPARE_LOADER=/opt/libpgbulkload/tests/library/prepare-loader.sh` を指定する。版の選択を計測前に行い、`PPBL_LIBRARY_PREPARED=1` により計測中は CLI へ直接進む。候補の整合性失敗を基準側の許容リストで成功にしない。

比較用イメージを作る（親ルート、Bash。外部コマンドは Docker）。

```bash
file=vendor/pg_bulkload/tests/library/Dockerfile
docker build -t ppbl-t3-combined:0 -f "$file" .
```

Nushell:

```nu
let file = 'vendor/pg_bulkload/tests/library/Dockerfile'
docker build -t ppbl-t3-combined:0 -f $file .
```

元の著作権表示と COPYRIGHT の三条項 BSD ライセンスを保持する。
