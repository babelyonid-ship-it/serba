---
title: Fine-grained tokenがより多くのAPIを読み取り可能に
tier: [ Free, Premium, Ultimate ]
offering: [ gitlab_com, self_managed, gitlab_dedicated ]
stage: software_supply_chain_security
documentation_link: "../../../auth/tokens/fine_grained_access_tokens_graphql/"
work_item: https://gitlab.com/gitlab-org/gitlab/-/merge_requests/271098
categories: [ Permissions ]
co_create: true
weight: 110
---

以前のバージョンのGitLabでは、fine-grained personal access tokenは、権限がリソースと一致している場合でも、GraphQL APIの多くの部分で`null`を返していました。パイプラインの実行詳細、ワークアイテム、セキュリティポリシー、CI/CDカタログリソース、GitLab Duo Chatの履歴、ライセンスとシートのデータなど、数十の領域で空のレスポンスが返されていました。

fine-grained tokenはこれらの領域のほとんどのデータを読み取れるようになりました。また、関連する2つのREST APIのバグも修正されています。fine-grained tokenがパブリックパイプラインのテストレポートを読み取れるようになり、ブランチAPIで無効なページトークンを指定した場合にサーバーエラーではなく明確なエラーが返されるようになりました。

これらのコントリビューションを提供してくださった[José M. Requena Plens](https://gitlab.com/jmrp)さんに感謝します（[MR 1](https://gitlab.com/gitlab-org/gitlab/-/merge_requests/271098)、[MR 2](https://gitlab.com/gitlab-org/gitlab/-/merge_requests/271132)、[MR 3](https://gitlab.com/gitlab-org/gitlab/-/merge_requests/273563)、[MR 4](https://gitlab.com/gitlab-org/gitlab/-/merge_requests/273335)、[MR 5](https://gitlab.com/gitlab-org/gitlab/-/merge_requests/273621)、[MR 6](https://gitlab.com/gitlab-org/gitlab/-/merge_requests/273372)、[MR 7](https://gitlab.com/gitlab-org/gitlab/-/merge_requests/273022)、[MR 8](https://gitlab.com/gitlab-org/gitlab/-/merge_requests/272015)、およびその他25件のマージリクエスト）。
