---
stage: Security Governance
group: AI Control Plane
info: To determine the technical writer assigned to the Stage/Group associated with this page, see <https://handbook.gitlab.com/handbook/marketing/product-and-technical-marketing/technical-writing/#assignments>
description: GitLab Duoへのアクセスを設定します。
title: GitLab Duoへのアクセスを設定する
---

{{< details >}}

- プラン: [Free](../../../subscriptions/gitlab_credits.md#for-the-free-tier)、Premium、Ultimate
- 提供形態: GitLab.com、GitLab Self-Managed、GitLab Dedicated

{{< /details >}}

{{< history >}}

- GitLab 18.8で[導入](https://gitlab.com/gitlab-org/gitlab/-/issues/583909)されました。

{{< /history >}}

グループに対して[GitLab Duoをオンまたはオフ](../../../user/duo_agent_platform/turn_on_off.md#turn-gitlab-duo-on-or-off)にしたり、1つ以上のグループに対してGitLab Duoへのアクセスを制限したりできます。

## GitLab Duoへのアクセスを制限する {#restrict-access-to-gitlab-duo}

{{< history >}}

- GitLab 18.10でデフォルトの**グループなし**ルールが[導入](https://gitlab.com/gitlab-org/gitlab/-/merge_requests/225728)されました。
- **メンバーアクセス**セクションと**グループなし**ルールは、GitLab 18.11で[名称変更](https://gitlab.com/gitlab-org/gitlab/-/merge_requests/229785)されました。
- GitLab 19.5のGitLab Self-ManagedとGitLab Dedicatedで、サブグループを選択する機能が`duo_admin_access_rules_subgroups`[機能フラグ](../../feature_flags/_index.md)とともに[導入](https://gitlab.com/gitlab-org/gitlab/-/merge_requests/255453)されました。デフォルトでは有効になっています。

{{< /history >}}

> [!flag]
> この機能の利用可否は、機能フラグによって制御されます。詳細については、履歴を参照してください。

{{< tabs >}}

{{< tab title="GitLab.com" >}}

前提条件: 

- トップレベルグループのオーナーロール。

トップレベルグループに対してGitLab Duoへのアクセスを制限するには:

1. 上部のバーで、**検索または移動先**を選択して、グループを見つけます。
1. 左側のサイドバーで、**設定** > **GitLab Duo**を選択します。
1. **設定の変更**を選択します。
1. **グループメンバーシップに基づいてアクセス権を制限する**で、**グループを追加**を選択します。
1. ドロップダウンリストからグループを選択します。

   最初のグループを選択すると、デフォルトの**すべての対象ユーザー**ルールも追加されます。このルールを使用して、他のすべてのユーザーのアクセスを設定できます。このルールは、グループがGitLab Duo Non-AgenticまたはGitLab Duo Agent Platformのどちらにもアクセスできなくなり、既存のグループがすべて削除されると、自動的に削除されます。

1. グループの直接メンバーがGitLab Duo Non-AgenticとGitLab Duo Agent Platformにアクセスできるかどうかを選択します。
1. **変更を保存**を選択します。

これらの設定は、次のユーザーに適用されます:

- **グループメンバーシップに基づいてアクセス権を制限する**で設定されたグループのいずれかの直接のメンバーであり、トップレベルグループ内のプロジェクトまたはサブグループでAIアクションを実行するユーザー。
- トップレベルグループを[デフォルトのGitLab Duoネームスペース](../../../user/profile/preferences.md#set-a-default-gitlab-duo-namespace)として設定しており、AIアクションが実行されるトップレベルグループのメンバーではないユーザー。

アクセス制御を設定する際には、トップレベルグループの直接のサブグループのみを選択できます。アクセス制御ルールでは、ネストされたサブグループを使用することはできません。

{{< /tab >}}

{{< tab title="GitLab Self-ManagedおよびGitLab Dedicatedの場合" >}}

前提条件: 

- 管理者アクセス権があること。

インスタンスに対してGitLab Duoへのアクセスを制限するには:

1. 右上隅で、**管理者**を選択します。
1. 左側のサイドバーで、**GitLab Duo**を選択します。
1. **設定の変更**を選択します。
1. **グループメンバーシップに基づいてアクセス権を制限する**で、次の操作を行います:
   - 既存のグループを追加するには、**グループを追加**を選択します。
   - 新しいグループを作成するには、**グループを作成**を選択します。
1. ドロップダウンリストからグループを選択します。

   最初のグループを選択すると、デフォルトの**すべての対象ユーザー**ルールも追加されます。このルールを使用して、他のすべてのユーザーのアクセスを設定できます。このルールは、グループがGitLab Duo Non-AgenticまたはGitLab Duo Agent Platformのどちらにもアクセスできなくなり、既存のグループがすべて削除されると、自動的に削除されます。

1. グループの直接メンバーがGitLab Duo Non-AgenticとGitLab Duo Agent Platformにアクセスできるかどうかを選択します。
1. **変更を保存**を選択します。

これらの設定は、**グループメンバーシップに基づいてアクセス権を制限する**で設定されたグループのいずれかの直接メンバーであるユーザーに適用されます。

アクセス制御を設定する際には、任意のトップレベルグループまたはサブグループを選択できます。アクセスの可否に関する判定結果はユーザーごとにキャッシュされるため、アクセスルールの変更が反映されるまでに最大5分かかる場合があります。

{{< /tab >}}

{{< /tabs >}}

グループメンバーシップを手動で管理しない場合は、[LDAPまたはSAMLを使用してメンバーシップを同期](#synchronize-group-membership)できます。

### グループメンバーシップ {#group-membership}

ユーザーが複数のグループに割り当てられている場合、そのユーザーは割り当てられたすべてのグループで許可されている機能にアクセスできます。たとえば、ユーザーがグループAでGitLab Duo Non-Agenticに、グループBでGitLab Duo Agent Platformにアクセスできる場合、両方の機能セットにアクセスできます。

**すべての対象ユーザー**ルールが設定されている場合、次のユーザーはGitLab Duo Non-AgenticとGitLab Duo Agent Platformの両方にアクセスできます:

- GitLab.com: トップレベルグループのすべてのメンバー。
- GitLab Self-Managed: すべてのユーザー。

追加の制御（トップレベルグループまたはインスタンスで機能を無効にする設定など）は引き続き適用されます。

#### グループメンバーシップを同期する {#synchronize-group-membership}

認証にLDAPまたはSAMLを使用する場合は、グループメンバーシップを自動的に同期できます:

1. GitLab Duo Agent Platformユーザーを表すグループを含むように、LDAPまたはSAMLプロバイダーを設定します。
1. GitLabで、そのグループがLDAPまたはSAMLプロバイダーにリンクされていることを確認します。
1. プロバイダー側のグループでユーザーが追加または削除されると、グループメンバーシップが自動的に更新されます。

詳細については、以下を参照してください:

- [LDAPグループ同期](../../auth/ldap/_index.md)
- [GitLab Self-ManagedのSAML](../../../integration/saml.md)
- [GitLab.comのSAML](../../../user/group/saml_sso/_index.md)

## アクセス制御を使用する {#using-access-control}

アクセス制御は、段階的なロールアウトやテストと検証に利用できます。

### 段階的なロールアウト {#phased-rollouts}

GitLab Duoの段階的なロールアウトを実施するには:

1. パイロットユーザーのグループを作成します（例: `engineering/duo-pilot`）。
1. 一部のユーザーをこのグループに追加します。
1. 機能の検証やユーザーのトレーニングを進めながら、グループにユーザーを徐々に追加します。
1. 全面的なロールアウトの準備ができたら、すべてのユーザーをこのグループに追加します。

### テストと検証 {#testing-and-validation}

制御された環境でGitLab Duoの機能をテストするには:

1. テスト専用のグループを作成します（例: `agent-testers`）。
1. テスト用のグループまたはプロジェクトを作成します。
1. `agent-testers`グループにテストユーザーを追加します。
1. 広範なロールアウトの前に、機能を検証し、ユーザーをトレーニングします。

## トラブルシューティング {#troubleshooting}

### ユーザーがGitLab Duo機能にアクセスできない {#user-cannot-access-gitlab-duo-features}

以下の場合、ユーザーはGitLab Duo機能にアクセスできません:

- グループに対してGitLab Duo Non-AgenticまたはGitLab Duo Agent Platformへのアクセスが設定されていない。
- グループに対してGitLab Duo Non-AgenticまたはGitLab Duo Agent Platformへのアクセスが設定されているが、次のいずれかに該当する:
  - ユーザーがグループの直接メンバーではない。
  - **すべての対象ユーザー**ルールが設定されていない。

この問題を解決するには、次のいずれかを実行します:

- 設定済みのグループのいずれかに、ユーザーを直接メンバーとして追加します。
- **すべての対象ユーザー**にGitLab Duo Non-AgenticまたはGitLab Duo Agent Platformへのアクセス権を付与します。
- グループメンバーシップに基づくアクセスルールをすべて削除します。

### 特定のグループでGitLab Duoサイドバーが表示されない {#gitlab-duo-sidebar-does-not-display-for-certain-groups}

GitLab 18.8以前のバージョンでは、グループにGitLab Duo Agent Platformへのアクセス権を付与しても、GitLab Duo Non-Agenticへのアクセス権を付与しない場合、そのグループのメンバーにはGitLab Duoのサイドバーが表示されません。回避策として、グループがGitLab Duo Non-AgenticとGitLab Duo Agent Platformの両方にアクセスできるようにしてください。

この問題を解決するには、GitLab 18.9以降にアップグレードしてください。
