---
title: "Packhorse EdgeでCI/CDクローンを高速化"
tier: [ Premium, Ultimate ]
offering: [ gitlab_com, self_managed, gitlab_dedicated ]
stage: tenant_scale
documentation_link: "https://docs.gitlab.com/packhorse/"
work_item: https://gitlab.com/gitlab-org/packhorse/-/work_items/277
categories: [ Gitaly ]
level: primary
---

以前のバージョンのGitLabでは、すべてのCI/CDジョブがリポジトリを個別にクローンしていました。
パイプラインが数百のジョブを同時に起動すると、各ジョブが同じクローン処理を繰り返すため、
大規模なパイプラインでは起動に時間がかかっていました。

Gitフェッチ用のキャッシングプロキシであるPackhorse Edgeを、Kubernetesクラスター内のランナーの前段に配置して実行できるようになりました。
Packhorse EdgeはGitLab.com、GitLab Self-Managed、GitLab Dedicatedでベータ版として提供されています。
Packhorse Edgeでは、GitLabインスタンスから各コミットを一度だけフェッチし、許可リストに登録されたリポジトリの新しいクローンをローカルディスクから提供します。
Packhorse Edgeのテスト結果は以下のとおりです。

- キャッシュされたクローンの所要時間が約97%短縮されました（72秒から約2秒に）。
- 最大1,024のジョブが同一の新しいコミットを同時にクローンしても、失敗は発生しませんでした。
- デザインパートナーにおけるクローンおよびフェッチのトラフィックが最大95%削減されました。

結果は、パイプラインがリポジトリにアクセスする方法やインフラストラクチャの構成によって異なります。
Packhorse EdgeはHTTP(S)経由のシャロークローンをキャッシュします。これはGitLab CI/CDがデフォルトで使用する方式です。
SSH経由のフェッチはキャッシュをバイパスします。

フィードバックは[イシュー277](https://gitlab.com/gitlab-org/packhorse/-/work_items/277)でお寄せください。
