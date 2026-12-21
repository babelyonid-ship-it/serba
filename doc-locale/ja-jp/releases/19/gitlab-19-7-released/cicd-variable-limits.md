---
title: プロジェクト、グループ、パイプラインスケジュール変数の制限
tier: [ Free, Premium, Ultimate ]
offering: [ gitlab_com, self_managed, gitlab_dedicated ]
stage: verify
documentation_link: "../../../administration/cicd/limits/#limit-cicd-variable-values"
work_item: https://gitlab.com/gitlab-org/gitlab/-/merge_requests/270929
categories: [ Pipeline Composition ]
level: secondary
weight: 50
---

[CI/CD変数値のサイズ制限](../../../administration/cicd/limits.md#limit-cicd-variable-values)が、パイプライン変数およびジョブ変数に加え、プロジェクト、グループ、パイプラインスケジュール変数にも適用されるようになりました。
既に設定済みのサイズ制限は、これらの変数にも適用されます。

**管理者**エリアまたは[プラン制限API](../../../api/plan_limits.md)を使用して、新しい件数制限を設定することもできます。

- [プロジェクトまたはグループ内のCI/CD変数の最大数](../../../administration/cicd/limits.md#count-limits-per-plan)
- [単一パイプラインスケジュール内の変数の最大数](../../../administration/cicd/limits.md#limit-pipeline-schedule-variables)

これらの制限により、CI/CDインフラストラクチャの安定性を維持できます。
既存の変数は引き続き機能します。

GitLab Self-ManagedおよびGitLab Dedicatedでは、デフォルトで新しい制限は設定されていません。
GitLab.comでの制限は以下のとおりです。

- プロジェクトまたはグループあたり1,000変数
- パイプラインスケジュールあたり1,200変数
- 値あたり128 KiB、またはファイルタイプ変数の場合は1 MiB
