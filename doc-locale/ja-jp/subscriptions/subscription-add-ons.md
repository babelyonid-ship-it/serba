---
stage: Fulfillment
group: Seat Management
info: To determine the technical writer assigned to the Stage/Group associated with this page, see <https://handbook.gitlab.com/handbook/marketing/product-and-technical-marketing/technical-writing/#assignments>
description: GitLab Duoサブスクリプションアドオンを検索し、シートを割り当てます。
title: GitLab Duoアドオン
---

{{< details >}}

- プラン: Premium、Ultimate
- 提供形態: GitLab.com、GitLab Self-Managed、GitLab Dedicated

{{< /details >}}

{{< history >}}

- GitLab 18.0でGitLab Duo Coreアドオンを含むように変更されました。
- GitLab 18.3でUIのGitLab Duo Non-Agentic Chatが[Coreに追加](https://gitlab.com/gitlab-org/gitlab/-/merge_requests/201721)されました。
- GitLab 18.4で[セルフマネージドインスタンスでのシート割り当てメールを無効にする機能を追加しました](https://gitlab.com/gitlab-org/gitlab/-/issues/557290)。

{{< /history >}}

GitLab Duoアドオンは、AIネイティブな機能でPremiumまたはUltimateサブスクリプションを拡張します。GitLab Duoを使用すると、開発ワークフローを迅速化し、反復的なコーディングタスクを削減し、プロジェクト全体にわたる、より深いインサイトを得られます。

3つのアドオンが利用可能です: GitLab Duo Core、Pro、Enterprise。

各アドオンでは、[一連のGitLab Duo機能](../user/gitlab_duo/feature_summary.md)にアクセスできます。

## GitLab Duo Core {#gitlab-duo-core}

{{< history >}}

- GitLab Duo Non-Agentic Chatへのアクセスは、2026年5月21日、GitLab 19.0の一部として、`no_duo_classic_for_duo_core_users`という名前の機能フラグにより、GitLab Duo Coreユーザーに対して削除されます。デフォルトでは有効になっています。

{{< /history >}}

次の条件を満たしている場合、GitLab Duo Coreが自動的に含まれます:

- GitLab 18.0以降。
- PremiumまたはUltimateサブスクリプション。

GitLab 17.11以前から利用している場合は、[GitLab Duo Coreの機能を有効にする](../user/gitlab_duo/turn_on_off.md#turn-gitlab-duo-core-on-or-off)必要があります。

GitLab 18.0以降の新規ユーザーの場合、GitLab Duo Coreの機能は自動的にオンになり、それ以上のアクションは必要ありません。

GitLab Duo Coreにアクセスできるロールを確認するには、[GitLab Duoグループの権限](../user/permissions.md#group-gitlab-duo)を参照してください。

### GitLab Duo Self-Hosted {#gitlab-duo-self-hosted}

オフラインライセンスをお持ちの場合、GitLab Duo CoreはGitLab AIゲートウェイへの接続を必要とするため、GitLab Duo Self-Hostedでは利用できません。

オンラインライセンスを使用している場合は、GitLab Duo Self-Hostedと組み合わせてGitLab Duo Coreを使用できます。GitLab Duo Coreを使用するには、インスタンスのコード提案用にGitLab管理モデルを選択する必要があります。

### GitLab Duo Coreの制限 {#gitlab-duo-core-limits}

PremiumおよびUltimateのお客様の場合、GitLab Duo Coreにはコード提案へのアクセスが含まれ、GitLab 19.0以降ではGitLab Duo Agentic Chatへのアクセスも含まれます。

これらの機能へのアクセスには、[GitLab利用規約](https://about.gitlab.com/terms/)および[使用量課金](gitlab_credits.md)が適用されます。

GitLabは、これらの制限が施行される30日前に通知します。その時までに、組織の管理者は消費量を監視および管理するためのツールを持ち、追加の容量を購入できるようになります。

制限は、GitLab Duo ProまたはEnterpriseには適用されません。

### GitLab Duo Core機能アクセスの変更 {#changes-to-gitlab-duo-core-feature-access}

2026年5月21日以降、すべてのGitLabバージョンで、GitLab Duo CoreユーザーはGitLab Duo Non-Agentic Chatにアクセスできません。

代わりに、GitLab Duo Coreユーザーは、非エージェント型機能が行っていた質問への回答やタスクの実行に、次のGitLab Duo Agent Platform機能を使用できます:

- GitLab Duo Agentic Chat。
- 基本エージェント、カスタムエージェント、外部エージェント。
- 基本フローとカスタムフロー。
- GitLab Duoコード提案。

これらの機能を使用するには、[GitLabクレジット](gitlab_credits.md)が必要です。

Agent Platformの使用方法の詳細については、以下を参照してください:

- [GitLab Duo Chatプロンプトの例](../user/gitlab_duo_chat/example_prompts.md)
- [エージェント](../user/duo_agent_platform/agents/_index.md)
- [フロー](../user/duo_agent_platform/flows/_index.md)

## GitLab Duo ProおよびEnterprise {#gitlab-duo-pro-and-enterprise}

GitLab Duo ProおよびEnterpriseでは、シートを購入してチームメンバーに割り当てる必要があります。シートベースのモデルにより、チームの具体的なニーズに基づいて、機能アクセスとコスト管理を制御できます。

## GitLab Duo Agent Platform Self-Hosted {#gitlab-duo-agent-platform-self-hosted}

{{< details >}}

- 提供形態: GitLab Self-Managed

{{< /details >}}

{{< history >}}

- GitLab 18.8で導入。

{{< /history >}}

オフラインライセンスを使用している場合、Agent Platformでセルフホストモデルを使用するには、GitLab Duo Agent Platform Self-Hostedアドオンを購入する必要があります。

このアドオンをお持ちのお客様は、[使用量](gitlab_credits.md)ではなくシートに基づいて課金されます。

オンラインライセンスを使用しているお客様は、アドオンなしでAgent Platformのセルフホストモデルを使用でき、使用量に基づいて課金されます。

GitLab Duo Agent Platform Self-Hostedを購入するには、[GitLab営業チーム](https://about.gitlab.com/solutions/gitlab-duo-pro/sales/)にお問い合わせください。

## GitLab Duoを購入する {#purchase-gitlab-duo}

GitLab Duo Enterpriseを購入するには、[GitLab営業チーム](https://about.gitlab.com/solutions/gitlab-duo-pro/sales/)にお問い合わせください。

GitLab Duo Proのシートを購入するには、カスタマーポータルを使用するか、[GitLab営業チーム](https://about.gitlab.com/solutions/gitlab-duo-pro/sales/)にお問い合わせください。

ポータルを使用するには:

1. [GitLab Customers Portal](https://customers.gitlab.com/)にサインインします。
1. サブスクリプションカードで、縦方向の省略記号 ({{< icon name="ellipsis_v" >}}) を選択します。
1. **GitLab Duo Proを購入**を選択します。
1. GitLab Duoのシート数を入力します。
1. **購入の概要**セクションを確認します。
1. **支払い方法**ドロップダウンリストから、支払い方法を選択します。
1. **ライセンスを購入する**を選択します。

## 追加のGitLab Duoシートを購入する {#purchase-additional-gitlab-duo-seats}

グループネームスペースまたはGitLab Self-Managedインスタンス用に、GitLab Duo ProまたはGitLab Duo Enterpriseの追加のシートを購入できます。購入が完了すると、シートはサブスクリプション内のGitLab Duoシートの合計数に追加されます。

前提条件: 

- GitLab Duo ProアドオンまたはGitLab Duo Enterpriseアドオンを購入済みである必要があります。

### GitLab.comの場合 {#for-gitlabcom}

前提条件: 

- オーナーロールを持っている必要があります。

1. 上部のバーで、**検索または移動先**を選択して、グループを見つけます。
1. 左サイドバーで、**設定** > **GitLab Duo**を選択します。
1. **シートの利用**で、**シートを割り当てる**を選択します。
1. **ライセンスを購入する**を選択します。
1. カスタマーポータルの**シートの追加**フィールドに、シート数を入力します。この数は、グループネームスペースに関連付けられているサブスクリプションのシート数を超えることはできません。
1. **料金情報**セクションで、ドロップダウンリストから支払い方法を選択します。
1. **プライバシーポリシー**チェックボックスと**利用規約**チェックボックスをオンにします。
1. **ライセンスを購入する**を選択します。
1. **GitLab SaaS**タブを選択し、ページを更新します。

### GitLab Self-ManagedおよびGitLab Dedicatedの場合 {#for-gitlab-self-managed-and-gitlab-dedicated}

前提条件: 

- 管理者である必要があります。

1. [GitLabカスタマーポータル](https://customers.gitlab.com/)にサインインします。
1. サブスクリプションカードの**GitLab Duo Pro**セクションで**シートを追加**を選択します。
1. シート数を入力します。この数は、サブスクリプションのシート数を超えることはできません。
1. **購入の概要**セクションを確認します。
1. **支払い方法**ドロップダウンリストから、支払い方法を選択します。
1. **ライセンスを購入する**を選択します。

## GitLab Duoシートを割り当てる {#assign-gitlab-duo-seats}

前提条件: 

- GitLab Duo ProまたはEnterpriseアドオンを購入するか、アクティブなGitLab Duoトライアルをお持ちである必要があります。
- GitLab Self-ManagedおよびGitLab Dedicatedの場合:
  - GitLab Duo Proアドオンは、GitLab 16.8以降で利用可能です。
  - GitLab Duo Enterpriseアドオンは、GitLab 17.3以降でのみ利用できます。

GitLab Duo ProまたはEnterpriseを購入した後、アドオンへのアクセスを許可するために、ユーザーにシートを割り当てることができます。

### GitLab.comの場合 {#for-gitlabcom-1}

前提条件: 

- オーナーロールを持っている必要があります。

いずれかのプロジェクトまたはグループでGitLab Duo機能を使用するには、少なくとも1つのトップレベルグループで、そのユーザーをシートに割り当てる必要があります。

1. 上部のバーで、**検索または移動先**を選択して、グループを見つけます。
1. 左サイドバーで、**設定** > **GitLab Duo**を選択します。
1. **シートの利用**で、**シートを割り当てる**を選択します。
1. ユーザーの右側にある切替をオンにして、GitLab Duoシートを割り当てます。

ユーザーに確認メールが送信されます。

### GitLab Self-Managedの場合 {#for-gitlab-self-managed}

前提条件: 

- 管理者である必要があります。

1. 右上隅で、**管理者**を選択します。
1. 左側のサイドバーで、**GitLab Duo**を選択します。
   - **GitLab Duo**メニュー項目が表示されない場合は、購入後にサブスクリプションを同期します:
     1. 左側のサイドバーで、**サブスクリプション**を選択します。
     1. **サブスクリプションの詳細**の**最終同期**の右側で、サブスクリプションの同期（{{< icon name="retry" >}}）を選択します。
1. **シートの利用**で、**シートを割り当てる**を選択します。
1. ユーザーの右側にある切替をオンにして、GitLab Duoシートを割り当てます。

ユーザーに確認メールが送信されます。

- このメールを無効にするには、`sm_duo_seat_assignment_email`機能フラグを`false`に設定します。このフラグはデフォルトで有効になっています。

シートを割り当てた後、[GitLab Self-ManagedインスタンスでGitLab Duoがセットアップされていることを確認](../administration/gitlab_duo/configure/_index.md)します。

## GitLab Duoシートを一括で割り当ておよび削除する {#assign-and-remove-gitlab-duo-seats-in-bulk}

複数のユーザーに対して、シートを一括で割り当てたり削除したりできます。

### SAML Group同期 {#saml-group-sync}

GitLab.comグループでは、SAMLグループ同期を使用して[GitLab Duoシートの割り当てを管理](../user/group/saml_sso/group_sync.md#manage-gitlab-duo-seat-assignment)できます。

### GitLab.comの場合 {#for-gitlabcom-2}

1. 上部のバーで、**検索または移動先**を選択して、グループを見つけます。
1. 左サイドバーで、**設定** > **GitLab Duo**を選択します。
1. 右下で、ページの表示を**50**または**100**項目に調整して、選択可能なユーザー数を増やすことができます。
1. シートを割り当てるか削除するユーザーを選択します:
   - 複数のユーザーを選択するには、各ユーザーの左側にあるチェックボックスを選択します。
   - すべてを選択するには、テーブルの先頭にあるチェックボックスを選択します。
1. シートを割り当てるか削除します:
   - シートを割り当てるには、**シートを割り当てる**を選択し、次に**シートをアサイン**を選択して確定します。
   - ユーザーをシートから削除するには、**シートを消去**を選択し、次に**シートを消去**を選択して確定します。

### GitLab Self-Managedの場合 {#for-gitlab-self-managed-1}

前提条件: 

- 管理者である必要があります。
- GitLab 17.5以降が必要です。

1. 右上隅で、**管理者**を選択します。
1. 左側のサイドバーで、**GitLab Duo**を選択します。
1. 右下で、ページの表示を**50**件または**100**件に調整して、選択可能なユーザー数を増やすことができます。
1. シートを割り当てる、または削除するユーザーを選択します:
   - 複数のユーザーを選択するには、各ユーザーの左側にあるチェックボックスをオンにします。
   - すべてを選択するには、テーブルの先頭にあるチェックボックスをオンにします。
1. シートを割り当てる、または削除します:
   - シートを割り当てるには、**シートを割り当てる**を選択し、次に**シートを割り当てる**を選択して確定します。
   - ユーザーをシートから削除するには、**シートを削除**を選択し、次に**シートを削除**を選択して確定します。
1. ユーザーの右側にある切替をオンにして、GitLab Duoシートを割り当てます。

GitLab Self-Managedインスタンスの管理者は、[Rakeタスク](../administration/raketasks/user_management.md#bulk-assign-users-to-gitlab-duo)を使用してシートを一括で割り当てたり削除したりすることもできます。

#### LDAP設定でGitLab Duoシートを管理する {#managing-gitlab-duo-seats-with-ldap-configuration}

LDAPグループメンバーシップに基づいて、LDAP対応ユーザーにGitLab Duoシートを自動的に割り当てたり削除したりできます。

この機能を有効にするには、LDAP設定で[`duo_add_on_groups`プロパティを設定](../administration/auth/ldap/ldap_synchronization.md#gitlab-duo-add-on-for-groups)する必要があります。

`duo_add_on_groups`が設定されている場合、LDAP対応ユーザー間でのGitLab Duoシート管理における信頼できる唯一の情報源となります。詳細については、[シート割り当てワークフロー](../administration/duo_add_on_seat_management_with_ldap.md#seat-management-workflow)を参照してください。

この自動化されたプロセスにより、組織のLDAPグループ構造に基づいてGitLab Duoシートが効率的に割り当てられます。詳細については、[LDAPによるGitLab Duoアドオンシートの管理](../administration/duo_add_on_seat_management_with_ldap.md)を参照してください。

## 割り当て済みGitLab Duoユーザーを表示する {#view-assigned-gitlab-duo-users}

{{< history >}}

- 最終GitLab Duoアクティビティフィールドは、GitLab 18.0で[導入されました](https://gitlab.com/gitlab-org/gitlab/-/issues/455761)。

{{< /history >}}

前提条件: 

- GitLab Duo ProアドオンまたはEnterpriseアドオンを購入済みであるか、有効なGitLab Duoトライアルを利用している必要があります。

GitLab Duo ProまたはEnterpriseを購入した後、ユーザーにシートを割り当てることで、アドオンへのアクセスを付与できます。その後、割り当て済みのGitLab Duoユーザーの詳細を表示できます。

GitLab Duoシートの使用状況ページには、各ユーザーについて次の情報が表示されます:

- ユーザーの氏名とユーザー名
- シートの割り当てステータス
- 公開メールアドレス: ユーザーの公開プロファイルに表示されるメールアドレス。
- 最終GitLabアクティビティ: ユーザーがGitLabで最後に何らかの操作を行った日付。
- 最後のGitLab Duoアクティビティ: ユーザーが最後にGitLab Duo機能を使用した日付。GitLab Duoのアクティビティがあるたびに更新されます。

これらのフィールドでは、[GraphQL API](../api/graphql/reference/_index.md#addonuser)の`AddOnUser`型のデータが使用されます。

### GitLab.comの場合 {#for-gitlabcom-3}

前提条件: 

- オーナーロールを持っている必要があります。

1. 上部のバーで、**検索または移動先**を選択して、グループを見つけます。
1. 左サイドバーで、**設定** > **GitLab Duo**を選択します。
1. **シートの利用**で、**シートを割り当てる**を選択します。
1. フィルターバーから**割り当て済みシート**を選択し、次に**はい**を選択します。
1. ユーザーリストは、GitLab Duoシートが割り当てられたユーザーのみにフィルターされます。

### GitLab Self-Managedの場合 {#for-gitlab-self-managed-2}

前提条件: 

- 管理者である必要があります。
- GitLab 17.5以降が必要です。

1. 右上隅で、**管理者**を選択します。
1. 左側のサイドバーで、**GitLab Duo**を選択します。
   - **GitLab Duo**メニュー項目が表示されない場合は、購入後にサブスクリプションを同期します:
     1. 左側のサイドバーで、**サブスクリプション**を選択します。
     1. **サブスクリプションの詳細**の**最終同期**の右側で、サブスクリプションの同期（{{< icon name="retry" >}}）を選択します。
1. **シートの利用**で、**シートを割り当てる**を選択します。
1. GitLab Duoシートが割り当てられたユーザーで絞り込むには、**ユーザーをフィルター**バーで**割り当て済みシート**を選択し、次に**はい**を選択します。
1. ユーザーリストは、GitLab Duoシートが割り当てられたユーザーのみにフィルターされます。

## シートを自動的に削除する {#automatic-seat-removal}

GitLab Duoアドオンシートは、対象となるユーザーのみがアクセスできるようにするため、自動的に削除されます。これは、次の場合に行われます:

- シートの超過
- ブロック、BAN、無効化されたユーザー

### サブスクリプションの有効期限が切れた場合 {#at-subscription-expiration}

GitLab Duoアドオンを含むサブスクリプションの有効期限が切れた場合でも、シート割り当ては28日間保持されます。この28日間の期間中にサブスクリプションが更新されるか、GitLab Duoを含む新しいサブスクリプションが購入された場合、ユーザーは自動的に再割り当てされます。それ以外の場合、シート割り当ては削除され、ユーザーは再割り当てる必要があります。

### シート超過の場合 {#for-seat-overages}

購入済みのGitLab Duoアドオンシート数が減った場合、サブスクリプションで利用できるシート数に合わせて、シートの割り当てが自動的に削除されます。

例: 

- 50シートのGitLab Duo Proサブスクリプションがあり、すべてのシートが割り当て済みであるとします。
- サブスクリプションを30シートで更新します。サブスクリプションのシート数を超過している20人のユーザーは、GitLab Duo Proシートの割り当てから自動的に削除されます。
- 更新前にGitLab Duo Proシートを割り当てていたユーザーが20人だけだった場合、シートの削除は行われません。

次の条件に基づき、以下の順序で、削除対象となるシートが選択されます:

1. コード提案をまだ使用していないユーザー。直近で割り当てられたユーザーから順に選択されます。
1. コード提案を使用したことがあるユーザー。コード提案の使用時期が最も古いユーザーから順に選択されます。

### ブロック、BAN、および無効化されたユーザーの場合 {#for-blocked-banned-and-deactivated-users}

1日に1回または2回、CronJobがGitLab Duoシートの割り当てを確認します。GitLab Duoシートを割り当てられているユーザーがブロック、BAN、または無効化された場合、そのユーザーのGitLab Duo機能へのアクセスは自動的に削除されます。

シートが削除されると、利用可能になり、新しいユーザーに再割り当てることができます。

## トラブルシューティング {#troubleshooting}

### UIを使用してユーザーにシートを割り当てることができない {#unable-to-use-the-ui-to-assign-seats-to-your-users}

**使用量クォータ**ページで次の両方が発生している場合、UIを使用してユーザーにシートを割り当てることはできません:

- **シート**タブが読み込まれない。
- 次のエラーメッセージが表示される:

  ```plaintext
  An error occurred while loading billable members list.
  ```

回避策として、[このスニペット](https://gitlab.com/gitlab-org/gitlab/-/snippets/3763094)内のGraphQLクエリを使用して、ユーザーにシートを割り当てることができます。
