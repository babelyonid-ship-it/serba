---
title: アップグレード前にデータベースの問題を検出する
stage: database_excellence
level: secondary
tier: [ Free, Premium, Ultimate ]
offering: [ self_managed ]
documentation_link: "../../../update/plan_your_upgrade/#check-database-health"
work_item: "https://gitlab.com/groups/gitlab-org/-/work_items/23918"
categories: [ Database ]
weight: 50
---

インデックスの欠落、誤ったスキーマに存在するGitLabオブジェクト、またはクリーンアップのバックログにより、アップグレードの途中でデータベースマイグレーションが失敗することがあります。
**管理者**エリアでは、アップグレードの前後にデータベースを確認できます。

- GitLab 19.6以降では、**データベースのアップグレード前チェック**を使用して、テーブル、インデックス、外部キー、シーケンスの欠落、および検索パスの複数のスキーマに存在するGitLabオブジェクトを検出できます。
- GitLab 19.7以降では、**データベース診断**を使用して、保留中のマイグレーションを確認し、アップグレードが完了していることを確認できます。
  このページには、ルーズ外部キーのバックログチェックも含まれており、削除されたレコードのクリーンアップが遅延している場合に警告を表示します。
