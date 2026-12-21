---
title: サブグループのカスタムレビュー指示
tier: [ Premium, Ultimate ]
offering: [ gitlab_com, self_managed, gitlab_dedicated ]
stage: ai_coding
documentation_link: "../../../user/duo_agent_platform/customize/review_instructions#configure-custom-review-instructions-for-a-group"
work_item: https://gitlab.com/groups/gitlab-org/-/work_items/22329
categories: [ DAP Code Review ]
level: secondary
---

以前のバージョンのGitLabでは、トップレベルグループに対してカスタムレビュー指示を追加できましたが、サブグループには対応していませんでした。
サブグループに指示を設定するには、`.gitlab/duo/mr-review-instructions.yaml`ファイルをすべてのプロジェクトにコピーし、ルールが変更されるたびにすべてのコピーを更新する必要がありました。

現在は、サブグループのオーナーロールを持つユーザーが、ソースプロジェクトを選択することでサブグループに指示を追加できます。
GitLab Duoがマージリクエストをレビューする際、各親グループ、サブグループ、およびプロジェクトからの指示を組み合わせます。
サブグループの指示は親グループの指示に追加されるものであり、上書きされることはありません。

同様の方法で、サブグループに対して[自動レビューからマージリクエストを除外する](../../../user/duo_agent_platform/flows/foundational_flows/code_review/_index.md#exclude-merge-requests-for-a-group)こともできます。

コードレビューフローとGitLab Duo Code Reviewはどちらもサブグループのカスタム指示をサポートしています。
