---
title: オフラインインスタンスの使用状況レポート
tier: [ Premium, Ultimate ]
offering: [ self_managed ]
stage: fulfillment
documentation_link: "../../../administration/license_usage/#usage-report"
work_item: "https://gitlab.com/gitlab-org/gitlab/-/merge_requests/272049"
categories: [ Consumables Cost Management ]
level: secondary
---

オフラインインスタンスはGitLabに使用状況データを送信できないため、代わりに使用状況レポートをアップロードします。
以前のバージョンのGitLabでは、使用状況レポートのエクスポートはデフォルトで無効になっており、本番環境での使用には対応していませんでした。

使用状況レポートのエクスポートは、オフラインライセンスまたはライセンスファイルでアクティベートされたインスタンスに対して、デフォルトで有効になりました。
毎月、**管理者** > **サブスクリプション**からレポートをエクスポートし、月末から2営業日以内にカスタマーポータルにアップロードしてください。

レポートは、日次の使用状況合計と各日の最大請求対象ユーザー数を含むJSONファイルです。
ユーザー名、メールアドレス、ユーザーIDは含まれません。

この機能はベータ版です。

詳細については、[使用状況レポート](../../../administration/license_usage.md#usage-report)を参照してください。
