---
stage: Verify
group: CI Functions Platform
info: To determine the technical writer assigned to the Stage/Group associated with this page, see <https://handbook.gitlab.com/handbook/marketing/product-and-technical-marketing/technical-writing/#assignments>
title: GitLab Functionを作成する
---

{{< details >}}

- プラン: Free、Premium、Ultimate
- 提供形態: GitLab.com、GitLab Self-Managed、GitLab Dedicated
- ステータス: 実験的機能

{{< /details >}}

GitLab Functionは、Functionのインターフェースと実装を定義する`func.yml`ファイルを含むディレクトリです。Functionはローカルで実行することも、OCIレジストリに公開してジョブやプロジェクト間で再利用することもできます。

CI/CDジョブでFunctionを使用する方法については、[GitLab Function](_index.md)を参照してください。Functionの例については、[GitLab Functionの例](examples.md)を参照してください。

## Functionの構造 {#function-structure}

Functionは、少なくとも`func.yml`ファイルと、実装に必要なすべての補助ファイルを含むディレクトリです:

```plaintext
my-function/
├── func.yml
└── my-script.sh
```

`func.yml`ファイルには、`---`で区切られた2つのYAMLドキュメントが含まれています。Functionのインプットとアウトプットを定義する仕様と、Functionが行うことを記述する定義です。

```yaml
# Document 1: spec
spec:
  inputs:
    message:
      type: string
  outputs:
    result:
      type: string
---
# Document 2: definition
exec:
  command: ["${{ func_dir }}/my-script.sh", "${{ inputs.message }}"]
```

## 仕様: インプットとアウトプットを宣言する {#spec-declare-inputs-and-outputs}

仕様には、Functionのインターフェースを記述します。

### インプット {#inputs}

各インプットには`type`が必要です。`default`値があるインプットはオプションです。デフォルト値がないインプットは、呼び出し元で指定する必要があります。

インプット名には英数字とアンダースコアを使用する必要があり、数字で始めることはできません。

インプットは、次のいずれかの型である必要があります:

| タイプ      | 例                 | 説明             |
|:----------|:------------------------|:------------------------|
| `array`   | `["a","b"]`             | 型付けされていないアイテムのリスト |
| `boolean` | `true`                  | 真偽値           |
| `number`  | `56.77`                 | 64ビット浮動小数点数            |
| `string`  | `"brown cow"`           | テキスト                    |
| `struct`  | `{"k1":"v1","k2":"v2"}` | 構造化されたコンテンツ      |

例: 

```yaml
spec:
  inputs:
    # Required string input
    message:
      type: string

    # Optional input with a default
    count:
      type: number
      default: 1

    # Struct input for passing structured data
    config:
      type: struct
      default: {}
```

### アウトプット {#outputs}

アウトプットでは、Functionが後続のステップに返す値を定義します。各アウトプットには`type`が必要です。`default`値があるアウトプットはオプションです。Functionがアウトプット値を書き込まない場合、デフォルト値が使用されます。

アウトプットでは、インプットと同じ型と命名規則を使用します。

例: 

```yaml
spec:
  outputs:
    # Required string output
    artifact_path:
      type: string

    # Optional output with a default
    compressed:
      type: boolean
      default: false
```

実行時に、Functionは`${{ output_file }}`で指定されたパスにアウトプット値を書き込みます。各行は、`name`および`value`フィールドを持つJSONオブジェクトである必要があります:

```shell
echo '{"name":"artifact_path","value":"/dist/app.tar.gz"}' >> "${{ output_file }}"
echo '{"name":"compressed","value":true}' >> "${{ output_file }}"
```

### アウトプットを委譲する {#delegate-outputs}

Functionに複数のステップがあり、Functionのアウトプットを特定の1つのステップから取得したい場合は、仕様で`outputs: delegate`を、定義で`delegate: <step_name>`を使用します:

```yaml
spec:
  outputs: delegate
---
run:
  - name: build
    func: ./build
  - name: package
    func: ./package
delegate: package  # use the package step outputs as this function outputs
```

## 定義: Functionを実装する {#definition-implement-the-function}

`func.yml`の2つ目のドキュメントには、実装を記述します。Functionを実装する方法は2つあります。

### `exec` {#exec}

単一のコマンドまたはスクリプトを実行するには、`exec`を使用します。コマンドはShellを介さずにOSに直接渡されるため、文字列の配列にする必要があります。

```yaml
spec:
  inputs:
    message:
      type: string
---
exec:
  command: ["./greet", "${{ inputs.message }}"]
```

