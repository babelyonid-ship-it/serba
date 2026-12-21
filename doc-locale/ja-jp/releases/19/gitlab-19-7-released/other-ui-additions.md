---
title: インターフェースへのその他の追加
tier: [ Free, Premium, Ultimate ]
offering: [ gitlab_com, self_managed, gitlab_dedicated ]
stage: verify
documentation_link: "../../../ci/jobs/job_logs/"
work_item: https://gitlab.com/gitlab-org/gitlab/-/merge_requests/261331
categories: [ Continuous Integration (CI) ]
co_create: true
weight: 180
---

このリリースには、インターフェースへの小規模な追加が含まれています。

- CI/CDジョブログのOSC 8ターミナルハイパーリンクが、ジョブページおよびフルログビューアーでクリック可能なリンクとして表示されるようになりました。以前は、生のエスケープシーケンスによってリンクテキストが文字化けしていました。（[Daniel Ziegenberg](https://gitlab.com/ziegenberg)、[MR](https://gitlab.com/gitlab-org/gitlab/-/merge_requests/261331)）
- リッチテキストエディターで**Shift+Enterを使用して改行を挿入**の設定を有効にすると、<kbd>Shift</kbd>+<kbd>Enter</kbd>で新しい段落を開始する代わりに改行を挿入できるようになります。詳細については、[新しい段落の代わりに改行を挿入する](../../../user/profile/preferences.md#insert-line-breaks-instead-of-new-paragraphs)を参照してください。（[Daniel Ziegenberg](https://gitlab.com/ziegenberg)、[MR](https://gitlab.com/gitlab-org/gitlab/-/merge_requests/263387)）
