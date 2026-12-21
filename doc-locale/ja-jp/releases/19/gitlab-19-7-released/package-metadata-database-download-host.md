---
title: Package Metadata DatabaseがCloudflare R2に移行
tier: [ Ultimate ]
offering: [ gitlab_com, self_managed, gitlab_dedicated ]
stage: software_supply_chain_security
documentation_link: "../../../user/application_security/detect/package-metadata-database/#instances-with-internet-access"
work_item: https://gitlab.com/groups/gitlab-org/-/work_items/23040
categories: [ Software Composition Analysis ]
level: secondary
---

GitLabはPackage Metadata Database v3のデータをGoogle Cloud StorageからCloudflare R2に移行しました。
v3データを読み取るインスタンスは引き続き配信サービスにリクエストを送信しますが、配信サービスはCloudflare R2上のダウンロードリンクを返すようになりました。データと同期の仕組みに変更はありません。

GitLabがv3データを読み取る対象は以下のとおりです。

- マルウェアアドバイザリ（GitLab 19.3以降）
- ライセンス（GitLab 19.4以降）
- セキュリティアドバイザリ（GitLab 19.7以降）

それ以前のGitLabバージョン、およびすべてのバージョンにおけるCVEエンリッチメントは、引き続き`storage.googleapis.com`からダウンロードします。

この移行が影響するのは、アウトバウンドトラフィックを制限しているインスタンスのみです。該当する場合は、`852e9d53d0f8adbd9205389356f2303d.r2.cloudflarestorage.com`を許可してください。オフラインインスタンスの場合は、データをダウンロードするマシン上で許可してください。ホストがブロックされている場合、データの更新が停止します。確認するには、[各データセットの最終同期日時を確認](../../../user/application_security/detect/package-metadata-database.md#check-when-a-dataset-last-synchronized)してください。