作業ディレクトリのデフォルトは`CI_PROJECT_DIR`です。これをオーバーライドするには、`work_dir`を使用します。`work_dir`キーワードは`exec`定義でのみ有効です。`run:`定義では使用できません。

コマンドから`func.yml`と同じディレクトリにあるファイルを参照する必要がある場合は、`work_dir`を`${{ func_dir }}`に設定します:

```yaml
exec:
  command: ["./build.sh"]
  work_dir: "${{ func_dir }}"
```

コマンドがゼロ以外の終了コードで終了すると、Functionは失敗します。

### `run` {#run}

他のFunctionを順番に呼び出すFunctionには、`run`を使用します。

シーケンス内のいずれかのステップが失敗すると、Functionは失敗します。失敗した場合、シーケンスの後続のステップは実行されません。

```yaml
spec:
  inputs:
    environment:
      type: string
  outputs:
    url:
      type: string
---
run:
  - name: build
    func: ./build
  - name: push
    func: registry.example.com/my-org/push:1.0.0
    inputs:
      artifact: ${{ steps.build.outputs.artifact_path }}
  - name: deploy
    func: ./deploy
    inputs:
      env: ${{ inputs.environment }}
      image: ${{ steps.push.outputs.image_ref }}
outputs:
  url: ${{ steps.deploy.outputs.url }}
```

### 環境変数を設定する {#set-environment-variables}

定義で`env`を使用すると、`exec`コマンド、または`run:`シーケンス内のすべてのステップに環境変数を設定できます。値には式を使用できます:

```yaml
spec:
---
run:
  - name: test
    func: ./run-tests
env:
  GOFLAGS: "-race"
  TARGET_ENV: "${{ inputs.environment }}"
```

## 環境変数をエクスポートする {#export-environment-variables}

Functionの実行後、ジョブが終了するまでに実行されるすべてのステップで環境変数を使用できるようにするには、その環境変数を`${{ export_file }}`に書き込みます。各行は、`name`および`value`フィールドを持つJSONオブジェクトである必要があります:

```shell
echo '{"name":"INSTALL_PATH","value":"/opt/myapp"}' >> "${{ export_file }}"
```

環境変数としてエクスポートできるのは、`string`、`number`、`boolean`の値のみです。

