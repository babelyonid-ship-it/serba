---
stage: Shared responsibility based on functional area
group: Shared responsibility based on functional area
info: To determine the technical writer assigned to the Stage/Group associated with this page, see <https://handbook.gitlab.com/handbook/marketing/product-and-technical-marketing/technical-writing/#assignments>
gitlab_dedicated: no
title: GitLabパフォーマンスモニタリング
---

{{< details >}}

- プラン: Free、Premium、Ultimate
- 提供形態: GitLab Self-Managed

{{< /details >}}

GitLabパフォーマンスモニタリングを使用すると、ユーザーに影響が及ぶ前にパフォーマンスのボトルネックを検出できます。応答時間の低下やメモリの問題が発生した場合は、SQLクエリ、Ruby処理、システムリソースに関する詳細なメトリクスから正確な原因を特定します。

パフォーマンスモニタリングを導入している管理者は、問題がインスタンス全体に波及する前に、潜在的な問題を即座にアラートで把握できます。トランザクション時間、クエリの実行パフォーマンス、メモリ使用量を追跡することで、組織に最適なGitLabのパフォーマンスを維持できます。

GitLabパフォーマンスモニタリングの設定方法の詳細については、以下を参照してください:

- [Prometheusドキュメント](../prometheus/_index.md)。
- [Grafana設定](grafana_configuration.md)。
- [パフォーマンスバー](performance_bar.md)。

収集されるメトリクスには2種類あります:

1. トランザクション固有のメトリクス。
1. サンプリングされたメトリクス。

## トランザクションメトリクス {#transaction-metrics}

トランザクションメトリクスとは、単一のトランザクションに関連付けられるメトリクスです。これには、トランザクションの継続時間、実行されたSQLクエリのタイミング、HAMLビューのレンダリングに費やされた時間などの統計情報が含まれます。これらのメトリクスは、処理されたすべてのRackリクエストとSidekiqジョブについて収集されます。

## サンプリングされたメトリクス {#sampled-metrics}

サンプリングされたメトリクスとは、単一のトランザクションに関連付けることができないメトリクスです。例としては、ガベージコレクションの統計情報や保持されているRubyオブジェクトなどがあります。これらのメトリクスは一定の間隔で収集されます。この間隔は2つの部分で構成されています:

1. ユーザーが定義した間隔。
1. 間隔に追加されるランダムに生成されたオフセット。同じオフセットを2回連続で使用することはできません。

実際の間隔は、定義された間隔の半分からその間隔の1.5倍の間になります。たとえば、ユーザーが定義した間隔が15秒の場合、実際の間隔は7.5から22.5の間のいずれかになります。この間隔は、プロセスの存続期間中、一度だけ生成して再利用するのではなく、サンプリングの実行のたびに再生成されます。

ユーザーが定義した間隔は、環境変数を使用して指定できます。以下の環境変数が認識されます:

- `RUBY_SAMPLER_INTERVAL_SECONDS`
- `DATABASE_SAMPLER_INTERVAL_SECONDS`
- `ACTION_CABLE_SAMPLER_INTERVAL_SECONDS`
- `PUMA_SAMPLER_INTERVAL_SECONDS`
- `THREADS_SAMPLER_INTERVAL_SECONDS`
- `GLOBAL_SEARCH_SAMPLER_INTERVAL_SECONDS`
- `PG_ASH_SAMPLER_INTERVAL_SECONDS`

## アクティブなセッションの履歴 {#active-session-history}

{{< details >}}

- プラン: Free、Premium、Ultimate
- 提供形態: GitLab Self-Managed
- ステータス: 実験的機能

{{< /details >}}

{{< history >}}

