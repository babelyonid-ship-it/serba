---
title: コードレビューフローのレビューレベルを選択（ベータ版）
tier: [ Free, Premium, Ultimate ]
offering: [ gitlab_com, self_managed, gitlab_dedicated ]
stage: ai_coding
documentation_link: "../../../user/duo_agent_platform/flows/foundational_flows/code_review/#review-level"
work_item: https://gitlab.com/groups/gitlab-org/-/work_items/23598
categories: [ DAP Code Review ]
level: secondary
---

以前のバージョンのGitLabでは、コードレビューフローはタイポの修正とクロスサービスのリファクタリングを同じ方法でレビューしていました。
レビュアーは、リスクの高い変更の影響を手動で追跡する必要がありました。

今回のリリースで、レビューレベルを使用して、各変更のリスクに応じてレビューの深さとコストを調整できるようになりました。

- Lite（デフォルト）: 通常の変更に対して、既にご利用いただいている定額制のレビューです。
- Standard（ベータ版）: リスクの高い変更に対するより深いレビューです。GitLab Duoは差分だけでなく、呼び出し元、ファイル履歴、関連プロジェクトまで変更を追跡します。Standardは従量制の料金体系を採用しています。

インスタンス、グループ、またはプロジェクトごとに、デフォルトのレベル、およびStandardを許可するかどうかを選択できます。
単一のマージリクエストに対しては、`@GitLabDuo`の横にあるドロップダウンリストからStandardを選択してください。

Standardレビューを使用するには、[実験的機能およびベータ版機能を有効にしてください](../../../user/duo_agent_platform/turn_on_off.md#turn-on-beta-and-experimental-features)。
