---
title: CI/CDインプットのフォールバック値
stage: verify
level: secondary
tier: [ Free, Premium, Ultimate ]
offering: [ gitlab_com, self_managed, gitlab_dedicated, gitlab_dedicated_for_government ]
documentation_link: "../../../ci/inputs/#default"
work_item: "https://gitlab.com/gitlab-org/gitlab/-/work_items/578504"
categories: [ Pipeline Composition ]
weight: 50
---

以前のバージョンのGitLabでは、インプットまたは[コンポーネントコンテキスト](../../../ci/components/_index.md#use-component-context-in-components)の値が空の場合、別の値にフォールバックすることができませんでした。
たとえば、ブランチやコミットSHAからインクルードされたコンポーネントはコンポーネントバージョンが空になるため、イメージタグでそのバージョンを使用することができませんでした。

`default`補間関数を使用することで、空の値をフォールバック値に置き換えられるようになりました。
フォールバックには、固定文字列、別のインプット、またはコンポーネントコンテキストフィールドを指定できます。
チェーンすることで、ユーザー指定のタグ、リリース済みバージョン、コミットSHAの順に複数の値を試すことも可能です。

コンポーネント作成者は、迂回措置をとらなくてもリリース前のバージョンをテストしたり、インプットを任意にしたりできます。