エクスポートされた変数と`env:`、および環境全体との関係については、[環境変数](_index.md#environment-variables)を参照してください。

## 式 {#expressions}

式では`${{ }}`構文を使用し、Functionが実行される直前に評価されます。式は、`inputs`の値、`env`の値、`exec`コマンド引数、`work_dir`で使用できます。

Function定義内では、[式](_index.md#expressions)で説明されているものに加えて、次のコンテキスト変数を利用できます:

| 変数                                  | 説明                                                                                 |
|:------------------------------------------|:--------------------------------------------------------------------------------------------|
| `inputs.<name>`                           | このFunctionに渡される、指定したインプットの値。                                       |
| `func_dir`                                | この`func.yml`を含むディレクトリの絶対パス。バンドルされたファイルを参照するために使用します。  |
| `output_file`                             | アウトプットを書き込むファイルのパス。                                                       |
| `export_file`                             | 環境変数のエクスポート先ファイルのパス。                                       |
| `steps.<step_name>.outputs.<output_name>` | 指定したステップからのアウトプット（`run:`定義でのみ利用可能）。                            |

## 完全な例 {#complete-example}

次のFunctionは、ファイルパスを受け取り、`gzip`で圧縮して、圧縮されたファイルのパスを返します。

### Functionを作成する {#create-the-function}

ディレクトリのレイアウト:

```plaintext
compress/
├── func.yml
└── compress.sh
```

`func.yml`: 

```yaml
spec:
  inputs:
    input_path:
      type: string
  outputs:
    output_path:
      type: string
---
exec:
  command: ["${{ func_dir }}/compress.sh", "${{ inputs.input_path }}", "${{ output_file }}"]
```

`compress.sh`（実行可能である必要があります）:

```shell
#!/usr/bin/env sh
set -e

INPUT_PATH="$1"
OUTPUT_FILE="$2"

gzip --keep "$INPUT_PATH"

echo "{\"name\":\"output_path\",\"value\":\"${INPUT_PATH}.gz\"}" >> "$OUTPUT_FILE"
```

### ジョブからFunctionを使用する {#use-the-function-from-a-job}

このFunctionを使用するには、ジョブ環境に`gzip`が必要です。この例では、ジョブが実行されるインスタンスで、すでに`gzip`を使用できることを前提としています。使用できない場合は、最初に`script:`ステップでインストールするか、`compress`を呼び出す前にインストールを処理するFunctionを呼び出すことができます。

```yaml
my-job:
  run:
    - name: compress_artifact
      func: ./compress
      inputs:
        input_path: "dist/app.tar"
    - name: list_compressed
      script: ls -lh ${{ steps.compress_artifact.outputs.output_path }}
```

その他のFunctionの例については、[GitLab Functionの例](examples.md)を参照してください。

## Functionをビルドしてリリースする {#build-and-release-functions}

FunctionはOCIイメージとして配布されます。ステップRunnerには、Functionイメージをビルドおよび公開するための2つのビルトインFunctionが用意されています。

### ビルド {#build}

`builtin://function/oci/build` Functionは、プロジェクトディレクトリ内のファイルからマルチアーキテクチャFunction OCIイメージをビルドし、`CI_PROJECT_DIR`内に`function-image.tar`としてアーカイブします。

`common.files`はすべてのプラットフォームで共有されるファイルをコピーします。`platforms.<os/arch>.files`は、そのプラットフォーム固有のファイルをコピーします。どちらの場合も、マップのキーは`CI_PROJECT_DIR`からの相対パスで指定したコピー元パス、値はイメージ内のコピー先パスです。

次の例では、`function-image.tar`は`linux/amd64`と`linux/arm64`の2つのプラットフォームをサポートするFunction OCIイメージです。各プラットフォームイメージには、`func.yml`、`my-script.sh`、`bin/my-binary`の3つのファイルがあります。プラットフォームごとのバイナリに同じファイル名を使用することで、`func.yml`のプラットフォーム非依存性を維持します。

```yaml
build_function:
  artifacts:
    paths:
      - function-image.tar
  run:
    - name: build
      func: builtin://function/oci/build
      inputs:
        version: "1.2.3"
        common:
          files:
            func.yml: func.yml
            my-script.sh: my-script.sh
        platforms:
          linux/amd64:
            files:
              bin/linux-amd64/my-binary: bin/my-binary
          linux/arm64:
            files:
              bin/linux-arm64/my-binary: bin/my-binary
```

### リリース {#release}

`builtin://function/oci/publish`Functionは、`function/oci/build`からのアーカイブをOCIレジストリに公開します。

publish Functionでは、Functionイメージのタグに次のようなセマンティックバージョニングを使用します: `1.0.0`、`1.1.0`、`2.0.0`。Functionは`function-image.tar`ファイルからバージョンを抽出します。publishでは、必要に応じて`major`、`major.minor`、`major.minor.patch`、`latest`タグを更新します。

リリース候補では、`1.2.0-rc1`のようなプレリリースサフィックスを使用します。リリース候補を公開すると、完全に一致する`major.minor.patch-prerelease`タグのみが作成されます。それは`major`、`major.minor`、または`latest`タグを更新しません。

```yaml
publish_function:
  needs: [build_function]
  run:
    - name: publish
      func: builtin://function/oci/publish
      inputs:
        archive: function-image.tar  # version is baked into the tar file
        to_repository: registry.example.com/my-org/my-function
```

### レジストリに認証する {#authenticate-to-a-registry}

プライベートレジストリに公開するには、`function/oci/publish`を実行する前に認証します。公開前のステップとして、[Docker Auth](https://gitlab.com/gitlab-org/ci-cd/runner-tools/gitlab-functions-examples/docker-auth) Functionを使用し、`DOCKER_AUTH_CONFIG`を生成してエクスポートします:

```yaml
publish_function:
  needs: [build_function]
  run:
    - name: auth
      func: registry.gitlab.com/gitlab-org/ci-cd/runner-tools/gitlab-functions-examples/docker-auth:1
      inputs:
        registry: ${{ vars.CI_REGISTRY }}
        username: ${{ vars.CI_REGISTRY_USER }}
        password: ${{ vars.CI_REGISTRY_PASSWORD }}
    - name: publish
      func: builtin://function/oci/publish
      inputs:
        archive: function-image.tar
        to_repository: ${{ vars.CI_REGISTRY_IMAGE }}
```

`docker-auth`は`DOCKER_AUTH_CONFIG`を後続のすべてのステップにエクスポートするため、`function/oci/publish`で自動的に使用されます。

公開後、呼び出し元はレジストリのURLとタグを使用してFunctionを参照します:

```yaml
run:
  - name: run_my_function
    func: registry.example.com/my-org/my-function:1.2.3
```
