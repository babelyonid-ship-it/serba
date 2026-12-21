---
stage: Analytics
group: Platform Insights
info: To determine the technical writer assigned to the Stage/Group associated with this page, see <https://handbook.gitlab.com/handbook/marketing/product-and-technical-marketing/technical-writing/#assignments>
title: GLQL表示タイプ
---

{{< details >}}

- プラン: Free、Premium、Ultimate
- 提供形態: GitLab.com、GitLab Self-Managed、GitLab Dedicated

{{< /details >}}

{{< history >}}

- [GitLab](https://gitlab.com/groups/gitlab-org/-/work_items/14767) 17.4で、`glql_integration`という機能フラグとともに[導入](../../administration/feature_flags/_index.md)されました。デフォルトでは無効になっています。
- GitLab 18.3で[一般提供](https://gitlab.com/gitlab-org/gitlab/-/issues/554870)になりました。機能フラグ`glql_integration`は削除されました。

{{< /history >}}

表示タイプは、[埋め込みビュー](_index.md#embedded-views)がGLQLクエリの結果をどのようにレンダリングするかを制御します。ビューのソースで`display`パラメータを使用して、表示タイプを設定します。

`display`パラメータを設定しない場合、結果はリストとしてレンダリングされます。

一部の表示タイプは任意のクエリで動作します。その他は、データをディメンションとメトリクスに集約する[分析モード](_index.md#analytics-mode)でのみ動作します。

次の表示タイプはすべてのモードで利用できます:

| 表示タイプ                  | `display`の値 | 説明 |
| ----------------------------- | --------------- | ----------- |
| テーブル               | `table`         | 結果ごとに1行、フィールドごとに1列のテーブル。 |
| リスト                 | `list`          | 結果の順序なしリスト。 |
| 順序付きリスト | `orderedList`   | 結果の番号付きリスト。 |

次の表示タイプは分析モードでのみ利用できます:

| 表示タイプ                  | `display`の値 | 説明 |
| ----------------------------- | --------------- | ----------- |
| 単一の統計 | `stat`          | 集約された単一のメトリクスが大きな値として表示されます。 |
| 縦棒チャート | `columnChart`   | 定義されたディメンションによってカテゴリー間でメトリクスを比較するチャート。 |
| 棒チャート | `barChart` | ディメンションで定義されたカテゴリ全体のメトリクスを比較する水平チャートです。 |
| 棒リスト | `barList` | 各ディメンション値を合計に対する割合として示す水平チャート。 |
| 折れ線チャート     | `lineChart`     | 1つ以上のメトリクスをディメンションにわたる線としてプロットし、トレンドを示すチャート。 |
| エリアチャート     | `areaChart`     | トレンドとボリュームを示すために、1つ以上のメトリクスを塗りつぶされたエリアとしてディメンション上にチャートとしてプロットするチャートです。 |
| ヒートマップ     | `heatMap`     | ディメンション値のペアごとに1つずつ、濃い色のセルほど大きな値を表す網掛けセルのグリッド。 |
| 発散棒チャート | `divergingBarChart` | 共有のカテゴリ列を中心に2つのメトリクスを左右対称に表示し、それぞれが自身の最大の棒に合わせてスケーリングされるチャート。 |

## テーブル {#table}

{{< history >}}

- 動的な説明と`hiddenMetrics`がGitLab 19.5で[導入](https://gitlab.com/gitlab-org/gitlab/-/merge_requests/256879)されました。

{{< /history >}}

テーブルは、結果ごとに1行、[フィールド](fields.md)ごとに1列をレンダリングします。

テーブルを列で並べ替えるには、列のヘッダーを選択します。このビューは、ビューに読み込まれた行を並べ替えます。結果セット全体ではありません。

テーブルは結果を説明できます。これには[分析モード](_index.md#analytics-mode)が必要です。`displayConfig`の下に`description`を設定し、メトリクスを列から除外するには`hiddenMetrics`を設定します。プレースホルダーの構文とルールについては、[動的な説明](#dynamic-descriptions)を参照してください。

ページ間など行が変化してもカラム境界を維持するには、`displayConfig`の下に`columnWidths`を設定します。これは、列名をテーブル幅に対する割合（1から100）にマッピングします。幅が指定されていない列は、残りのスペースを共有します。指定したサイズの列に収まらないテキストは切り捨てられ、ホバーすると全文を確認できます。

```yaml
displayConfig:
  columnWidths:
    group: 35
    project: 25
```

### 例 {#example}

`gitlab-org/gitlab`プロジェクトで現在のユーザーに割り当てられた最初の5つのオープンイシューをテーブルとして、`title`、`state`、`health`、`epic`、`milestone`、`weight`、および`updated`列とともに表示するには:

````yaml
```glql
display: table
title: My open issues
fields: title, state, health, epic, milestone, weight, updated
limit: 5
query: type = Issue AND project = "gitlab-org/gitlab" AND assignee = currentUser() AND state = opened
```
````

## リスト {#list}

リストは結果を順序なしリストとしてレンダリングします。リストはデフォルトの表示タイプです。

### 例 {#example-1}

`gitlab-org/gitlab`プロジェクトで現在のユーザーに割り当てられた最初の5つのオープンイシューをリストとして、期限日で最も早いものから順に並べ替え、`title`、`health`、および`due`フィールドを表示するには:

````yaml
```glql
display: list
fields: title, health, due
limit: 5
sort: due asc
query: type = Issue AND project = "gitlab-org/gitlab" AND assignee = currentUser() AND state = opened
```
````

## 順序付きリスト {#ordered-list}

順序付きリストは結果を番号付きリストとしてレンダリングします。結果の順序が意味のある場合（例えばランキングなど）は、順序付きリストを使用します。

### 例 {#example-2}

`gitlab-org/gitlab`プロジェクトで現在のユーザーに割り当てられた最初の5つのオープンイシューを順序付きリストとして、期限日で最も早いものから順に並べ替え、`title`、`health`、および`due`フィールドを表示するには:

````yaml
```glql
display: orderedList
fields: title, health, due
limit: 5
sort: due asc
query: type = Issue AND project = "gitlab-org/gitlab" AND assignee = currentUser() AND state = opened
```
````

## 単一の統計 {#single-stat}

{{< history >}}

- GitLab 19.2で[導入](https://gitlab.com/gitlab-org/gitlab/-/merge_requests/241395)されました。
- `compact`表示オプションがGitLab 19.5で[導入](https://gitlab.com/groups/gitlab-org/-/work_items/23470)されました。
- 動的な説明がGitLab 19.5で[導入](https://gitlab.com/gitlab-org/gitlab/-/merge_requests/255287)されました。
- 時間バケットディメンションがGitLab 19.6で[導入](https://gitlab.com/gitlab-org/gitlab/-/work_items/633019)されました。

{{< /history >}}

単一の統計は、[分析モード](_index.md#analytics-mode)からの集約された1つのメトリクスを大きな値として可視化します。合計や割合など、重要な数値を強調するには単一の統計を使用します。

単一の統計には以下が必要です:

- 分析モード。`mode: analytics`で設定します。
- `metrics`パラメータで設定する1つ以上のメトリクス。統計は最初のメトリクスの値を表示し、説明がそれらを参照していない限り、残りは無視します。
- `dimensions`なし、または`created(granularity=30d)`のような時間バケットディメンションを1つだけ指定します。

時間バケットディメンションを使用すると、統計は最新のバケットの値を表示します。統計はバケットを日付順に並べるため、`sort`はどのバケットが最新かには影響しません。その直前のバケットは前の期間となり、トレンドバッジとして表示されます。これは`churnedUsersCount`のような期間を比較するメトリクスに使用します。このようなメトリクスは、各バケットの直前のバケットに対して計算されるため、結果内で最も早いバケットは基準にすぎません。統計は、結果に前の期間よりさらに前のバケットも含まれている場合にのみ、トレンドバッジを表示します。

値はメトリクスに基づいて自動的にフォーマットされます。例えば、カウントは千の区切りを使用し、割合はパーセンテージとして表示されます。代わりに数値をコンパクト表記（例: `1.45M`）で表示するには、`displayConfig`の下に`compact: true`を設定します。レートはパーセント形式を維持し、期間は最大単位に切り下げられます。たとえば`1h 1m 1s`は`1h`になります。

値を説明するには、`displayConfig`の下に`description`を設定します。プレースホルダーの構文とルールについては、[動的な説明](#dynamic-descriptions)を参照してください。

### 例 {#example-3}

過去30日間のコード提案の総数を単一の統計として表示するには:

````yaml
```glql
display: stat
mode: analytics
query: type = CodeSuggestion and timestamp >= -30d
metrics: totalCount
```
````

クエリが選択する他のメトリクスと合わせて値を説明するには:

````yaml
```glql
display: stat
displayConfig:
  description: "%{acceptedCount} of %{shownCount} suggestions accepted"
mode: analytics
query: type = CodeSuggestion and timestamp >= -30d
metrics: acceptanceRate, acceptedCount, shownCount
```
````

## 縦棒チャート {#column-chart}

{{< history >}}

- GitLab 19.1で[導入](https://gitlab.com/groups/gitlab-org/-/work_items/21212)されました。
- `maxSeries`表示オプションがGitLab 19.5で[導入](https://gitlab.com/groups/gitlab-org/-/work_items/23470)されました。

{{< /history >}}

縦棒チャートは、[分析モード](_index.md#analytics-mode)からの集約されたデータを可視化します。ディメンションで定義されたカテゴリー間でメトリクスを比較するには、縦棒チャートを使用します。

縦棒チャートには以下が必要です:

- 分析モード。`mode: analytics`で設定します。
- 結果をグループ化するための1つまたは2つの`dimensions`。
- プロットするメトリクスが少なくとも1つ（`metrics`パラメータを使用）。

ディメンションとメトリクスの数がチャートのレンダリング方法を決定します:

- 1つ以上のメトリクスを持つ1つのディメンションは、各メトリクスの列をプロットします。これらの列をスタックするには、`displayConfig`の下に`stacked: true`を設定します。単一のメトリクスの場合、`stacked`は表示に影響しません。
- 1つのメトリクスを持つ2つのディメンションは、2番目のディメンションでグループ化された積み重ね縦棒チャートをプロットします。2つのディメンションがある場合、使用できるメトリクスは1つのみで、GitLabは`displayConfig.stacked`を無視します。

2つのディメンションがある場合、`displayConfig`の下の`maxSeries`オプションは、2番目のディメンション値がそれぞれ独自のセグメントを持つ数を制限します。合計値が最も大きい値はそのまま維持され、残りは`Other (N)`セグメントにまとめられます。制限を超えた単一の値はそのまま保持されます。`maxSeries`を指定しない場合、すべての値がセグメントを持ちます。`maxSeries`の値が0より大きい整数でない場合は無視されます。

### 例 {#example-4}

過去30日間のコード提案の使用状況を言語別に縦棒チャートとして表示するには:

````yaml
```glql
display: columnChart
mode: analytics
query: type = CodeSuggestion and timestamp >= -30d
dimensions: language
metrics: totalCount
```
````

メトリクスを並べてプロットする代わりに、単一の列にスタックするには:

````yaml
```glql
display: columnChart
displayConfig:
  stacked: true
mode: analytics
query: type = CodeSuggestion and timestamp >= -30d
dimensions: language
metrics: acceptedCount, rejectedCount
```
````

## 棒チャート {#bar-chart}

{{< history >}}

- GitLab 19.2で[導入](https://gitlab.com/groups/gitlab-org/-/work_items/21212)されました。
- `categoryLabels`、`colorBy`、`showAxisTitles`表示オプションがGitLab 19.4で[導入](https://gitlab.com/gitlab-org/gitlab/-/work_items/628025)されました。

{{< /history >}}

棒チャートは、[分析モード](_index.md#analytics-mode)からの集計データを水平棒として可視化します。棒チャートは、特にカテゴリラベルが長い場合に、ディメンションで定義されたカテゴリ全体のメトリクスを比較するのに使用します。

棒チャートには以下が必要です:

- 分析モード。`mode: analytics`で設定します。
- 結果をグループ化するための1つまたは2つの`dimensions`。
- プロットするメトリクスが少なくとも1つ（`metrics`パラメータを使用）。

ディメンションとメトリクスの数がチャートのレンダリング方法を決定します:

- 1つ以上のメトリクスを持つ1つのディメンションは、メトリクスごとに棒をプロットします。これらの棒をスタックするには、`displayConfig`の下で`stacked: true`を設定します。単一のメトリクスの場合、`stacked`は表示に影響しません。
- 1つのメトリクスを持つ2つのディメンションは、2番目のディメンションでグループ化されたスタックされた棒チャートをプロットします。2つのディメンションがある場合、使用できるメトリクスは1つのみで、GitLabは`displayConfig.stacked`を無視します。

棒チャートは最初の行を一番下に描画するため、最大の値を一番上にするには昇順で並べ替えます。チャートの高さは、デフォルトのチャートの高さまで、行に必要な分だけ高くなります。

棒チャートは`displayConfig`の下に次のオプションも受け付けます:

- `categoryLabels: valueAndShare`は、各カテゴリの値とその合計に対する割合をカテゴリラベルに追加します（例: `Returning · 1,555 · 78%`）。デフォルトの`plain`は、カテゴリ名のみを表示します。これは、1つのディメンションと1つのメトリクスの場合に限り、`usersCount`、`totalCount`、`acceptedCount`などのカウントメトリクスにのみ適用され、それ以外の場合は無視されます。合計は表示されている行の合計であるため、割合は常に表示されている内容の100%になります。この割合は、各項目が正確に1つのカテゴリに属している場合にのみ意味があります。たとえば`usersCount`の場合、複数のカテゴリでアクティブなユーザーは各行で1回ずつカウントされるため、この割合はユーザーの割合ではありません。クエリが`limit`を使用している場合、合計には現在のページの行のみが含まれます。
- `colorBy: category`は、系列全体に1色を使う代わりに、各棒にブルー系のスケールから独自の単色の濃淡を割り当てます。一番上の棒は最も濃い色合いになり、ライトモードでは最も暗く、ダークモードでは最も明るくなるため、どちらのモードでも棒を見やすく保てます。1つのディメンションと1つのメトリクスが必要で、それ以外の場合は無視されます。
- `showAxisTitles: false`は両方の軸タイトルを非表示にします。

### 例 {#example-5}

過去30日間の言語ごとのコード提案の使用状況を棒チャートとして表示するには:

````yaml
```glql
display: barChart
mode: analytics
query: type = CodeSuggestion and timestamp >= -30d
dimensions: language
metrics: totalCount
```
````

メトリクスを並べてプロットするのではなく、単一の棒にスタックするには:

````yaml
```glql
display: barChart
displayConfig:
  stacked: true
mode: analytics
query: type = CodeSuggestion and timestamp >= -30d
dimensions: language
metrics: acceptedCount, rejectedCount
```
````

軸タイトルなしで、各言語の受け入れられた提案の割合をラベル付きの個別に色分けされた棒で表示するには:

````yaml
```glql
display: barChart
displayConfig:
  categoryLabels: valueAndShare
  colorBy: category
  showAxisTitles: false
mode: analytics
query: type = CodeSuggestion and timestamp >= -30d
dimensions: language
metrics: acceptedCount
sort: acceptedCount asc
```
````

## 棒リスト {#bar-list}

{{< history >}}

- GitLab 19.4で[導入](https://gitlab.com/gitlab-org/gitlab/-/work_items/623319)されました。
- `valueLabels`、`color`、`scale`表示オプションがGitLab 19.5で[導入](https://gitlab.com/gitlab-org/gitlab/-/work_items/628026)されました。
- ディメンションのないクエリに対するメトリクスからの行、および`color: gray`がGitLab 19.5で[導入](https://gitlab.com/gitlab-org/gitlab/-/work_items/628932)されました。
- 2次元の積み上げ棒と`maxSeries`表示オプションがGitLab 19.5で[導入](https://gitlab.com/groups/gitlab-org/-/work_items/23470)されました。
- `metricRows`表示オプションがGitLab 19.5で[導入](https://gitlab.com/gitlab-org/gitlab/-/work_items/628025)されました。
- 動的な説明と`hiddenMetrics`がGitLab 19.5で[導入](https://gitlab.com/gitlab-org/gitlab/-/merge_requests/256879)されました。

{{< /history >}}

棒リストは、[分析モード](_index.md#analytics-mode)からの集計データを水平棒として可視化します。デフォルトでは、各棒の長さは全行の合計に対するその行の割合であり、最大の行との比較ではありません。棒リストは「全体のうちこれがどのくらいの割合を占めるか」に答え、棒チャートは「これらが互いにどのように比較されるか」に答えます。

棒リストには以下が必要です:

- 分析モード。`mode: analytics`で設定します。
- 最大2つの`dimensions`値。
- `metrics`パラメータで設定する少なくとも1つのメトリクス。

1つのディメンションの場合、各行はそのディメンションの値であり、最初のメトリクスが行の値を設定します。複数のメトリクスを指定したクエリは、最初のメトリクスを表示し、残りは無視します。行は値の降順で並べ替えられます。3つ以上のディメンションを指定するとビューで検証エラーが発生します。2つのディメンションとともに複数のメトリクスを指定した場合も同様です。

ディメンションがない場合、各メトリクスがクエリで指定された順序で1つの行になります。これは、マージまでの中央値や75パーセンタイルの時間など、単一の指標のパーセンタイルやカウントを比較する場合に使用します。各行の値はそのメトリクスの単位でフォーマットされるため、期間はミリ秒の数値ではなく`9h 24m`のように表示されます。これらの行は順序を維持し、`Other`行に折りたたまれることはなく、前の期間との変化も表示されません。マージリクエストのないパーセンタイルなど、レスポンスに値がないメトリクスは、空の棒とともにエムダッシュ（`—`）として表示されます。

一部のメトリクスはディメンションを省略できません。`returningUsersCount`のように、1つの時間バケットを直前のバケットと比較するメトリクスには、日付ディメンションが必要です。ディメンションを持つクエリからメトリクスごとに1行を取得するには、`displayConfig`の下に`metricRows: true`を設定します。値はレスポンスの最初の行から取得されるため、目的の行が先頭になるようにクエリを並べ替えます。このようなメトリクスを単一の数値として表示するには、代わりに[単一の統計](#single-stat)を使用します。

ディメンションがある場合、`displayConfig`の下の`maxRows`オプションは、1ページに表示する行数を設定します。デフォルトは6で、行は値が大きい順にランク付けされます。クエリがそれ以上の行を返す場合、**前ページ**と**次ページ**のコントロールは、すでに[自動取得済み](#pagination-support)の行をページ送りするため、ページをめくっても新たな取得は発生しません。その取得は1,000行で停止するため、ページ送りの対象は最初の1,000行までです。ページサイズを超える1行は、独自のページを開始するのではなく、最初のページにとどまります。割合は、すべてのページにわたる合計に対して相対的なままです。`maxRows`の値が0より大きい整数でない場合は、デフォルトにフォールバックします。

合計に対する割合は、メトリクスがカウントまたは合計である場合にのみ意味を持ちます。平均値や中央値などのメトリクスでは、割合の背後にある合計には意味がありません。

ディメンションのない棒リストは、メトリクスごとに1本の棒を表示します。棒を表示せずに説明のためだけにメトリクスを選択するには、`displayConfig`の下の`hiddenMetrics`に追加します。プレースホルダーの構文と`hiddenMetrics`のルールについては、[動的な説明](#dynamic-descriptions)を参照してください。

### 1つのディメンション {#one-dimension}

各行はそのディメンションの1つの値です。

各行のラベルは、棒の末端を超えた値を表示し、`displayConfig`の下の`valueLabels`で制御します:

- `valueLabels: shareAndValue`がデフォルトです。これは、行の合計に対する割合とコンパクトな値を表示します（例: `89% · 85.6k`）。
- `valueLabels: value`は、行の値のみを完全な桁数で表示します（例: `1,071`）。割合よりもカウントのほうが重要な場合に使用します。

棒の色は`displayConfig`の下の`color`で設定します:

- `color: orange`がデフォルトです。これは既存の見た目と一致します。
- `color: blue`は、他のGLQLチャートが最初の系列に使用するものと同じブルーで棒を描画します。これはチャートパレットのデフォルトカラーです。
- `color: gray`は、色付きのリストの横に表示するベースラインとして、ニュートラルなグレーの棒を描画します。

棒の長さは、`displayConfig`の下の`scale`で設定されたスケールに対して測定されます:

- `scale: total`がデフォルトです。棒の長さは、全行の合計に対するその行の割合であり、トラックは全体の100%として表され、棒の後ろの隙間は合計の残りの部分です。
- `scale: max`は、最大の行がトラックを満たすようにし、他のすべての棒をそれに対する相対サイズにするため、棒同士で行を比較できます。行が多い場合や均等に分散している場合に使用します。そのような場合、合計に対する割合では、どの棒も短くなってしまいます。

ラベルは`scale`の影響を受けません。`valueLabels: shareAndValue`を使用した場合、`scale`が何であっても、常に合計に対する割合が表示されます。

`valueLabels`、`color`、または`scale`にそれ以外の値を指定すると、ビューで検証エラーが発生します。

### 2つのディメンション {#two-dimensions}

各行は最初のディメンションの値であり、その棒はチャートの下に凡例を伴って、2番目のディメンションの値ごとに1つずつ積み上げセグメントに分割されます。行には、コンパクトな合計がラベル表示されます。

`displayConfig`の下の`maxSeries`オプションは、2番目のディメンション値がそれぞれ独自のセグメントを持つ数を制限し、残りは`Other (N)`セグメントにまとめられます。制限を超えた単一のセグメントはそのまま保持されます。デフォルトは6です。

行は1つのディメンションの場合と同じ`maxRows`とコントロールでページ送りされ、各行はそのセグメントを維持します。

凡例の項目を選択すると、そのセグメントが非表示になり、残りの棒とラベルが表示されている合計に合わせて再スケーリングされます。

`valueLabels`、`color`、`scale`オプションおよび前期間との比較は、1つのディメンションのみに適用されます。

### 例 {#examples}

過去30日間の言語別のコード提案使用状況を棒リストとして表示するには:

````yaml
```glql
display: barList
mode: analytics
query: type = CodeSuggestion and timestamp >= -30d
dimensions: language
metrics: totalCount
```
````

デフォルトの6行を超えて表示するには:

````yaml
```glql
display: barList
displayConfig:
  maxRows: 10
mode: analytics
query: type = CodeSuggestion and timestamp >= -30d
dimensions: language
metrics: totalCount
```
````

過去30日間のフロータイプ別のDuo Agent Platformセッションを、ブルーで各ラベルに値のみを表示し、合計ではなく最大の行に対して棒をサイズ調整して表示するには:

````yaml
```glql
display: barList
displayConfig:
  valueLabels: value
  color: blue
  scale: max
mode: analytics
query: type = AgentPlatformSession and created >= -30d
dimensions: flowType
metrics: usersCount
```
````

過去30日間にマージされたマージリクエストについて、中央値と75パーセンタイルのマージまでの時間を、パーセンタイルごとに1行ずつ、長いほうの棒がトラックを埋めるように比較するには:

````yaml
```glql
display: barList
displayConfig:
  valueLabels: value
  scale: max
mode: analytics
query: type = MergeRequest and merged >= -30d
metrics: timeToMergeQuantile(0.5) as "Median", timeToMergeQuantile(0.75) as "p75"
```
````

期間中にアクティブだったユーザーを、その前の期間にもセッションがあったユーザーとなかったユーザーに、それぞれ1行として分割するには。このクエリは連続する2つの30日間の期間をカバーします。これは、`returningUsersCount`がそれ以前の期間と比較する対象を持たないためであり、また最新のバケットを先頭にソートすることで、`metricRows`が後のバケットを読み取るようにします。`origin`はバケットを範囲の開始にアンカーするため、Unixエポックから数える代わりに、範囲の開始に合わせて並びます:

````yaml
```glql
display: barList
displayConfig:
  metricRows: true
mode: analytics
query: type = DuoWorkflow and created >= 2026-07-16 and created < 2026-09-14
dimensions: created(granularity=30d, origin=2026-07-16)
metrics: joinedUsersCount as "New", returningUsersCount as "Returning"
sort: created desc
```
````

過去30日間の各ユーザーのセッションをフロータイプ別に分割し、最大4つのフロータイプをそれぞれ独自のセグメントとして表示するには:

````yaml
```glql
display: barList
displayConfig:
  maxSeries: 4
mode: analytics
query: type = AgentPlatformSession and created >= -30d
dimensions: user, flowType
metrics: totalCount
```
````

## 折れ線チャート {#line-chart}

{{< history >}}

- GitLab 19.1で[導入](https://gitlab.com/gitlab-org/gitlab/-/merge_requests/240016)されました。

{{< /history >}}

折れ線チャートは、[分析モード](_index.md#analytics-mode)からの集約されたデータを1つ以上の線として可視化します。時間経過など、ディメンションにわたるメトリクスの変化を示すには、折れ線チャートを使用します。

折れ線チャートには以下が必要です:

- 分析モード。`mode: analytics`で設定します。
- X軸に正確に1つの`dimension`。
- プロットする`metric`が少なくとも1つ。各メトリクスは個別の線としてレンダリングされます。

### 例 {#example-6}

過去30日間のコード提案の使用状況を言語別に折れ線チャートとして、総提案数に1本、承認された提案数に1本の線を表示するには:

````yaml
```glql
display: lineChart
mode: analytics
query: type = CodeSuggestion and timestamp >= -30d
dimensions: language
metrics: totalCount, acceptedCount
```
````

## エリアチャート {#area-chart}

{{< history >}}

- GitLab 19.3で[導入](https://gitlab.com/gitlab-org/glql/-/work_items/103)されました。

{{< /history >}}

エリアチャートは、[分析モード](_index.md#analytics-mode)からの集計データを1つ以上の塗りつぶされたエリアとして可視化します。エリアチャートは、時間などディメンション全体のメトリクスがどのように変化するかを示し、トレンドの背後にあるボリュームを強調するのに使用します。

エリアチャートには以下が必要です:

- 分析モード。`mode: analytics`で設定します。
- 結果をグループ化するための1つまたは2つの`dimensions`。
- プロットするメトリクスが少なくとも1つ（`metrics`パラメータを使用）。

ディメンションとメトリクスの数がチャートのレンダリング方法を決定します:

- 1つ以上のメトリクスを持つ1つのディメンションは、メトリクスごとにエリアをプロットします。エリアは半透明の塗りつぶしでオーバーラップします。代わりにエリアを累計的にスタックするには、`displayConfig`の下で`stacked: true`を設定します。単一のメトリクスの場合、`stacked`は表示に影響しません。
- 1つのメトリクスを持つ2つのディメンションは、2番目のディメンションでグループ化されたスタックされたエリアチャートをプロットします。2つのディメンションがある場合、使用できるメトリクスは1つのみで、GitLabは`displayConfig.stacked`を無視します。

### 例 {#example-7}

過去30日間に表示および承諾されたコード提案をオーバーラップするエリアとして表示するには:

````yaml
```glql
display: areaChart
mode: analytics
query: type = CodeSuggestion and timestamp >= -30d
dimensions: timestamp
metrics: shownCount, acceptedCount
```
````

代わりにメトリクスを累計的にスタックするには:

````yaml
```glql
display: areaChart
displayConfig:
  stacked: true
mode: analytics
query: type = CodeSuggestion and timestamp >= -30d
dimensions: timestamp
metrics: shownCount, acceptedCount
```
````

## ヒートマップ {#heat-map}

{{< history >}}

- GitLab 19.4で[導入](https://gitlab.com/gitlab-org/gitlab/-/work_items/628031)されました。
- `maxColumns`と`maxRows`表示オプションがGitLab 19.5で[導入](https://gitlab.com/gitlab-org/gitlab/-/work_items/628031)されました。

{{< /history >}}

ヒートマップは、[分析モード](_index.md#analytics-mode)からの集計データを、ディメンション値のペアごとに1セルの網掛けセルのグリッドとして可視化します。ヒートマップを使用すると、2つのディメンションにわたって単一のメトリクスを一度に比較し、最大の値がどこにあるかを確認できます。

ヒートマップには以下が必要です:

- 分析モード。`mode: analytics`で設定します。
- 結果をグループ化するための、正確に2つの`dimensions`。最初のディメンションは列に沿って、2番目は行に沿って並びます。
- セルを網掛けするための、正確に1つのメトリクス（`metrics`パラメータを使用）。

各セルはその値を表示し、値が大きくなるにつれて明るい色から暗い色へと網掛けされます。網掛けは結果内の値から導き出された固定の帯を使用するため、濃い色のセルは常に大きな値を意味します。値がまったくないセルは、最も明るい色ではなくニュートラルなグレーで網掛けされるため、小さな値が存在しない値と誤解されることはありません。セルにホバーすると、その行、列、正確な値が表示されます。

グリッドの上のパネルを説明するには、`displayConfig`の下に`description`を設定します。

グリッドが描画するディメンション値の数を制限するには、`displayConfig`の下に`maxColumns`または`maxRows`を設定します。`maxColumns`は列に沿って並ぶ最初のディメンションを制限し、`maxRows`は行に沿って並ぶ2番目のディメンションを制限します。保持される値は、もう一方の軸全体で合計されたメトリクスによってランク付けされた最大の値であり、制限された軸は値の大きい順に並べられ、同点の場合はラベルで決着します。この並べ替えは、その軸に対して`sort`が与える並べ替えに取って代わります。もう一方の軸は引き続きクエリに従います。

制限を超える値は削除され、グリッド上にはそれらが欠落していることを示すものは何も表示されないため、パネルのタイトルや説明で制限を明記してください。どちらのオプションにもデフォルトはなく、0より大きい整数でない値は無視されます。

### 例 {#example-8}

過去30日間のIDEと言語別のコード提案の使用量を比較するには:

````yaml
```glql
display: heatMap
mode: analytics
query: type = CodeSuggestion and timestamp >= -30d
dimensions: ideName, language
metrics: totalCount
```
````

グリッドの上に説明を追加するには:

````yaml
```glql
display: heatMap
displayConfig:
  description: Code Suggestions accepted per language, by IDE.
mode: analytics
query: type = CodeSuggestion and timestamp >= -30d
dimensions: ideName, language
metrics: acceptedCount
```
````

最も使用頻度の高い5つのIDEのみを表示するには:

````yaml
```glql
display: heatMap
displayConfig:
  description: Code Suggestions accepted per language, for the five busiest IDEs.
  maxColumns: 5
mode: analytics
query: type = CodeSuggestion and timestamp >= -30d
dimensions: ideName, language
metrics: acceptedCount
```
````

## 発散棒チャート {#diverging-bar-chart}

発散棒チャートは、[分析モード](_index.md#analytics-mode)からの集計データを、共有の中央揃えのカテゴリ列を中心に左右対称に表示される2つのメトリクスとして可視化します。最初のメトリクスの棒は中央から左方向に伸び、2番目のメトリクスの棒は右方向に伸びます。発散棒チャートは、一方のメトリクスが絶対値でもう一方をはるかに上回る可能性がある場合に、カテゴリ間で2つのメトリクスを比較するために使用します。

チャートの各半分は、それぞれ独自に最大の棒に合わせて独立してスケーリングされます。これは、あるカテゴリが一方のメトリクスでは小さな割合を占め、もう一方では大部分を占めていても、両方の棒がチャートのそれぞれの側を満たすことを意味します。2つの半分は異なるスケールを使用するため、棒の長さは片方の半分の中でのみ比較可能であり、中央をまたいで比較することはできません。

発散棒チャートには以下が必要です:

- 分析モード。`mode: analytics`で設定します。
- 結果をグループ化するための、`dimensions`内の正確に1つの値。
- プロットするための、正確に2つのメトリクス（`metrics`パラメータを使用）。

正確に1つのディメンションと正確に2つのメトリクス以外を指定すると、ビューで検証エラーが発生します。

行は、クエリが返す順序でレンダリングされます。発散棒チャートは行自体を並べ替えないため、この順序を制御するには`sort`を使用します。各メトリクスの値はそのメトリクス自身の単位でフォーマットされるため、カウントとレートを組み合わせることができます。

カテゴリ列はチャートの幅に対する割合であるため、収まらないカテゴリラベルは切り捨てられます。狭いパネルでは、カテゴリ名を短く保ってください。

この表示タイプには`displayConfig`オプションはありません。

### 例 {#example-9}

過去30日間のフロータイプ別にグループ化した、GitLab Duo Agent Platformのユニークユーザー数とセッション総数を比較するには:

````yaml
```glql
display: divergingBarChart
mode: analytics
query: type = AgentPlatformSession and created >= -30d
dimensions: flowType
metrics: usersCount, totalCount
sort: totalCount desc
```
````

## 動的な説明 {#dynamic-descriptions}

{{< history >}}

- 単一の統計用の動的な説明がGitLab 19.5で[導入](https://gitlab.com/gitlab-org/gitlab/-/merge_requests/255287)されました。
- 棒リストとテーブル用の動的な説明がGitLab 19.5で[導入](https://gitlab.com/gitlab-org/gitlab/-/merge_requests/256879)されました。
- 棒リストとテーブル用の`hiddenMetrics`がGitLab 19.5で[導入](https://gitlab.com/gitlab-org/gitlab/-/merge_requests/256879)されました。

{{< /history >}}

`stat`、`barList`、`table`表示タイプは、[分析モード](_index.md#analytics-mode)で動的な説明をサポートします。説明を使用して、可視化と並べて結果を文章で要約します。

結果を説明するには、`displayConfig`の下に`description`を設定します。説明には`%{metricName}`プレースホルダーを含めることができます。ここで`metricName`は`metrics`からメトリクスを識別します。GitLabは各プレースホルダーを、そのメトリクスの値に、そのメトリクス自身の単位でフォーマットして置き換えます。クエリが選択していないメトリクスを指定するプレースホルダーは、検証エラーを表示します。メトリクスの値がレスポンスにない場合、そのプレースホルダーはエムダッシュ（`—`）として表示されます。

メトリクスは常にキー名で識別されますが、重複したパラメータ化メトリクスの場合は除き、その場合は識別のためにエイリアスが必要です。たとえば、`metrics: totalCount as "count"`は依然として`%{totalCount}`として参照されます。これは、エイリアスがラベルのみを設定するためです。`metrics: durationQuantile(0.5) as "Median", durationQuantile(0.95) as "p95 duration"`のように、同じメトリクスが異なるパラメータで2回表示される場合、各エイリアスがキーになるため、`%{Median}`および`%{p95 duration}`として参照します。

棒リストとテーブルでは、クエリに`dimensions`がある場合、説明でプレースホルダーを使用できません。これはビューで次の検証エラーを引き起こします: `Description placeholders cannot be used with dimensions.`プレースホルダーは1つの行を読み取るため、ディメンションがあると、1つのグループの値があたかもすべてのグループをカバーしているかのように表示されてしまいます。プレースホルダーのない説明は、ディメンションがあっても機能します。

棒リストとテーブルでは、棒や列から除外するメトリクスのリストとして、`displayConfig`の下に`hiddenMetrics`を設定します。プレースホルダーと同じ方法で指定します。`durationQuantile`のような重複したメトリクスの基本名を指定すると、そのすべてのコピーが非表示になります。GitLabはそれらのメトリクスを引き続き実行するため、説明でそれらを引用できます。`hiddenMetrics`の値がリストでない場合、またはクエリのメトリクスのいずれでもない名前を指定した場合、ビューで検証エラーが発生します。棒リストでは、`hiddenMetrics`から除外されていないメトリクスが少なくとも1つ必要です。

説明は可視化の上に表示されます。クエリの読み込み中は、プレースホルダーを含む説明は非表示のままなので、まだ値がないエムダッシュが一瞬表示されることはありません。

### 例 {#example-10}

GitLab Duoによって作成されたマージリクエストのマージまでの中央値と75パーセンタイルの時間をプロットし、3本目の棒を描画せずにマージ件数を引用するには:

````yaml
```glql
display: barList
mode: analytics
query: type = MergeRequest and createdByDuo = true and merged >= -30d
metrics: timeToMergeQuantile(0.5) as "Median", timeToMergeQuantile(0.75) as "p75", throughputCount
displayConfig:
  description: "%{throughputCount} merged merge requests"
  hiddenMetrics: [throughputCount]
```
````

## ページネーションのサポート {#pagination-support}

{{< history >}}

- 分析モードの可視化の自動ページネーションがGitLab 19.5で[導入](https://gitlab.com/gitlab-org/glql/-/work_items/170)されました。
- 分析モードのテーブル用の**前ページ**と**次ページ**のページングがGitLab 19.6で[導入](https://gitlab.com/gitlab-org/gitlab/-/work_items/633584)されました。
- `columnWidths`がGitLab 19.6で[導入](https://gitlab.com/gitlab-org/gitlab/-/merge_requests/262111)されました。
- `limit`を持つ分析モードチャート用の**前ページ**と**次ページ**のコントロールがGitLab 19.6で[導入](https://gitlab.com/gitlab-org/gitlab/-/merge_requests/264152)されました。

{{< /history >}}

すべてのモードで利用可能な表示タイプは、結果の最初のページを表示し、追加のページをフェッチするための**さらに読み込む**アクションを提供します。詳細については、[ページネーション](_index.md#pagination)を参照してください。

分析モードのテーブルは、**前ページ**と**次ページ**のコントロールを使用して、`limit`行（デフォルトでは20行）を1ページ分表示します。**次ページ**は次のページを取得し、**前ページ**はすでに取得済みのページに戻ります。列で並べ替えると、現在のページ内の行が並べ替えられます。

チャートや統計などの分析モードの集計可視化には、**さらに読み込む**アクションはありません。最大1,000行まで、集計結果のすべてのページを自動的に取得します。

クエリが1,000行を超える集計行を返す場合、可視化には最初の1,000行が表示されます。すべてのデータを確認するには、クエリにフィルターを追加するか、グループ化するディメンションの数を減らしてください。

### チャートをページ送りする {#page-through-a-chart}

一度に表示する最初のディメンションの値の数を指定するには、列、線、棒、エリア、または発散棒チャートに`limit`を設定します。**前ページ**と**Next**のコントロールで残りをページ送りします。各ページにはその値のすべての行が表示されるため、2つのディメンションがある場合、棒は常にその完全な内訳を表示します。2つのディメンションがある場合、凡例にはすべてのページで全系列が表示されるため、各系列は色を維持します。コントロールはすでに取得済みの行をページ送りするため、ページをめくっても新たな取得は発生せず、ページ送りの対象は最初の1,000行までです。すべての値が1ページに収まる場合、コントロールは表示されません。

`stat`、`barList`、`heatMap`の場合、代わりに`limit`でその数の行を1ページ分取得し、最大100行までとなります。
