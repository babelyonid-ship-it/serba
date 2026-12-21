---
stage: Runtime
group: Geo
info: To determine the technical writer assigned to the Stage/Group associated with this page, see https://handbook.gitlab.com/handbook/marketing/product-and-technical-marketing/technical-writing/#assignments
title: Geoの無効化
---

{{< details >}}

- プラン: Premium、Ultimate
- 提供形態: GitLab Self-Managed

{{< /details >}}

テスト後に通常のLinuxパッケージインストールセットアップに戻したい場合、またはディザスターリカバリーが発生し、Geoを一時的に無効にしたい場合は、これらの手順に従ってGeoセットアップを無効にできます。

正しく削除した場合、Geoを無効にすることと、セカンダリGeoサイトがないアクティブなGeo設定を持つこととの間に機能的な違いはないはずです。

Geoを無効化するには、次の手順に従います:

1. [すべてのセカンダリGeoサイトを削除する](#remove-all-secondary-geo-sites)。
1. [UIからプライマリサイトを削除](#remove-the-primary-site-from-the-ui)。
1. [セカンダリレプリケーションスロットを削除](#remove-secondary-replication-slots)。
1. [Geo関連の設定を削除](#remove-geo-related-configuration)。
1. [オプション。PostgreSQLの設定を元に戻して、パスワードを使用しIPでリッスンするようにする](#optional-revert-postgresql-settings-to-use-a-password-and-listen-on-an-ip)。

## すべてのセカンダリGeoサイトを削除する {#remove-all-secondary-geo-sites}

Geoを無効にするには、まずすべてのセカンダリGeoサイトを削除する必要があります。つまり、これらのサイトではレプリケーションはもう行われません。ドキュメントに従って[セカンダリGeoサイトを削除](remove_geo_site.md)できます。

使い続けたい現在のサイトがセカンダリサイトの場合は、まずそれをプライマリにプロモートする必要があります。[セカンダリサイトをプロモートする方法](../disaster_recovery/_index.md#step-2-promoting-a-secondary-site)の手順を使用してください。

## UIからプライマリサイトを削除する {#remove-the-primary-site-from-the-ui}

**プライマリ**サイトを削除するには、次の手順を実行します:

1. [すべてのセカンダリGeoサイトを削除する](remove_geo_site.md)。
1. 左側のサイドバーの下部で、**管理者**を選択します。
1. 左側のサイドバーの下部にある**Geo** > **ノード**を選択します。
1. **プライマリ**ノードの**削除**を選択します。
1. プロンプトが表示されたら**削除**を選択して確認します。

## セカンダリレプリケーションスロットを削除する {#remove-secondary-replication-slots}

セカンダリレプリケーションスロットを削除するには、プライマリGeoノードのPostgreSQLコンソール（`sudo gitlab-psql`）でいずれかのクエリを実行します:

- PostgreSQLクラスターが既にある場合は、同じクラスターからセカンダリデータベースを削除しないように、名前で個別のレプリケーションスロットをドロップします。次のコマンドですべての名前を取得し、各スロットを個別にドロップできます:

  ```sql
  SELECT slot_name, slot_type, active FROM pg_replication_slots; -- view present replication slots
  SELECT pg_drop_replication_slot('slot_name'); -- where slot_name is the one expected from the previous command
  ```

- すべてのセカンダリレプリケーションスロットを削除するには:

  ```sql
  SELECT pg_drop_replication_slot(slot_name) FROM pg_replication_slots;
  ```

## Geo関連の設定を削除する {#remove-geo-related-configuration}

1. プライマリGeoサイトの各ノードに対して、ノードにSSH接続してrootとしてサインインします:

   ```shell
   sudo -i
   ```

1. `/etc/gitlab/gitlab.rb`を編集し、`geo_primary_role`を有効にした行を削除して、Geo関連の設定を削除します:

   ```ruby
   ## In pre-11.5 documentation, the role was enabled as follows. Remove this line.
   geo_primary_role['enable'] = true

   ## In 11.5+ documentation, the role was enabled as follows. Remove this line.
   roles ['geo_primary_role']
   ```

1. これらの変更を行った後、変更を反映するために[GitLabを再設定](../../restart_gitlab.md#reconfigure-a-linux-package-installation)します。

## （オプション）PostgreSQL設定を元に戻してパスワードを使用しIPでリッスンするようにする {#optional-revert-postgresql-settings-to-use-a-password-and-listen-on-an-ip}

PostgreSQL固有の設定を削除してデフォルト（ソケットを使用）に戻したい場合は、`/etc/gitlab/gitlab.rb`ファイルから次の行を安全に削除できます:

```ruby
postgresql['sql_user_password'] = '...'
gitlab_rails['db_password'] = '...'
postgresql['listen_address'] = '...'
postgresql['md5_auth_cidr_addresses'] =  ['...', '...']
```
