---
stage: Software Supply Chain Security
group: Authentication
info: To determine the technical writer assigned to the Stage/Group associated with this page, see https://handbook.gitlab.com/handbook/marketing/product-and-technical-marketing/technical-writing/#assignments
title: GitLabでOIDC/OAuthをテストする
---

{{< details >}}

- プラン: Free、Premium、Ultimate
- 提供形態: GitLab Self-Managed

{{< /details >}}

GitLabでOIDC/OAuthをテストするには、次の作業を行う必要があります。

1. [OIDC/OAuthを有効にする](#enable-oidcoauth-in-gitlab)
1. [クライアントアプリケーションでOIDC/OAuthをテストする](#test-oidcoauth-with-your-client-application)
1. [OIDC/OAuth認証を確認する](#verify-oidcoauth-authentication)

## 前提要件 {#prerequisites}

GitLabでOIDC/OAuthをテストするには、次の条件を満たしている必要があります。

- パブリックアクセスが可能なインスタンスがあること。
- そのインスタンスの管理者であること。
- OIDC/OAuthのテストに使用するクライアントアプリケーションがあること。

## GitLabでOIDC/OAuthを有効にする {#enable-oidcoauth-in-gitlab}

まず、GitLabインスタンスでOIDC/OAuthアプリケーションを作成する必要があります。これを行うには、次の手順を実行します:

1. 左側のサイドバーの下部で、**管理者**を選択します。[新しいナビゲーションをオン](../../user/interface_redesign.md#turn-new-navigation-on-or-off)にした場合は、右上隅でアバターを選択し、**管理者**を選択します。
1. **アプリケーション**を選択します。
1. **新しいアプリケーションを追加**を選択します。
1. 名前、リダイレクトURI、許可されているスコープなど、クライアントアプリケーションの詳細を入力します。
1. `openid`スコープが有効になっていることを確認します。
1. **アプリケーションを保存**を選択して、新しいOAuthアプリケーションを作成します。

## クライアントアプリケーションでOIDC/OAuthをテストする {#test-oidcoauth-with-your-client-application}

GitLabでOAuthアプリケーションを作成したら、それを使用してOIDC/OAuthをテストできます:

1. OIDC/OAuthのプレイグラウンドとして<https://openidconnect.net>を使用できます。
1. GitLabからサインアウトします。
1. クライアントアプリケーションにアクセスし、前の手順で作成したGitLab OAuthアプリケーションを使用して、OIDC/OAuthフローを開始します。
1. プロンプトに従ってGitLabにサインインし、クライアントアプリケーションがGitLabアカウントにアクセスすることを認可します。
1. OIDC/OAuthフローが完了すると、クライアントアプリケーションは、GitLabとの認証に使用できるアクセストークンを取得しているはずです。

## OIDC/OAuth認証を確認する {#verify-oidcoauth-authentication}

GitLabでOIDC/OAuth認証が正しく機能していることを確認するには、次のチェックを行います:

1. 前の手順で取得したアクセストークンが有効であり、GitLabとの認証に使用できることを確認します。これを行うには、認証用のアクセストークンを使用して、GitLabに対してテストAPIリクエストを送信します。次に例を示します:

   ```shell
   curl --header "Authorization: Bearer <access_token>" https://mygitlabinstance.com/api/v4/user
   ```

    `<access_token>`を、前の手順で取得した実際のアクセストークンに置き換えます。APIリクエストが成功し、認証済みユーザーに関する情報が返されたら、OIDC/OAuth認証は正しく機能しています。

1. OAuthアプリケーションで指定したスコープが正しく適用されていることを確認します。これを行うには、特定のスコープを必要とするAPIリクエストを送信し、想定どおりに成功または失敗するかを確認します。

以上です。これらの手順により、クライアントアプリケーションを使用して、GitLabインスタンスでのOIDC/OAuth認証をテストできます。
