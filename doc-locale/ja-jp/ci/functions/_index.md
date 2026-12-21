---
stage: Verify
group: CI Functions Platform
info: To determine the technical writer assigned to the Stage/Group associated with this page, see <https://handbook.gitlab.com/handbook/marketing/product-and-technical-marketing/technical-writing/#assignments>
title: GitLab Function
---

{{< details >}}

- プラン: Free、Premium、Ultimate
- 提供形態: GitLab.com、GitLab Self-Managed、GitLab Dedicated
- ステータス: 実験的機能

{{< /details >}}

GitLab Functionは、GitLab CI/CDジョブの`script`を置き換え、CI/CDジョブロジックを実行する再利用可能な単位として機能します。

> [!note]
> GitLab Functionは、現在活発に開発が進められている実験的機能であり、破壊的変更が加えられる可能性があります。詳細については、[変更履歴](https://gitlab.com/gitlab-org/step-runner/-/blob/main/CHANGELOG.md)をご確認ください。

## なぜFunctionを使用するのか {#why-functions}

パイプラインの規模が大きくなると、`script`ブロックのメンテナンスが困難になります。ロジックが複数のジョブ間で重複し、実行時に外部ソースからスクリプトをフェッチしなければならず、小さな変更でも多くの箇所で更新が必要になります。GitLab Functionは、こうした問題に対処するために設計されています。

Functionには次のようなメリットがあります:

- Functionは自己完結型で、バージョン管理されます。Functionは、ロジック、補助スクリプトまたはバイナリ、およびインプットとアウトプットを記述する仕様をパッケージ化したOCIイメージです。ステップが実行されると、GitLabはFunctionを自動的にフェッチします。ジョブの開始時にスクリプトをフェッチしたり、外部依存関係を手動で管理したりする必要はありません。特定のバージョンタグでFunctionを参照すると、毎回そのバージョンを確実に使用できます。

- Functionは、ジョブやプロジェクト間で再利用できます。FunctionをOCIレジストリに公開すると、各リポジトリでスクリプトファイルをコピーしてメンテナンスすることなく、どのジョブからでも1つの`func`参照だけで使用できます。

- Functionでは、データフローが明示的になります。`script`ブロックでは、Shell変数を介してコマンド間で値が渡されます。これらは任意の順序で設定、上書き、または読み取りが可能です。`run`リストでは、各ステップがインプットとアウトプットを宣言し、ステップは既に実行されたステップからのアウトプットのみにアクセスできます。

- Functionは独立してテスト可能です。Functionではインプットとアウトプットが定義されているため、パイプライン全体を実行しなくても、Functionを単独で実行してテストできます。

- Function実行はクロスプラットフォームで信頼性があります。専用エージェントが、ネットワーク経由で送信されたスクリプトを解釈するのではなく、ビルドホスト上でFunctionの実行を管理します。これにより、適切なプロセス制御、プラットフォーム間での一貫性、再開可能なジョブの基盤が実現します。こうした機能は、Shellスクリプトだけでは実現が困難、または不可能です。

既存のShellスクリプトを再利用するには、段階的に移行しながら、`script`ステップを使用して`run`リスト内で直接実行します。すべてを一度に変換しなくても、Functionを使用できます。

## Functionを理解する {#understand-functions}

従来のCI/CDジョブでは、`script`キーワードにShellコマンドのリストが含まれます。ジョブがすべてのステップを管理し、ロジックはYAMLに直接記述されます。そこには、結果をどのように実現するかが具体的に示されます。パイプラインの規模が大きくなると、この方法ではプロジェクト間での再利用、テスト、共有が困難になります。

GitLab Functionでは、`run`キーワードを使用してステップのリストを宣言します。各ステップは実装を含むFunctionを参照し、ジョブには、どのように実行するかではなく、何を実行するかを記述します。ロジックはYAMLではなく、Functionに存在します。

次に、JavaScriptプロジェクトで使用する従来の`.gitlab-ci.yml`の例を示します:

```yaml
build_and_release:
  script:
    - npm run lint
    - npm test
    - npm run bundle
    - BUNDLE_PATH=$(find dist -name '*.js' | head -1)
    - npm run minify -- --input $BUNDLE_PATH
    - npm run deploy -- --artifact $MINIFIED_PATH --env production
```

同じパイプラインをGitLab Functionで記述すると、次のようになります:

```yaml
build_and_release:
  run:
    - name: validate
      func: registry.gitlab.com/js/validate:1.0.0
    - name: release
      func: registry.gitlab.com/js/release:1.0.0
      inputs:
        environment: production
```

各ジョブでは、ステップを通じて何を実行するかを宣言します。Function自体に実装が含まれます。

## GitLab Function用語集 {#gitlab-functions-glossary}

この用語集では、GitLab Functionに関連する用語を定義します。

Function: 再利用可能な自己完結型のCI/CDロジックのパッケージ。Functionには、プラットフォーム固有のコンパイル済みコード、そのインプットとアウトプットを定義する仕様、そのFunctionの動作を記述する定義が含まれます。Functionはコマンドを実行したり、他のFunctionを組み合わせて使用したりできます。

ステップ: `run`リスト内でFunctionを1回呼び出します。ステップには、名前、Function参照、提供されるインプット、およびその呼び出しに対して設定される環境変数が含まれます。

インプット: Functionをステップとして呼び出す際に渡す、名前付きの値です。インプットは、型とオプションのデフォルト値とともにFunctionの仕様で宣言されます。

アウトプット: Functionの実行後に返される、名前付きの値です。アウトプットはFunctionの仕様で宣言され、実行中にアウトプットファイルに書き込まれます。

環境変数: 実行時にFunctionで使用できる変数です。環境変数は、オペレーティングシステムのプロセス環境、Runner、Function定義、ステップの呼び出し、または以前に実行され、環境変数をエクスポートしたFunctionから取得できます。

## CI/CDステップからの名称変更 {#rename-from-cicd-steps}

GitLab Functionは、以前はCI/CDステップという名称でした。この機能とその構文の名称が変更されました。

| 旧                                       | 新規                           |
|:------------------------------------------|:------------------------------|
| CI/CDステップ                               | GitLab Function              |
| `step:`（非推奨）                      | `func:`                       |
| `step.yml`（非推奨）                   | `func.yml`                    |
| `${{ step_dir }}`（非推奨）            | `${{ func_dir }}`             |
| `${{ job.<variable_name> }}`（非推奨） | `${{ vars.<variable_name> }}` |

## コンポーネントとFunction {#components-and-functions}

コンポーネントとFunctionは、パイプラインの異なるレベルで動作し、それぞれ異なる問題を解決します。

[CI/CDコンポーネント](../components/_index.md)は、パイプラインレベルで再利用できます。GitLabは、ジョブが実行される前にコンポーネントをインクルードし、そのコンポーネントに含まれるジョブ、パイプラインステージ、設定をパイプラインに追加します。コンポーネントは、パイプラインにどのようなジョブが存在するかを記述します。

GitLab Functionは、ジョブレベルで再利用できます。Functionはジョブ内で実行され、`script`を置き換えます。

コンポーネントとFunctionは異なるレベルで動作し、互いにうまく補完し合います。コンポーネントはジョブを定義し、その内部でFunctionを使用してジョブを実装できます。コンポーネントをインクルードすると、その仕組みを把握していなくても、完全に設定されたジョブを利用できます。コンポーネントの作成者は、Functionを使用して、ジョブが実行する処理の複雑さに対処できます。

### 式の構文 {#expression-syntax}

コンポーネントとFunctionでは評価されるタイミングが異なるため、それぞれ異なる式の構文を使用します:

- `$[[ ]]`式は、ジョブが実行される前のパイプライン作成時に評価されます。この構文は、[CI/CDインプット](../inputs/_index.md)とコンポーネントのインプットに使用します。
- `${{ }}`式は、ジョブの実行中、各ステップが実行される直前に評価されます。この構文は、Functionのインプット、環境変数、および実行時の状態に依存する値に使用します。

どちらの構文も、CI/CDコンポーネントのYAML設定ファイル内で使用できます:

```yaml
spec:
  inputs:
    go_version:
      default: "1.22"
---

my-format-job:
  run:
    - name: install_go
      func: ./languages/go/install
      inputs:
        version: $[[ inputs.go_version ]]                      # resolved at pipeline creation
    - name: format
      func: ./languages/go/go-fmt
      inputs:
        go_binary: ${{ steps.install_go.outputs.go_binary }}   # resolved during job execution
```

## Function実行モデル {#function-execution-model}

Functionは、インプットを受け取り、アウトプットを返し、環境変数をエクスポートできる自己完結型のパッケージです。Functionは、CIジョブの実行環境がホストマシンでもコンテナでも、その環境内で実行されます。Functionは、ローカルのファイルシステム、OCIレジストリ、またはGitリポジトリでホストできます。

`run`リスト内の各ステップは順番に実行されます。ステップ間では、Shellの状態を共有するのではなく、インプット、アウトプット、およびエクスポートされた環境変数を通じてデータをやり取りします。

あるステップのアウトプットは、`${{ steps.<step-name>.outputs.<output-name> }}`式を使用して後続のステップで使用できます。ステップによってエクスポートされた環境変数は、後続のすべてのステップで使用できます。アウトプットと環境変数は、いずれもそのステップが完了した後にのみ利用可能になります。

Runnerが`run`リストを持つジョブを取得すると、ステップRunnerを呼び出して実行を管理します。ステップRunnerはリスト内の各ステップについて、次の処理を行います:

1. Function参照を解決し、ファイルシステム、OCIリポジトリ、またはGitリポジトリからFunctionパッケージをフェッチします。
1. ステップのインプットと環境変数に含まれる式を評価します。
1. Functionを実行し、解決済みのインプットと環境変数を渡します。
1. Functionによってアウトプットファイルに書き込まれたアウトプットを読み取り、後続のステップで使用できるようにします。
1. Functionによってエクスポートされた環境変数を読み取り、グローバル環境に追加します。
1. 次のステップに進みます。ステップが失敗した場合は停止します。

## Functionの要件 {#function-requirements}

Functionを使用するには、使用するRunner executorにステップRunnerをインストールする必要がある場合があります。詳細については、[ステップRunnerを手動でインストールする](https://docs.gitlab.com/runner/install/step-runner/)を参照してください。

## Functionを使用する {#use-functions}

`run`キーワードを使用して、Functionを使用するようにGitLab CI/CDジョブを設定します。Functionを実行する場合、ジョブ内で`before_script`、`after_script`、または`script`を使用することはできません。

### ステップでFunctionを実行する {#run-a-function-with-a-step}

`run`キーワードには、実行するステップのリストを指定できます。ステップは、リストで定義されている順に1つずつ実行されます。各ステップには`name`と、`func`または`script`のいずれかがあり、必要に応じて`inputs`と`env`も指定できます。

名前には英数字とアンダースコアのみを使用でき、数字で始めることはできません。

#### Functionを実行する {#invoke-a-function}

ステップでは、`func`キーワードに[Function参照](#function-reference)を指定してFunctionを呼び出すことができます。`inputs`キーワードを使用してFunctionにインプットを渡し、`env`キーワードを使用して環境変数の値をオーバーライドします。[式](#expressions)は、`func`の値、および`inputs`と`env`のキーと値で使用できます。

呼び出されたFunctionが作業ディレクトリをオーバーライドしない限り、Functionは`CI_PROJECT_DIR`ディレクトリで実行されます。

たとえば、次のecho Functionを実行すると、`Hi Sally!`というメッセージがジョブログに出力されます。

```yaml
my-job:
  variables:
    FRIEND: "Sally"
  run:
    - name: say_hi
      func: registry.gitlab.com/gitlab-org/ci-cd/runner-tools/gitlab-functions-examples/echo:1
      inputs:
        message: "Hi ${{ vars.FRIEND }}!"
```

#### スクリプトを実行する {#run-a-script}

ステップでは、`script`キーワードを使用してスクリプトを呼び出すことができます。`env`を使用してスクリプトに渡された環境変数は、Shellに設定されます。スクリプトステップでは`bash` Shellを使用し、bashが見つからない場合は`sh`にフォールバックします。[式](#expressions)は、`script`の値、および`env`のキーと値で使用できます。スクリプトステップは`CI_PROJECT_DIR`ディレクトリで実行されます。

Functionに加えてカスタム処理が必要な場合は、スクリプトステップを使用します。内部的には、FunctionによってスクリプトがFunctionの呼び出しに変換され、スクリプトがインプットとして渡されます。

たとえば、次のスクリプトステップでは、`Hi Sally!`というメッセージがジョブログに出力されます:

```yaml
my-job:
  variables:
    FRIEND: "Sally"
  run:
    - name: say_hi
      script: echo 'Hi ${{ vars.FRIEND }}!'
```

### Function参照 {#function-reference}

Functionは、ファイルシステムまたはOCIリポジトリから読み込まれます。Gitリポジトリからの読み込みもサポートされていますが、非推奨です。

#### OCIリポジトリから読み込む {#load-from-an-oci-repository}

{{< history >}}

- GitLab Runner 18.9で[導入](https://gitlab.com/gitlab-org/gitlab-runner/-/merge_requests/6351)されました。

{{< /history >}}

OCIリポジトリからFunctionを読み込むには、レジストリ、リポジトリ、およびバージョン（タグ）を指定します。この方法は、Functionを配布および使用する際に推奨される方法です。

FunctionのOCIイメージは、複数のプラットフォームをサポートしています。ステップRunnerは、実行中のプラットフォームに一致するイメージをダウンロードします。一致するイメージが見つからない場合、ステップは失敗します。

```yaml
# prints 'Hi from GitLab Functions'
my-job:
  run:
    - name: echo
      func: registry.gitlab.com/gitlab-org/ci-cd/runner-tools/gitlab-functions-examples/echo:1
      inputs:
        message: "Hi from GitLab Functions"
```

Functionがルートにない場合は、イメージ内のサブディレクトリとファイル名を指定することもできます:

```yaml
# prints 'snoitcnuF baLtiG morf iH'
my-job:
  run:
    - name: echo
      func: registry.gitlab.com/gitlab-org/ci-cd/runner-tools/gitlab-functions-examples/echo:1 reverse/func.yml
      inputs:
        message: "Hi from GitLab Functions"
```

プライベートOCIリポジトリに対して認証するには、`DOCKER_AUTH_CONFIG`環境変数にDocker設定ファイル形式の値を設定します。認証をFunctionとして実装する実例については、[Docker Auth](https://gitlab.com/gitlab-org/ci-cd/runner-tools/gitlab-functions-examples/docker-auth) Functionを参照してください。

#### ファイルシステムから読み込む {#load-from-the-file-system}

相対パスを使用してファイルシステムからFunctionを読み込むには、Function参照を`.`で始めます。パスは、呼び出し元のFunctionのディレクトリを基準とします。ジョブからFunctionを直接呼び出す場合、パスは`CI_PROJECT_DIR`を基準とする相対パスです。

絶対パスを使用してファイルシステムからFunctionを読み込むには、Function参照を`/`で始めます。

ステップの実行時には、このパスがFunctionディレクトリになります。Function定義のYAMLがこのディレクトリに存在する必要があります。標準以外のファイル名を使用する場合は、Function定義のYAMLファイル名を指定することもできます。

オペレーティングシステムにかかわらず、パスの区切り文字にはスラッシュ`/`を使用する必要があります。

例: 

- 相対ディレクトリから読み込む:

  ```yaml
  - name: my_step
    func: ./path/to/my-function
  ```

- 絶対ディレクトリから読み込む:

  ```yaml
  - name: my_step
    func: /opt/gitlab-functions/my-function
  ```

- カスタムのFunction定義ファイルを使用して読み込む:

  ```yaml
  - name: my_step
    func: ./funcs/release/dry-run.yml
  ```

#### Gitリポジトリから読み込む（非推奨） {#load-from-a-git-repository-deprecated}

> [!warning]
> GitLabは、将来のリリースでGitリポジトリからFunctionを読み込む機能のサポートを終了する予定です。代わりに、OCIリポジトリからFunctionを読み込んでください。

GitリポジトリからFunctionを読み込むには、リポジトリのURLとリビジョン（コミット、ブランチ、またはタグ）を指定します。リポジトリに対して認証するには、URLにユーザー名とパスワードを追加します。

`func`で、Git形式のFunction参照をテキストとして指定する場合、Functionは`steps`サブディレクトリに存在する必要があります。Git形式のFunction参照の長形式である`git`を使用する場合、Functionは`dir`ディレクトリに存在する必要があります。

Gitリポジトリには、コンパイル済みコードではなくソースコードが含まれています。可能な場合は、OCIリポジトリからFunctionを読み込んでください。

例: 

- タグを使用してFunctionを指定する:

  ```yaml
  - name: my_step
    func: gitlab.com/funcs/my-git-repo@v1.0.0
  ```

- ブランチを使用してFunctionを指定する:

  ```yaml
  - name: my_step
    func: gitlab.com/funcs/my-git-repo@main
  ```

- ディレクトリ、ファイル名、Gitコミットを使用してFunctionを指定する:

  ```yaml
  - name: my_step
    func: gitlab.com/funcs/my-git-repo/-/reverse/my-func.yml@3c63f399ace12061db4b8b9a29f522f41a3d7f25
  ```

- フェッチ時にGitに対して認証する:

  ```yaml
  - name: my_step
    func: gitlab-ci-token:${{ vars.CI_JOB_TOKEN }}@gitlab.com/funcs/my-git-repo@v2.0.0
  ```

`steps`フォルダーの外にあるディレクトリまたはファイルを指定するには、展開形式の`func`構文を使用します:

```yaml
my-job:
  run:
    - name: my_step
      func:
        git:
          url: gitlab.com/funcs/my-git-repo
          rev: main
          dir: my-functions/sub-directory  # optional, defaults to the repository root
          file: my-func.yml                # optional, defaults to `func.yml`
```

### 式 {#expressions}

ジョブが実行されるまで値が確定しない場合（以前のステップからのアウトプット、ジョブ変数、計算された値など）は、式を使用します。

式では`${{ }}`構文を使用し、各Functionが実行される前に評価されます。演算子、データ構造、組み込み関数など、式言語の完全なリファレンスについては、[Moa式言語](moa.md)を参照してください。

式は次の場所で使用できます:

- インプット値（`inputs`）
- 環境変数値（`env`）
- Function参照（`func`）
- スクリプトの内容（`script`）

#### 利用可能なコンテキスト {#available-context}

GitLab Functionを使用する際は、次のコンテキスト変数を使用できます。コンテキストの完全なリファレンスについては、[Moa式言語](moa.md#context-reference)を参照してください。

| 変数                                  | タイプ   | 説明                                                                                                                                                                                                   |
|:------------------------------------------|:-------|:--------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| `env.<name>`                              | 文字列 | Functionの実行時の環境。OS、Runner、および以前に実行されたステップによってエクスポートされた環境変数が含まれます。`env`にはCI/CDジョブ変数は含まれません。 |
| `vars.<name>`                             | 文字列 | Runnerから渡されるCI/CDジョブ変数。`env`とは異なり、この変数はステップによるエクスポートの影響を受けません。                                                                                                      |
| `inputs.<name>`                           | 任意    | 現在のFunctionに渡されるインプット値。                                                                                                                                                              |
| `steps.<step_name>.outputs.<output_name>` | 任意    | 現在の`run`リスト内で、以前に完了したステップからのアウトプット値。                                                                                                                                     |
| `func_dir`                                | 文字列 | Functionの定義ファイルを含むディレクトリのパス。Functionにバンドルされたファイルを参照するために使用します。                                                                                            |
| `work_dir`                                | 文字列 | 現在の実行で使用する作業ディレクトリのパス。                                                                                                                                                      |

#### 例 {#examples}

- 前のステップからのアウトプットを参照する:

  ```yaml
  my-job:
    run:
      - name: generate_rand
        func: registry.gitlab.com/gitlab-org/ci-cd/runner-tools/gitlab-functions-examples/random:1
      - name: echo
        func: registry.gitlab.com/gitlab-org/ci-cd/runner-tools/gitlab-functions-examples/echo:1
        inputs:
          message: "The random value is: ${{ steps.generate_rand.outputs.random_value }}"
  ```

- フォールバックのデフォルト値を指定してジョブ変数を使用する:

  ```yaml
  run:
    - name: deploy
      func: ./deploy
      inputs:
        environment: ${{ vars.CI_COMMIT_REF_NAME == "main" && "production" || "staging" }}
  ```

### 環境変数 {#environment-variables}

環境変数は2つの方法でステップ間を移動します。`env`で設定するか、Functionを介してエクスポートします。それぞれスコープが異なるため、この違いは重要です。

CI/CDジョブ変数は、環境変数としては使用できません。代わりに、`${{ vars.<name> }}`を使用してジョブ変数にアクセスします。

#### ステップの環境変数を設定する {#set-environment-variables-for-a-step}

ステップで`env`キーワードを使用すると、そのステップ自身と、それが内部で呼び出すすべてのFunctionに対して環境変数を設定できます。環境内の既存の変数に加えて、`env`で設定した変数をそのステップで使用できます。変数がすでに存在する場合、`env`で設定した値が優先されます。この方法で設定した変数は、同じ`run`リスト内の後続のステップでは使用できません。

```yaml
run:
  - name: build
    func: ./build
    env:
      BUILD_TARGET: release   # available to build and its child steps only
  - name: test
    func: ./test              # BUILD_TARGET is not available here
```

`env`のキーと値に[式](#expressions)を使用します。

#### エクスポートされた環境変数 {#exported-environment-variables}

Functionが`${{ export_file }}`に書き込むと、書き込まれた変数は`run`リスト内の後続のすべてのステップにエクスポートされます。Functionは、この方法を使用して後続のステップと状態を共有します。

エクスポートされた変数は、式内で`env`を通じて使用できます:

```yaml
run:
  - name: setup
    func: ./setup             # exports INSTALL_PATH during execution
  - name: build
    func: ./build
    inputs:
      path: ${{ env.INSTALL_PATH }}   # available because setup exported it
```

#### 優先順位 {#precedence}

同じ変数が複数の場所で設定されている場合、優先順位は高いものから順に次のようになります:

1. Function定義（`func.yml`）で設定された`env`
1. `run`リスト内のステップで設定された`env`
1. 以前に実行されたステップによってエクスポートされた値
1. Runnerによって設定された値
1. OSのプロセス環境によって設定された値

## 独自のFunctionを作成する {#create-your-own-function}

Functionを作成する方法については、[GitLab Functionを作成する](create.md)を参照してください。

Functionの例については、[GitLab Functionの例](examples.md)を参照してください。

## トラブルシューティング {#troubleshooting}

### HTTPS URLからFunctionをフェッチする {#fetch-functions-from-an-https-url}

`tls: failed to verify certificate: x509: certificate signed by unknown authority`のようなエラーメッセージは、オペレーティングシステムがFunctionをホスティングしているサーバーを認識または信頼していないことを示します。

一般的な原因として、信頼されたルート証明書がインストールされていないDockerイメージが使用されていることが挙げられます。コンテナに証明書をインストールするか、ジョブの`image`に証明書を組み込むことで、この問題を解決できます。

`script`ステップを使用して、Functionをフェッチする前に依存関係をインストールできます:

```yaml
ubuntu_job:
  image: ubuntu:24.04
  run:
    - name: install_certs
      script: apt update && apt install --assume-yes --no-install-recommends ca-certificates
    - name: echo_step
      func: registry.gitlab.com/user/my_functions/hello_world:1.0.0
```
