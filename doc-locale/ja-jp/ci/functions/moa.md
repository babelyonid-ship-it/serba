---
stage: Verify
group: Runner
info: To determine the technical writer assigned to the Stage/Group associated with this page, see <https://handbook.gitlab.com/handbook/marketing/product-and-technical-marketing/technical-writing/#assignments>
title: Moa式言語
---

Moaは、ジョブ実行中に動的に値を構築するための式言語です。式は`${{ }}`区切り文字で囲み、GitLab Functionおよびジョブのインプットで使用します。

Moaは、文字列操作、算術演算、比較、論理演算、プロパティへのアクセス、関数呼び出しをサポートしています。

## CI/CD式との違い {#differences-from-cicd-expressions}

GitLabには、パイプラインライフサイクルのさまざまなステージで、それぞれ異なる目的に使用される3つの式構文があります。

- [ルール](../yaml/_index.md#rules)では、`rules:`キーワード内で独自の式構文を使用して、ジョブを含めるかどうかを制御します。これらの式はパイプラインの作成時に評価され、CI/CD変数に対する比較やパターンマッチングをサポートしますが、算術演算を実行したり、実行時の状態にアクセスしたりすることはできません。
- CI/CD式は`$[[ ]]`構文を使用し、ジョブが実行される前のパイプライン作成時に評価されます。これらの式は、[CI/CDインプット](../inputs/_index.md)、[マトリックス値](../yaml/matrix_expressions.md)、[コンポーネントのインプット](../components/_index.md)の値を置換します。算術演算、比較、論理演算を実行することはできず、実行時の状態にもアクセスできません。詳細については、[CI/CD式](../yaml/expressions.md)を参照してください。
- Moaでは`${{ }}`構文を使用し、ジョブの実行中にRunnerによって評価されます。Moaは、演算子、データ構造、関数呼び出しを備えた完全な式言語です。

3つの構文はすべて、同じパイプライン内で共存できます。GitLab Functionを含むCI/CDコンポーネントでは、これら3つのすべてを使用する場合があります:

```yaml
spec:
  inputs:
    echo_version:
      type: string
---

hi-job:
  # rules expression - evaluated when the pipeline is created
  rules:
    - if: $CI_COMMIT_BRANCH == "main"
  run:
    - name: say_hi
      # $[[ ]] - resolved when the pipeline is created
      step: registry.gitlab.com/gitlab-org/ci-cd/runner-tools/gitlab-functions-examples/echo@$[[ inputs.echo_version ]]
      inputs:
        # ${{ }} - resolved when the job runs
        message: "Hello, ${{ vars.CI_PROJECT_NAME }}"
```

Moaが独立した言語として存在するのは、GitLab Functionでは、パイプラインの作成時には使用できない次の機能が必要になるためです:

- ランタイム評価: Functionの実行が完了するまで、ステップアウトプットは存在しません。`${{ steps.build.outputs.image_ref }}`のような式は、実行時にのみ評価できます。
- 型付きの値: Moaはネイティブ型（数値、ブール値、配列、オブジェクト）を維持し、文字列に変換することなくFunction間で受け渡します。
- 演算子とロジック: GitLab Functionでは、変数やアウトプットからステップのインプットを構築するために、算術演算（`major_version + 1`）、比較（`vulnerabilities == 0`）、短絡論理演算（`inputs.tag || "latest"`）を必要とします。
- 機密性の高い値の追跡: Moaでは、演算を通じて機密性の高い値が引き継がれます。機密性の高い値を文字列に連結したり、関数呼び出しに渡したりした場合、その結果も機密として扱われます。これにより、ログやアウトプットにシークレットが誤って開示されるのを防ぎます。

## コンテキスト参照 {#context-reference}

式で使用できる値は、その式が使用される場所によって異なります。

| コンテキスト       | 利用可能                                                                                             | タイプ   | 評価時点                        | 説明                                                                                                                             |
|---------------|----------------------------------------------------------------------------------------------------------|--------|----------------------------------|-----------------------------------------------------------------------------------------------------------------------------------------|
| `job.inputs`  | ジョブ設定: `script`、`before_script`、`after_script`、`artifacts`、`cache`、`image`、`services`  | オブジェクト | Runnerがジョブを受け取ったとき | ジョブに定義されたインプット値。個々の変数には`job.inputs.<name>`でアクセスします。                                                 |
| `env`         | GitLab Function                                                                                         | オブジェクト | Functionの実行前         | Functionで使用できる環境変数。`env.<name>`を使用して個々の変数にアクセスします。                                         |
| `inputs`      | GitLab Function                                                                                         | オブジェクト | Functionの実行前         | Functionに渡されるインプット値。個々のインプットには`inputs.<name>`でアクセスします。                                                     |
| `vars`        | GitLab Function                                                                                         | オブジェクト | Functionの実行前         | CIジョブから渡されるジョブ変数。個々の変数には`vars.<name>`でアクセスします。                                                   |
| `steps`       | GitLab Function                                                                                         | オブジェクト | Functionの実行前         | 現在のFunctionで以前に実行されたステップの結果。ステップのアウトプットには`steps.<step_name>.outputs.<output_name>`でアクセスします。 |
| `export_file` | GitLab Function                                                                                         | 文字列 | Functionの実行前         | Functionが後続のステップにエクスポートする環境変数を書き込むファイルのパス。                                      |
| `output_file` | GitLab Function                                                                                         | 文字列 | Functionの実行前         | Functionがアウトプット値を書き込むファイルのパス。                                                                           |
| `func_dir`    | GitLab Function                                                                                         | 文字列 | Functionの実行前         | Functionの定義ファイルを含むディレクトリのパス。Functionにバンドルされたファイルを参照するために使用します。                      |
| `work_dir`    | GitLab Function                                                                                         | 文字列 | Functionの実行前         | 現在の実行で使用する作業ディレクトリのパス。                                                                                |

## テンプレート構文 {#template-syntax}

### 補間 {#interpolation}

式を`${{ }}`で囲むと評価されます:

```yaml
script:
  - echo "Hello, ${{ job.inputs.name }}"
```

式の前後にテキストがある場合、結果は常に文字列に変換されます。複数の式が単一の値に表示されることがあります:

```yaml
script:
  - echo "${{ job.inputs.greeting }}, ${{ job.inputs.name }}!"
```

### ネイティブ型のパススルー {#native-type-passthrough}

`${{ expression }}`が前後にテキストのない値全体である場合、式はネイティブ型のまま値を返します。ネイティブ型の式を使用して、数値、ブール値、配列、オブジェクトなどの文字列以外の値を、文字列に変換せずにステップ間で渡します。

```yaml
inputs:
  count: ${{ steps.previous.outputs.total }}
```

この例では、`total`が数値の場合、`count`は文字列表現ではなく数値を受け取ります。

### Moa式をエスケープする {#escape-moa-expressions}

補間を発生させずにリテラルの`${{`をテキストに含めるには、バックスラッシュでエスケープします:

```yaml
script:
  - echo "Use \${{ to start an expression"
```

このコマンドは、評価を行わずに`Use ${{ to start an expression`というテキストを出力します。

## リテラル {#literals}

### Null {#null}

キーワード`null`は値が存在しないことを表します。

```yaml
${{ null }}
```

### ブール値 {#booleans}

キーワード`true`と`false`はブール値を表します。

```yaml
${{ true }}
${{ false }}
```

### 数値 {#numbers}

数値は、53ビットの精度を持つIEEE 754倍精度浮動小数点値です。2^53（約9千兆）を超える整数は正確に表現できません。整数、小数、指数表記がサポートされています。

```yaml
${{ 42 }}
${{ 3.14 }}
${{ 1.5e3 }}
${{ 2E-4 }}
```

### 文字列 {#strings}

文字列は、二重引用符または一重引用符で囲みます。この2種類の引用符では、エスケープシーケンスとテンプレート式の処理方法が異なります。

二重引用符で囲まれた文字列では、テンプレート式とすべてのエスケープシーケンスがサポートされます:

| シーケンス  | 意味                                 |
|-----------|-----------------------------------------|
| `\\`      | バックスラッシュ                               |
| `\"`      | 二重引用符                            |
| `\n`      | 改行                                 |
| `\r`      | キャリッジリターン                         |
| `\t`      | タブ                                     |
| `\a`      | アラート（ベル）                            |
| `\b`      | バックスペース                               |
| `\f`      | フォームフィード                               |
| `\v`      | 垂直タブ                            |
| `\/`      | スラッシュ                           |
| `\uXXXX`  | Unicodeコードポイント                      |
| `\${{`    | リテラルの`${{`（補間を防止）  |

二重引用符で囲まれた文字列内のテンプレート式（`${{ }}`）は評価され、その結果が文字列に補間されます。

一重引用符で囲まれた文字列は、解釈が最小限に抑えられるraw文字列リテラルです。一重引用符で囲まれた文字列内のテンプレート式は評価されません。サポートされるエスケープシーケンスは、次の2つのみです:

| シーケンス | 意味      |
|----------|--------------|
| `\\`     | バックスラッシュ    |
| `\'`     | 一重引用符 |

```yaml
${{ "Hello\nWorld" }}
${{ 'It\'s a string' }}
${{ 'Literal ${{ not evaluated }}' }}
```

## 識別子 {#identifiers}

識別子は、式のコンテキストから値を参照します。識別子は英字またはアンダースコアで始まり、英字、数字、アンダースコアを含めることができます。識別子では大文字と小文字が区別されます: `foo`、`Foo`、`FOO`は、3つの異なる識別子です。

```yaml
${{ env }}
${{ my_variable }}
```

識別子は、利用可能なコンテキストに基づいて解決されます。各コンテキストで利用可能な値については、[コンテキスト参照](#context-reference)を参照してください。

識別子がコンテキストオブジェクトを参照している場合は、オブジェクト全体が返されます。たとえば、`${{ vars }}`はすべてのジョブ変数をオブジェクトとして返します。

## 演算子 {#operators}

### 算術演算子 {#arithmetic-operators}

算術演算子は数値に対して機能します。`+`演算子は文字列の連結にも使用できます。演算子は暗黙的な型変換を行わないため、`"hello" + 42`はエラーになります。

| Operator | 説明                 | 例             | 結果     |
|----------|-----------------------------|---------------------|------------|
| `+`      | 加算                    | `${{ 2 + 3 }}`      | `5`        |
| `+`      | 連結               | `${{ "a" + "b" }}`  | `"ab"`     |
| `-`      | 減算                 | `${{ 10 - 4 }}`     | `6`        |
| `*`      | 乗算              | `${{ 3 * 4 }}`      | `12`       |
| `/`      | 除算                    | `${{ 10 / 3 }}`     | `3.333...` |
| `%`      | 剰余（切り捨て除算） | `${{ 10 % 3 }}`     | `1`        |

ゼロによる除算はエラーになります。

### 比較演算子 {#comparison-operators}

比較演算子はブール値を返します。

| Operator | 説明           | 例            | 結果  |
|----------|-----------------------|--------------------|---------|
| `==`     | 等しい                 | `${{ 1 == 1 }}`    | `true`  |
| `!=`     | 等しくない             | `${{ 1 != 2 }}`    | `true`  |
| `<`      | より小さい             | `${{ 1 < 2 }}`     | `true`  |
| `<=`     | 以下    | `${{ 2 <= 2 }}`    | `true`  |
| `>`      | より大きい          | `${{ 3 > 2 }}`     | `true`  |
| `>=`     | 以上 | `${{ 3 >= 3 }}`    | `true`  |

異なる型の値は型に基づいて比較されるため、`1 == "1"`は`false`と評価されます。同じ型の値には、次の比較ルールが適用されます:

- 数値: 数値として比較します。
- 文字列: 辞書順（UTF-8バイト順）で比較します。
- ブール値: `false`は`true`より小さい値として扱われます。
- 配列: 要素ごとに比較します。
- オブジェクト: 長さ、キー、値の順に比較します。キーの順序は関係ありません。
- null: `null`は`null`と等しくなります。

### 論理演算子 {#logical-operators}

論理演算子は短絡評価を使用し、必ずしもブール値ではなく、いずれかのオペランドを返します。この動作は、JavaScriptの`&&`演算子および`||`演算子に似ています。

| Operator   | 説明 | 動作                                                                                      |
|------------|-------------|-----------------------------------------------------------------------------------------------|
| `\|\|`     | 論理OR  | 左オペランドが真とみなされる場合は左オペランドを返します。それ以外の場合は右オペランドを評価して返します。  |
| `&&`       | 論理AND | 左オペランドが偽とみなされる場合は左オペランドを返します。それ以外の場合は右オペランドを評価して返します。   |
| `!`        | 論理NOT | オペランドが偽とみなされる場合は`true`、真とみなされる場合は`false`を返します。                                    |

`||`演算子は、デフォルト値を指定するために使用します:

```yaml
${{ inputs.name || "default" }}
```

`inputs.name`が空でない文字列の場合、その値がそのまま返されます。空またはnullの場合、`"default"`が返されます。

### 単項演算子 {#unary-operators}

| Operator | 説明    | 例          | 結果  |
|----------|----------------|------------------|---------|
| `+`      | 単項プラス     | `${{ +5 }}`      | `5`     |
| `-`      | 単項マイナス | `${{ -5 }}`      | `-5`    |
| `!`      | 論理NOT    | `${{ !true }}`   | `false` |

### 演算子の優先順位 {#operator-precedence}

以下に、優先順位の高い順に演算子を示します。同じ行にある演算子の優先順位は同じです。すべての二項演算子は左結合です。

| 優先順位  | 演算子                        |
|-------------|----------------------------------|
| 7（最高） | `.`、`[]`、`()`                  |
| 6           | `+`、`-`、`!`                    |
| 5           | `*`、`/`、`%`                    |
| 4           | `+`、`-`                         |
| 3           | `==`、`!=`、`<`、`<=`、`>`、`>=` |
| 2           | `&&`                             |
| 1（最低）  | `\|\|`                           |

優先順位をオーバーライドするには括弧を使用します:

```yaml
${{ (1 + 2) * 3 }}
```

## データ構造 {#data-structures}

### 配列 {#arrays}

角括弧表記を使用して配列を作成します。要素には任意の型を使用でき、異なる型を混在させることもできます。最後の要素の後にもカンマを付けることができます。

```yaml
${{ [1, 2, 3] }}
${{ ["a", 1, true, null] }}
${{ [] }}
```

### オブジェクト {#objects}

波括弧表記を使用してオブジェクトを作成します。キーは文字列として評価される必要があります。値には任意の型を使用できます。末尾のカンマは許可されています。

```yaml
${{ {name: "runner", version: 1} }}
${{ {"string-key": true} }}
${{ {} }}
```

オブジェクトのキーとして使用される引用符で囲まれていない識別子は、変数参照ではなく文字列リテラルとして扱われます。変数をキーとして使用するには、括弧で囲みます:

```yaml
${{ {name: "Alice"} }}           # "name" is the string "name", not a variable reference
${{ {(obj.prop): "value"} }}     # key is the value of obj.prop, which must be a string
```

## プロパティへのアクセス {#property-access}

### ドット表記 {#dot-notation}

ドット表記を使用してオブジェクトのプロパティにアクセスします:

```yaml
${{ env.HOME }}
${{ steps.build.outputs.artifact_path }}
```

### 角括弧表記 {#bracket-notation}

インデックスを使用して配列の要素にアクセスするか、文字列キーを使用してオブジェクトのプロパティにアクセスします:

```yaml
${{ my_array[0] }}
${{ my_object["property-name"] }}
```

プロパティ名にハイフンなどの特殊文字が含まれている場合は、角括弧表記を使用する必要があります。

### チェーン {#chaining}

プロパティへのアクセスと関数呼び出しを連結できます:

```yaml
${{ steps.build.outputs.items[0] }}
```

## 関数呼び出し {#function-calls}

括弧を使用して、名前で関数を呼び出します:

```yaml
${{ str(42) }}
${{ num("3.14") }}
```

## 真偽値 {#truthiness}

論理演算子と`!`演算子では、次のルールに従って真偽が評価されます:

| タイプ    | 真の場合             | 偽の場合        |
|---------|-------------------------|-------------------|
| ブール値 | `true`                  | `false`           |
| 文字列  | 長さが`0`より大きい | 空の文字列`""` |
| 数値  | `0`ではない                 | `0`               |
| 配列   | 長さが`0`より大きい | 空の配列`[]`  |
| オブジェクト  | 長さが`0`より大きい | 空のオブジェクト`{}` |
| Null    | なし                   | 常時            |

## 組み込み関数 {#built-in-functions}

### `str(value)` {#strvalue}

任意の値を、その文字列表現に変換します。

```yaml
${{ str(42) }}       # "42"
${{ str(true) }}     # "true"
${{ str(null) }}     # "<null>"
```

### `num(value)` {#numvalue}

文字列を数値に変換します。文字列は、有効な数値表現である必要があります。

```yaml
${{ num("42") }}     # 42
${{ num("3.14") }}   # 3.14
```

### `bool(value)` {#boolvalue}

任意の値を、その[真偽の評価](#truthiness)に基づいてブール値に変換します。

```yaml
${{ bool("hello") }}  # true
${{ bool("") }}       # false
${{ bool(0) }}        # false
${{ bool(1) }}        # true
```

## 予約語 {#reserved-words}

以下の単語は予約されており、識別子として使用することはできません。これらは、将来的な言語機能のために予約されています。

`array`、`as`、`break`、`case`、`const`、`continue`、`default`、`else`、`fallthrough`、`float`、`for`、`func`、`function`、`goto`、`if`、`import`、`in`、`int`、`let`、`loop`、`map`、`namespace`、`number`、`object`、`package`、`range`、`return`、`string`、`struct`、`switch`、`type`、`var`、`void`、`while`

キーワード`null`、`true`、`false`も、リテラル値として予約されています。

## 例 {#examples}

### 戦略を選択してデプロイする {#deploy-with-strategy-selection}

```yaml
deploy job:
  when: manual
  inputs:
    environment:
      default: staging
      options: [staging, production]
      description: Target deployment environment
    strategy:
      default: rolling
      options: [rolling, blue-green, canary]
      description: Deployment strategy
    replicas:
      type: number
      default: 3
      description: Number of replicas to deploy
  image: ${{ job.inputs.environment == "production" && "deploy-tools:stable" || "deploy-tools:latest" }}
  script:
    - 'echo "Deploying to ${{ job.inputs.environment }} using ${{ job.inputs.strategy }}"'
    - deploy
        --env ${{ job.inputs.environment }}
        --strategy ${{ job.inputs.strategy }}
        --replicas ${{ str(job.inputs.replicas) }}
```

### ブール型のジョブインプットに基づく条件付きフラグ {#conditional-flags-from-boolean-job-inputs}

```yaml
test_job:
  inputs:
    coverage:
      type: boolean
      default: false
    verbose:
      type: boolean
      default: false
  script:
    - pytest ${{ job.inputs.verbose && "-v" || "" }} ${{ job.inputs.coverage && "--cov=src" || "" }}
```

### ジョブ変数からイメージ参照を構築する {#building-an-image-reference-from-job-variables}

```yaml
build_job:
  run:
    - name: build
      func: ./docker-build
      inputs:
        image: ${{ vars.CI_REGISTRY + "/" + vars.CI_PROJECT_PATH + ":" + vars.CI_PIPELINE_IID }}
```

### 継続ゲート {#continue-gate}

```yaml
security_scan_job:
  run:
    - name: scan
      func: ./security-scan
    - name: gate
      func: ./quality-gate
      inputs:
        should_proceed: ${{ steps.scan.outputs.critical == 0 && steps.scan.outputs.high < 5 }}
```

### バージョン管理 {#version-management}

```yaml
increment_version_job:
  run:
    - name: current
      func: ./find-version
    - name: bump
      func: ./bump-version
      inputs:
        new_version: ${{ str(steps.current.outputs.major + 1) + ".0.0" }}
```

### 環境固有の設定 {#environment-specific-configuration}

```yaml
deploy_job:
  run:
    - name: deploy
      func: ./deploy
      inputs:
        registry: ${{ (vars.CI_COMMIT_REF_NAME == "main" && "prod.registry.com") || "staging.registry.com" }}
        replicas: ${{ (vars.CI_COMMIT_REF_NAME == "main" && 5) || 2 }}
```

### A/Bテストを設定する {#configure-ab-testing}

```yaml
configure_job:
  run:
    - name: configure_ab
      func: ./traffic-split
      inputs:
        variants: |
          ${{ [
            {name: "control", use_new_feature: false, weight: 90},
            {name: "experiment", use_new_feature: true, weight: 10}
          ] }}
```
