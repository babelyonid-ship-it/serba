---
title: GitLab Runner 19.7
tier: [ Free, Premium, Ultimate ]
offering: [ gitlab_com, self_managed, gitlab_dedicated, gitlab_dedicated_for_government ]
stage: verify
documentation_link: https://docs.gitlab.com/runner
work_item: https://gitlab.com/gitlab-org/gitlab-runner/-/issues/?milestone_title=19.7&state=closed
categories: [ GitLab Runner Core ]
level: secondary
---

GitLab Runner 19.7 も本日リリースされました！GitLab Runner は、CI/CDジョブを実行し、結果をGitLabインスタンスに送信する高いスケーラビリティを持つビルドエージェントです。GitLab Runner は、GitLabに含まれるオープンソースの継続的インテグレーションサービスであるGitLab CI/CDと連携して動作します。

**新機能**

- [Kubernetesエグゼキューターコンテナのセキュリティコンテキストにおける`proc_mount`オプションのドキュメント化](https://gitlab.com/gitlab-org/gitlab-runner/-/work_items/40022)
- [`gitlab_runner_concurrent`への`system_id`ラベルの追加](https://gitlab.com/gitlab-org/gitlab-runner/-/work_items/39950)

**バグ修正**

- [`FF_WAIT_FOR_POD_TO_BE_REACHABLE`が有効な場合、Kubernetesエグゼキューターの`FF_CONCRETE`ジョブが`pod failed to become attachable`エラーで起動しない](https://gitlab.com/gitlab-org/gitlab-runner/-/work_items/40787)
- [`allowed_users`に記載されていないビルドコンテナユーザーをリクエストするジョブが、設定エラーではなくランナーシステム障害として失敗する](https://gitlab.com/gitlab-org/gitlab-runner/-/work_items/40506)
- [`hostUsers: false`を使用するKubernetesポッド上のジョブが、ランナーが保留中のポッドごとにすべての名前空間イベントをリストするため、起動が遅れる](https://gitlab.com/gitlab-org/gitlab-runner/-/work_items/40375)
- [GitLab Runner 19.5.1のKubernetesエグゼキューターで、ランナーマネージャーが`OOMKilled`になるまでゴルーチンとメモリをリークする](https://gitlab.com/gitlab-org/gitlab-runner/-/work_items/40285)
- [`FF_CONCRETE`使用時、`pre_clone_script`と`post_clone_script`がジョブの`PATH`を無視し、Windowsで`PATH`セパレーターとして`:`を使用する](https://gitlab.com/gitlab-org/gitlab-runner/-/work_items/40283)
- [`normal` Gitサブモジュール戦略が不要な再帰を行う](https://gitlab.com/gitlab-org/gitlab-runner/-/work_items/40257)
- [`docker+machine`ジョブが、別のジョブがそのために作成されたVMを取得した後、`Preparing`状態で永遠に待機する](https://gitlab.com/gitlab-org/gitlab-runner/-/work_items/40224)
- [`clean_git_config`使用時、`GIT_STRATEGY: fetch`がGitの初期化時にプローブするコア設定（`core.filemode`、`core.ignorecase`、`core.symlinks`）を失う](https://gitlab.com/gitlab-org/gitlab-runner/-/work_items/40222)
- [ConcreteディスパッチビルドコンテナのログストリームがKubernetesの`retry_limits`を無視する](https://gitlab.com/gitlab-org/gitlab-runner/-/work_items/40205)
- [インスタンスエグゼキューターが`use_common_build_dir has no effect`警告を表示しない](https://gitlab.com/gitlab-org/gitlab-runner/-/work_items/40194)
- [無効なDockerの`memory`または`memory_swap`の値が`FATAL`エラーでランナー全体を終了させ、ジョブが実行中のまま残る](https://gitlab.com/gitlab-org/gitlab-runner/-/work_items/40193)
- [トレースの`PATCH`レスポンスが失われた場合、最終的なジョブステータスが送信されず、成功したジョブが`running`状態のまま停止する](https://gitlab.com/gitlab-org/gitlab-runner/-/work_items/40158)
- [`prepare_timeout`より長く実行されるDockerエグゼキュータージョブが、アーティファクト、キャッシュ、またはクリーンアップステージで失敗する](https://gitlab.com/gitlab-org/gitlab-runner/-/work_items/40113)
- [並列キャッシュおよびアーティファクトのダウンロードで、ダウンロード中に置き換えられたオブジェクトの2つのバージョンが混在する可能性がある](https://gitlab.com/gitlab-org/gitlab-runner/-/work_items/40109)
- [`docker-windows`エグゼキューターが、`helper_image`が設定されている場合でも、ランナーが認識しないWindowsビルドで`unsupported Windows version`エラーによりすべてのジョブを失敗させる](https://gitlab.com/gitlab-org/gitlab-runner/-/work_items/39956)
- [ビルドコンテナカーネルに`CONFIG_PROC_CHILDREN`がない場合、Kubernetesエグゼキューターのジョブキャンセルがプロセスを終了しない](https://gitlab.com/gitlab-org/gitlab-runner/-/work_items/39713)
- [再試行されたアーティファクトのアップロードが最初の試行とは異なるアーカイブを作成し、競合として失敗する可能性がある。`FASTZIP_ARCHIVER_CONCURRENCY`が1より大きい場合に再試行を同一にするには、`FF_USE_FASTZIP_STABLE_FILE_ORDER`フィーチャーフラグを有効にする](https://gitlab.com/gitlab-org/gitlab-runner/-/work_items/39686)
- [GitLabが`409 Conflict`で拒否したアーティファクトのアップロードが3回再試行された後、誤解を招く`upload failed with no response from coordinator`エラーで失敗する](https://gitlab.com/gitlab-org/gitlab-runner/-/work_items/39685)
- [Kubernetesエグゼキューターが並列ジョブポッドに対して重複したPod Disruption Budget（PDB）マッチを作成し、ポッドの退避につながる](https://gitlab.com/gitlab-org/gitlab-runner/-/work_items/39549)
- [`custom_build_dir`が有効で、rootでない`pod_security_context`の場合、ジョブが`chown`権限エラーで失敗する](https://gitlab.com/gitlab-org/gitlab-runner/-/work_items/39265)
- [`virtualbox`エグゼキューターがシステムタスクの実行時にフルパスを使用する](https://gitlab.com/gitlab-org/gitlab-runner/-/work_items/39219)
- [無効なJSONレスポンスを受信した場合、ランナーの検証がパニックで失敗する](https://gitlab.com/gitlab-org/gitlab-runner/-/work_items/39125)
- [Dockerエグゼキューターで、GitLab Runner 18.3へのアップグレード後に{{< ui text="CICD|保護されたブランチに個別のキャッシュを使用する" >}}設定をオフにしてもキャッシュボリュームに効果がない](https://gitlab.com/gitlab-org/gitlab-runner/-/work_items/39029)
- [ランナーの`unregister`コマンドが、存在しない場合に`.runner_system_id`ファイルを作成する](https://gitlab.com/gitlab-org/gitlab-runner/-/work_items/38722)
- [`--template-config`を使用したランナー登録で、テンプレートファイルが見つからない場合に誤ったエラーメッセージが表示される](https://gitlab.com/gitlab-org/gitlab-runner/-/work_items/38662)
- [Windowsで、デバッグメッセージがWindowsイベントログに記録されない](https://gitlab.com/gitlab-org/gitlab-runner/-/work_items/38641)
- [Docker Autoscalerエグゼキューターが利用可能なボリュームを再利用しない](https://gitlab.com/gitlab-org/gitlab-runner/-/work_items/37906)
- [`command_exit_code`の改行によりKubernetesエグゼキューターでジョブがタイムアウトまでハングする](https://gitlab.com/gitlab-org/gitlab-runner/-/work_items/35976)
- [`gitlab-runner install`コマンドが`systemd`サービスユニットに制限的な`umask`を適用するため、`systemd`がユニットへの他のユーザーからのアクセスが不可能であると警告する](https://gitlab.com/gitlab-org/gitlab-runner/-/work_items/29497)
- [ジョブをキャンセルした後、後続のすべての実行で`.git/logs/HEAD.lock`警告が表示される](https://gitlab.com/gitlab-org/gitlab-runner/-/work_items/29187)
- [`[runners.cache]`に`Type`がない場合、ランナーが各ジョブに対して誤解を招く`Could not create cache adapter`エラーをログに記録する](https://gitlab.com/gitlab-org/gitlab-runner/-/work_items/27610)

すべての変更の一覧は、GitLab Runner の [CHANGELOG](https://gitlab.com/gitlab-org/gitlab-runner/blob/19-7-stable/CHANGELOG.md) をご覧ください。