- GitLab 19.5で[実験](../../../policy/development_stages_support.md)として導入されました。
- サンプル間隔が変更されたときに収集した履歴を削除するよう、GitLab 19.6で[変更](https://gitlab.com/gitlab-org/gitlab/-/merge_requests/264876)されました。

{{< /history >}}

アクティブなセッションの履歴は、メインデータベースの`pg_stat_activity`をサンプリングするため、過去のある時点でデータベースが何をしていたかを確認できます。GitLabはサンプルを収集して保存するために[pg_ash](https://github.com/NikolayS/pg_ash)をベンダー提供しています。

この機能は実験段階であり、本番環境での使用には対応していません。まず本番環境以外でテストしてください。

`pg_ash`はデフォルトではインストールされておらず、サンプリングもデフォルトでオフになっています。

前提条件: 

- GitLabが接続に使用するデータベースユーザーには以下が必要です:
  - メインデータベースに対する`CREATE`権限
  - `pg_stat_activity`に対する`SELECT`権限、および`pg_stat_get_activity(integer)`に対する`EXECUTE`権限

PostgreSQLはデフォルトで`pg_stat_activity`権限をすべてのユーザーに付与します。権限が不足している場合、インストールのRakeタスクは停止し、データベースのスーパーユーザーとして実行すべき`GRANT`ステートメントを表示します。インストール後に`pg_stat_activity`権限が不足している場合、statusのRakeタスクは同じステートメントを表示します。

`pg_read_all_stats`ロールの権限がない場合、`pg_ash`はGitLabが接続に使用するデータベースユーザーのセッションのみをサンプリングします。PostgreSQLは、ロックを保持しているコンソールセッションなど、他のユーザーのセッションが何をしているかを隠します。この場合、インストールのRakeタスクは`GRANT`ステートメントを含む警告を表示します。`pg_read_all_stats`ロールは、すべてのデータベースユーザーのクエリと統計情報を読み取ることも許可します。

{{< tabs >}}

{{< tab title="Linuxパッケージ（Omnibus）" >}}

`pg_ash`をインストールするには:

```shell
sudo gitlab-rake gitlab:db:pg_ash:install
```

インストールを確認するには:

```shell
sudo gitlab-rake gitlab:db:pg_ash:status
```

`pg_ash`とその保持しているすべてのサンプルを削除するには:

```shell
sudo gitlab-rake gitlab:db:pg_ash:uninstall
```

{{< /tab >}}

{{< tab title="Helmチャート（Kubernetes）" >}}

`pg_ash`をインストールするには:

```shell
kubectl exec -it <toolbox-pod-name> -- gitlab-rake gitlab:db:pg_ash:install
```

インストールを確認するには:

```shell
kubectl exec -it <toolbox-pod-name> -- gitlab-rake gitlab:db:pg_ash:status
```

`pg_ash`とその保持しているすべてのサンプルを削除するには:

```shell
kubectl exec -it <toolbox-pod-name> -- gitlab-rake gitlab:db:pg_ash:uninstall
```

{{< /tab >}}

{{< tab title="Docker" >}}

`pg_ash`をインストールするには:

```shell
sudo docker exec -t <container-name> gitlab-rake gitlab:db:pg_ash:install
```

インストールを確認するには:

```shell
sudo docker exec -t <container-name> gitlab-rake gitlab:db:pg_ash:status
```

`pg_ash`とその保持しているすべてのサンプルを削除するには:

```shell
sudo docker exec -t <container-name> gitlab-rake gitlab:db:pg_ash:uninstall
```

{{< /tab >}}

{{< tab title="自己コンパイル（ソース）" >}}

`pg_ash`をインストールするには:

```shell
sudo -u git -H bundle exec rake gitlab:db:pg_ash:install RAILS_ENV=production
```

インストールを確認するには:

```shell
sudo -u git -H bundle exec rake gitlab:db:pg_ash:status RAILS_ENV=production
```

`pg_ash`とその保持しているすべてのサンプルを削除するには:

```shell
sudo -u git -H bundle exec rake gitlab:db:pg_ash:uninstall RAILS_ENV=production
```

{{< /tab >}}

{{< /tabs >}}

各GitLabバージョンは1つの`pg_ash`バージョンをサポートします。{{< ui text="アクティブなセッションの履歴" >}}タブに、このバージョンのGitLabが別の`pg_ash`バージョンを必要としている旨が表示された場合（GitLabをアップグレードした後などに発生します）、`pg_ash`をアンインストールして再度インストールしてください。アンインストールするとすべてのサンプルが削除されます。

サンプリングを有効にするには:

1. 管理者アクセス権を持つユーザーとしてサインインします。
1. 右上隅で、**管理者**を選択します。
1. 左側のサイドバーで、**設定** > **メトリクスとプロファイリング**を選択します。
1. **アクティブなセッションの履歴**セクションを展開します。
1. **セッションのサンプリングを有効にする**チェックボックスを選択します。
1. オプション。**サンプルインターバル(秒)**を変更します。デフォルトは1秒です。
1. **変更を保存**を選択します。

Sidekiqプロセス内のバックグラウンドスレッドがサンプルを取得します。一度にサンプリングを行うプロセスは1つのみであるため、設定した間隔はインスタンス全体の間隔になります。サンプリングにはGitLab Prometheusメトリクスエンドポイントが必要であり、これはデフォルトで有効になっています。サンプリングはSidekiqが停止すると停止するため、再起動やデプロイによってサンプルが失われる可能性があります。3回連続でサンプリングに失敗すると、約90秒間はどのプロセスも再試行しません。

どちらの設定の変更も再起動なしで適用されますが、即座には反映されません。各Sidekiqプロセスは最大90秒以内に新しい値を読み取ります。

> [!warning]
> 新しいサンプル間隔が適用されると、GitLabはこれまでに収集したすべてのサンプルとサマリーを削除します。異なる間隔で取得されたサンプルは比較できません。間隔を変更したときにすでにサンプリングがオフになっている場合、サンプリングを再度オンにしたときにGitLabはそれらを削除します。

`PG_ASH_SAMPLER_INTERVAL_SECONDS`は、Sidekiqプロセスがサンプリングプロセスを引き継ぐべきかどうかを確認する頻度を設定します。サンプル間隔を設定するものではありません。

### アクティブなセッションの履歴を表示する {#view-active-session-history}

{{< history >}}

- GitLab 19.6で[実験](../../../policy/development_stages_support.md#experiment)として[導入](https://gitlab.com/gitlab-org/gitlab/-/work_items/608101)されました。

{{< /history >}}

時間範囲、待機イベントの種類、原因となったクエリ別に、メインデータベースの負荷を表示します。

前提条件: 

- 管理者アクセス権があること。
- `pg_ash`がインストールされていること。新しいアクティビティを記録するには、セッションのサンプリングをオンにする必要があります。

アクティブなセッションの履歴を表示するには:

1. 右上隅で、{{< ui text="管理者" >}}を選択します。
1. 左側のサイドバーで、{{< ui text="モニタリング" >}} > {{< ui text="データベース診断" >}}を選択します。
1. {{< ui text="アクティブなセッションの履歴" >}}タブを選択します。
1. オプション。{{< ui text="時間範囲" >}}ドロップダウンリストから、時間範囲を選択します。デフォルトは過去1時間です。開始と終了を選択するには、{{< ui text="カスタム" >}}を選択し、{{< ui text="From" >}}および{{< ui text="To" >}}の日時を選択します。

時間範囲は最大24時間で、最大30日前まで開始できます。61分未満の時間範囲は早く開始され、61分の長さになるように調整されます。データは`pg_ash_rollup_minute_worker`ジョブが集計した最後の分で終わるため、最新のデータは通常1～2分前のものです。このタブには以下が表示されます:

- {{< ui text="データベース負荷" >}}: 待機イベントの種類ごとに積み上げた、各分のアクティブなセッション数の平均を示すチャート。平均値が1の場合、1つのセッションが1分間丸々実行または待機したか、2つのセッションがそれぞれ30秒間実行または待機したことを意味します。
- {{< ui text="待機イベントの種類" >}}: 待機イベントの種類ごとの負荷の割合、およびアクティブなセッション数の平均とピーク。`CPU*`は、待機イベントなしでアクティブだったセッションをカウントします。これらのセッションはCPU上で実行されていたか、または待機イベントを報告しないPostgreSQLの一部で実行されていました。`Client`は、アプリケーションを待機しているとPostgreSQLが報告したセッション（トランザクション内でアイドル状態だったセッションを含む）をカウントします。`pg_ash`は、トランザクション外でアイドル状態のセッションをサンプリングしないため、アイドル状態の接続（接続プール内のものなど）は`Client`にカウントされません。`IdleTx`は、待機イベントなしでトランザクション内でアイドル状態だったとPostgreSQLが報告したセッションのみをカウントします。
- {{< ui text="上位のクエリ" >}}: すべての待機イベントの種類の中で最も負荷が高かったクエリ。待機イベントの種類の背後にあるクエリと同様に、このリストは最大10行であるため、割合の合計が100%未満になることがあります。

時間範囲が`pg_ash`内の最も古い分のサマリーより前から始まる場合（インストールした初日など）、`pg_ash`は代わりに時間単位のサマリーを読み取ります:

- 時間範囲は時間単位に拡大されます。現在の時間にはまだ時間単位のサマリーがないため、その負荷は表示されません。
- {{< ui text="データベース負荷" >}}チャートには、各時間の平均負荷が表示されます。現在の時間など、時間単位のサマリーがない時間は、ギャップとして表示されます。
- {{< ui text="アクティブなセッションのピーク" >}}には、{{< ui text="利用不可" >}}と表示されます。
- インストール前や現在の時間など、サマリー化されていないサンプルがない時間は、負荷なしとしてカウントされるため、サンプリングが実行されていたときの負荷よりも平均値が低くなります。

このタブにはプライマリデータベースのセッションのみが表示されるため、リードレプリカの負荷は表示されません。他のデータベースユーザーのセッションは、GitLabのデータベースユーザーが`pg_read_all_stats`ロールを持っている場合にのみ表示されます。

#### 待機イベントの種類の背後にあるクエリを表示する {#view-the-queries-behind-a-wait-event-type}

{{< history >}}

- GitLab 19.7で[導入](https://gitlab.com/gitlab-org/gitlab/-/merge_requests/266416)されました。

{{< /history >}}

待機イベントの種類の背後にあるクエリを表示するには:

1. 次のいずれかを実行します:
   - {{< ui text="待機イベントの種類" >}}タブで、待機イベントの種類を選択します。クエリは、時間範囲内でその待機イベントの種類の負荷が最も高かった5分間のものです。
   - {{< ui text="データベース負荷" >}}チャートでポイントを選択します。クエリは、選択したポイント周辺の5分間のもので、選択した待機イベントの種類についてのものです。積み上げ領域の上部を選択した場合、クエリはその数分間で最も負荷が高かった待機イベントの種類のものになります。その時間帯に負荷がある待機イベントの種類がない場合、何も開きません。この選択では、チャートの凡例で非表示にした待機イベントの種類は無視されます。

   クエリはドロワーに表示され、チャートにはそれらのクエリがどの分のものかがマークされます。
1. オプション。前後の数分を確認するには、ドロワー内で{{< ui text="前の5分間" >}}（{{< icon name="chevron-left" >}}）または{{< ui text="次の5分間" >}}（{{< icon name="chevron-right" >}}）を選択します。
1. ドロワーを閉じるには、**ドロワーを閉じる**（{{< icon name="close" >}}）を選択するか、<kbd>Escape</kbd>を押します。

これらのクエリは、読み取りに時間がかかる生のサンプルから取得されるため、一度に5分間分をカバーします。生のサンプルは、チャートやテーブルで使用されるサマリーよりも短い期間しか保持されません。それらの分の生のサンプルが削除されると、クエリは表示できなくなります。それぞれの保持期間については、[ロールアップと保持](#rollup-and-retention)を参照してください。

タブが時間単位のサマリーを読み取る場合、クエリは利用できません。時間範囲は少なくとも61分の長さであるため、インストール直後やサンプル間隔を変更した直後など、`pg_ash`に1時間を超える分のサマリーがない限り、これはすべての時間範囲で発生する可能性があります。クエリを表示するには、より後から始まる時間範囲を選択するか、しばらく待ってください。

#### クエリIDとテキスト {#query-ids-and-text}

`pg_ash`は、各アクティブセッションについてPostgreSQLが報告するクエリIDを記録します。PostgreSQLは、`compute_query_id`が`on`の場合、または`auto`であり`pg_stat_statements`ライブラリがロードされている場合にクエリIDを計算します。トランザクション内でアイドル状態のセッションの場合、PostgreSQLは`BEGIN`など、そのセッションが実行した最後のステートメントを報告します。セッションはアイドル状態の間、そのステートメントを実行していません。

クエリIDのない負荷は{{< ui text="クエリに関連付けられていません" >}}と表示されます。PostgreSQLは通常、クエリがテーブルロックを取得した後にのみクエリIDを割り当てるため、この負荷にはテーブルロックを待機しているクエリも含まれます。{{< ui text="上位のクエリ" >}}では、この行には各分の上位クエリに含まれていないクエリや、その分のサンプルが3つ未満のクエリからの負荷も含まれます。時間単位のサマリーでは、各時間の上位100件以外のクエリも含まれます。

クエリテキストは、メインデータベースの`pg_stat_statements`拡張機能から取得されます。クエリ、トランザクションコマンド、および`ALTER TABLE`、`CREATE INDEX`、`VACUUM`など、重いロックを保持する可能性のあるスキーマ変更やメンテナンスは、そのテキストを表示します。文字列や数値などの値は、たとえば`$1`のようにプレースホルダーとして表示されます。コメントは削除され、テーブル名や列名などの名前はそのまま表示されます。以下の場合、クエリは{{< ui text="クエリテキストを利用できません" >}}と表示されます:

- 拡張機能がインストールされていないか、クエリがすでに存在しません。
- ステートメントが`ALTER ROLE`やファイルへの`COPY`など、パスワードを含む可能性がある別の種類である場合。
- テキストにバックスラッシュが含まれている。`standard_conforming_strings`がオフになっている場合、バックスラッシュによって値の終了位置が変わることがあります。
- ステートメントが完了していない。`pg_stat_statements`は完了したステートメントのテキストのみを保存するため、ロックを待機中のスキーマ変更は、そのクエリIDのみを表示します。同じステートメントが完了した後、待機に費やした分も含めてテキストが表示されます。

収まりきらないクエリを読むには、{{< ui text="クエリの全文を表示" >}}を選択します。クエリテキストは1,000文字までに制限されています。

### アクティブなセッションの履歴レポートを作成する {#create-an-active-session-history-report}

{{< details >}}

- ステータス: 実験的機能

{{< /details >}}

{{< history >}}

- GitLab 19.7で[実験](../../../policy/development_stages_support.md#experiment)として[導入](https://gitlab.com/gitlab-org/gitlab/-/work_items/608101)されました。

{{< /history >}}

時間範囲におけるメインデータベースの負荷のレポートを作成します。レポートをターミナルで読むか、JSONファイルとして保存してサポートチケットに添付します。

このレポートには、{{< ui text="アクティブなセッションの履歴" >}}タブが時間範囲について表示する内容と、以下が含まれます:

- 要求した時間範囲内で最も負荷が高かった連続する2分間について、負荷が最も高かった最大3種類の待機イベントの種類の背後にあるクエリ。`pg_ash`がこれらのクエリを持つのは、その数分間の生のサンプルがある間のみであるため、インシデントの直後にレポートを作成してください。`pg_ash`が時間範囲について時間単位のサマリーを読み取る場合、レポートにはこれらのクエリは含まれません。
- レポートを作成した時点でデータを制限している要因。

レポートには以下が示されます:

- サンプリングがオンになっているかどうか。`pg_ash`が最後にサンプルを取得した時刻を含みます。
- サンプルにすべてのデータベースユーザーのセッションが含まれているかどうか。
- クエリテキストが利用可能かどうか。

前提条件: 

- `pg_ash`がインストールされていること。

過去1時間のレポートをテキストとして作成するには、以下のタスクを実行します:

{{< tabs >}}

{{< tab title="Linuxパッケージ（Omnibus）" >}}

```shell
sudo gitlab-rake gitlab:db:pg_ash:report
```

{{< /tab >}}

{{< tab title="Helmチャート（Kubernetes）" >}}

```shell
kubectl exec <toolbox-pod-name> -- gitlab-rake gitlab:db:pg_ash:report
```

{{< /tab >}}

{{< tab title="Docker" >}}

```shell
sudo docker exec <container-name> gitlab-rake gitlab:db:pg_ash:report
```

{{< /tab >}}

{{< tab title="自己コンパイル（ソース）" >}}

```shell
sudo -u git -H bundle exec rake gitlab:db:pg_ash:report RAILS_ENV=production
```

{{< /tab >}}

{{< /tabs >}}

レポートを変更するには、タスク名の後に以下の変数を追加します:

| 変数     | 説明 |
|--------------|-------------|
| `FROM`       | 時間範囲の開始。形式はISO 8601（`YYYY-MM-DDTHH:MM:SSZ`）です。 |
| `TO`         | 時間範囲の終了。形式はISO 8601（`YYYY-MM-DDTHH:MM:SSZ`）です。 |
| `FORMAT`     | JSONドキュメントを作成するには`json`。デフォルトは`text`です。 |
| `QUERY_TEXT` | レポートからクエリテキストを除外するには`false`。デフォルトは`true`です。 |

たとえば、Linuxパッケージインストールで2時間分のレポートをJSONファイルとして保存するには、以下のタスクを実行します:

```shell
sudo gitlab-rake gitlab:db:pg_ash:report FROM=2026-01-31T14:00:00Z TO=2026-01-31T16:00:00Z FORMAT=json > ash_report.json
```

このタスクは、レポートのみを標準出力に書き込み、レポートの一部ではないメッセージを標準エラー出力に書き込みます。クエリテキストを除き、レポートにはユーザー名、クライアントアドレス、ホスト名は含まれません。

アクティブなセッションの履歴またはクエリテキストの読み取りに時間がかかりすぎる場合はキャンセルされます。以下の場合、タスクはステータス`1`で終了します:

- レポートの一部を読み取れない。その部分はJSONドキュメント内の`Errors`または`errors`の下に記載されます。
- 変数が無効である。
- 時間範囲が`pg_ash`の最新の分のサマリーより後から始まっている。

`pg_ash`がインストールされていないか、GitLabがそのバージョンを読み取れない場合、タスクはステータス`0`で終了します。

テキストレポートは、タイムラインを最大61行で表示します。61分を超える時間範囲の場合、レポートは分を行にグループ化します。各行には、そのグループの平均値と最も負荷が高かった分が表示されます。サンプルがあるすべての分を取得するには、`FORMAT=json`を使用します。`pg_ash`が時間範囲について時間単位のサマリーを読み取る場合、どちらの形式でも各行は1時間になります。

JSONドキュメントには以下のフィールドがあります。`legend`フィールドは、各セクションと値について説明します。

| フィールド                      | 説明 |
|----------------------------|-------------|
| `schema_version`           | 形式のバージョン。 |
| `generated_at`             | レポートが作成された日時。 |
| `gitlab_version`           | GitLabのバージョン。 |
| `postgresql_version`       | PostgreSQLのバージョン。 |
| `pg_ash_version`           | インストールされている`pg_ash`のバージョン。 |
| `supported_pg_ash_version` | このバージョンのGitLabが読み取る`pg_ash`のバージョン。 |
| `database`                 | レポートが説明するデータベース。 |
| `installed`                | `pg_ash`がインストールされているかどうか。 |
| `supported`                | このバージョンのGitLabが、インストールされているバージョンの`pg_ash`を読み取るかどうか。`pg_ash`がインストールされていない場合は存在しません。 |
| `message`                  | ドキュメントにデータがない理由。`pg_ash`がインストールされていないか、サポートされていない場合に存在します。 |
| `window`                   | 要求した時間範囲、レポートが読み取った時間範囲、`pg_ash`がカバーした期間。 |
| `data_quality`             | データを制限している要因と警告。 |
| `errors`                   | 読み取れなかったレポートの部分。 |
| `read_duration_s`          | 各部分の読み取りにかかった秒数。 |
| `legend`                   | フィールドと値の説明。 |
| `limits`                   | 各リストの最大行数、クエリテキストの最大文字数、クエリテキストが含まれるかどうか。 |
| `total_avg_aas`            | 時間範囲内の負荷。 |
| `wait_event_types`         | 待機イベントの種類別の時間範囲内の負荷。 |
| `top_queries`              | 時間範囲内で最も負荷が高かったクエリ。 |
| `busiest_period`           | 時間範囲内で最も負荷が高かった分、その負荷、およびその背後にあるクエリ。 |
| `timeline`                 | サンプルがある各分、または`pg_ash`が時間単位のサマリーを読み取る場合は各時間の、待機イベントの種類別の負荷。 |

この機能が実験段階である間、形式は変更される可能性があります。フィールドはいつでも追加される可能性があります。`schema_version`フィールドは、フィールドが削除されたり、その意味が変更されたりした場合に変更されます。

#### テキストでのサンプル出力 {#sample-output-as-text}

```plaintext
Active session history report
Generated at 2026-11-23T10:52:17Z
GitLab 19.7.0, PostgreSQL 17.8, pg_ash 2.0-beta1, main database

Time range (UTC)
  Requested  2026-11-23T06:30:00Z to 2026-11-23T07:30:00Z
  Read       2026-11-23T06:29:00Z to 2026-11-23T07:30:00Z
  Covered    2026-11-23T06:29:00Z to 2026-11-23T07:30:00Z from rollup_1m

Data quality (when the report was created)
  Sampling turned on           yes
  All sessions sampled         yes
  Query text available         yes
  sample_interval              PT5S
  last_sample_ts               2026-11-23 10:52:15+00
  missed_samples               2
  skipped_samples              3
  insert_errors                0
  consecutive_rotate_failures  0
  raw_retention_start          2026-10-27 09:46:00+00
  rollup_1m_oldest             2026-11-05 17:24:00+00
  rollup_1m_newest             2026-11-23 10:41:00+00
  last_rollup_1m_ts            2026-11-23 10:42:00+00

Load by wait event type (average active sessions)
  Wait event type  Average  Peak   p99    Share
  ---------------  -------  -----  -----  ------
  Lock             3.60     11.83  11.78  74.35%
  Timeout          0.86     2.83   2.83   17.88%
  CPU*             0.36     1.75   1.63   7.40%
  IO               0.01     0.08   0.08   0.23%
  Client           0.00     0.25   0.18   0.08%
  IPC              0.00     0.17   0.12   0.06%

Top queries
  Query ID              Average  Peak   p99    Share   Query
  --------------------  -------  -----  -----  ------  --------------------------------------------------------------------------------
  -5437515161187323548  0.55     1.83   1.78   11.36%  SELECT count(*), pg_sleep($1) FROM builds WHERE id < $2
  2819966809402733923   0.32     1.17   1.17   6.69%   not available
  -8054442623989310696  0.31     1.25   1.23   6.50%   not available
  ...
  not attributed        3.14     10.17  10.12  64.92%

Timeline (average active sessions)
  Start (UTC)           Total  Lock   Timeout  CPU*  IO    Client  IPC
  --------------------  -----  -----  -------  ----  ----  ------  ----
  2026-11-23T06:29:00Z  6.42   4.67   1.33     0.42  0.00  0.00    0.00
  2026-11-23T06:30:00Z  7.66   5.83   1.33     0.50  0.00  0.00    0.00
  2026-11-23T06:31:00Z  6.92   5.25   1.25     0.42  0.00  0.00    0.00
  ...
  31 of 61 minutes have samples. The others are not listed.

Queries in the busiest minutes
  2026-11-23T06:56:00Z to 2026-11-23T06:58:00Z (UTC), 15.16 average active sessions
  Lock
    Query ID              Average  Peak   p99   Share   Query
    --------------------  -------  -----  ----  ------  -------------------------------------------------------------------------
    7412279102881225187   1.04     1.08   1.08  9.03%   ALTER TABLE builds ADD COLUMN IF NOT EXISTS status_reason text DEFAULT $1
    -3725720620571416769  0.58     0.67   0.67  5.05%   ALTER TABLE builds DROP COLUMN IF EXISTS status_reason
    7728640994882223737   0.33     0.50   0.50  2.89%   not available
    not attributed        9.58     10.00  9.99  83.03%
  Timeout
    Query ID              Average  Peak  p99   Share   Query
    --------------------  -------  ----  ----  ------  -------------------------------------------------------
    -5437515161187323548  1.67     1.67  1.67  64.52%  SELECT count(*), pg_sleep($1) FROM builds WHERE id < $2
    -8054442623989310696  0.92     1.17  1.16  35.48%  not available
  ...

Notes
  - Load is in average active sessions: the average number of sessions that were running or waiting at
    the same time.
  - Share is the share of the load in the covered period. In Queries in the busiest minutes, it is the
    share of the load of that wait event type in those minutes.
  - "not attributed" is load that pg_ash could not attribute to a query, such as queries that wait for a
    table lock. In Top queries, it is also the load of queries that were not among the top queries of a
    minute.
  - A query is "not available" when pg_stat_statements has no text for it, when its statement type is
    not shown, or when Errors lists query_text.
  - A minute without samples counts as no load, so no load does not prove that the database was idle.
  - Only the main database on the primary is covered. Load on read replicas is not included.

Read from the database in 0.28 seconds
```

### ロールアップと保持 {#rollup-and-retention}

サンプリングがオンの間、Sidekiqのcronジョブは古いサンプルをサマリー化し、削除します:

| ジョブ | 実行 | 効果 |
|-----|------|--------|
| `pg_ash_rollup_minute_worker` | 毎分 | 生のサンプルを1分ごとに1行にサマリー化します。 |
| `pg_ash_rollup_hour_worker` | 毎時 | 分単位の行を1時間ごとに1行にサマリー化します。 |
| `pg_ash_rotate_worker` | 00:03から05:03まで毎時 | 1日1回、最も古い日の生のサンプルを削除します。それ以外の実行は再試行です。 |
| `pg_ash_rollup_cleanup_worker` | 03:07から05:07まで毎時 | 保持期間を超えた分単位および時間単位の行を削除します。 |

時刻は[cronジョブのタイムゾーン](../../settings/sidekiq.md#cron-jobs-time-zone)で、デフォルトはUTCです。

`pg_ash`のデフォルト設定では、生のサンプルは丸1日分と当日分、分単位の行は30日分、時間単位の行は5年分保持されます。保持期間の値は`ash.config`テーブルにあります。これらに対する管理者設定は[イシュー608100](https://gitlab.com/gitlab-org/gitlab/-/work_items/608100)で提案されています。

生のサンプルは、サマリー化された後にのみ削除されます。ローテーションがこれを確認できない場合は失敗し、`gitlab_pg_ash_consecutive_rotate_failures`メトリクスが増加します。`gitlab:db:pg_ash:status`Rakeタスクは同じカウンターを表示します。

サンプリングをオフにすると、ジョブは停止します。それまでに収集されたデータは、`pg_ash`をアンインストールするか、新しいサンプル間隔が適用されるまで保持されます。
