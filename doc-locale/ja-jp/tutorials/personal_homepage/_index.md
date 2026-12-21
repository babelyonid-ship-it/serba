---
stage: Growth
group: Engagement
info: For assistance with this tutorial, see <https://handbook.gitlab.com/handbook/marketing/product-and-technical-marketing/technical-writing/#assignments-to-other-projects-and-subjects>.
title: 'チュートリアル: パーソナルホームページを使用する'
---

{{< details >}}

- プラン: Free、Premium、Ultimate
- 提供形態: GitLab.com、GitLab Self-Managed、GitLab Dedicated

{{< /details >}}

{{< history >}}

- GitLab 18.1で`personal_homepage`[フラグ](../../administration/feature_flags/_index.md)とともに[導入](https://gitlab.com/gitlab-org/gitlab/-/issues/546151)されました。デフォルトでは無効になっています。
- GitLab 18.4で一部のユーザーを対象に[GitLab.comで有効](https://gitlab.com/gitlab-org/gitlab/-/issues/554048)になりました。
- GitLab 18.5の[GitLab.com、GitLab Self-Managed、およびGitLab Dedicatedで有効](https://gitlab.com/groups/gitlab-org/-/epics/17932)になりました。
- 最近閲覧したWikiページ:
  - GitLab 19.0で、`recently_viewed_wiki_pages`という名前の[フラグで](../../administration/feature_flags/_index.md)[導入](https://gitlab.com/gitlab-org/gitlab/-/merge_requests/233014)されました。デフォルトでは無効になっています。
  - GitLab 19.1で[一般提供](https://gitlab.com/gitlab-org/gitlab/-/work_items/597889)になりました。機能フラグ`recently_viewed_wiki_pages`は削除されました。

{{< /history >}}

<!-- vale gitlab_base.FutureTense = NO -->

パーソナルホームページには、関連するすべての情報が1か所に集約されます。注意が必要な新しい作業アイテムをすばやく特定したり、前回中断したところから作業を再開したりできます。

このチュートリアルでは、ホームページの操作方法と、ホームページを最大限に活用する方法について説明します。

## はじめる前 {#before-you-begin}

環境設定で、[個人ホームページ](../../user/profile/preferences.md#choose-your-homepage)をデフォルトのホームページとして設定します。

## ホームページにアクセスする {#access-the-homepage}

GitLabのどこからでも、パーソナルホームページにアクセスできます:

- 左側のサイドバーの上部で、**ホームページ**を選択します。
- 上部のバーで、**検索または移動先**を選択して、**マイワーク**を選択してから**ホーム**を選択します。

## ホームページのレイアウト {#layout-of-the-homepage}

上部付近でアバターを選択して、自分のステータスを設定します。ステータスを設定している場合、アバターにはステータスバッジと絵文字が表示されます。アバターにカーソルを合わせるとステータステキストを確認できます。

アバターの下で、関与しているマージリクエストとイシューの数を表示します。

**注意が必要なアイテム**リストには、自分の対応が必要なGitLab全体の作業アイテムがすべて表示されます。

**最新の更新をフォロー**フィードには、GitLab全体での自分のアクティビティと、関心のある特定のプロジェクトやユーザーのアクティビティが表示されます。

ホームページの右側には、最近表示したアイテムや頻繁にアクセスするプロジェクトへのクイックリンクがあります。

## ホームページで一日を始める {#use-the-homepage-to-start-your-day}

ホームページを使用して、その日の作業を始める方法をいくつかご紹介します:

1. **注意が必要なアイテム**リストのフィルターを使用して、自分にとって最も重要なイベントを表示します。たとえば、パイプラインの失敗が原因でブロックされているマージリクエストを確認するには、フィルターのドロップダウンリストから**ビルド失敗**を選択します。
1. ホームページの上部付近で**レビュー待ちのマージリクエスト**を選択し、自分のレビューが必要なマージリクエストを表示し、他のユーザーのブロックを解除できます。

また、あなたが取り組んできたことを追跡することもできます。たとえば、次のようにします:

1. **最新の更新をフォロー**セクションで、自分の**アクティビティ**フィルターを使用して最近の作業を確認します。リンクを選択すると、イシューまたはマージリクエストに直接移動し、前回中断したところから再開できます。
1. 右側の**クイックアクセス**ウィジェットで:
   - **最近表示したもの**を選択して、最近アクセスしたイシュー、マージリクエスト、エピック、Wikiページを確認します。
   - **プロジェクト**を選択して、頻繁にアクセスするプロジェクトとStar付きのプロジェクトを確認します。
     - プロジェクトタイプでフィルタリングするには、**表示オプション**（{{< icon name="preferences" >}}）を選択します。
   - 任意のリンクを選択して、作業していたアイテムにすばやく戻ります。

## チームのアクティビティとつながる {#stay-connected-with-team-activity}

プロジェクトで共同作業をしている場合は、プロジェクトにStarを付けると、後で見つけやすくなります。その後、ホームページを使用して、そのプロジェクトで起きていることの概要を確認できます。

プロジェクトにStarを付け、ホームページでそのアクティビティを表示するには:

1. 上部のバーで、**検索または移動先**を選択して、プロジェクトを見つけます。
1. ページ右上隅で、**Star付き**（{{< icon name="star" >}}）を選択します。
1. 左側のサイドバーの上部で、**ホームページ**を選択します。
1. **最新の更新をフォロー**セクションで、ドロップダウンリストから**Star付きのプロジェクト**を選択します。

チームとの共同作業をより効果的に行うため、他のGitLabユーザーをフォローし、そのユーザーが取り組んでいる作業を確認できます:

1. たとえば`https://gitlab.example.com/username`など、GitLabでユーザーのプロフィールに移動し、**フォローする**を選択します。または、GitLab内の任意の場所でユーザー名にカーソルを合わせると表示される小さなポップオーバーで、**フォローする**を選択します。
1. 左側のサイドバーの上部で、**ホームページ**を選択します。
1. **最新の更新をフォロー**セクションで、ドロップダウンリストから**フォロー中のユーザー**を選択します。

## 関連トピック {#related-topics}

ホームページから表示およびアクセスできるさまざまな作業アイテムについて詳しく説明しています。

- [To Doリスト](../../user/todos.md)
- [マージリクエスト](../../user/project/merge_requests/_index.md)
- [イシュー](../../user/project/issues/_index.md)
